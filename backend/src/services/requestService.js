import pool from '../db/pool.js';
import { quantity } from './warehouseService.js';

const BASE_SELECT = `
  SELECT 
    r.*,
    p.name AS project_name, p.location AS project_location,
    f.full_name AS foreman_name, f.email AS foreman_email, f.phone AS foreman_phone,
    s.full_name AS supplier_name,
    sk.full_name AS storekeeper_name
  FROM material_requests r
  JOIN projects p ON r.project_id = p.id
  JOIN users f ON r.foreman_id = f.id
  LEFT JOIN users s ON r.supplier_id = s.id
  LEFT JOIN users sk ON r.storekeeper_id = sk.id
`;

const getItems = async (requestId, queryable = pool) => {
  const res = await queryable.query(`
    SELECT i.*, m.name AS material_name, m.unit, m.color, m.category
    FROM material_request_items i
    JOIN materials m ON i.material_id = m.id
    WHERE i.request_id = $1
    ORDER BY m.name
  `, [requestId]);
  return res.rows;
};

export const requestService = {
  async getRequests(filters = {}) {
    const { request_type, status, foreman_id, project_id } = filters;
    let query = BASE_SELECT + ' WHERE 1=1';
    const params = [];
    let idx = 1;

    if (request_type) { query += ` AND r.request_type = $${idx++}`; params.push(request_type); }
    if (status) { query += ` AND r.status = $${idx++}`; params.push(status); }
    if (foreman_id) { query += ` AND r.foreman_id = $${idx++}`; params.push(foreman_id); }
    if (project_id) { query += ` AND r.project_id = $${idx++}`; params.push(project_id); }

    query += ' ORDER BY r.created_at DESC';
    const result = await pool.query(query, params);
    const requests = result.rows;
    for (const req of requests) {
      req.items = await getItems(req.id);
    }
    return requests;
  },

  async getById(id) {
    const result = await pool.query(BASE_SELECT + ' WHERE r.id = $1', [id]);
    if (!result.rows.length) throw { status: 404, message: 'Заявка табылмады' };
    const req = result.rows[0];
    req.items = await getItems(req.id);
    return req;
  },

  async createRequest(data, foremanId) {
    const { project_id, notes, items, request_type = 'purchase', waybill_required = true, needed_at } = data;
    if (needed_at != null && (!Number.isFinite(Date.parse(needed_at)) || !/(Z|[+-]\d{2}:\d{2})$/.test(needed_at))) {
      throw { status: 400, message: 'Қажет күн мен уақыт белдеуін дұрыс енгізіңіз.' };
    }
    const client = await pool.connect();
    try {
      await client.query('BEGIN');

      const { rowCount } = await client.query("SELECT id FROM projects WHERE id = $1 AND status = 'active'", [project_id]);
      if (!rowCount) throw { status: 400, message: 'Белсенді нысанды таңдаңыз.' };

      // Validate items
      if (!Array.isArray(items) || items.length === 0 || items.length > 200) {
        throw { status: 400, message: '1–200 материал жолын енгізіңіз.' };
      }
      if (new Set(items.map(item => Number(item.material_id))).size !== items.length) {
        throw { status: 400, message: 'Бір материалды бір жолға біріктіріңіз.' };
      }
      for (const item of items) quantity(item.quantity);

      // For issuance: check stock
      if (request_type === 'issuance' && data.waybill_required === undefined) {
        for (const item of items) {
          const m = await client.query('SELECT current_quantity, name, unit FROM materials WHERE id = $1', [item.material_id]);
          if (!m.rows.length) throw { status: 400, message: 'Материал табылмады' };
          if (parseFloat(m.rows[0].current_quantity) < parseFloat(item.quantity)) {
            throw { status: 400, message: `"${m.rows[0].name}" — қоймада жеткіліксіз (бар: ${m.rows[0].current_quantity} ${m.rows[0].unit})` };
          }
        }
      }

      const reqRes = await client.query(`
        INSERT INTO material_requests (foreman_id, project_id, notes, status, request_type, waybill_required, needed_at)
        VALUES ($1, $2, $3, 'pending', $4, $5, $6)
        RETURNING *
      `, [foremanId, project_id, notes, request_type, waybill_required === true, needed_at || null]);

      const requestId = reqRes.rows[0].id;

      for (const item of items) {
        await client.query(`
          INSERT INTO material_request_items (request_id, material_id, quantity)
          VALUES ($1, $2, $3)
        `, [requestId, item.material_id, item.quantity]);
      }

      const { rows: [created] } = await client.query(BASE_SELECT + ' WHERE r.id = $1', [requestId]);
      created.items = await getItems(requestId, client);
      await client.query('COMMIT');
      return created;
    } catch (err) {
      await client.query('ROLLBACK');
      throw err;
    } finally {
      client.release();
    }
  },

  // Foreman confirms receipt
  async confirmReceipt(id, foremanId, notes) {
    const req = await requestService.getById(id);
    if (req.foreman_id !== foremanId) throw { status: 403, message: 'Бұл сіздің заявкаңыз емес' };
    if (req.status !== 'issued') throw { status: 400, message: 'Заявка әлі берілмеген' };

    await pool.query(`
      UPDATE material_requests
      SET status = 'confirmed', foreman_confirmed = true, foreman_confirmed_at = NOW(), updated_at = NOW(), receipt_notes = $2
      WHERE id = $1 AND status = 'issued'
    `, [id, typeof notes === 'string' ? notes.trim().slice(0, 500) : null]);

    return await requestService.getById(id);
  },

  async updateStatus(id, status) {
    if (!['pending', 'processing', 'approved', 'rejected'].includes(status)) {
      throw { status: 400, message: 'Бұл мәртебе қойма операциясымен ғана өзгереді.' };
    }
    const result = await pool.query(`
      UPDATE material_requests SET status = $1, updated_at = NOW() WHERE id = $2
        AND status IN ('pending', 'processing', 'approved', 'rejected')
        AND NOT EXISTS (SELECT 1 FROM material_dispatches WHERE request_id = $2)
    `, [status, id]);
    if (!result.rowCount) throw { status: 409, message: 'Өтінімнің мәртебесін өзгерту мүмкін емес.' };
    return await requestService.getById(id);
  }
};
