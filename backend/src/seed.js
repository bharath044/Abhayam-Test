// Seeds hospitals + ready-to-use demo accounts.  Usage:  npm run seed
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const { q, pool } = require('./db');
const uuid = () => crypto.randomUUID();

const hospitals = [
  'PSG Hospitals', 'Sri Ramakrishna Hospital', 'KMCH Hospital',
  'Ganga Hospital', 'Kovai Medical Center & Hospital',
];

const accounts = [
  { name: 'Super Admin',        phone: '9111111111', role: 'admin',       pass: 'admin1' },
  { name: 'Raghavan S.',        phone: '9000000002', role: 'secretary',   pass: 'coord1' },
  { name: 'Ramesh M.',          phone: '9500011111', role: 'volunteer',   pass: 'field1', vtype: 'salaried' },
  { name: 'Divya',              phone: '9500022222', role: 'volunteer',   pass: 'vol1',   vtype: 'part_time' },
  { name: 'Bharath',            phone: '8870004020', role: 'beneficiary', pass: 'benef1' },
  { name: 'Karthik A.',         phone: '9000000008', role: 'nominee',     pass: 'nomin1' },
];

(async () => {
  for (const h of hospitals) {
    const found = await q('SELECT id FROM hospitals WHERE name=?', [h]);
    if (!found.length)
      await q('INSERT INTO hospitals (id, name, area) VALUES (?,?,?)', [uuid(), h, 'Coimbatore']);
  }

  for (const a of accounts) {
    const found = await q('SELECT id FROM profiles WHERE phone=?', [a.phone]);
    if (found.length) continue;
    const id = uuid();
    const hash = await bcrypt.hash(a.pass, 10);
    await q('INSERT INTO profiles (id, full_name, phone, password_hash, role) VALUES (?,?,?,?,?)',
      [id, a.name, a.phone, hash, a.role]);
    if (a.role === 'beneficiary')
      await q('INSERT INTO beneficiaries (id, beneficiary_code, blood_group) VALUES (?,?,?)',
        [id, 'ABH-2026-0006', 'O+']);
    if (a.role === 'volunteer')
      await q('INSERT INTO volunteers (id, volunteer_type) VALUES (?,?)', [id, a.vtype]);
  }

  console.log('✅ Seeded hospitals + demo accounts.');
  await pool.end();
  process.exit(0);
})().catch((e) => { console.error('❌ Seed failed:', e.message); process.exit(1); });
