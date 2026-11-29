import express from 'express';
import pool from '../db/pool.js';
import { protect, authorize } from '../middlewares/authMiddleware.js';
import asyncHandler from '../utils/asyncHandler.js';

const router = express.Router();
const staff = authorize('admin', 'general_director');
const text = (value, limit = 160) => typeof value === 'string' ? value.trim().slice(0, limit) : '';
const invalid = message => Object.assign(new Error(message), { status: 400 });
router.use(protect);

router.get('/listings', asyncHandler(async (req, res) => {
  const { rows } = await pool.query(`SELECT h.*, s.listing_id IS NOT NULL AS saved
    FROM housing_listings h LEFT JOIN housing_shortlist s ON s.listing_id=h.id AND s.user_id=$1
    WHERE h.published ORDER BY (h.demo_key IS NOT NULL), h.id DESC`, [req.user.id]);
  res.json({ listings: rows });
}));

router.put('/shortlist/:id', authorize('client'), asyncHandler(async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id < 1 || id > 2147483647 || typeof req.body.saved !== 'boolean') throw invalid('Таңдаулы пәтерді тексеріңіз.');
  if (req.body.saved) {
    const { rowCount } = await pool.query(`INSERT INTO housing_shortlist(user_id, listing_id)
      SELECT $1,id FROM housing_listings WHERE id=$2 AND published ON CONFLICT DO NOTHING`, [req.user.id, id]);
    if (!rowCount) {
      const { rowCount: exists } = await pool.query('SELECT 1 FROM housing_listings WHERE id=$1 AND published', [id]);
      if (!exists) return res.status(404).json({ message: 'Пәтер табылмады.' });
    }
  } else await pool.query('DELETE FROM housing_shortlist WHERE user_id=$1 AND listing_id=$2', [req.user.id, id]);
  res.json({ saved: req.body.saved });
}));

router.get('/manage', staff, asyncHandler(async (_req, res) => {
  const { rows } = await pool.query("SELECT * FROM housing_listings ORDER BY id DESC");
  res.json({ listings: rows });
}));

router.post('/listings', staff, asyncHandler(async (req, res) => {
  const { name, city, address, description, image_url, floorplan_url, price_from, price_per_m2, completion_year, rooms } = req.body;
  const from = Number(price_from);
  const square = Number(price_per_m2);
  const year = Number(completion_year);
  if (!text(name) || !text(city) || !text(address) || !Number.isSafeInteger(from) || from < 1 ||
      !Number.isSafeInteger(square) || square < 1 || !Number.isInteger(year) || year < 1950 || year > 2100 ||
      !Array.isArray(rooms) || !rooms.length || rooms.some(room => !Number.isInteger(room) || room < 1 || room > 12)) {
    throw invalid('Нысан, қала, мекенжай, жыл, бөлме саны мен бағаларды тексеріңіз.');
  }
  const link = value => {
    if (!text(value, 2048)) return '';
    try {
      const url = new URL(value);
      if (url.protocol !== 'https:') throw new Error();
      return url.toString().slice(0, 2048);
    } catch (_) {
      throw invalid('Сурет пен жоспарға HTTPS сілтемесін көрсетіңіз.');
    }
  };
  const { rows: [listing] } = await pool.query(
    'INSERT INTO housing_listings (name,city,address,description,image_url,floorplan_url,price_from,price_per_m2,completion_year,rooms) ' +
    'VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) RETURNING *',
    [text(name),text(city),text(address),text(description,6000),link(image_url),link(floorplan_url),from,square,year,[...new Set(rooms)]]);
  res.status(201).json({ listing });
}));

router.patch('/listings/:id', staff, asyncHandler(async (req, res) => {
  if (typeof req.body.published !== 'boolean') throw invalid('Жариялау күйі жарамсыз.');
  const { rows: [listing] } = await pool.query('UPDATE housing_listings SET published=$2 WHERE id=$1 RETURNING *',
    [req.params.id, req.body.published]);
  if (!listing) return res.status(404).json({ message: 'Нысан табылмады.' });
  res.json({ listing });
}));

router.post('/inquiries', authorize('client'), asyncHandler(async (req, res) => {
  const name = text(req.body.name);
  const phone = text(req.body.phone, 40);
  const topic = text(req.body.topic);
  if (!name || !topic || phone.replace(/\D/g, '').length < 8) throw invalid('Атыңыз бен телефон нөміріңізді дұрыс енгізіңіз.');
  const { rows: [inquiry] } = await pool.query(
    'INSERT INTO housing_inquiries (client_id,name,phone,topic) VALUES ($1,$2,$3,$4) RETURNING id',
    [req.user.id,name,phone,topic]);
  res.status(201).json({ inquiry });
}));

router.get('/inquiries', staff, asyncHandler(async (_req, res) => {
  const { rows } = await pool.query('SELECT * FROM housing_inquiries ORDER BY created_at DESC LIMIT 200');
  res.json({ inquiries: rows });
}));

export default router;
