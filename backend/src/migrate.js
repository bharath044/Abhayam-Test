// Runs schema.sql against the configured MySQL database.
// Usage:  npm run migrate
const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');
require('dotenv').config();

(async () => {
  const dbName = process.env.DB_NAME || 'abhayam';
  const base = {
    host: process.env.DB_HOST || 'localhost',
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    multipleStatements: true,
  };

  // 1. Try to create the database (shared hosts like Hostinger create it for
  //    you in the panel and don't grant CREATE DATABASE — that's fine, skip).
  try {
    const root = await mysql.createConnection(base);
    await root.query(`CREATE DATABASE IF NOT EXISTS \`${dbName}\``);
    await root.end();
  } catch (e) {
    console.log(`ℹ️  Skipping CREATE DATABASE (${e.code || e.message}). Using existing "${dbName}".`);
  }

  // 2. Run schema.sql inside the database.
  const conn = await mysql.createConnection({ ...base, database: dbName });
  const sql = fs.readFileSync(path.join(__dirname, '..', 'schema.sql'), 'utf8');
  await conn.query(sql);
  await conn.end();

  console.log(`✅ Migrated schema into database "${dbName}".`);
  process.exit(0);
})().catch((e) => {
  console.error('❌ Migration failed:', e.message);
  process.exit(1);
});
