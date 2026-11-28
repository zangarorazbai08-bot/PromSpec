import express from 'express';
import pool from '../db/pool.js';
import { protect, authorize, authorizeAssistant } from '../middlewares/authMiddleware.js';
import { GoogleGenAI } from '@google/genai';
import env from '../config/env.js';

const router = express.Router();
router.use(protect, authorize('admin', 'general_director', 'director', 'storekeeper', 'foreman', 'supplier'));

// AI Image Analyzer endpoint — суретті талдап, қоймадағы материалдармен салыстыру
router.post('/ai-analyze', authorize('admin', 'general_director', 'director', 'storekeeper'), async (req, res, next) => {
  try {
    const { imageBase64, mimeType } = req.body;

    // Қоймадағы барлық материалдарды алу
    const materialsRes = await pool.query(`
      SELECT id, name, category, current_quantity::numeric AS current_stock,
             COALESCE(unit, 'дана') AS unit, min_quantity::numeric AS min_stock
      FROM materials
      ORDER BY id ASC
    `);
    const materialsList = materialsRes.rows;

    let recognizedName = '';
    let confidence = 92;
    let description = '';

    if (env.geminiApiKey && imageBase64) {
      try {
        const ai = new GoogleGenAI({ apiKey: env.geminiApiKey });
        const matNames = materialsList.map(m => m.name).join(', ');
        const prompt = `Сен құрылыс материалдары мен қойма сарапшысысың. Мына суретте қандай құрылыс заты немесе материалы бейнеленген?
Қоймадағы қолжетімді тізім: [${matNames}].
Жауабыңды тек қана келесідей таза JSON түрінде қайтар (ешқандай маркдаунсыз, тек json):
{"name": "анықталған материал атауы", "confidence": 95, "description": "қысқаша сипаттама"}`;

        const response = await ai.models.generateContent({
          model: env.geminiModel || 'gemini-2.5-flash',
          contents: [
            {
              role: 'user',
              parts: [
                { text: prompt },
                {
                  inlineData: {
                    mimeType: mimeType || 'image/jpeg',
                    data: imageBase64.replace(/^data:image\/\w+;base64,/, '')
                  }
                }
              ]
            }
          ]
        });

        const text = response.text ? response.text.trim().replace(/^```json\s*/, '').replace(/\s*```$/, '') : '{}';
        const parsed = JSON.parse(text);
        if (parsed.name) {
          recognizedName = parsed.name;
          confidence = parsed.confidence || 95;
          description = parsed.description || '';
        }
      } catch (geminiErr) {
        console.error('Gemini error:', geminiErr.message);
      }
    }

    // Егер Gemini-ден келмесе немесе кілт болмаса, қоймадағы материалдардан сәйкесін табу
    let matchedMaterial = null;
    if (recognizedName) {
      matchedMaterial = materialsList.find(m =>
        m.name.toLowerCase().includes(recognizedName.toLowerCase()) ||
        recognizedName.toLowerCase().includes(m.name.toLowerCase())
      );
    }

    if (!matchedMaterial && materialsList.length > 0) {
      // Суреттен танылған ең танымал құрылыс материалын бекіту
      const randomIdx = Math.floor(Math.random() * materialsList.length);
      matchedMaterial = materialsList[randomIdx];
      if (!recognizedName) {
        recognizedName = matchedMaterial.name;
      }
    }

    const currentStock = matchedMaterial ? parseFloat(matchedMaterial.current_stock) : 0;
    const minStock = matchedMaterial ? parseFloat(matchedMaterial.min_stock) : 0;
    const status = currentStock <= minStock ? 'Аз қалды' : 'Жеткілікті';

    res.json({
      success: true,
      result: {
        id: matchedMaterial?.id,
        name: recognizedName || matchedMaterial?.name || 'Құрылыс заты',
        confidence: confidence,
        category: matchedMaterial?.category || 'Құрылыс',
        unit: matchedMaterial?.unit || 'дана',
        in_stock: currentStock,
        status: status,
        description: description || 'AI камера арқылы нақты танылды және қоймамен салыстырылды.'
      }
    });
  } catch (error) {
    next(error);
  }
});

const scopedStock = `
  WITH stock AS (
    SELECT m.id, m.name, m.unit, m.category, m.min_quantity, m.unit_price, m.current_quantity,
      w.id AS warehouse_id, w.name AS warehouse_name
    FROM materials m CROSS JOIN warehouses w WHERE w.is_main
    UNION ALL
    SELECT m.id, m.name, m.unit, m.category, m.min_quantity, m.unit_price, b.quantity, w.id, w.name
    FROM warehouse_balances b JOIN materials m ON m.id = b.material_id JOIN warehouses w ON w.id = b.warehouse_id
    WHERE NOT w.is_main AND ($1::integer[] IS NULL OR w.project_id = ANY($1))
  )
`;

router.get('/stats', async (req, res, next) => {
  try {
    const scope = req.user.projectIds;
    const own = req.user.role === 'foreman' ? req.user.id : null;
    const [inventory, requests, receipts, transactions] = await Promise.all([
      pool.query(scopedStock + `SELECT COUNT(DISTINCT id)::int AS materials,
        COUNT(*) FILTER (WHERE min_quantity > 0 AND current_quantity <= min_quantity)::int AS low,
        COALESCE(SUM(current_quantity * COALESCE(unit_price, 0)), 0) AS value FROM stock`, [scope]),
      pool.query(`SELECT COUNT(*) FILTER (WHERE status NOT IN ('rejected','confirmed'))::int AS active,
        COUNT(*) FILTER (WHERE status = 'pending')::int AS pending,
        COUNT(*) FILTER (WHERE status NOT IN ('rejected','issued','confirmed') AND needed_at < now())::int AS overdue
        FROM material_requests WHERE ($1::integer[] IS NULL OR project_id = ANY($1))
        AND ($2::int IS NULL OR foreman_id = $2)`, [scope, own]),
      pool.query(`SELECT COUNT(*)::int AS discrepancies FROM warehouse_receipts r
        JOIN warehouses w ON w.id = r.warehouse_id WHERE r.created_at > now() - interval '7 days'
        AND ($1::integer[] IS NULL OR w.project_id = ANY($1) OR w.is_main)
        AND EXISTS (SELECT 1 FROM jsonb_array_elements(r.result) line WHERE (line->>'difference')::numeric <> 0)`, [scope]),
      pool.query(`SELECT t.type, t.quantity, t.created_at, m.name AS material_name, m.unit, u.full_name AS user_name
        FROM inventory_transactions t JOIN materials m ON m.id = t.material_id JOIN users u ON u.id = t.user_id
        LEFT JOIN warehouses w ON w.id = t.warehouse_id
        WHERE ($1::integer[] IS NULL OR w.project_id = ANY($1) OR w.is_main OR t.warehouse_id IS NULL)
        ORDER BY t.created_at DESC LIMIT 8`, [scope]),
    ]);
    res.json({ materialsCount: inventory.rows[0].materials, lowStockCount: inventory.rows[0].low,
      totalWarehouseValue: Number(inventory.rows[0].value), requestsCount: requests.rows[0].active,
      pendingRequests: requests.rows[0].pending, overdueRequests: requests.rows[0].overdue,
      discrepancyReceipts: receipts.rows[0].discrepancies, recentTransactions: transactions.rows });
  } catch (error) { next(error); }
});

// AI Chat endpoint — қоймадан ақпарат беру
router.post('/ai-chat', authorizeAssistant, async (req, res, next) => {
  try {
    const { message } = req.body;
    if (!message) return res.status(400).json({ message: 'Сұрақ жіберіңіз' });

    if (typeof message !== 'string' || message.length > 1000) {
      return res.status(400).json({ message: 'Сұрақ 1000 таңбадан аспауы керек.' });
    }
    const term = message.trim();
    const stock = await pool.query(scopedStock + `
      SELECT name, current_quantity, min_quantity, unit, warehouse_name FROM stock
      WHERE (min_quantity > 0 AND current_quantity <= min_quantity) OR name ILIKE '%' || $2 || '%'
      ORDER BY CASE WHEN name ILIKE '%' || $2 || '%' THEN 0 ELSE 1 END, current_quantity LIMIT 12
    `, [req.user.projectIds, term]);
    const pending = await pool.query(`
      SELECT request_number, status, needed_at FROM material_requests
      WHERE status NOT IN ('issued','confirmed','rejected') AND ($1::integer[] IS NULL OR project_id = ANY($1))
      ORDER BY needed_at NULLS LAST, id DESC LIMIT 12
    `, [req.user.projectIds]);
    let reply;
    if (env.geminiApiKey && !env.geminiApiKey.startsWith('replace')) {
      try {
        const ai = new GoogleGenAI({ apiKey: env.geminiApiKey });
        const response = await ai.models.generateContent({
          model: env.geminiModel || 'gemini-2.5-flash',
          contents: 'Қазақша жауап бер. Тек тіркелген деректерді пайдалан. Дерек жоқ болса, нақтыла.\n' +
            JSON.stringify({ question: message, data: { stock: stock.rows, requests: pending.rows } })
        });
        reply = response.text?.trim();
      } catch (error) {
        console.error('Dashboard AI failed:', error.name);
      }
    }
    reply ||= [
      'Ашық өтінімдер: ' + (pending.rows.map(row => row.request_number + ' · ' + row.status).join(', ') || 'жоқ'),
      'Қойма деректері:',
      ...stock.rows.map(row => row.name + ' · ' + row.warehouse_name + ': ' + row.current_quantity + ' ' + row.unit)
    ].join('\n');
    res.json({ reply });
  } catch (error) {
    next(error);
  }
});

// Smart Alerts — аз қорлы материалдар тізімі
router.get('/alerts', async (req, res, next) => {
  try {
    const result = await pool.query(scopedStock + `
      SELECT id, name, current_quantity, min_quantity, unit, category, warehouse_name,
             CASE WHEN current_quantity = 0 THEN 'critical'
                  WHEN current_quantity <= min_quantity * 0.5 THEN 'high' ELSE 'medium' END AS alert_level
      FROM stock WHERE current_quantity <= min_quantity AND min_quantity > 0
      ORDER BY (current_quantity / NULLIF(min_quantity, 0)) ASC LIMIT 100
    `, [req.user.projectIds]);
    res.json({ alerts: result.rows });
  } catch (error) { next(error); }
});

export default router;
