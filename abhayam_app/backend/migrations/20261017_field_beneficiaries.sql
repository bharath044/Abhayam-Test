-- Run before deploying field_beneficiaries.php and api_v2.php. Back up first.
-- MySQL UNIQUE permits multiple NULL values; never use blank or dummy phone numbers.
ALTER TABLE profiles MODIFY phone VARCHAR(20) NULL;
CREATE TABLE IF NOT EXISTS field_beneficiary_registrations (
    id VARCHAR(100) PRIMARY KEY,
    created_by VARCHAR(100) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    mobile_updated_by VARCHAR(100) NULL,
    mobile_updated_at TIMESTAMP NULL
);
