CREATE TABLE IF NOT EXISTS donation_orders (
    id VARCHAR(64) PRIMARY KEY,
    access_token CHAR(64) NOT NULL,
    gateway_order_id VARCHAR(100) UNIQUE,
    amount_paise BIGINT NOT NULL,
    donor_name VARCHAR(150) NOT NULL,
    donor_phone VARCHAR(20) NOT NULL,
    donor_email VARCHAR(254) NOT NULL,
    donor_address VARCHAR(500) NOT NULL,
    donor_pan VARCHAR(10) NULL,
    purpose VARCHAR(500) NOT NULL,
    beneficiary_id VARCHAR(100) NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',
    created_at DATETIME NOT NULL,
    verified_at DATETIME NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS donation_receipts (
    sequence BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    payment_id VARCHAR(64) NOT NULL UNIQUE,
    gateway_payment_id VARCHAR(100) NOT NULL UNIQUE,
    receipt_number VARCHAR(50) NULL UNIQUE,
    issued_at DATETIME NOT NULL,
    payment_method VARCHAR(50) NOT NULL,
    pdf LONGBLOB NULL,
    CONSTRAINT receipt_donation_order FOREIGN KEY (payment_id) REFERENCES donation_orders(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS receipt_deliveries (
    receipt_sequence BIGINT UNSIGNED NOT NULL,
    channel VARCHAR(12) NOT NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',
    attempts INT NOT NULL DEFAULT 0,
    next_attempt_at DATETIME NULL,
    provider_id VARCHAR(255) NULL,
    last_error VARCHAR(500) NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (receipt_sequence, channel),
    CONSTRAINT delivery_receipt FOREIGN KEY (receipt_sequence) REFERENCES donation_receipts(sequence)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
