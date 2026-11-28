import pool from '../db/pool.js';

const fail = (status, message) => Object.assign(new Error(message), { status });
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const text = (value, length = 160) => typeof value === 'string' ? value.trim().slice(0, length) : '';

export function quantity(value) {
  if (!/^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$/.test(String(value)) || Number(value) <= 0) {
    throw fail(400, 'Саны оң сан болуы керек (үтірден кейін ең көбі екі таңба).');
  }
  return Number(value);
}

async function transaction(action) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await action(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    await client.query('ROLLBACK');
    if (error.constraint === 'receipts_document_idx') {
      throw fail(409, 'Бұл жеткізушінің құжаты бұрын қабылданған.');
    }
    throw error;
  } finally {
    client.release();
  }
}

async function warehouse(client, id) {
  const { rows } = await client.query(
    'SELECT * FROM warehouses WHERE ($1::integer IS NULL AND is_main) OR id = $1', [id ?? null]);
  if (!rows.length) throw fail(404, 'Қойма табылмады.');
  return rows[0];
}

async function material(client, id) {
  const { rows } = await client.query('SELECT * FROM materials WHERE id = $1 FOR UPDATE', [id]);
  if (!rows.length) throw fail(404, 'Материал табылмады.');
  return rows[0];
}

async function stock(client, target, item) {
  if (target.is_main) return Number(item.current_quantity);
  const { rows } = await client.query(
    'SELECT quantity FROM warehouse_balances WHERE warehouse_id = $1 AND material_id = $2',
    [target.id, item.id]);
  return Number(rows[0]?.quantity ?? 0);
}

async function reserved(client, target, item, requestId) {
  const { rows: [row] } = await client.query(`
    SELECT COALESCE(SUM(i.reserved_quantity), 0) AS quantity
    FROM material_request_items i JOIN material_requests r ON r.id = i.request_id
    WHERE r.warehouse_id = $1 AND i.material_id = $2 AND r.id <> $3
      AND r.status = 'approved'
  `, [target.id, item.id, requestId]);
  return Number(row.quantity);
}

const difference = (a, b) => Math.round((Number(a) - Number(b)) * 100) / 100;

async function movement(client, target, item, userId, delta, referenceType, referenceId, notes) {
  let after;
  if (target.is_main) {
    const { rows: [updated] } = await client.query(`
      UPDATE materials SET current_quantity = current_quantity + $2, updated_at = now()
      WHERE id = $1 RETURNING current_quantity
    `, [item.id, delta]);
    after = Number(updated.current_quantity);
  } else {
    const next = difference(await stock(client, target, item), -delta);
    await client.query(`
      INSERT INTO warehouse_balances (warehouse_id, material_id, quantity) VALUES ($1, $2, $3)
      ON CONFLICT (warehouse_id, material_id) DO UPDATE SET quantity = EXCLUDED.quantity
    `, [target.id, item.id, next]);
    after = next;
  }
  await client.query(`
    INSERT INTO inventory_transactions
      (warehouse_id, user_id, material_id, type, quantity, reference_type, reference_id, notes)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
  `, [target.id, userId, item.id, delta > 0 ? 'in' : 'out', Math.abs(delta), referenceType, referenceId, notes]);
  return after;
}

function operationKey(key) {
  if (typeof key !== 'string' || !uuidPattern.test(key)) throw fail(400, 'Операция коды жарамсыз.');
  return key;
}

async function requestRows(client, id) {
  const { rows } = await client.query(`
    SELECT r.*, p.name AS project_name FROM material_requests r JOIN projects p ON p.id = r.project_id
    WHERE r.id = $1 FOR UPDATE OF r
  `, [id]);
  if (!rows.length) throw fail(404, 'Өтінім табылмады.');
  const { rows: items } = await client.query(
    'SELECT * FROM material_request_items WHERE request_id = $1 ORDER BY material_id, id', [id]);
  if (!items.length) throw fail(409, 'Өтінімде материал жоқ.');
  return { request: rows[0], items };
}

export const warehouseService = {
  async list(projectIds = null) {
    const { rows } = await pool.query(
      'SELECT * FROM warehouses WHERE ($1::integer[] IS NULL OR project_id = ANY($1) OR is_main) ORDER BY is_main DESC, name',
      [projectIds]);
    return rows;
  },

  async create(data) {
    const name = text(data.name);
    if (!name) throw fail(400, 'Қойма атауы міндетті.');
    const { rows } = await pool.query(
      'INSERT INTO warehouses (name, project_id) VALUES ($1, $2) ON CONFLICT DO NOTHING RETURNING *',
      [name, data.project_id || null]);
    if (!rows.length) throw fail(409, 'Мұндай қойма атауы бар.');
    return rows[0];
  },

  async balances(id, search) {
    const target = await warehouse(pool, id);
    const { rows } = await pool.query(`
      SELECT m.id, m.name, m.color, m.category, m.unit, m.min_quantity, m.unit_price,
        CASE WHEN $2 THEN m.current_quantity ELSE COALESCE(b.quantity, 0) END AS current_quantity,
        COALESCE(reserved.quantity, 0) AS reserved_quantity
      FROM materials m
      LEFT JOIN warehouse_balances b ON b.warehouse_id = $1 AND b.material_id = m.id
      LEFT JOIN LATERAL (
        SELECT SUM(i.reserved_quantity) AS quantity
        FROM material_request_items i JOIN material_requests r ON r.id = i.request_id
        WHERE r.status = 'approved' AND r.warehouse_id = $1 AND i.material_id = m.id
      ) reserved ON true
      WHERE $3 = '' OR m.name ILIKE '%' || $3 || '%' ORDER BY m.name
    `, [target.id, target.is_main, text(search)]);
    return rows;
  },

  async adjust(data, userId) {
    const key = operationKey(data.operation_key);
    const { type, material_id: materialId } = data;
    const notes = text(data.notes, 500);
    if (!['transfer', 'return', 'count'].includes(type) || !notes) {
      throw fail(400, 'Операция түрі мен себебін көрсетіңіз.');
    }
    const count = type === 'count' && String(data.quantity) === '0' ? 0 : quantity(data.quantity);
    return transaction(async client => {
      const source = await warehouse(client, data.warehouse_id);
      const destination = type === 'transfer' ? await warehouse(client, data.destination_id) : null;
      if (destination?.id === source.id) throw fail(400, 'Басқа қойманы таңдаңыз.');
      const item = await material(client, materialId);
      const { rows: [operation] } = await client.query(`
        INSERT INTO warehouse_adjustments (operation_key, user_id, source_id, destination_id, material_id, type, notes)
        VALUES ($1,$2,$3,$4,$5,$6,$7) ON CONFLICT (operation_key) DO NOTHING RETURNING id
      `, [key, userId, source.id, destination?.id ?? null, item.id, type, notes]);
      if (!operation) {
        const { rows: [previous] } = await client.query(
          'SELECT result FROM warehouse_adjustments WHERE operation_key = $1 AND user_id = $2', [key, userId]);
        if (!previous) throw fail(409, 'Бұл операция коды қолданылған.');
        return previous.result;
      }
      const before = await stock(client, source, item);
      const delta = type === 'transfer' ? -count : type === 'return' ? count : difference(count, before);
      if (delta < 0 && difference(before, -delta) < await reserved(client, source, item, 0)) {
        throw fail(409, 'Қалдық жеткіліксіз немесе басқа өтінімге резервтелген.');
      }
      const after = delta === 0 ? before : await movement(client, source, item, userId, delta, type, operation.id, notes);
      const destinationAfter = destination == null ? null :
        await movement(client, destination, item, userId, count, type, operation.id, notes);
      const result = { id: operation.id, material: item.name, unit: item.unit, before, after, destinationAfter };
      await client.query('UPDATE warehouse_adjustments SET result = $2 WHERE id = $1', [operation.id, JSON.stringify(result)]);
      return result;
    });
  },

  async receive(data, userId) {
    const key = operationKey(data.operation_key);
    if (!Array.isArray(data.items) || !data.items.length || data.items.length > 200) {
      throw fail(400, '1–200 материал жолын енгізіңіз.');
    }
    const photos = data.photos ?? [];
    if (!Array.isArray(photos) || photos.length > 8 || photos.some(photo =>
      typeof photo !== 'string' || !/^data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(photo))) {
      throw fail(400, '8 фотоға дейін JPEG, PNG немесе WebP жүктеңіз.');
    }
    return transaction(async client => {
      const target = await warehouse(client, data.warehouse_id);
      const { rows: [inserted] } = await client.query(`
        INSERT INTO warehouse_receipts (operation_key, warehouse_id, user_id, document_number, supplier, photos)
        VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT (operation_key) DO NOTHING RETURNING id
      `, [key, target.id, userId, text(data.document_number) || null, text(data.supplier) || null, JSON.stringify(photos)]);
      if (!inserted) {
        const { rows: [previous] } = await client.query(
          'SELECT id, result FROM warehouse_receipts WHERE operation_key = $1 AND user_id = $2', [key, userId]);
        if (!previous) throw fail(409, 'Бұл операция коды қолданылған.');
        return previous;
      }
      const result = [];
      const lines = [...data.items].sort((a, b) => Number(a.material_id ?? 0) - Number(b.material_id ?? 0));
      for (const line of lines) {
        const count = quantity(line.quantity);
        const expected = line.document_quantity == null ? null : quantity(line.document_quantity);
        let id = line.material_id;
        if (!id) {
          const name = text(line.name);
          const unit = text(line.unit, 48);
          const color = text(line.color, 48);
          if (!name || !unit) throw fail(400, 'Жаңа материалдың атауы мен өлшем бірлігін енгізіңіз.');
          await client.query('SELECT pg_advisory_xact_lock(601, 1)');
          const { rows: [existing] } = await client.query(`
            SELECT id FROM materials WHERE LOWER(name) = LOWER($1) AND LOWER(unit) = LOWER($2)
              AND LOWER(COALESCE(color, '')) = LOWER($3) ORDER BY id LIMIT 1
          `, [name, unit, color]);
          if (existing) {
            id = existing.id;
          } else {
            const { rows: [created] } = await client.query(`
              INSERT INTO materials (name, unit, category, color, current_quantity, min_quantity)
              VALUES ($1, $2, $3, $4, 0, 0) RETURNING id
            `, [name, unit, text(line.category), color]);
            id = created.id;
          }
        }
        const item = await material(client, id);
        const before = await stock(client, target, item);
        const after = await movement(client, target, item, userId, count, 'receipt', inserted.id, text(data.notes, 500));
        result.push({ material_id: item.id, name: item.name, unit: item.unit, quantity: count,
          document_quantity: expected, difference: expected == null ? null : difference(count, expected), before, after });
      }
      await client.query('UPDATE warehouse_receipts SET result = $2 WHERE id = $1', [inserted.id, JSON.stringify(result)]);
      return { id: inserted.id, result };
    });
  },

  async accept(id, warehouseId) {
    return transaction(async client => {
      const { request, items } = await requestRows(client, id);
      const target = await warehouse(client, warehouseId);
      if (!['pending', 'processing', 'approved'].includes(request.status)) {
        throw fail(409, 'Бұл өтінімді қабылдау мүмкін емес.');
      }
      if (items.some(line => Number(line.issued_quantity) > 0) && request.warehouse_id !== target.id) {
        throw fail(409, 'Материалдың бір бөлігі осы қоймадан берілген.');
      }
      for (const line of items) {
        const item = await material(client, line.material_id);
        const available = difference(await stock(client, target, item), await reserved(client, target, item, id));
        const count = Math.max(0, Math.min(available, difference(line.quantity, line.issued_quantity)));
        await client.query('UPDATE material_request_items SET reserved_quantity = $2 WHERE id = $1', [line.id, count]);
      }
      await client.query(`
        UPDATE material_requests SET warehouse_id = $2, status = 'approved', updated_at = now() WHERE id = $1
      `, [id, target.id]);
    });
  },

  async dispatch(id, data, user) {
    const key = operationKey(data.operation_key);
    if (!Array.isArray(data.items) || !data.items.length || data.items.length > 200) {
      throw fail(400, 'Берілетін материалды көрсетіңіз.');
    }
    const quantities = new Map(data.items.map(line => [Number(line.id), quantity(line.quantity)]));
    if (quantities.size !== data.items.length) throw fail(400, 'Қайталанған материал жолы бар.');
    return transaction(async client => {
      const { request, items } = await requestRows(client, id);
      const { rows: [previous] } = await client.query(
        'SELECT snapshot FROM material_dispatches WHERE operation_key = $1 AND request_id = $2 AND storekeeper_id = $3',
        [key, id, user.id]);
      if (previous) return previous.snapshot;
      if (!['pending', 'approved', 'processing'].includes(request.status)) {
        throw fail(409, 'Бұл өтінім бойынша материал беру мүмкін емес.');
      }
      const target = await warehouse(client, request.warehouse_id);
      const { rows: [dispatch] } = await client.query(`
        INSERT INTO material_dispatches (request_id, operation_key, storekeeper_id) VALUES ($1, $2, $3)
        ON CONFLICT (operation_key) DO NOTHING RETURNING id, created_at
      `, [id, key, user.id]);
      if (!dispatch) throw fail(409, 'Бұл операция коды қолданылған.');
      const lines = [];
      let complete = true;
      for (const line of items) {
        const count = quantities.get(line.id) ?? 0;
        const outstanding = difference(line.quantity, line.issued_quantity);
        if (count < outstanding) complete = false;
        if (!count) continue;
        if (count > outstanding) throw fail(400, 'Берілген сан өтінімдегі қалған саннан артық.');
        const item = await material(client, line.material_id);
        if (count > difference(await stock(client, target, item), await reserved(client, target, item, id))) {
          throw fail(409, `«${item.name}» қоймада жеткіліксіз.`);
        }
        await movement(client, target, item, user.id, -count, 'dispatch', dispatch.id, request.request_number);
        await client.query(`
          UPDATE material_request_items SET issued_quantity = issued_quantity + $2,
            reserved_quantity = GREATEST(0, reserved_quantity - $2) WHERE id = $1
        `, [line.id, count]);
        lines.push({ name: item.name, unit: item.unit, quantity: count });
      }
      if (lines.length !== quantities.size) throw fail(400, 'Өтінімге жатпайтын материал бар.');
      const snapshot = { id: dispatch.id, number: `JK-${dispatch.id}`, request_number: request.request_number,
        warehouse: target.name, project: request.project_name, storekeeper: user.fullName,
        issued_at: dispatch.created_at, items: lines, waybill_required: request.waybill_required };
      await client.query('UPDATE material_dispatches SET snapshot = $2 WHERE id = $1', [dispatch.id, JSON.stringify(snapshot)]);
      await client.query(`
        UPDATE material_requests SET warehouse_id = $2, storekeeper_id = $3,
          status = $4, issued_at = now(), updated_at = now() WHERE id = $1
      `, [id, target.id, user.id, complete ? 'issued' : 'approved']);
      await client.query(
        'INSERT INTO workspace_notices (user_id, request_id, title, detail) VALUES ($1, $2, $3, $4)',
        [request.foreman_id, request.id, complete ? 'Материал берілді' : 'Материалдың бір бөлігі берілді',
          request.request_number + (request.waybill_required ? ' · Жүкқұжат ' + snapshot.number : '')]);
      return snapshot;
    });
  },

  async dispatches(id) {
    const { rows } = await pool.query('SELECT snapshot FROM material_dispatches WHERE request_id = $1 ORDER BY id', [id]);
    return rows.map(row => row.snapshot);
  }
};
