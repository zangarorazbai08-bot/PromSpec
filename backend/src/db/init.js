import pool from './pool.js';
import env from '../config/env.js';
import { hashPassword } from '../utils/password.js';
import { seedDemoHousing } from './demoHousing.js';

const demoProjects = [
  { name: 'Тұрғын үй кешені "Асыл Арман", А блок', location: 'Алматы қ., Абай даңғылы' },
  { name: 'Тұрғын үй кешені "Асыл Арман", Б блок', location: 'Алматы қ., Абай даңғылы' },
  { name: 'Бизнес орталығы "Болашақ"', location: 'Астана қ., Мәңгілік ел 10' },
  { name: 'Мектеп құрылысы (1200 орындық)', location: 'Шымкент қ., Нұрсәт мөлтек ауданы' },
  { name: 'Қойма кешені "Логистика"', location: 'Қарағанды қ., Индустриялық аймақ' }
];

const demoMaterials = [
  { name: 'Резиновая краска (75л)', category: 'Бояулар', color: 'Металлик', unit: 'шелек', min_quantity: 10, current_quantity: 52 },
  { name: 'Цемент ПЦ 400 Д20', category: 'Құрғақ қоспалар', color: 'Сұр', unit: 'қап (50кг)', min_quantity: 100, current_quantity: 450 },
  { name: 'Арматура А3 12мм', category: 'Металл прокаты', color: 'Қара', unit: 'тонна', min_quantity: 20, current_quantity: 85 },
  { name: 'Арматура А3 16мм', category: 'Металл прокаты', color: 'Қара', unit: 'тонна', min_quantity: 15, current_quantity: 40 },
  { name: 'Кірпіш М150 (Қызыл)', category: 'Қабырға материалдары', color: 'Қызыл', unit: 'поддон', min_quantity: 50, current_quantity: 320 },
  { name: 'Кірпіш силикатты', category: 'Қабырға материалдары', color: 'Ақ', unit: 'поддон', min_quantity: 30, current_quantity: 150 },
  { name: 'Құм (Жуылған)', category: 'Үйінді материалдар', color: 'Сары', unit: 'тонна', min_quantity: 50, current_quantity: 210 },
  { name: 'Қиыршық тас (Щебень) 5-20мм', category: 'Үйінді материалдар', color: 'Сұр', unit: 'тонна', min_quantity: 50, current_quantity: 180 },
  { name: 'Гипсокартон (Кәдімгі) 12.5мм', category: 'Әрлеу материалдары', color: 'Ақ', unit: 'лист', min_quantity: 200, current_quantity: 850 },
  { name: 'Гипсокартон (Ылғалға төзімді) 12.5мм', category: 'Әрлеу материалдары', color: 'Жасыл', unit: 'лист', min_quantity: 100, current_quantity: 420 },
  { name: 'Сырлауға арналған эмаль ПФ-115', category: 'Бояулар', color: 'Көк', unit: 'банка (3кг)', min_quantity: 20, current_quantity: 65 },
  { name: 'Фасадтық бояу (Акрил)', category: 'Бояулар', color: 'Ақ', unit: 'шелек (15л)', min_quantity: 30, current_quantity: 110 },
  { name: 'Плитка желімі (Кафель)', category: 'Құрғақ қоспалар', color: 'Сұр', unit: 'қап (25кг)', min_quantity: 80, current_quantity: 240 },
  { name: 'Еден тақтайы (Ламинат) 32 класс', category: 'Әрлеу материалдары', color: 'Ашық емен', unit: 'кв.м', min_quantity: 100, current_quantity: 600 },
  { name: 'Кабель ВВГнг-LS 3x2.5', category: 'Электр тауарлары', color: 'Қара', unit: 'метр', min_quantity: 500, current_quantity: 3200 },
  { name: 'Розетка (Екі орындық)', category: 'Электр тауарлары', color: 'Ақ', unit: 'дана', min_quantity: 50, current_quantity: 150 },
  { name: 'Профиль (Бағыттаушы) 27х28', category: 'Металл бұйымдары', color: 'Күміс', unit: 'дана (3м)', min_quantity: 300, current_quantity: 1200 },
  { name: 'Профиль (Тіреуіш) 60х27', category: 'Металл бұйымдары', color: 'Күміс', unit: 'дана (3м)', min_quantity: 300, current_quantity: 1500 },
  { name: 'Монтаждық көбік (Макрофлекс)', category: 'Оқшаулау материалдары', color: 'Сары', unit: 'баллон', min_quantity: 40, current_quantity: 130 },
  { name: 'Минералды мақта (Минвата) 50мм', category: 'Оқшаулау материалдары', color: 'Сары', unit: 'орама', min_quantity: 50, current_quantity: 220 }
];

const createTables = async (client) => {
  // ROLES: admin | director | supplier (жеткізуші) | storekeeper (қоймашы) | foreman (жұмыс жүргізуші)
  await client.query(`CREATE SEQUENCE IF NOT EXISTS request_seq START 1001`);
  await client.query(`
    CREATE TABLE IF NOT EXISTS users (
      id SERIAL PRIMARY KEY,
      full_name VARCHAR(120) NOT NULL,
      email VARCHAR(160) NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      phone VARCHAR(40),
      role VARCHAR(20) NOT NULL DEFAULT 'foreman'
        CHECK (role IN ('admin', 'director', 'supplier', 'storekeeper', 'foreman', 'client')),
      is_approved BOOLEAN NOT NULL DEFAULT false,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  await client.query(`
    CREATE TABLE IF NOT EXISTS projects (
      id SERIAL PRIMARY KEY,
      name VARCHAR(255) NOT NULL,
      location TEXT,
      status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'paused')),
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  await client.query(`
    CREATE TABLE IF NOT EXISTS materials (
      id SERIAL PRIMARY KEY,
      name VARCHAR(255) NOT NULL,
      category VARCHAR(120),
      color VARCHAR(50),
      unit VARCHAR(50) NOT NULL,
      unit_price NUMERIC(12, 2) DEFAULT 0,
      current_quantity NUMERIC(12, 2) NOT NULL DEFAULT 0,
      min_quantity NUMERIC(12, 2) NOT NULL DEFAULT 0,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  // material_requests: foreman creates → supplier (purchase) or storekeeper (issuance)
  await client.query(`
    CREATE TABLE IF NOT EXISTS material_requests (
      id SERIAL PRIMARY KEY,
      request_number VARCHAR(20) UNIQUE NOT NULL DEFAULT 'REQ-' || nextval('request_seq')::text,
      request_type VARCHAR(20) NOT NULL DEFAULT 'purchase'
        CHECK (request_type IN ('purchase', 'issuance')),
      foreman_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
      supplier_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
      storekeeper_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
      status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'processing', 'approved', 'issued', 'confirmed', 'rejected')),
      foreman_confirmed BOOLEAN NOT NULL DEFAULT false,
      foreman_confirmed_at TIMESTAMPTZ,
      notes TEXT,
      issued_at TIMESTAMPTZ,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  await client.query(`
    CREATE TABLE IF NOT EXISTS material_request_items (
      id SERIAL PRIMARY KEY,
      request_id INTEGER NOT NULL REFERENCES material_requests(id) ON DELETE CASCADE,
      material_id INTEGER NOT NULL REFERENCES materials(id) ON DELETE CASCADE,
      quantity NUMERIC(12, 2) NOT NULL,
      issued_quantity NUMERIC(12, 2) NOT NULL DEFAULT 0,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  await client.query(`
    CREATE TABLE IF NOT EXISTS inventory_transactions (
      id SERIAL PRIMARY KEY,
      material_id INTEGER NOT NULL REFERENCES materials(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      type VARCHAR(10) NOT NULL CHECK (type IN ('in', 'out')),
      quantity NUMERIC(12, 2) NOT NULL,
      reference_type VARCHAR(50),
      reference_id INTEGER,
      notes TEXT,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `);

  await client.query(`CREATE INDEX IF NOT EXISTS idx_materials_category ON materials(category)`);
  await client.query(`CREATE INDEX IF NOT EXISTS idx_inventory_material_id ON inventory_transactions(material_id)`);
  await client.query(`CREATE INDEX IF NOT EXISTS idx_requests_foreman ON material_requests(foreman_id)`);
  await client.query(`CREATE INDEX IF NOT EXISTS idx_requests_supplier ON material_requests(supplier_id)`);
};

const ensureInitialUsers = async (client) => {
  // Admin
  const adminEmail = env.admin.email.toLowerCase();
  const existingAdmin = await client.query('SELECT id FROM users WHERE email=$1', [adminEmail]);
  if (!existingAdmin.rows.length && (!env.isProduction || process.env.ADMIN_PASSWORD)) {
    const ph = await hashPassword(env.admin.password);
    await client.query(
      `INSERT INTO users (full_name, email, password_hash, role, is_approved) VALUES ($1,$2,$3,'admin',true)`,
      [env.admin.name, adminEmail, ph]
    );
    console.log(`✓ Әкімші тіркелді: ${adminEmail}`);
  }

  if (env.isProduction) return null;

  // Director
  const directorEmail = (env.director?.email || 'director@promspec.local').toLowerCase();
  const existingDir = await client.query('SELECT id FROM users WHERE email=$1', [directorEmail]);
  if (!existingDir.rows.length) {
    const ph = await hashPassword(env.director?.password || 'password123');
    await client.query(
      `INSERT INTO users (full_name, email, password_hash, role, is_approved) VALUES ($1,$2,$3,'director',true)`,
      [env.director?.name || 'Бас Директор', directorEmail, ph]
    );
    console.log(`✓ Бас Директор тіркелді: ${directorEmail}`);
  }

  // Demo Supplier (Жеткізуші)
  const supplierEmail = 'supply@promspec.kz';
  const existingSupplier = await client.query('SELECT id FROM users WHERE email=$1', [supplierEmail]);
  if (!existingSupplier.rows.length) {
    const ph = await hashPassword('password123');
    await client.query(
      `INSERT INTO users (full_name, email, password_hash, role, is_approved) VALUES ($1,$2,$3,'supplier',true)`,
      ['Серік Жеткізуші', supplierEmail, ph]
    );
    console.log(`✓ Жеткізуші тіркелді: ${supplierEmail}`);
  }

  // Demo Storekeeper
  const storekeeperEmail = 'sklad@promspec.kz';
  const existingSK = await client.query('SELECT id FROM users WHERE email=$1', [storekeeperEmail]);
  let storekeeperId = existingSK.rows[0]?.id;
  if (!existingSK.rows.length) {
    const ph = await hashPassword('password123');
    const r = await client.query(
      `INSERT INTO users (full_name, email, password_hash, role, is_approved) VALUES ($1,$2,$3,'storekeeper',true) RETURNING id`,
      ['Берік Қоймашы', storekeeperEmail, ph]
    );
    storekeeperId = r.rows[0].id;
    console.log(`✓ Қоймашы тіркелді: ${storekeeperEmail}`);
  }

  // Demo Foreman
  const foremanEmail = 'prorab@promspec.kz';
  const existingForeman = await client.query('SELECT id FROM users WHERE email=$1', [foremanEmail]);
  if (!existingForeman.rows.length) {
    const ph = await hashPassword('password123');
    await client.query(
      `INSERT INTO users (full_name, email, password_hash, role, is_approved) VALUES ($1,$2,$3,'foreman',true)`,
      ['Асқар Жұмыс Жүргізуші', foremanEmail, ph]
    );
    console.log(`✓ Жұмыс жүргізуші тіркелді: ${foremanEmail}`);
  }

  return storekeeperId;
};

const seedData = async (client, storekeeperId) => {
  const projectCount = await client.query('SELECT COUNT(*)::int AS total FROM projects');
  if (projectCount.rows[0].total === 0) {
    for (const project of demoProjects) {
      await client.query('INSERT INTO projects (name, location) VALUES ($1, $2)', [project.name, project.location]);
    }
    console.log(`✓ ${demoProjects.length} нысан қосылды`);
  }

  const materialCount = await client.query('SELECT COUNT(*)::int AS total FROM materials');
  if (materialCount.rows[0].total === 0) {
    for (const material of demoMaterials) {
      const res = await client.query(
        `INSERT INTO materials (name, category, color, unit, min_quantity, current_quantity) VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
        [material.name, material.category, material.color, material.unit, material.min_quantity, material.current_quantity]
      );
      if (storekeeperId) {
        await client.query(
          `INSERT INTO inventory_transactions (material_id, user_id, type, quantity, reference_type, notes) VALUES ($1,$2,'in',$3,'initial_stock','Бастапқы қалдық')`,
          [res.rows[0].id, storekeeperId, material.current_quantity]
        );
      }
    }
    console.log(`✓ ${demoMaterials.length} материал қосылды`);
  }
};

export const initializeDatabase = async () => {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // Only drop leftover StayNest tables that don't belong to this app
    await createTables(client);

    // Alter constraint to support client role in case table already exists
    await client.query(`
      ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;
      ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (
        role IN ('admin', 'general_director', 'director', 'supplier', 'storekeeper', 'foreman', 'worker', 'client')
      );
      ALTER TABLE users ADD COLUMN IF NOT EXISTS ai_enabled BOOLEAN NOT NULL DEFAULT false;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS department TEXT;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS project_ids INTEGER[];
    `);

    // Add unit_price to materials if missing
    await client.query(`
      ALTER TABLE materials ADD COLUMN IF NOT EXISTS unit_price NUMERIC(12, 2) DEFAULT 0;
    `);

    // Add admin/director only if they don't exist yet
    const storekeeperId = await ensureInitialUsers(client);

    const adminResetPassword = process.env.ADMIN_RESET_PASSWORD;
    const resetPasswordBytes = Buffer.byteLength(adminResetPassword || '');
    if (env.isProduction && resetPasswordBytes >= 8 && resetPasswordBytes <= 72) {
      await client.query(`
        CREATE TABLE IF NOT EXISTS applied_admin_password_resets (
          reset_id TEXT PRIMARY KEY
        )
      `);
      const reset = await client.query(`
        INSERT INTO applied_admin_password_resets (reset_id) VALUES ('2026-11-28')
        ON CONFLICT DO NOTHING RETURNING reset_id
      `);
      if (reset.rowCount === 1) {
        const admin = await client.query(`
          UPDATE users SET password_hash = $1, updated_at = NOW()
          WHERE email = $2 AND role = 'admin'
        `, [await hashPassword(adminResetPassword), env.admin.email.toLowerCase()]);
        if (admin.rowCount !== 1) {
          await client.query("DELETE FROM applied_admin_password_resets WHERE reset_id = '2026-11-28'");
          console.warn('Administrator password reset skipped: configured administrator not found');
        }
      }
    }

    // Seed demo data only if tables are empty
    if (!env.isProduction) await seedData(client, storekeeperId);
    await client.query(`
      ALTER TABLE material_requests ADD COLUMN IF NOT EXISTS waybill_required BOOLEAN NOT NULL DEFAULT true;
      ALTER TABLE material_requests ADD COLUMN IF NOT EXISTS needed_at TIMESTAMPTZ;
      ALTER TABLE material_request_items ADD COLUMN IF NOT EXISTS reserved_quantity NUMERIC(12, 2) NOT NULL DEFAULT 0;
      CREATE TABLE IF NOT EXISTS housing_listings (
        id SERIAL PRIMARY KEY, name TEXT NOT NULL, city TEXT NOT NULL, address TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '', image_url TEXT NOT NULL DEFAULT '', floorplan_url TEXT NOT NULL DEFAULT '',
        price_from BIGINT NOT NULL, price_per_m2 BIGINT NOT NULL, completion_year INTEGER NOT NULL,
        rooms INTEGER[] NOT NULL, published BOOLEAN NOT NULL DEFAULT false,
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE TABLE IF NOT EXISTS housing_inquiries (
        id SERIAL PRIMARY KEY, client_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        name TEXT NOT NULL, phone TEXT NOT NULL, topic TEXT NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      ALTER TABLE housing_listings ADD COLUMN IF NOT EXISTS demo_key TEXT;
      CREATE UNIQUE INDEX IF NOT EXISTS housing_listings_demo_key ON housing_listings(demo_key);
      CREATE TABLE IF NOT EXISTS housing_shortlist (
        user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
        listing_id INTEGER REFERENCES housing_listings(id) ON DELETE CASCADE,
        PRIMARY KEY (user_id, listing_id)
      );
      CREATE TABLE IF NOT EXISTS workspace_tasks (
        id SERIAL PRIMARY KEY, author_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        assignee_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        author_name TEXT NOT NULL, author_role TEXT NOT NULL, assignee_name TEXT NOT NULL,
        title TEXT NOT NULL, details TEXT NOT NULL, due_at TIMESTAMPTZ,
        status TEXT NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'in_progress', 'done')),
        read_at TIMESTAMPTZ, created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE INDEX IF NOT EXISTS task_assignee_idx ON workspace_tasks (assignee_id, created_at);
      CREATE TABLE IF NOT EXISTS workspace_notices (
        id SERIAL PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        request_id INTEGER NOT NULL REFERENCES material_requests(id) ON DELETE CASCADE,
        title TEXT NOT NULL, detail TEXT NOT NULL, read_at TIMESTAMPTZ,
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE INDEX IF NOT EXISTS notice_user_idx ON workspace_notices (user_id, created_at);
      ALTER TABLE material_requests ADD COLUMN IF NOT EXISTS receipt_notes TEXT;
      CREATE TABLE IF NOT EXISTS workspace_events (
        id SERIAL PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        title TEXT NOT NULL, location TEXT NOT NULL DEFAULT '', starts_at TIMESTAMPTZ NOT NULL
      );
      CREATE INDEX IF NOT EXISTS event_user_idx ON workspace_events (user_id, starts_at);
      ALTER TABLE workspace_events ADD COLUMN IF NOT EXISTS reminder_dismissed_at TIMESTAMPTZ;
      ALTER TABLE workspace_events ADD COLUMN IF NOT EXISTS reminder_at TIMESTAMPTZ;
      CREATE TABLE IF NOT EXISTS workspace_calls (
        id SERIAL PRIMARY KEY,
        caller_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        callee_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        caller_name TEXT NOT NULL, callee_name TEXT NOT NULL,
        state TEXT NOT NULL DEFAULT 'ringing' CHECK (state IN ('ringing', 'accepted', 'ended')),
        caller_consent BOOLEAN NOT NULL DEFAULT false, callee_consent BOOLEAN NOT NULL DEFAULT false,
        caller_transcript TEXT, callee_transcript TEXT,
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      ALTER TABLE workspace_calls ADD COLUMN IF NOT EXISTS task_draft JSONB;
      ALTER TABLE workspace_calls ADD COLUMN IF NOT EXISTS auto_tasks BOOLEAN NOT NULL DEFAULT false;
      ALTER TABLE workspace_calls ADD COLUMN IF NOT EXISTS caller_role TEXT;
      ALTER TABLE workspace_tasks ADD COLUMN IF NOT EXISTS call_id INT REFERENCES workspace_calls(id) ON DELETE SET NULL;
      CREATE UNIQUE INDEX IF NOT EXISTS workspace_one_task_per_call_recipient
        ON workspace_tasks(call_id, assignee_id) WHERE call_id IS NOT NULL;
      CREATE TABLE IF NOT EXISTS executive_meetings (
        id SERIAL PRIMARY KEY, host_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        host_name TEXT NOT NULL, host_role TEXT NOT NULL, recording BOOLEAN NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT now(), ended_at TIMESTAMPTZ,
        documents_at TIMESTAMPTZ
      );
      CREATE TABLE IF NOT EXISTS executive_meeting_members (
        meeting_id INT NOT NULL REFERENCES executive_meetings(id) ON DELETE CASCADE,
        user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        state TEXT NOT NULL DEFAULT 'invited', consent BOOLEAN NOT NULL DEFAULT false,
        transcript TEXT, PRIMARY KEY (meeting_id, user_id)
      );
      CREATE TABLE IF NOT EXISTS executive_meeting_signals (
        id SERIAL PRIMARY KEY, meeting_id INT NOT NULL REFERENCES executive_meetings(id) ON DELETE CASCADE,
        sender_id INT NOT NULL, target_id INT NOT NULL, kind TEXT NOT NULL, payload JSONB NOT NULL
      );
      CREATE INDEX IF NOT EXISTS executive_meeting_signal_target ON executive_meeting_signals(meeting_id, target_id, id);
      ALTER TABLE workspace_tasks ADD COLUMN IF NOT EXISTS meeting_id INT REFERENCES executive_meetings(id) ON DELETE SET NULL;
      CREATE UNIQUE INDEX IF NOT EXISTS workspace_one_task_per_meeting_recipient
        ON workspace_tasks(meeting_id, assignee_id) WHERE meeting_id IS NOT NULL;
      CREATE TABLE IF NOT EXISTS workspace_call_signals (
        id SERIAL PRIMARY KEY, call_id INTEGER NOT NULL REFERENCES workspace_calls(id) ON DELETE CASCADE,
        sender_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        kind TEXT NOT NULL, payload JSONB NOT NULL
      );
      CREATE INDEX IF NOT EXISTS call_signals_idx ON workspace_call_signals(call_id, id);
      CREATE TABLE IF NOT EXISTS warehouses (
        id SERIAL PRIMARY KEY,
        name TEXT NOT NULL,
        project_id INTEGER REFERENCES projects(id),
        is_main BOOLEAN NOT NULL DEFAULT false
      );
      CREATE UNIQUE INDEX IF NOT EXISTS warehouses_main_idx ON warehouses (is_main) WHERE is_main;
      CREATE UNIQUE INDEX IF NOT EXISTS warehouses_name_idx ON warehouses (LOWER(name));
      INSERT INTO warehouses (name, is_main) VALUES ('Бас қойма', true) ON CONFLICT DO NOTHING;
      ALTER TABLE material_requests ADD COLUMN IF NOT EXISTS warehouse_id INTEGER REFERENCES warehouses(id);
      ALTER TABLE inventory_transactions ADD COLUMN IF NOT EXISTS warehouse_id INTEGER REFERENCES warehouses(id);
      CREATE TABLE IF NOT EXISTS warehouse_balances (
        warehouse_id INTEGER NOT NULL REFERENCES warehouses(id),
        material_id INTEGER NOT NULL REFERENCES materials(id),
        quantity NUMERIC(12, 2) NOT NULL CHECK (quantity >= 0),
        PRIMARY KEY (warehouse_id, material_id)
      );
      CREATE TABLE IF NOT EXISTS warehouse_adjustments (
        id SERIAL PRIMARY KEY,
        operation_key UUID NOT NULL UNIQUE,
        user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        source_id INTEGER NOT NULL REFERENCES warehouses(id),
        destination_id INTEGER REFERENCES warehouses(id),
        material_id INTEGER NOT NULL REFERENCES materials(id),
        type TEXT NOT NULL CHECK (type IN ('transfer', 'return', 'count')),
        notes TEXT NOT NULL,
        result JSONB NOT NULL DEFAULT '{}',
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE TABLE IF NOT EXISTS warehouse_receipts (
        id SERIAL PRIMARY KEY,
        operation_key UUID NOT NULL UNIQUE,
        warehouse_id INTEGER NOT NULL REFERENCES warehouses(id),
        user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        document_number TEXT,
        supplier TEXT,
        photos JSONB NOT NULL DEFAULT '[]',
        result JSONB NOT NULL DEFAULT '[]',
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE UNIQUE INDEX IF NOT EXISTS receipts_document_idx
        ON warehouse_receipts (LOWER(supplier), LOWER(document_number))
        WHERE document_number IS NOT NULL AND supplier IS NOT NULL;
      CREATE TABLE IF NOT EXISTS material_dispatches (
        id SERIAL PRIMARY KEY,
        request_id INTEGER REFERENCES material_requests(id) ON DELETE SET NULL,
        operation_key UUID NOT NULL UNIQUE,
        storekeeper_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
        snapshot JSONB NOT NULL DEFAULT '{}',
        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
      );
      CREATE INDEX IF NOT EXISTS dispatch_request_idx ON material_dispatches(request_id);
      UPDATE material_request_items i SET issued_quantity = i.quantity
        FROM material_requests r WHERE r.id = i.request_id AND r.status IN ('issued', 'confirmed')
        AND i.issued_quantity = 0
        AND NOT EXISTS (SELECT 1 FROM material_dispatches d WHERE d.request_id = r.id);
    `);

    if (process.env.DEMO_HOUSING === 'true') await seedDemoHousing(client);
    await client.query('COMMIT');
    console.log('✓ Мәліметтер базасы сәтті іске қосылды (деректер сақталды)');
  } catch (error) {
    await client.query('ROLLBACK');
    console.error('Database init error:', error.message);
    throw error;
  } finally {
    client.release();
  }
};
