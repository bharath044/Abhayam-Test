const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const path = require('path');
require('dotenv').config();
const { q } = require('./db');

const app = express();
app.use(cors());
app.use(express.json({ limit: '2mb' }));

const publicPath = path.join(__dirname, '../public');
app.use(express.static(publicPath));

const JWT_SECRET = process.env.JWT_SECRET || 'dev_secret';
const JWT_EXPIRES = process.env.JWT_EXPIRES || '30d';
const uuid = () => crypto.randomUUID();
const digits = (s) => (s || '').toString().replace(/\D/g, '');

// ---------- auth middleware ----------
function auth(required = true) {
  return (req, res, next) => {
    const h = req.headers.authorization || '';
    const token = h.startsWith('Bearer ') ? h.slice(7) : null;
    if (!token) {
      if (required) return res.status(401).json({ error: 'No token' });
      return next();
    }
    try {
      req.user = jwt.verify(token, JWT_SECRET); // { id, role, phone }
      next();
    } catch {
      if (required) return res.status(401).json({ error: 'Invalid token' });
      next();
    }
  };
}
const wrap = (fn) => (req, res) =>
  fn(req, res).catch((e) => {
    console.error(e);
    res.status(500).json({ error: e.message });
  });

// =====================================================================
// AUTH
// =====================================================================
app.post('/auth/register', wrap(async (req, res) => {
  const { phone, password, full_name, role = 'beneficiary', volunteer_type } = req.body;
  const ph = digits(phone);
  if (!ph || !password) return res.status(400).json({ error: 'phone & password required' });

  const existing = await q('SELECT id FROM profiles WHERE phone = ?', [ph]);
  if (existing.length) return res.status(409).json({ error: 'Phone already registered' });

  const id = uuid();
  const hash = await bcrypt.hash(password, 10);
  await q(
    'INSERT INTO profiles (id, full_name, phone, password_hash, role) VALUES (?,?,?,?,?)',
    [id, full_name || '', ph, hash, role]
  );

  // role-specific rows
  if (role === 'beneficiary') {
    await q('INSERT INTO beneficiaries (id, beneficiary_code) VALUES (?,?)',
      [id, 'ABH-' + new Date().getFullYear() + '-' + ph.slice(-4)]);
  } else if (role === 'volunteer' || role === 'field_executive') {
    await q('INSERT INTO volunteers (id, volunteer_type) VALUES (?,?)',
      [id, volunteer_type || (role === 'field_executive' ? 'salaried' : 'part_time')]);
  } else if (role === 'nominee') {
    // auto-link to any beneficiary who listed this phone as an emergency contact
    const contacts = await q(
      'SELECT beneficiary_id, relationship FROM emergency_contacts WHERE REPLACE(REPLACE(phone," ",""),"-","") = ?',
      [ph]
    );
    for (const c of contacts) {
      if (c.beneficiary_id)
        await q('INSERT INTO nominee_links (id, nominee_id, beneficiary_id, relationship) VALUES (?,?,?,?)',
          [uuid(), id, c.beneficiary_id, c.relationship || 'Nominee']);
    }
  }

  const token = jwt.sign({ id, role, phone: ph }, JWT_SECRET, { expiresIn: JWT_EXPIRES });
  const [profile] = await q('SELECT id, full_name, phone, role, is_active FROM profiles WHERE id = ?', [id]);
  res.json({ token, profile });
}));

app.post('/auth/login', wrap(async (req, res) => {
  const ph = digits(req.body.phone);
  const rows = await q('SELECT * FROM profiles WHERE phone = ?', [ph]);
  if (!rows.length) return res.status(401).json({ error: 'Invalid credentials' });
  const p = rows[0];
  const ok = await bcrypt.compare(req.body.password || '', p.password_hash || '');
  if (!ok) return res.status(401).json({ error: 'Invalid credentials' });
  const token = jwt.sign({ id: p.id, role: p.role, phone: p.phone }, JWT_SECRET, { expiresIn: JWT_EXPIRES });
  res.json({
    token,
    profile: { id: p.id, full_name: p.full_name, phone: p.phone, role: p.role, is_active: p.is_active },
  });
}));

app.get('/auth/me', auth(), wrap(async (req, res) => {
  const [p] = await q('SELECT id, full_name, phone, role, address, is_active FROM profiles WHERE id = ?', [req.user.id]);
  res.json(p || null);
}));

// =====================================================================
// PROFILES
// =====================================================================
app.get('/profiles', auth(false), wrap(async (req, res) => {
  const { role } = req.query;
  const rows = role
    ? await q('SELECT p.*, v.volunteer_type FROM profiles p LEFT JOIN volunteers v ON v.id=p.id WHERE role=? ORDER BY created_at DESC', [role])
    : await q('SELECT p.*, v.volunteer_type FROM profiles p LEFT JOIN volunteers v ON v.id=p.id ORDER BY created_at DESC');
  res.json(rows);
}));

app.get('/profiles/:id', auth(false), wrap(async (req, res) => {
  const [p] = await q('SELECT * FROM profiles WHERE id = ?', [req.params.id]);
  res.json(p || null);
}));

app.patch('/profiles/:id', auth(), wrap(async (req, res) => {
  const allowed = ['full_name', 'phone', 'address', 'photo_url', 'is_active', 'role'];
  const sets = [], vals = [];
  for (const k of allowed) if (k in req.body) { sets.push(`${k}=?`); vals.push(req.body[k]); }
  if (sets.length) { vals.push(req.params.id); await q(`UPDATE profiles SET ${sets.join(',')} WHERE id=?`, vals); }
  res.json({ ok: true });
}));

// =====================================================================
// BENEFICIARIES
// =====================================================================
app.get('/beneficiaries/:id', auth(false), wrap(async (req, res) => {
  const [b] = await q('SELECT * FROM beneficiaries WHERE id = ?', [req.params.id]);
  res.json(b || null);
}));

app.put('/beneficiaries/:id', auth(), wrap(async (req, res) => {
  const b = req.body;
  await q(
    `INSERT INTO beneficiaries (id, beneficiary_code, age, sex, blood_group, family_doctor_name, family_doctor_phone, regular_hospital, preferred_hospital_id, existing_diseases)
     VALUES (:id,:code,:age,:sex,:bg,:fdn,:fdp,:rh,:phid,:dis)
     ON DUPLICATE KEY UPDATE age=:age, sex=:sex, blood_group=:bg, family_doctor_name=:fdn,
       family_doctor_phone=:fdp, regular_hospital=:rh, preferred_hospital_id=:phid, existing_diseases=:dis`,
    {
      id: req.params.id, code: b.beneficiary_code || null, age: b.age ?? null, sex: b.sex ?? null,
      bg: b.blood_group ?? null, fdn: b.family_doctor_name ?? null, fdp: b.family_doctor_phone ?? null,
      rh: b.regular_hospital ?? null, phid: b.preferred_hospital_id ?? null,
      dis: JSON.stringify(b.existing_diseases || []),
    }
  );
  res.json({ ok: true });
}));

// =====================================================================
// VOLUNTEERS
// =====================================================================
app.get('/volunteers', auth(false), wrap(async (req, res) => {
  const rows = await q(
    `SELECT v.*, p.full_name, p.phone, p.role, h.name AS hospital_name
     FROM volunteers v JOIN profiles p ON p.id=v.id
     LEFT JOIN hospitals h ON h.id=v.hospital_id`
  );
  res.json(rows);
}));

app.patch('/volunteers/:id', auth(), wrap(async (req, res) => {
  const allowed = ['volunteer_type', 'hospital_id', 'is_available', 'time_availability', 'preferred_area', 'govt_id_number'];
  const sets = [], vals = [];
  for (const k of allowed) if (k in req.body) { sets.push(`${k}=?`); vals.push(req.body[k]); }
  if (sets.length) { vals.push(req.params.id); await q(`UPDATE volunteers SET ${sets.join(',')} WHERE id=?`, vals); }
  res.json({ ok: true });
}));

// =====================================================================
// HOSPITALS
// =====================================================================
app.get('/hospitals', auth(false), wrap(async (req, res) => {
  res.json(await q('SELECT * FROM hospitals WHERE is_active=1 ORDER BY name'));
}));
app.post('/hospitals', auth(), wrap(async (req, res) => {
  const id = uuid();
  await q('INSERT INTO hospitals (id, name, area, phone, address) VALUES (?,?,?,?,?)',
    [id, req.body.name, req.body.area || null, req.body.phone || null, req.body.address || null]);
  res.json({ id });
}));
app.delete('/hospitals/:id', auth(), wrap(async (req, res) => {
  await q('UPDATE hospitals SET is_active=0 WHERE id=?', [req.params.id]);
  res.json({ ok: true });
}));

// =====================================================================
// EMERGENCY CONTACTS  +  NOMINEE LINKS
// =====================================================================
app.get('/emergency_contacts', auth(false), wrap(async (req, res) => {
  const { beneficiary_id } = req.query;
  res.json(await q('SELECT * FROM emergency_contacts WHERE beneficiary_id=? ORDER BY priority', [beneficiary_id]));
}));

app.post('/emergency_contacts', auth(), wrap(async (req, res) => {
  const b = req.body;
  const id = uuid();
  await q('INSERT INTO emergency_contacts (id, beneficiary_id, priority, name, phone, email, relationship) VALUES (?,?,?,?,?,?,?)',
    [id, b.beneficiary_id, b.priority || 1, b.name || null, digits(b.phone), b.email || null, b.relationship || null]);

  // auto-link any existing nominee with this phone
  const ph = digits(b.phone);
  if (ph) {
    const noms = await q("SELECT id FROM profiles WHERE role='nominee' AND phone=?", [ph]);
    for (const n of noms)
      await q('INSERT INTO nominee_links (id, nominee_id, beneficiary_id, relationship) VALUES (?,?,?,?)',
        [uuid(), n.id, b.beneficiary_id, b.relationship || 'Nominee']);
  }
  res.json({ id });
}));

app.get('/nominee_links', auth(), wrap(async (req, res) => {
  const rows = await q(
    `SELECT nl.beneficiary_id, nl.relationship, p.full_name, p.phone, b.beneficiary_code, b.blood_group
     FROM nominee_links nl
     JOIN profiles p ON p.id=nl.beneficiary_id
     LEFT JOIN beneficiaries b ON b.id=nl.beneficiary_id
     WHERE nl.nominee_id=?`, [req.user.id]);
  res.json(rows.map((r) => ({
    beneficiary_id: r.beneficiary_id,
    relationship: r.relationship,
    beneficiaries: {
      beneficiary_code: r.beneficiary_code,
      blood_group: r.blood_group,
      profiles: { full_name: r.full_name, phone: r.phone },
    },
  })));
}));

// =====================================================================
// SOS CASES
// =====================================================================
app.get('/sos_cases', auth(false), wrap(async (req, res) => {
  const rows = await q(
    `SELECT s.*, p.full_name AS beneficiary_name, p.phone AS beneficiary_phone, h.name AS hospital_name_ref
     FROM sos_cases s LEFT JOIN profiles p ON p.id=s.beneficiary_id
     LEFT JOIN hospitals h ON h.id=s.hospital_id
     ORDER BY s.triggered_at DESC LIMIT 100`);
  res.json(rows);
}));

app.post('/sos_cases', auth(), wrap(async (req, res) => {
  const id = uuid();
  const year = new Date().getFullYear();
  const [{ c }] = await q('SELECT COUNT(*)+1 AS c FROM sos_cases');
  const caseNumber = `REQ-${year}-${String(c).padStart(4, '0')}`;
  const b = req.body;
  await q(
    `INSERT INTO sos_cases (id, case_number, beneficiary_id, status, hospital_id, hospital_name, latitude, longitude, notes)
     VALUES (?,?,?,?,?,?,?,?,?)`,
    [id, caseNumber, req.user.id, 'triggered', b.hospital_id || null, b.hospital_name || null,
     b.latitude ?? null, b.longitude ?? null, b.notes || null]);
  await q('INSERT INTO case_updates (id, case_id, status, note) VALUES (?,?,?,?)',
    [uuid(), id, 'triggered', b.notes || 'Request raised from app']);
  const [row] = await q('SELECT * FROM sos_cases WHERE id=?', [id]);
  res.json(row);
}));

app.patch('/sos_cases/:id', auth(), wrap(async (req, res) => {
  const allowed = ['status', 'hospital_id', 'hospital_name', 'assigned_volunteer_id'];
  const sets = [], vals = [];
  for (const k of allowed) if (k in req.body) { sets.push(`${k}=?`); vals.push(req.body[k]); }
  if (sets.length) { vals.push(req.params.id); await q(`UPDATE sos_cases SET ${sets.join(',')} WHERE id=?`, vals); }
  if (req.body.status)
    await q('INSERT INTO case_updates (id, case_id, status, note) VALUES (?,?,?,?)',
      [uuid(), req.params.id, req.body.status, req.body.note || null]);
  res.json({ ok: true });
}));

// =====================================================================
// CASE UPDATES
// =====================================================================
app.get('/case_updates', auth(false), wrap(async (req, res) => {
  res.json(await q('SELECT * FROM case_updates WHERE case_id=? ORDER BY created_at', [req.query.case_id]));
}));

// =====================================================================
// PAYMENTS / DONATIONS
// =====================================================================
app.get('/payments', auth(false), wrap(async (req, res) => {
  res.json(await q(
    `SELECT pay.*, p.full_name, p.phone FROM payments pay
     LEFT JOIN profiles p ON p.id=pay.beneficiary_id ORDER BY pay.created_at DESC`));
}));
app.post('/payments', auth(), wrap(async (req, res) => {
  const id = uuid();
  await q('INSERT INTO payments (id, beneficiary_id, amount, method, note, status) VALUES (?,?,?,?,?,?)',
    [id, req.body.beneficiary_id || req.user.id, req.body.amount || 0, req.body.method || null,
     req.body.note || null, req.body.status || 'success']);
  res.json({ id });
}));

// =====================================================================
// NOTIFICATIONS
// =====================================================================
app.get('/notifications', auth(), wrap(async (req, res) => {
  res.json(await q('SELECT * FROM notifications WHERE user_id=? ORDER BY created_at', [req.user.id]));
}));
app.post('/notifications', auth(), wrap(async (req, res) => {
  const id = uuid();
  await q('INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?,?,?,?,?)',
    [id, req.body.user_id, req.body.title || '', req.body.body || null, req.body.case_id || null]);
  res.json({ id });
}));
app.patch('/notifications/:id/read', auth(), wrap(async (req, res) => {
  await q('UPDATE notifications SET is_read=1 WHERE id=?', [req.params.id]);
  res.json({ ok: true });
}));

// =====================================================================
// GENERIC PostgREST-lite endpoint  /rest/:table  (used by the Flutter shim)
// Supports:  ?select=..  ?col=eq.val|neq|gt|lt|gte|lte|like|is  ?order=col.desc  ?limit=n
// POST = insert (auto-uuid + case_number/beneficiary_code where relevant)
// PATCH = update (filtered)   DELETE = delete (filtered)
// =====================================================================
const REST_TABLES = new Set([
  'profiles', 'beneficiaries', 'volunteers', 'hospitals', 'emergency_contacts',
  'nominee_links', 'sos_cases', 'case_updates', 'payments', 'notifications',
]);
const OPS = { eq: '=', neq: '!=', gt: '>', lt: '<', gte: '>=', lte: '<=', like: 'LIKE' };

function buildFilters(query) {
  const where = [], params = [];
  let order = '', limit = '';
  for (const [k, raw] of Object.entries(query)) {
    if (k === 'select') continue;
    if (k === 'order') {
      const [col, dir] = String(raw).split('.');
      if (/^[a-z_]+$/i.test(col)) order = ` ORDER BY \`${col}\` ${/desc/i.test(dir) ? 'DESC' : 'ASC'}`;
      continue;
    }
    if (k === 'limit') { limit = ` LIMIT ${parseInt(raw) || 100}`; continue; }
    if (!/^[a-z_]+$/i.test(k)) continue;
    const m = String(raw).match(/^(\w+)\.(.*)$/);
    if (m && m[1] === 'is') where.push(`\`${k}\` IS ${m[2] === 'null' ? 'NULL' : '?'}`),
      (m[2] !== 'null') && params.push(m[2]);
    else if (m && OPS[m[1]]) { where.push(`\`${k}\` ${OPS[m[1]]} ?`); params.push(m[2]); }
    else { where.push(`\`${k}\` = ?`); params.push(raw); }
  }
  return { clause: where.length ? ' WHERE ' + where.join(' AND ') : '', params, order, limit };
}

app.get('/rest/:table', auth(false), wrap(async (req, res) => {
  const t = req.params.table;
  if (!REST_TABLES.has(t)) return res.status(404).json({ error: 'unknown table' });
  const f = buildFilters(req.query);
  const rows = await q(`SELECT * FROM \`${t}\`${f.clause}${f.order}${f.limit}`, f.params);
  res.json(rows);
}));

app.post('/rest/:table', auth(false), wrap(async (req, res) => {
  const t = req.params.table;
  if (!REST_TABLES.has(t)) return res.status(404).json({ error: 'unknown table' });
  const rowsIn = Array.isArray(req.body) ? req.body : [req.body];
  const out = [];
  for (const row of rowsIn) {
    if (!row.id) row.id = uuid();
    if (t === 'sos_cases' && !row.case_number) {
      const [{ c }] = await q('SELECT COUNT(*)+1 AS c FROM sos_cases');
      row.case_number = `REQ-${new Date().getFullYear()}-${String(c).padStart(4, '0')}`;
    }
    const cols = Object.keys(row);
    const ph = cols.map(() => '?').join(',');
    const upd = cols.map((c) => `\`${c}\`=VALUES(\`${c}\`)`).join(',');
    await q(
      `INSERT INTO \`${t}\` (${cols.map((c) => `\`${c}\``).join(',')}) VALUES (${ph})
       ON DUPLICATE KEY UPDATE ${upd}`,
      cols.map((c) => (typeof row[c] === 'object' && row[c] !== null ? JSON.stringify(row[c]) : row[c]))
    );
    const [saved] = await q(`SELECT * FROM \`${t}\` WHERE id=?`, [row.id]);
    out.push(saved);
  }
  res.json(out);
}));

app.patch('/rest/:table', auth(false), wrap(async (req, res) => {
  const t = req.params.table;
  if (!REST_TABLES.has(t)) return res.status(404).json({ error: 'unknown table' });
  const f = buildFilters(req.query);
  const body = req.body || {};
  const sets = Object.keys(body).map((c) => `\`${c}\`=?`);
  const vals = Object.values(body).map((v) => (typeof v === 'object' && v !== null ? JSON.stringify(v) : v));
  if (sets.length) await q(`UPDATE \`${t}\` SET ${sets.join(',')}${f.clause}`, [...vals, ...f.params]);
  res.json({ ok: true });
}));

app.delete('/rest/:table', auth(false), wrap(async (req, res) => {
  const t = req.params.table;
  if (!REST_TABLES.has(t)) return res.status(404).json({ error: 'unknown table' });
  const f = buildFilters(req.query);
  await q(`DELETE FROM \`${t}\`${f.clause}`, f.params);
  res.json({ ok: true });
}));

// ---------- health & SPA fallback ----------
app.get('/api/health', (_req, res) => res.json({ ok: true, service: 'ABHAYAM backend', ts: Date.now() }));

app.get('*', (req, res, next) => {
  if (req.path.startsWith('/auth') || req.path.startsWith('/rest') || req.path.startsWith('/api')) {
    return next();
  }
  const indexPath = path.join(publicPath, 'index.html');
  const fs = require('fs');
  if (fs.existsSync(indexPath)) {
    return res.sendFile(indexPath);
  }
  return res.json({ ok: true, service: 'ABHAYAM backend', ts: Date.now() });
});

const PORT = process.env.PORT || 4000;
app.listen(PORT, () => console.log(`🚀 ABHAYAM backend running on http://localhost:${PORT}`));
