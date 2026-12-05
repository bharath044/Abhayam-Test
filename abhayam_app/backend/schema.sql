-- ABHAYAM · MySQL Database Schema for Hostinger phpMyAdmin
-- Import this SQL script into Hostinger phpMyAdmin

CREATE TABLE IF NOT EXISTS profiles (
  id VARCHAR(100) PRIMARY KEY,
  full_name VARCHAR(150) NOT NULL,
  phone VARCHAR(20) UNIQUE NULL,
  email VARCHAR(150),
  role VARCHAR(50) DEFAULT 'beneficiary',
  volunteer_type VARCHAR(50),
  address TEXT,
  photo_url TEXT,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS hospitals (
  id VARCHAR(100) PRIMARY KEY,
  name VARCHAR(200) NOT NULL,
  area VARCHAR(100),
  phone VARCHAR(30),
  address TEXT,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sos_cases (
  id VARCHAR(100) PRIMARY KEY,
  case_number VARCHAR(50) NOT NULL,
  beneficiary_id VARCHAR(100) NOT NULL,
  assigned_volunteer_id VARCHAR(100),
  hospital_id VARCHAR(100),
  status VARCHAR(50) DEFAULT 'triggered',
  latitude DOUBLE,
  longitude DOUBLE,
  notes TEXT,
  triggered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS case_updates (
  id INT AUTO_INCREMENT PRIMARY KEY,
  case_id VARCHAR(100) NOT NULL,
  status VARCHAR(50) NOT NULL,
  note TEXT,
  updated_by VARCHAR(100),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (case_id) REFERENCES sos_cases(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS emergency_contacts (
  id VARCHAR(100) PRIMARY KEY,
  beneficiary_id VARCHAR(100) NOT NULL,
  name VARCHAR(150) NOT NULL,
  phone VARCHAR(20) NOT NULL,
  relationship VARCHAR(100),
  priority INT DEFAULT 1,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS payments (
  id VARCHAR(100) PRIMARY KEY,
  beneficiary_id VARCHAR(100),
  case_id VARCHAR(100),
  amount DECIMAL(10, 2) NOT NULL,
  method VARCHAR(50) NOT NULL,
  razorpay_payment_id VARCHAR(100),
  note TEXT,
  status VARCHAR(50) DEFAULT 'success',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Insert Default Coimbatore Partner Hospitals
INSERT IGNORE INTO hospitals (id, name, area, phone, address, is_active) VALUES
('hosp_psg', 'PSG Hospitals', 'Peelamedu, Coimbatore', '+91 422 257 0170', 'Avinashi Road, Peelamedu, Coimbatore - 641004', 1),
('hosp_kmch', 'Kovai Medical Center and Hospital (KMCH)', 'Avinashi Road, Coimbatore', '+91 422 432 3800', '99 Avinashi Road, Coimbatore - 641014', 1),
('hosp_gknm', 'GKNM Hospital', 'Pappanaickenpalayam, Coimbatore', '+91 422 224 5000', 'PN Palayam, Coimbatore - 641037', 1),
('hosp_srirama', 'Sri Ramakrishna Hospital', 'Siddhapudur, Coimbatore', '+91 422 450 0000', '395 Sarojini Naidu Road, Siddhapudur, Coimbatore - 641044', 1),
('hosp_ganga', 'Ganga Hospital', 'Mettupalayam Road, Coimbatore', '+91 422 248 5000', '313 Mettupalayam Road, Coimbatore - 641043', 1);

-- Insert Authorized Demo Accounts
INSERT IGNORE INTO profiles (id, full_name, phone, role, volunteer_type) VALUES
('super_admin_1', 'Super Admin', '9111111111', 'admin', NULL),
('coordinator_1', 'Coordinator', '9222222222', 'secretary', NULL),
('field_exec_1', 'Field Executive', '9500011111', 'volunteer', 'salaried'),
('volunteer_1', 'Volunteer', '9500022222', 'volunteer', 'part_time'),
('beneficiary_1', 'Beneficiary User', '8870004020', 'beneficiary', NULL),
('nominee_1', 'Nominee User', '9000000008', 'nominee', NULL);

CREATE TABLE IF NOT EXISTS field_beneficiary_registrations (
    id VARCHAR(100) PRIMARY KEY,
    created_by VARCHAR(100) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    mobile_updated_by VARCHAR(100) NULL,
    mobile_updated_at TIMESTAMP NULL
);
