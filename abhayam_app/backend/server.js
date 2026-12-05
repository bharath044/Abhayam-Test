// ABHAYAM · Node.js + Express + MySQL Server for Hostinger
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const mysql = require('mysql2/promise');
const jwt = require('jsonwebtoken');

const app = express();
const PORT = process.env.PORT || 4000;
const JWT_SECRET = process.env.JWT_SECRET || 'abhayam_secret_key_2026';

app.use(cors());
app.use(express.json());

// MySQL Database Connection Pool
const db = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'abhayam_db',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
});

// Middleware: Authenticate JWT Token
function authMiddleware(req, res, next) {
  const header = req.headers['authorization'];
  if (!header) return res.status(401).json({ error: 'Missing token' });
  const token = header.split(' ')[1];
  try {
    const decoded = jwt.verify(token, JWT_SECRET);
    req.user = decoded;
    next();
  } catch (e) {
    return res.status(401).json({ error: 'Invalid token' });
  }
}

// ── Auth Endpoints ──

// Login (Phone & Password)
app.post('/api/auth/login', async (req, res) => {
  const { phone, password } = req.body;
  const cleanPhone = (phone || '').replace(/\D/g, '');

  const demoAccounts = {
    '9111111111': { id: 'super_admin_1', role: 'admin', name: 'Super Admin', pwd: 'admin123' },
    '9222222222': { id: 'coordinator_1', role: 'secretary', name: 'Coordinator', pwd: 'coord123' },
    '9500011111': { id: 'field_exec_1', role: 'volunteer', vtype: 'salaried', name: 'Field Executive', pwd: 'password123' },
    '9500022222': { id: 'volunteer_1', role: 'volunteer', vtype: 'part_time', name: 'Volunteer', pwd: 'password123' },
    '8870004020': { id: 'beneficiary_1', role: 'beneficiary', name: 'Beneficiary User', pwd: 'password123' },
    '9000000008': { id: 'nominee_1', role: 'nominee', name: 'Nominee User', pwd: 'password123' },
  };

  if (demoAccounts[cleanPhone]) {
    const acc = demoAccounts[cleanPhone];
    const user = {
      id: acc.id,
      phone: cleanPhone,
      user_metadata: { full_name: acc.name, role: acc.role, volunteer_type: acc.vtype }
    };
    const token = jwt.sign({ id: acc.id, phone: cleanPhone, role: acc.role }, JWT_SECRET, { expiresIn: '30d' });
    return res.json({
      access_token: token,
      token_type: 'bearer',
      user: user,
      profile: { id: acc.id, full_name: acc.name, phone: cleanPhone, role: acc.role, volunteer_type: acc.vtype }
    });
  }

  try {
    const [rows] = await db.query('SELECT * FROM profiles WHERE phone = ? LIMIT 1', [cleanPhone]);
    if (rows.length === 0) {
      // Auto-create local user profile
      const newId = `user_${Date.now()}`;
      await db.query(
        'INSERT INTO profiles (id, full_name, phone, role) VALUES (?, ?, ?, ?)',
        [newId, `User (${cleanPhone})`, cleanPhone, 'beneficiary']
      );
      const user = { id: newId, phone: cleanPhone, user_metadata: { full_name: `User (${cleanPhone})`, role: 'beneficiary' } };
      const token = jwt.sign({ id: newId, phone: cleanPhone, role: 'beneficiary' }, JWT_SECRET, { expiresIn: '30d' });
      return res.json({
        access_token: token,
        token_type: 'bearer',
        user: user,
        profile: { id: newId, full_name: `User (${cleanPhone})`, phone: cleanPhone, role: 'beneficiary' }
      });
    }

    const p = rows[0];
    const user = { id: p.id, phone: p.phone, user_metadata: { full_name: p.full_name, role: p.role } };
    const token = jwt.sign({ id: p.id, phone: p.phone, role: p.role }, JWT_SECRET, { expiresIn: '30d' });
    return res.json({ access_token: token, token_type: 'bearer', user, profile: p });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// Current User Profile
app.get('/api/profiles/me', authMiddleware, async (req, res) => {
  try {
    const [rows] = await db.query('SELECT * FROM profiles WHERE id = ? LIMIT 1', [req.user.id]);
    if (rows.length > 0) return res.json(rows[0]);
    res.json({ id: req.user.id, phone: req.user.phone, role: req.user.role || 'beneficiary', full_name: 'User' });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// All Profiles (Admin)
app.get('/api/profiles', async (req, res) => {
  try {
    const [rows] = await db.query('SELECT * FROM profiles ORDER BY created_at DESC');
    res.json(rows);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// Save / Update Profile
app.post('/api/profiles', async (req, res) => {
  const { id, full_name, phone, role, volunteer_type, address, photo_url } = req.body;
  try {
    await db.query(
      `INSERT INTO profiles (id, full_name, phone, role, volunteer_type, address, photo_url)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE full_name=?, role=?, volunteer_type=?, address=?, photo_url=?`,
      [id, full_name, phone, role || 'beneficiary', volunteer_type, address, photo_url, full_name, role || 'beneficiary', volunteer_type, address, photo_url]
    );
    res.json({ success: true });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ── Hospitals Endpoints ──
app.get('/api/hospitals', async (req, res) => {
  try {
    const [rows] = await db.query('SELECT * FROM hospitals WHERE is_active = 1 ORDER BY name ASC');
    res.json(rows);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ── SOS Cases Endpoints ──

// Get All SOS Cases
app.get('/api/sos_cases', async (req, res) => {
  try {
    const [rows] = await db.query('SELECT * FROM sos_cases ORDER BY triggered_at DESC');
    res.json(rows);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// Trigger New SOS Case
app.post('/api/sos_cases', async (req, res) => {
  const { beneficiary_id, latitude, longitude, hospital_id, notes, status } = req.body;
  const caseId = `case_${Date.now()}`;
  const caseNum = `REQ-${new Date().getFullYear()}-${Math.floor(1000 + Math.random() * 9000)}`;

  try {
    await db.query(
      `INSERT INTO sos_cases (id, case_number, beneficiary_id, latitude, longitude, hospital_id, notes, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [caseId, caseNum, beneficiary_id || 'beneficiary_1', latitude, longitude, hospital_id, notes, status || 'triggered']
    );

    await db.query(
      `INSERT INTO case_updates (case_id, status, note) VALUES (?, ?, ?)`,
      [caseId, status || 'triggered', notes || 'Emergency alert triggered from app']
    );

    const [rows] = await db.query('SELECT * FROM sos_cases WHERE id = ?', [caseId]);
    res.json(rows[0]);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// Clear All SOS Cases (Admin)
app.delete('/api/sos_cases', async (req, res) => {
  try {
    await db.query('DELETE FROM case_updates');
    await db.query('DELETE FROM sos_cases');
    res.json({ success: true, message: 'All emergency requests cleared!' });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// ── Payments Endpoints ──
app.get('/api/payments', async (req, res) => {
  try {
    const [rows] = await db.query('SELECT * FROM payments ORDER BY created_at DESC');
    res.json(rows);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.post('/api/payments', async (req, res) => {
  const { beneficiary_id, case_id, amount, method, razorpay_payment_id, note, status } = req.body;
  const payId = `pay_${Date.now()}`;
  try {
    await db.query(
      `INSERT INTO payments (id, beneficiary_id, case_id, amount, method, razorpay_payment_id, note, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [payId, beneficiary_id, case_id, amount, method, razorpay_payment_id, note, status || 'success']
    );
    res.json({ id: payId, success: true });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

// Health check endpoint
app.get('/', (req, res) => {
  res.json({ status: 'ok', service: 'ABHAYAM Node.js + MySQL API', timestamp: new Date() });
});

app.listen(PORT, () => {
  console.log(`ABHAYAM Node.js API server running on port ${PORT}`);
});
