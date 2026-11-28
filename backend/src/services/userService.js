import pool from '../db/pool.js';
import { hashPassword, comparePassword } from '../utils/password.js';

// Roles that only admin can assign (not public self-registration)
const EMPLOYEE_ROLES = ['foreman', 'storekeeper', 'supplier', 'director', 'general_director', 'worker', 'admin'];

export const userService = {
  async getUsers() {
    const result = await pool.query(
      'SELECT id, full_name, email, phone, role, is_approved, ai_enabled, department, project_ids, created_at FROM users ORDER BY created_at DESC'
    );
    return result.rows;
  },

  async createEmployee({ full_name, email, password, phone, role }) {
    if (!EMPLOYEE_ROLES.includes(role)) {
      throw { status: 400, message: 'Жарамсыз рөл' };
    }
    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [email.toLowerCase()]);
    if (existing.rows.length) {
      throw { status: 400, message: 'Бұл email тіркеліп қойған' };
    }
    const hashed = await hashPassword(password);
    const result = await pool.query(
      `INSERT INTO users (full_name, email, password_hash, phone, role, is_approved)
       VALUES ($1, $2, $3, $4, $5, true)
       RETURNING id, full_name, email, phone, role, is_approved`,
      [full_name, email.toLowerCase(), hashed, phone || '', role]
    );
    return result.rows[0];
  },

  async deleteUser(id) {
    const result = await pool.query('DELETE FROM users WHERE id = $1 RETURNING id', [id]);
    if (result.rows.length === 0) {
      throw { status: 404, message: 'Пайдаланушы табылмады' };
    }
  },

  async approveUser(id, { role, ai_enabled, department, project_ids } = {}, actorId) {
    if (role !== undefined && !EMPLOYEE_ROLES.includes(role)) {
      throw { status: 400, message: 'Жарамсыз рөл' };
    }
    if (Number(id) === actorId && role && role !== 'admin') {
      throw { status: 409, message: 'Өз әкімші рөліңізді өзгерте алмайсыз.' };
    }
    const updateScope = project_ids !== undefined;
    if (project_ids != null && (!Array.isArray(project_ids) ||
        project_ids.some(projectId => !Number.isInteger(projectId) || projectId <= 0))) {
      throw { status: 400, message: 'Нысан тізімі жарамсыз.' };
    }
    const projects = project_ids == null ? null : [...new Set(project_ids)];
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      await client.query('SELECT pg_advisory_xact_lock(601, 2)');
      if (projects !== null) {
        const result = await client.query('SELECT id FROM projects WHERE id = ANY($1::integer[])', [projects]);
        if (result.rows.length !== projects.length) throw { status: 400, message: 'Нысан табылмады.' };
      }
      if (ai_enabled === true) {
        const limit = Math.min(100, Math.max(1, Number.parseInt(process.env.STROY_AI_SEATS ?? '30', 10) || 30));
        const { rows: [usage] } = await client.query(
          "SELECT COUNT(*)::int AS used FROM users WHERE is_approved AND role = 'director' AND ai_enabled AND id <> $1", [id]);
        if (usage.used >= limit) throw { status: 409, message: 'AI үшін бөлінген орындар толды.' };
      }
      const result = await client.query(
        `UPDATE users SET is_approved = true, updated_at = NOW(), role = COALESCE($2, role),
          ai_enabled = CASE WHEN COALESCE($2, role) = 'director' THEN COALESCE($3, ai_enabled) ELSE false END,
          department = COALESCE($4, department),
          project_ids = CASE WHEN $6 THEN $5::integer[] ELSE project_ids END
          WHERE id = $1 RETURNING id, full_name, email, role, is_approved, ai_enabled, department, project_ids`,
        [id, role ?? null, typeof ai_enabled === 'boolean' ? ai_enabled : null,
          typeof department === 'string' ? department.trim().slice(0, 120) : null, projects, updateScope]
      );
      if (!result.rows.length) throw { status: 404, message: 'Пайдаланушы табылмады' };
      await client.query('COMMIT');
      return result.rows[0];
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  },

  async updateProfile(id, { full_name, email, phone }) {
    // Check if email is already used by someone else
    if (email) {
      const existing = await pool.query('SELECT id FROM users WHERE email = $1 AND id != $2', [email.toLowerCase(), id]);
      if (existing.rows.length) {
        throw { status: 400, message: 'Бұл email басқа аккаунтқа тіркеліп қойған' };
      }
    }

    const result = await pool.query(
      `UPDATE users 
       SET full_name = COALESCE($1, full_name), 
           email = COALESCE($2, email), 
           phone = COALESCE($3, phone),
           updated_at = NOW() 
       WHERE id = $4 
       RETURNING id, full_name, email, phone, role, is_approved`,
      [full_name, email?.toLowerCase(), phone, id]
    );

    if (result.rows.length === 0) {
      throw { status: 404, message: 'Пайдаланушы табылмады' };
    }
    return result.rows[0];
  },

  async updatePassword(id, oldPassword, newPassword) {
    const result = await pool.query('SELECT password_hash FROM users WHERE id = $1', [id]);
    const user = result.rows[0];
    if (!user) throw { status: 404, message: 'Пайдаланушы табылмады' };

    if (!(await comparePassword(oldPassword, user.password_hash))) {
      throw { status: 401, message: 'Қазіргі құпиясөз қате' };
    }

    const hashed = await hashPassword(newPassword);
    await pool.query('UPDATE users SET password_hash = $1, updated_at = NOW() WHERE id = $2', [hashed, id]);
    return { success: true };
  }
};
