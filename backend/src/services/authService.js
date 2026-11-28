import pool from '../db/pool.js';
import { hashPassword, comparePassword } from '../utils/password.js';

export const authService = {
  async register(data) {
    const full_name = typeof data.full_name === 'string' ? data.full_name.trim() : '';
    const email = typeof data.email === 'string' ? data.email.trim().toLowerCase() : '';
    const { password, phone } = data;
    if (!full_name || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
        typeof password !== 'string' || password.length < 6 || Buffer.byteLength(password) > 72) {
      throw { status: 400, message: 'Аты-жөніңізді, email және жарамды құпиясөз енгізіңіз.' };
    }
    const role = !data.role || data.role === 'client' ? 'client' : 'worker';
    
    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [email]);
    if (existing.rows.length) {
      throw { status: 400, message: 'Бұл email тіркеліп қойған' };
    }

    const hashed = await hashPassword(password);
    const isApproved = role === 'client';

    const result = await pool.query(
      `
        INSERT INTO users (full_name, email, password_hash, phone, role, is_approved)
        VALUES ($1, $2, $3, $4, $5, $6)
        RETURNING id, full_name, email, role, is_approved
      `,
      [full_name, email, hashed, phone, role, isApproved]
    );

    return result.rows[0];
  },

  async login(email, password) {
    const result = await pool.query('SELECT * FROM users WHERE email = $1', [email.toLowerCase()]);
    const user = result.rows[0];

    if (!user || !(await comparePassword(password, user.password_hash))) {
      throw { status: 401, message: 'Email немесе құпиясөз қате' };
    }

    if (!user.is_approved) {
      throw { status: 403, message: 'Аккаунтыңызды бастық әлі растамады. Күте тұрыңыз.' };
    }

    return {
      id: user.id,
      fullName: user.full_name,
      email: user.email,
      role: user.role,
      is_approved: user.is_approved,
      ai_enabled: user.ai_enabled,
      department: user.department
    };
  },

  async getMe(id) {
    const result = await pool.query(
      'SELECT id, full_name, email, phone, role, is_approved, ai_enabled, department FROM users WHERE id = $1',
      [id]
    );
    if (!result.rows[0]) throw { status: 404, message: 'Пайдаланушы табылмады' };
    return result.rows[0];
  },

  async oauthMock(provider) {
    if (process.env.NODE_ENV === 'production' || process.env.ENABLE_MOCK_SIGN_IN !== 'true') {
      throw { status: 503, message: 'Email және құпиясөз арқылы кіріңіз.' };
    }
    if (!['google', 'apple'].includes(provider)) throw { status: 400, message: 'Кіру әдісі жарамсыз.' };
    const email = `mock_${provider}@example.com`;
    const fullName = `${provider.charAt(0).toUpperCase() + provider.slice(1)} User`;
    
    try {
      // Check if user already exists
      let result = await pool.query('SELECT * FROM users WHERE email = $1', [email]);
      let user = result.rows[0];
      
      if (!user) {
        // Create new user instantly, auto-approved
        const hashed = await hashPassword('OAuth_Pass_' + provider + '_123!');
        const insertRes = await pool.query(
          `INSERT INTO users (full_name, email, password_hash, phone, role, is_approved)
           VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
          [fullName, email, hashed, '', 'client', true]
        );
        user = insertRes.rows[0];
      } else if (!user.is_approved) {
        // Make sure OAuth users are always approved
        await pool.query('UPDATE users SET is_approved = true WHERE id = $1', [user.id]);
        user.is_approved = true;
      }
      
      return {
        id: user.id,
        fullName: user.full_name,
        email: user.email,
        role: user.role,
        is_approved: true,
        phone: user.phone || ''
      };
    } catch (err) {
      console.error('oauthMock error:', err);
      throw { status: 500, message: 'OAuth кіру қатесі: ' + (err.message || 'Unknown error') };
    }
  }
};
