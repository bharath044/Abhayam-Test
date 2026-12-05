CREATE TABLE IF NOT EXISTS report_recipients (
  id VARCHAR(40) PRIMARY KEY,
  email VARCHAR(254) NOT NULL UNIQUE,
  name VARCHAR(150) NOT NULL DEFAULT '',
  daily_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  weekly_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  created_by VARCHAR(100) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS report_settings (
  id INT PRIMARY KEY,
  daily_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  weekly_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  attention_hours INT NOT NULL DEFAULT 48
);
INSERT IGNORE INTO report_settings (id) VALUES (1);
CREATE TABLE IF NOT EXISTS report_deliveries (
  id VARCHAR(40) PRIMARY KEY,
  kind VARCHAR(10) NOT NULL,
  schedule_date DATE NOT NULL,
  recipient_email VARCHAR(254) NOT NULL,
  status VARCHAR(20) NOT NULL,
  attempts INT NOT NULL DEFAULT 0,
  last_error VARCHAR(1000),
  attempted_at DATETIME,
  sent_at DATETIME,
  UNIQUE KEY report_delivery_once (kind, schedule_date, recipient_email)
);
CREATE TABLE IF NOT EXISTS report_downloads (
  token_hash CHAR(64) PRIMARY KEY,
  filename VARCHAR(150) NOT NULL,
  mime VARCHAR(100) NOT NULL,
  content LONGBLOB NOT NULL,
  expires_at DATETIME NOT NULL,
  INDEX report_download_expiry (expires_at)
);
CREATE TABLE IF NOT EXISTS report_request_events (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  source VARCHAR(30) NOT NULL,
  request_id VARCHAR(100) NOT NULL,
  status VARCHAR(50) NOT NULL,
  actor_id VARCHAR(100),
  recorded_at DATETIME NOT NULL,
  INDEX report_request_history (request_id, recorded_at)
);
-- Apply once after the field-beneficiary migration. NULL means historical state was not captured.
ALTER TABLE field_beneficiary_registrations ADD COLUMN mobile_unavailable_at_registration BOOLEAN NULL;
