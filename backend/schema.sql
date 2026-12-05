-- =====================================================================
-- ABHAYAM — MySQL schema
-- Create the database first:  CREATE DATABASE abhayam;  USE abhayam;
-- Then run this file, or use `npm run migrate`.
-- =====================================================================

CREATE TABLE IF NOT EXISTS profiles (
  id            CHAR(36)     NOT NULL PRIMARY KEY,
  full_name     VARCHAR(160),
  phone         VARCHAR(20)  UNIQUE,
  password_hash VARCHAR(255),
  role          VARCHAR(30)  NOT NULL DEFAULT 'beneficiary',
  address       TEXT,
  photo_url     TEXT,
  is_active     TINYINT(1)   NOT NULL DEFAULT 1,
  created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS hospitals (
  id         CHAR(36)     NOT NULL PRIMARY KEY,
  name       VARCHAR(160) NOT NULL,
  area       VARCHAR(120),
  phone      VARCHAR(20),
  address    TEXT,
  is_active  TINYINT(1)   NOT NULL DEFAULT 1,
  created_at TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS beneficiaries (
  id                    CHAR(36) NOT NULL PRIMARY KEY,
  beneficiary_code      VARCHAR(40),
  age                   INT,
  sex                   VARCHAR(10),
  blood_group           VARCHAR(10),
  family_doctor_name    VARCHAR(120),
  family_doctor_phone   VARCHAR(20),
  regular_hospital      VARCHAR(160),
  preferred_hospital_id CHAR(36),
  existing_diseases     JSON,
  created_at            TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_ben_profile FOREIGN KEY (id) REFERENCES profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_ben_hosp    FOREIGN KEY (preferred_hospital_id) REFERENCES hospitals(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS volunteers (
  id                CHAR(36)    NOT NULL PRIMARY KEY,
  volunteer_type    VARCHAR(20) NOT NULL DEFAULT 'part_time',  -- 'salaried' | 'part_time'
  hospital_id       CHAR(36),
  is_available      TINYINT(1)  NOT NULL DEFAULT 1,
  time_availability TEXT,
  preferred_area    VARCHAR(120),
  govt_id_number    VARCHAR(60),
  created_at        TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_vol_profile FOREIGN KEY (id) REFERENCES profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_vol_hosp    FOREIGN KEY (hospital_id) REFERENCES hospitals(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS emergency_contacts (
  id             CHAR(36) NOT NULL PRIMARY KEY,
  beneficiary_id CHAR(36),
  priority       INT      NOT NULL DEFAULT 1,
  name           VARCHAR(120),
  phone          VARCHAR(20),
  email          VARCHAR(160),
  relationship   VARCHAR(60),
  created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_ec_ben FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS nominee_links (
  id             CHAR(36) NOT NULL PRIMARY KEY,
  nominee_id     CHAR(36),
  beneficiary_id CHAR(36),
  relationship   VARCHAR(60),
  created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_nl_nom FOREIGN KEY (nominee_id) REFERENCES profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_nl_ben FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sos_cases (
  id                    CHAR(36)    NOT NULL PRIMARY KEY,
  case_number           VARCHAR(40),
  beneficiary_id        CHAR(36),
  status                VARCHAR(30) NOT NULL DEFAULT 'triggered',
  hospital_id           CHAR(36),
  hospital_name         VARCHAR(160),
  assigned_volunteer_id CHAR(36),
  latitude              DOUBLE,
  longitude             DOUBLE,
  notes                 TEXT,
  triggered_at          TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_sos_ben  FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE SET NULL,
  CONSTRAINT fk_sos_hosp FOREIGN KEY (hospital_id) REFERENCES hospitals(id) ON DELETE SET NULL,
  CONSTRAINT fk_sos_vol  FOREIGN KEY (assigned_volunteer_id) REFERENCES profiles(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS case_updates (
  id         CHAR(36) NOT NULL PRIMARY KEY,
  case_id    CHAR(36),
  status     VARCHAR(30),
  note       TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_cu_case FOREIGN KEY (case_id) REFERENCES sos_cases(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS payments (
  id             CHAR(36)      NOT NULL PRIMARY KEY,
  beneficiary_id CHAR(36),
  amount         DECIMAL(10,2) NOT NULL DEFAULT 0,
  method         VARCHAR(40),
  note           TEXT,
  status         VARCHAR(20)   NOT NULL DEFAULT 'success',
  created_at     TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_pay_ben FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notifications (
  id         CHAR(36)   NOT NULL PRIMARY KEY,
  user_id    CHAR(36),
  title      VARCHAR(200),
  body       TEXT,
  case_id    CHAR(36),
  is_read    TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP  NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE INDEX idx_sos_ben    ON sos_cases(beneficiary_id);
CREATE INDEX idx_sos_status ON sos_cases(status);
CREATE INDEX idx_ec_phone   ON emergency_contacts(phone);
CREATE INDEX idx_nl_nom     ON nominee_links(nominee_id);
CREATE INDEX idx_notif_user ON notifications(user_id);
