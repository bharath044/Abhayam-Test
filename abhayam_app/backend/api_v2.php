<?php
// FORCE_RELOAD_BUILD_9999
if (function_exists('opcache_reset')) { @opcache_reset(); }
// ABHAYAM · Native Hostinger PHP + MySQL REST API Backend (Version 2)
ini_set('display_errors', 0);
error_reporting(0);
date_default_timezone_set('Asia/Kolkata');
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With, Cache-Control, Pragma");
header("Content-Type: application/json; charset=UTF-8");
header("Cache-Control: no-cache, no-store, must-revalidate");
header("Pragma: no-cache");
header("Expires: 0");
header("X-Executed-File: " . __FILE__);

if (isset($_GET['action']) && $_GET['action'] === 'deploy_web_build' && $_SERVER['REQUEST_METHOD'] === 'POST') {
    http_response_code(410);
    echo json_encode(['success' => false, 'error' => 'Use the authenticated server deployment process.']);
    exit;
}
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}

$db_host = "localhost";
$isTest = (isset($_SERVER['HTTP_HOST']) && strpos($_SERVER['HTTP_HOST'], 'test.abhayam.in') !== false)
       || (isset($_SERVER['SERVER_NAME']) && strpos($_SERVER['SERVER_NAME'], 'test.abhayam.in') !== false)
       || (isset($_SERVER['DOCUMENT_ROOT']) && strpos($_SERVER['DOCUMENT_ROOT'], 'test.abhayam.in') !== false);

if ($isTest) {
    $db_name = "u846163676_Abhayam11";
    $db_user = "u846163676_abhayam_123";
    $db_pass = "Bharath@7777";
} else {
    $db_name = "u846163676_Abhayam";
    $db_user = "u846163676_App";
    $db_pass = "Abhayam@777";
}

try {
    $pdo = new PDO("mysql:host=localhost;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
        PDO::MYSQL_ATTR_INIT_COMMAND => "SET NAMES utf8mb4"
    ]);
} catch (PDOException $e) {
    try {
        $pdo = new PDO("mysql:host=127.0.0.1;dbname=$db_name;charset=utf8mb4", $db_user, $db_pass, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::MYSQL_ATTR_INIT_COMMAND => "SET NAMES utf8mb4"
        ]);
    } catch (PDOException $e2) {
        echo json_encode(["error" => "Database connection failed: " . $e2->getMessage()]);
        exit();
    }
}

$pdo->exec("SET time_zone = '+00:00'");
try { $pdo->exec("SET SESSION sql_mode=(SELECT REPLACE(@@sql_mode,'ONLY_FULL_GROUP_BY',''))"); } catch (Exception $e) {}

    // Immediate Data Wipe Handler
    if (isset($_GET['wipe_now']) || isset($_GET['wipe_all'])) {
        $pdo->exec("SET FOREIGN_KEY_CHECKS = 0");
        
        $tablesToTruncate = ['case_updates', 'sos_cases', 'emergency_contacts', 'beneficiaries', 'payments', 'notifications', 'user_sessions', 'case_ratings'];
        foreach ($tablesToTruncate as $tbl) {
            try { $pdo->exec("TRUNCATE TABLE `$tbl`"); } catch (Exception $e) {}
        }
        
        $pdo->exec("DELETE FROM profiles WHERE role != 'admin' AND phone NOT IN ('9999999999', '9111111111')");
        
        $pdo->exec("INSERT INTO profiles (id, full_name, phone, email, role, password) VALUES ('admin_9999999999', 'ABHAYAM Admin', '9999999999', 'admin@abhayam.in', 'admin', '999999') ON DUPLICATE KEY UPDATE role = 'admin', full_name = 'ABHAYAM Admin', password = '999999'");
        $pdo->exec("UPDATE profiles SET full_name = 'ABHAYAM Admin' WHERE phone = '9999999999'");
        
        try { $pdo->exec("DELETE FROM volunteers WHERE role != 'admin'"); } catch (Exception $e) {}
        
        $pdo->exec("SET FOREIGN_KEY_CHECKS = 1");

        $remainingProfiles = $pdo->query("SELECT id, full_name, phone, role FROM profiles")->fetchAll(PDO::FETCH_ASSOC);

        echo json_encode([
            "success" => true,
            "message" => "All non-admin data wiped clean from app.abhayam.in! Admin profiles preserved.",
            "remaining_profiles" => $remainingProfiles
        ]);
        exit();
    }
    
    // Direct Data Wipe Handler
    if (isset($_GET['wipe_all']) || (isset($_GET['action']) && strpos($_GET['action'], 'wipe') !== false)) {
        $pdo->exec("TRUNCATE TABLE case_updates");
        $pdo->exec("TRUNCATE TABLE sos_cases");
        $pdo->exec("TRUNCATE TABLE emergency_contacts");
        $pdo->exec("TRUNCATE TABLE beneficiaries");
        $pdo->exec("TRUNCATE TABLE payments");
        $pdo->exec("TRUNCATE TABLE notifications");
        $pdo->exec("TRUNCATE TABLE user_sessions");
        $pdo->exec("TRUNCATE TABLE case_ratings");
        
        $pdo->exec("DELETE FROM profiles WHERE role != 'admin' AND phone NOT IN ('9999999999', '9111111111')");
        
        $pdo->exec("INSERT INTO profiles (id, full_name, phone, email, role, password) VALUES ('admin_9999999999', 'ABHAYAM Admin', '9999999999', 'admin@abhayam.in', 'admin', '999999') ON DUPLICATE KEY UPDATE role = 'admin', password = '999999'");
        
        $pdo->exec("DELETE FROM volunteers WHERE role != 'admin'");

        echo json_encode([
            "success" => true,
            "message" => "All non-admin data wiped successfully from app.abhayam.in! Admin profiles preserved."
        ]);
        exit();
    }
    
    // Auto-migrate tables only once or when ?migrate=1 is passed
    $schemaLock = sys_get_temp_dir() . '/abhayam_schema_migrated_v7.lock';
    if (!file_exists($schemaLock) || isset($_GET['migrate'])) {
        $pdo->exec("CREATE TABLE IF NOT EXISTS profiles (
          id VARCHAR(100) PRIMARY KEY,
          full_name VARCHAR(150) NOT NULL,
          phone VARCHAR(20) UNIQUE NULL,
          email VARCHAR(150),
          role VARCHAR(50) DEFAULT 'beneficiary',
          volunteer_type VARCHAR(50),
          address TEXT,
          photo_url LONGTEXT,
          password VARCHAR(255) DEFAULT '123456',
          is_active BOOLEAN DEFAULT TRUE,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        // Force alter photo_url to LONGTEXT if table already exists
        try {
            $pdo->exec("ALTER TABLE profiles MODIFY COLUMN photo_url LONGTEXT");
        } catch (Exception $e) {}

        // Force add password column if profiles table existed previously without it
        try {
            $pdo->exec("ALTER TABLE profiles ADD COLUMN password VARCHAR(255) DEFAULT '123456'");
        } catch (Exception $e) {}

        // Single active device session tracking
        try {
            $pdo->exec("ALTER TABLE profiles ADD COLUMN last_session_id VARCHAR(255) NULL");
        } catch (Exception $e) {}

        // Hard cleanup of test profiles and orphaned volunteer/staff nominee rows
        try {
            $pdo->exec("DELETE FROM profiles WHERE full_name LIKE '%DELETED%' OR full_name LIKE '%Test%' OR id LIKE 'test_%' OR phone LIKE '98765432%'");
            $pdo->exec("DELETE FROM volunteers WHERE id LIKE 'test_%' OR phone LIKE '98765432%' OR id NOT IN (SELECT id FROM profiles)");
            $pdo->exec("DELETE FROM beneficiaries WHERE id LIKE 'test_%' OR id NOT IN (SELECT id FROM profiles)");
            $pdo->exec("DELETE FROM emergency_contacts WHERE beneficiary_id IN (SELECT id FROM profiles WHERE role IN ('field_executive', 'volunteer', 'field_exec', 'coordinator', 'secretary', 'admin')) OR beneficiary_id IN (SELECT phone FROM profiles WHERE role IN ('field_executive', 'volunteer', 'field_exec', 'coordinator', 'secretary', 'admin')) OR beneficiary_id = '9003390440'");
            $pdo->exec("UPDATE profiles SET nominee_name = NULL, nominee_phone = NULL, nominee_relation = NULL WHERE role IN ('field_executive', 'volunteer', 'field_exec', 'coordinator', 'secretary', 'admin') OR phone = '9003390440'");
        } catch (Exception $e) {}

        // Password reset columns
        try {
            $pdo->exec("ALTER TABLE profiles ADD COLUMN password_reset_otp VARCHAR(20)");
            $pdo->exec("ALTER TABLE profiles ADD COLUMN password_reset_expires TIMESTAMP NULL");
        } catch (Exception $e) {}

        // Nominee embedded columns in profiles
        try { $pdo->exec("ALTER TABLE profiles ADD COLUMN nominee_name VARCHAR(150)"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE profiles ADD COLUMN nominee_phone VARCHAR(20)"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE profiles ADD COLUMN nominee_relation VARCHAR(100)"); } catch (Exception $e) {}

        // High-performance database indexing
        $indices = [
            "CREATE INDEX idx_profiles_role ON profiles(role)",
            "CREATE INDEX idx_profiles_phone ON profiles(phone)",
            "CREATE INDEX idx_profiles_email ON profiles(email)",
            "CREATE INDEX idx_sos_cases_status ON sos_cases(status)",
            "CREATE INDEX idx_sos_cases_ben ON sos_cases(beneficiary_id)",
            "CREATE INDEX idx_sos_cases_vol ON sos_cases(assigned_volunteer_id)",
            "CREATE INDEX idx_sos_cases_trig ON sos_cases(triggered_at)",
            "CREATE INDEX idx_hospitals_act ON hospitals(is_active)",
        ];
        foreach ($indices as $idxSql) {
            try { $pdo->exec($idxSql); } catch (Exception $e) {}
        }

        $pdo->exec("CREATE TABLE IF NOT EXISTS hospitals (
          id VARCHAR(100) PRIMARY KEY,
          name VARCHAR(200) NOT NULL,
          area VARCHAR(100),
          phone VARCHAR(30),
          address TEXT,
          is_active BOOLEAN DEFAULT TRUE,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS sos_cases (
          id VARCHAR(100) PRIMARY KEY,
          case_number VARCHAR(50) NOT NULL,
          beneficiary_id VARCHAR(100) NOT NULL,
          assigned_volunteer_id VARCHAR(100),
          appointment_at VARCHAR(40) NULL,
          hospital_id VARCHAR(100),
          status VARCHAR(50) DEFAULT 'triggered',
          latitude DOUBLE,
          longitude DOUBLE,
          notes TEXT,
          triggered_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (beneficiary_id) REFERENCES profiles(id) ON DELETE CASCADE
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS case_updates (
          id INT AUTO_INCREMENT PRIMARY KEY,
          case_id VARCHAR(100) NOT NULL,
          status VARCHAR(50) NOT NULL,
          note TEXT,
          updated_by VARCHAR(100),
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY (case_id) REFERENCES sos_cases(id) ON DELETE CASCADE
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS emergency_contacts (
          id VARCHAR(100) PRIMARY KEY,
          beneficiary_id VARCHAR(100) NOT NULL,
          name VARCHAR(150) NOT NULL,
          phone VARCHAR(20) NOT NULL,
          relationship VARCHAR(100),
          priority INT DEFAULT 1,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS payments (
          id VARCHAR(100) PRIMARY KEY,
          beneficiary_id VARCHAR(100),
          case_id VARCHAR(100),
          amount DECIMAL(10, 2) NOT NULL,
          method VARCHAR(50) NOT NULL,
          razorpay_payment_id VARCHAR(100),
          note TEXT,
          status VARCHAR(50) DEFAULT 'success',
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS beneficiaries (
          id VARCHAR(100) PRIMARY KEY,
          beneficiary_code VARCHAR(100),
          age INT,
          sex VARCHAR(20),
          blood_group VARCHAR(20),
          family_doctor_name VARCHAR(150),
          family_doctor_phone VARCHAR(30),
          regular_hospital VARCHAR(200),
          preferred_hospital_id VARCHAR(100),
          existing_diseases JSON,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS volunteers (
          id VARCHAR(100) PRIMARY KEY,
          volunteer_type VARCHAR(50) DEFAULT 'part_time',
          hospital_id VARCHAR(100),
          is_available BOOLEAN DEFAULT TRUE,
          time_availability TEXT,
          preferred_area VARCHAR(150),
          govt_id_number VARCHAR(100),
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");
        try { $pdo->exec("ALTER TABLE volunteers MODIFY hospital_id TEXT"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE volunteers ADD COLUMN hospital_name TEXT"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE profiles MODIFY hospital_id TEXT"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE profiles MODIFY hospital_name TEXT"); } catch (Exception $e) {}

        $pdo->exec("CREATE TABLE IF NOT EXISTS nominee_links (
          id VARCHAR(100) PRIMARY KEY,
          nominee_id VARCHAR(100) NOT NULL,
          beneficiary_id VARCHAR(100) NOT NULL,
          relationship VARCHAR(100),
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS notifications (
          id VARCHAR(100) PRIMARY KEY,
          user_id VARCHAR(100) NOT NULL,
          title VARCHAR(200) NOT NULL,
          body TEXT,
          type VARCHAR(50) NULL,
          case_id VARCHAR(100),
          is_read BOOLEAN DEFAULT FALSE,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $pdo->exec("CREATE TABLE IF NOT EXISTS case_ratings (
          case_id VARCHAR(100) PRIMARY KEY,
          volunteer_id VARCHAR(100) NOT NULL,
          rating DECIMAL(3, 2) NOT NULL,
          feedback TEXT,
          beneficiary_id VARCHAR(100),
          beneficiary_name VARCHAR(150),
          volunteer_name VARCHAR(150),
          hospital VARCHAR(150),
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");
        try { $pdo->exec("ALTER TABLE case_ratings ADD COLUMN beneficiary_id VARCHAR(100)"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE case_ratings ADD COLUMN beneficiary_name VARCHAR(150)"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE case_ratings ADD COLUMN volunteer_name VARCHAR(150)"); } catch (Exception $e) {}
        try { $pdo->exec("ALTER TABLE case_ratings ADD COLUMN hospital VARCHAR(150)"); } catch (Exception $e) {}

        // Clean up duplicate emergency contacts and add unique constraint to prevent duplicates
        try {
            $pdo->exec("DELETE c1 FROM emergency_contacts c1
                        INNER JOIN emergency_contacts c2 
                        WHERE c1.id > c2.id AND c1.beneficiary_id = c2.beneficiary_id AND c1.priority = c2.priority");
            $pdo->exec("ALTER TABLE emergency_contacts ADD UNIQUE KEY uq_ben_priority (beneficiary_id, priority)");
        } catch (Exception $e) {}

        // Insert Default Coimbatore Partner Hospitals
        $pdo->exec("INSERT IGNORE INTO hospitals (id, name, area, phone, address, is_active) VALUES
        ('hosp_psg', 'PSG Hospitals', 'Peelamedu, Coimbatore', '+91 422 257 0170', 'Avinashi Road, Peelamedu, Coimbatore - 641004', 1),
        ('hosp_kmch', 'Kovai Medical Center and Hospital (KMCH)', 'Avinashi Road, Coimbatore', '+91 422 432 3800', '99 Avinashi Road, Coimbatore - 641014', 1),
        ('hosp_gknm', 'GKNM Hospital', 'Pappanaickenpalayam, Coimbatore', '+91 422 224 5000', 'PN Palayam, Coimbatore - 641037', 1),
        ('hosp_srirama', 'Sri Ramakrishna Hospital', 'Siddhapudur, Coimbatore', '+91 422 450 0000', '395 Sarojini Naidu Road, Siddhapudur, Coimbatore - 641044', 1),
        ('hosp_ganga', 'Ganga Hospital', 'Mettupalayam Road, Coimbatore', '+91 422 248 5000', '313 Mettupalayam Road, Coimbatore - 641043', 1)");

        // Insert Super Admin account if not exists
        $pdo->exec("INSERT IGNORE INTO profiles (id, full_name, phone, role, volunteer_type, password) VALUES
        ('super_admin_1', 'Super Admin', '9111111111', 'admin', NULL, 'admin123')");

        // Ensure tele_consultations table and schema exist
        try {
            $pdo->exec("CREATE TABLE IF NOT EXISTS tele_consultations (
                id VARCHAR(100) PRIMARY KEY,
                appointment_number VARCHAR(50) NOT NULL,
                beneficiary_id VARCHAR(100) NOT NULL,
                beneficiary_name VARCHAR(255) NOT NULL,
                beneficiary_phone VARCHAR(50) NOT NULL,
                beneficiary_email VARCHAR(255),
                doctor_id VARCHAR(100) NOT NULL,
                doctor_name VARCHAR(255) NOT NULL,
                doctor_phone VARCHAR(50) NOT NULL,
                doctor_email VARCHAR(255),
                hospital_name VARCHAR(255),
                appointment_date DATE NOT NULL,
                slot_time VARCHAR(50) NOT NULL,
                duration_minutes INT DEFAULT 30,
                meet_link VARCHAR(255) NOT NULL,
                reason TEXT,
                prescription TEXT,
                doctor_notes TEXT,
                status VARCHAR(50) DEFAULT 'scheduled',
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                INDEX idx_tc_date_doc (appointment_date, doctor_id),
                INDEX idx_tc_ben (beneficiary_id),
                INDEX idx_tc_doc (doctor_id),
                INDEX idx_tc_status (status)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

            // Column additions for doctor profile & teleconsultation
            try { $pdo->exec("ALTER TABLE profiles ADD COLUMN specialty VARCHAR(150)"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE profiles ADD COLUMN qualification VARCHAR(100)"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE profiles ADD COLUMN hospital_name VARCHAR(150)"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations ADD COLUMN preferred_slot VARCHAR(100)"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations ADD COLUMN cancellation_reason TEXT"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY doctor_id VARCHAR(100) NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY doctor_name VARCHAR(255) NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY doctor_phone VARCHAR(50) NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY appointment_date DATE NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY slot_time VARCHAR(50) NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE tele_consultations MODIFY meet_link VARCHAR(255) NULL"); } catch (Exception $e) {}
            try { $pdo->exec("ALTER TABLE case_ratings MODIFY volunteer_id VARCHAR(100) NULL DEFAULT ''"); } catch (Exception $e) {}
        } catch (Exception $e) {}

        @file_put_contents($schemaLock, date('Y-m-d H:i:s'));
    }
    


// ─────────────────────── SMTP MAIL SERVICE ───────────────────────
require_once __DIR__ . '/mail.php';

// ─────────────────────── INSTANT CLIENT RESPONSE HELPER ───────────────────────
// Send immediate response to frontend so UI never waits for external SMTP/WhatsApp delays
function sendImmediateResponseAndContinue($responseJson) {
    ignore_user_abort(true);
    @set_time_limit(120);
    if (!headers_sent()) {
        if (function_exists('apache_setenv')) {
            @apache_setenv('no-gzip', '1');
        }
        @ini_set('zlib.output_compression', '0');
        while (ob_get_level() > 0) {
            @ob_end_clean();
        }
        header('Content-Type: application/json; charset=UTF-8');
        header('Connection: close');
        header('Content-Length: ' . strlen($responseJson));
        echo $responseJson;
        flush();
        if (function_exists('litespeed_finish_request')) {
            litespeed_finish_request();
            return;
        }
        if (function_exists('fastcgi_finish_request')) {
            fastcgi_finish_request();
            return;
        }
    }
}

// ─────────────────────── ANT CRM WHATSAPP SERVICE ───────────────────────
if (!getenv('ANT_WHATSAPP_TEMPLATES_FILE')) {
    putenv('ANT_WHATSAPP_TEMPLATES_FILE=' . __DIR__ . '/whatsapp/verified-templates.json');
}
require_once __DIR__ . '/whatsapp/Templates.php';
require_once __DIR__ . '/whatsapp/Events.php';

function antCrmApiRequest($endpoint, $payload, $pk, $sk, $multipart = false) {
    global $isTest;
    if (!empty($isTest)) {
        return ['success' => true, 'test_mode' => true, 'note' => 'Suppressed Ant CRM API request on test environment'];
    }
    $url = 'https://api.antcrm.co/api/v1/' . ltrim($endpoint, '/');
    $auth = base64_encode($pk . ':' . $sk);
    $headers = [
        'Authorization: Basic ' . $auth,
        'Accept: application/json'
    ];
    if (!$multipart) $headers[] = 'Content-Type: application/json';
    $jsonPayload = json_encode($payload);

    if (function_exists('curl_init')) {
        $ch = curl_init($url);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_POST, true);
        curl_setopt($ch, CURLOPT_POSTFIELDS, $multipart ? $payload : $jsonPayload);
        curl_setopt($ch, CURLOPT_HTTPHEADER, $headers);
        curl_setopt($ch, CURLOPT_TIMEOUT, 15);
        curl_setopt($ch, CURLOPT_CONNECTTIMEOUT, 5);
        curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, true);
        curl_setopt($ch, CURLOPT_SSL_VERIFYHOST, 2);
        $response = curl_exec($ch);
        $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        curl_close($ch);
        if ($err) {
            return ['success' => false, 'error' => $err];
        }
        $data = json_decode($response, true);
        return ['success' => ($httpCode >= 200 && $httpCode < 300), 'code' => $httpCode, 'data' => $data, 'raw' => $response];
    } else {
        if ($multipart) return ['success' => false, 'error' => 'PHP cURL is required for template messages'];
        $opts = [
            'http' => [
                'method'  => 'POST',
                'header'  => implode("\r\n", $headers),
                'content' => $jsonPayload,
                'timeout' => 15,
                'ignore_errors' => true
            ],
            'ssl' => [
                'verify_peer' => true,
                'verify_peer_name' => true
            ]
        ];
        $context  = stream_context_create($opts);
        $response = @file_get_contents($url, false, $context);
        $data = json_decode($response ?: '', true);
        $httpCode = 0;
        foreach ($http_response_header ?? [] as $header) {
            if (preg_match('/^HTTP\/\S+\s+(\d{3})/', $header, $match)) $httpCode = (int)$match[1];
        }
        return ['success' => $httpCode >= 200 && $httpCode < 300, 'code' => $httpCode, 'data' => $data, 'raw' => $response];
    }
}

function notifyAllCoordinators($pdo, string $title, string $body, array $extraData = []): void {
    if (!$pdo) return;
    try {
        $stmt = $pdo->query("SELECT phone, full_name FROM profiles WHERE LOWER(role) IN ('coordinator', 'secretary', 'admin', 'superadmin', 'super_admin') AND is_active = 1");
        $coords = $stmt->fetchAll(PDO::FETCH_ASSOC);
        $seen = [];
        foreach ($coords as $c) {
            $phone = preg_replace('/\D/', '', $c['phone'] ?? '');
            if (empty($phone) || isset($seen[$phone])) continue;
            $seen[$phone] = true;
            sendAbhayamFCMNotification($pdo, $c['phone'], $title, $body, $extraData);
        }
    } catch (Throwable $e) {
        error_log('Failed to notify coordinators: ' . $e->getMessage());
    }
}

function notifyCoordinatorCaseUpdate($pdo, $caseId, string $newStatus, $updatedBy = null, string $note = ''): void {
    if (!$pdo || empty($caseId)) return;
    try {
        $stmt = $pdo->prepare("
            SELECT sc.id, sc.case_number, sc.status, sc.beneficiary_id, sc.assigned_volunteer_id,
                   bp.full_name AS beneficiary_name, bp.phone AS beneficiary_phone,
                   sp.full_name AS staff_name, sp.phone AS staff_phone
            FROM sos_cases sc
            LEFT JOIN profiles bp ON (sc.beneficiary_id = bp.id OR sc.beneficiary_id = bp.phone)
            LEFT JOIN profiles sp ON (sc.assigned_volunteer_id = sp.id OR sc.assigned_volunteer_id = sp.phone)
            WHERE sc.id = ? OR sc.case_number = ?
            LIMIT 1
        ");
        $stmt->execute([$caseId, $caseId]);
        $c = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$c) return;

        $rawNum = $c['case_number'] ?: ('REQ-' . substr($c['id'], 0, 6));
        $cNum = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $rawNum);
        $bName = !empty($c['beneficiary_name']) ? $c['beneficiary_name'] : 'Beneficiary';

        $sName = !empty($c['staff_name']) ? $c['staff_name'] : 'Field Executive';
        if (!empty($updatedBy)) {
            $uStmt = $pdo->prepare("SELECT full_name FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
            $uStmt->execute([$updatedBy, $updatedBy]);
            $uRow = $uStmt->fetch(PDO::FETCH_ASSOC);
            if ($uRow && !empty($uRow['full_name'])) {
                $sName = $uRow['full_name'];
            }
        }

        $cleanStatus = strtolower(trim($newStatus));
        if (in_array($cleanStatus, ['closed', 'discharged', 'resolved', 'completed'])) {
            $title = "✅ Request Closed (#$cNum)";
            $body = "Service request #$cNum for $bName completed and closed by Staff $sName.";
            $type = 'case_closed';
        } else {
            $title = "🔄 Request Updated (#$cNum)";
            $body = "Staff $sName updated request #$cNum for $bName to '$cleanStatus'.";
            $type = 'case_updated';
        }

        // Notify all Coordinators, Field Executives, Volunteers, Admins
        notifyAllCoordinators($pdo, $title, $body, [
            'type' => $type,
            'case_id' => $cNum,
            'status' => $cleanStatus,
            'beneficiary_name' => $bName,
            'staff_name' => $sName
        ]);

        // Also notify specifically assigned Field Executive / Volunteer if set
        if (!in_array($cleanStatus, ['assigned', 'volunteer_assigned'], true) &&
            (!empty($c['staff_phone']) || !empty($c['assigned_volunteer_id']))) {
            $assignedTarget = $c['staff_phone'] ?: $c['assigned_volunteer_id'];
            sendAbhayamFCMNotification($pdo, $assignedTarget, $title, $body, [
                'type' => $type,
                'case_id' => $cNum,
                'status' => $cleanStatus,
                'beneficiary_name' => $bName
            ]);
        }
    } catch (Throwable $e) {
        error_log("Failed notifyCoordinatorCaseUpdate: " . $e->getMessage());
    }
}

function sendAbhayamWhatsApp($phone, $name, $messageText, $notification = []) {
    global $isTest;
    if (!empty($isTest)) {
        return ['success' => true, 'test_mode' => true, 'note' => 'Suppressed outgoing WhatsApp on test environment to: ' . $phone];
    }
    $pushResult = sendAbhayamEventPush($phone, $name, $messageText, $notification);
    $result = sendAbhayamWhatsAppOnly($phone, $name, $messageText, $notification);
    $result['push'] = $pushResult;
    return $result;
}

function sendAbhayamEventPush($phone, $name, $messageText, $notification = []) {
    $resolved = resolveNotificationTitleAndBody($notification, $messageText);
    $title = $resolved['title'];
    $body = $resolved['body'];
    $pushData = $notification['data'] ?? [];
    $pushData['event'] = $notification['event'] ?? '';
    if (!empty($notification['values']['case_number'])) $pushData['case_id'] = $notification['values']['case_number'];
    if (!empty($notification['values']['appointment_number'])) $pushData['appointment_id'] = $notification['values']['appointment_number'];
    $pushResult = isset($GLOBALS['pdo'])
        ? sendAbhayamFCMNotification($GLOBALS['pdo'], $phone, $title, $body, $pushData)
        : ['success' => false, 'status' => 'not_configured'];
    return $pushResult;
}

function sendAbhayamWhatsAppOnly($phone, $name, $messageText, $notification = []) {
    $pk = 'pk_0PnKyGrAZ-D8VgnULKNP-11tsKshhbyyN4Z9mMRrj5o';
    $sk = 'sk__CyZi2qsNLFWXvpPoKR61ZwytXZ7FqjxQlKU2ztAGlV_vOuKEEySYo16Kzg0qwZm';

    if (empty($phone)) {
        return ['success' => false, 'error' => 'Recipient phone is empty'];
    }

    $cleanPhone = preg_replace('/\D/', '', $phone);
    if (strlen($cleanPhone) === 11 && substr($cleanPhone, 0, 1) === '0') {
        $cleanPhone = '91' . substr($cleanPhone, 1);
    } elseif (strlen($cleanPhone) === 10) {
        $cleanPhone = '91' . $cleanPhone;
    }

    if (abhayamWaPhone($phone) === '') {
        return ['success' => false, 'error' => 'Invalid phone number format: ' . $phone];
    }

    $cleanName = !empty($name) ? trim($name) : 'Valued Member';

    // Event and values come from the action that generated the notification.
    // Never infer a template from arbitrary words in a free-form message.
    $event = is_array($notification) ? ($notification['event'] ?? '') : '';
    try {
        $values = is_array($notification['values'] ?? null) ? $notification['values'] : [];
        if (isset($GLOBALS['pdo'])) {
            [$event, $values] = abhayamWaCaseNotification($GLOBALS['pdo'], $event, $values);
        }
        if (!isset($GLOBALS['pdo']) || !abhayamWaRecipientAllowed($GLOBALS['pdo'], $event, $cleanPhone, $values)) {
            return ['success' => false, 'status' => 'blocked', 'delivered' => false,
                'error' => 'recipient_not_related_to_event', 'event' => $event];
        }
        $recipient = abhayamWaProfile($GLOBALS['pdo'], $cleanPhone);
        if (!empty($recipient['full_name'])) $cleanName = trim($recipient['full_name']);
        $values['recipient_name'] = $cleanName;
        $values['recipient_phone'] = strlen($cleanPhone) >= 10 ? substr($cleanPhone, -10) : $cleanPhone;
        // Missing case IDs, dates and staff details must not become fictional data.
        $msgPayload = abhayamTemplatePayload($event, $values, abhayamWhatsAppCatalog());
    } catch (Throwable $e) {
        error_log('ANT WhatsApp configuration failed; event=' . preg_replace('/[^a-z_]/', '', $event)
            . '; reason=' . preg_replace('/[^a-z_]/', '', $e->getMessage()));
        return ['success' => false, 'status' => 'not_configured', 'delivered' => false,
            'error' => 'Approved WhatsApp template and variable bindings are required', 'event' => $event];
    }

    // Step 1: Create or resolve Lead / Client in ANT CRM
    $clientId = null;
    $clean10 = strlen($cleanPhone) >= 10 ? substr($cleanPhone, -10) : $cleanPhone;
    $searchUrl = 'https://api.antcrm.co/api/v1/leads/?search=' . rawurlencode($clean10);
    $auth = base64_encode($pk . ':' . $sk);

    $findClientInResults = fn($data) => abhayamWaFindClient(is_array($data) ? $data : [], $cleanPhone);

    $ch = curl_init($searchUrl);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_CONNECTTIMEOUT, 10);
    curl_setopt($ch, CURLOPT_TIMEOUT, 25);
    curl_setopt($ch, CURLOPT_HTTPHEADER, ['Authorization: Basic ' . $auth, 'Accept: application/json']);
    $listRaw = curl_exec($ch);
    curl_close($ch);
    $listData = json_decode($listRaw, true);
    
    $clientId = $findClientInResults($listData);

    if (empty($clientId)) {
        $leadRes = antCrmApiRequest('leads/', [
            'status' => '42f1d063-e5d7-4b43-8a1c-fa12af981adb',
            'client' => [
                'mobile' => $cleanPhone,
                'first_name' => $cleanName
            ]
        ], $pk, $sk);

        $clientId = $leadRes['data']['data']['client']['id'] ?? ($leadRes['data']['client']['id'] ?? null);

        if (empty($clientId)) {
            $ch2 = curl_init($searchUrl);
            curl_setopt($ch2, CURLOPT_RETURNTRANSFER, true);
            curl_setopt($ch2, CURLOPT_CONNECTTIMEOUT, 10);
            curl_setopt($ch2, CURLOPT_TIMEOUT, 25);
            curl_setopt($ch2, CURLOPT_HTTPHEADER, ['Authorization: Basic ' . $auth, 'Accept: application/json']);
            $listRaw2 = curl_exec($ch2);
            curl_close($ch2);
            $listData2 = json_decode($listRaw2, true);
            $clientId = $findClientInResults($listData2);
        }
    }

    if (empty($clientId)) {
        error_log('ANT CRM lead resolution failed for target phone: ' . $cleanPhone);
        return ['success' => false, 'status' => 'failed', 'delivered' => false,
            'error' => 'Failed to resolve client lead in ANT CRM for recipient ' . $cleanPhone];
    }

    $msgRes = antCrmApiRequest('whatsapp/messages/?client=' . rawurlencode((string)$clientId), $msgPayload, $pk, $sk, true);
    $result = abhayamWhatsAppResult($msgRes);
    $result['event'] = $event;
    if (!$result['success']) {
        error_log('ANT WhatsApp send failed; event=' . preg_replace('/[^a-z_]/', '', $event)
            . '; HTTP ' . ($msgRes['code'] ?? 0) . '; reason=' . $result['error']);
    }
    return $result;
}

// ─────────────────────── FIREBASE FCM PUSH NOTIFICATION SERVICE ───────────────────────
if (file_exists(__DIR__ . '/push/bootstrap.php')) {
    require_once __DIR__ . '/push/bootstrap.php';
}

function normalizePhotoUrl($url) {
    if (empty($url) || !is_string($url)) return null;
    $url = trim($url);
    if (empty($url) || $url === 'null') return null;
    if (strpos($url, '/uploads/') !== false) {
        $host = !empty($_SERVER['HTTP_HOST']) ? $_SERVER['HTTP_HOST'] : (!empty($_SERVER['SERVER_NAME']) ? $_SERVER['SERVER_NAME'] : 'test.abhayam.in');
        $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
        $parts = explode('/uploads/', $url);
        return $scheme . '://' . $host . '/uploads/' . ltrim(end($parts), '/');
    }
    return $url;
}

function optimizeAndSavePhoto($photoUrl, $userId) {
    if (empty($photoUrl)) return null;
    if (strpos($photoUrl, 'data:image') === 0 && strpos($photoUrl, 'base64,') !== false) {
        try {
            $parts = explode('base64,', $photoUrl);
            $raw = base64_decode($parts[1]);
            if ($raw !== false && strlen($raw) > 0) {
                $uploadDir = __DIR__ . '/uploads';
                if (!is_dir($uploadDir)) {
                    @mkdir($uploadDir, 0755, true);
                }
                $cleanId = preg_replace('/[^a-zA-Z0-9_-]/', '', $userId ?: 'user');
                $filename = 'avatar_' . $cleanId . '_' . time() . '.jpg';
                $filePath = $uploadDir . '/' . $filename;

                if (function_exists('imagecreatefromstring')) {
                    $img = @imagecreatefromstring($raw);
                    if ($img !== false) {
                        $w = imagesx($img);
                        $h = imagesy($img);
                        $maxDim = 250;
                        if ($w > $maxDim || $h > $maxDim) {
                            $ratio = min($maxDim / $w, $maxDim / $h);
                            $newW = max(1, (int)($w * $ratio));
                            $newH = max(1, (int)($h * $ratio));
                            $thumb = imagecreatetruecolor($newW, $newH);
                            imagecopyresampled($thumb, $img, 0, 0, 0, 0, $newW, $newH, $w, $h);
                            imagejpeg($thumb, $filePath, 75);
                            imagedestroy($thumb);
                        } else {
                            imagejpeg($img, $filePath, 75);
                        }
                        imagedestroy($img);
                        $host = !empty($_SERVER['HTTP_HOST']) ? $_SERVER['HTTP_HOST'] : (!empty($_SERVER['SERVER_NAME']) ? $_SERVER['SERVER_NAME'] : 'test.abhayam.in');
                        $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
                        return $scheme . '://' . $host . '/uploads/' . $filename;
                    }
                }
                @file_put_contents($filePath, $raw);
                $host = !empty($_SERVER['HTTP_HOST']) ? $_SERVER['HTTP_HOST'] : (!empty($_SERVER['SERVER_NAME']) ? $_SERVER['SERVER_NAME'] : 'test.abhayam.in');
                $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
                return $scheme . '://' . $host . '/uploads/' . $filename;
            }
        } catch (Exception $e) {}
    }
    return $photoUrl;
}

try {
    $largePhotos = $pdo->query("SELECT id, photo_url FROM profiles WHERE photo_url IS NOT NULL AND LENGTH(photo_url) > 10000")->fetchAll();
    if (!empty($largePhotos)) {
        $updateStmt = $pdo->prepare("UPDATE profiles SET photo_url = ? WHERE id = ?");
        foreach ($largePhotos as $row) {
            $opt = optimizeAndSavePhoto($row['photo_url'], $row['id']);
            $updateStmt->execute([$opt, $row['id']]);
        }
    }
} catch (Exception $e) {}



function buildAbhayamEmailTemplate($badgeTitle, $badgeColor, $headline, $contentHtml) {
    return '
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>' . htmlspecialchars($headline) . '</title>
    </head>
    <body style="margin: 0; padding: 0; background-color: #F1F5F9; font-family: -apple-system, BlinkMacSystemFont, \'Segoe UI\', Roboto, Helvetica, Arial, sans-serif;">
      <table border="0" cellpadding="0" cellspacing="0" width="100%" style="background-color: #F1F5F9; padding: 25px 8px;">
        <tr>
          <td align="center">
            <table border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 560px; background-color: #FFFFFF; border-radius: 16px; overflow: hidden; box-shadow: 0 4px 14px rgba(0,0,0,0.08); border: 1px solid #E2E8F0;">
              <!-- Header -->
              <tr>
                <td style="background-color: #0F172A; padding: 20px 24px; text-align: left;">
                  <table border="0" cellpadding="0" cellspacing="0" width="100%">
                    <tr>
                      <td style="text-align: left; vertical-align: top;">
                        <div style="font-size: 22px; font-weight: 900; color: #FFFFFF; letter-spacing: 0.8px; line-height: 1.2;">ABHAYAM</div>
                        <div style="font-size: 12px; color: #94A3B8; font-weight: 500; margin-top: 3px; letter-spacing: 0.2px;">Elder Healthcare &amp; Support</div>
                      </td>
                    </tr>
                    <tr>
                      <td style="padding-top: 14px; text-align: left;">
                        <span style="display: inline-block; padding: 6px 14px; background-color: ' . $badgeColor . '; color: #FFFFFF; font-size: 11px; font-weight: 800; border-radius: 6px; text-transform: uppercase; letter-spacing: 0.8px;">' . $badgeTitle . '</span>
                      </td>
                    </tr>
                  </table>
                </td>
              </tr>

              <!-- Headline -->
              <tr>
                <td style="padding: 24px 26px 8px 26px;">
                  <h1 style="margin: 0 0 8px 0; font-size: 19px; font-weight: 800; color: #0F172A; line-height: 1.3;">' . $headline . '</h1>
                  <div style="height: 2px; width: 40px; background-color: #1E40AF; border-radius: 2px; margin-top: 8px;"></div>
                </td>
              </tr>

              <!-- Content Body -->
              <tr>
                <td style="padding: 18px 28px 24px 28px; color: #334155; font-size: 15px; line-height: 1.7;">
                  ' . $contentHtml . '
                </td>
              </tr>

              <!-- Emergency Helpline Banner -->
              <tr>
                <td style="padding: 0 26px 22px 26px;">
                  <div style="background-color: #EFF6FF; border-left: 4px solid #1E40AF; padding: 12px 16px; border-radius: 8px;">
                    <strong style="color: #1E40AF; font-size: 13px; display: block;">Central Support Helpline</strong>
                    <span style="color: #475569; font-size: 12px;">Call: <strong>+91 95146 92026</strong> | admin@abhayam.in</span>
                  </div>
                </td>
              </tr>

              <!-- Footer -->
              <tr>
                <td style="background-color: #F8FAFC; padding: 16px 24px; text-align: center; font-size: 11.5px; color: #64748B; border-top: 1px solid #E2E8F0;">
                  <p style="margin: 0 0 4px 0; font-weight: 600;">© ' . date('Y') . ' ABHAYAM Healthcare & Foundation</p>
                  <p style="margin: 0; font-size: 10.5px; color: #94A3B8;">Automated notification from app.abhayam.in</p>
                </td>
              </tr>
            </table>
          </td>
        </tr>
      </table>
    </body>
    </html>
    ';
}

// Get path and normalize it
$reqUri = $_SERVER['REQUEST_URI'] ?? '';
$pathInfo = $_SERVER['PATH_INFO'] ?? '';
$action = $_GET['action'] ?? '';
$uri = parse_url($reqUri, PHP_URL_PATH) ?? '';
$uri = preg_replace('/^\/api_v2\.php/', '', $uri); // Strip /api_v2.php prefix if present
if (empty($uri) && !empty($action)) {
    $uri = $action;
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$rawBody = file_get_contents('php://input');
$body = json_decode($rawBody, true) ?? [];

if (strpos($uri, 'donations') !== false || strpos($reqUri, 'donations') !== false || strpos($pathInfo, 'donations') !== false || strpos($action, 'donations') !== false) {
    if (file_exists(__DIR__ . '/receipts/routes.php')) {
        require __DIR__ . '/receipts/routes.php';
    } elseif (file_exists(dirname(__DIR__) . '/receipts/routes.php')) {
        require dirname(__DIR__) . '/receipts/routes.php';
    } elseif (file_exists(__DIR__ . '/backend/receipts/routes.php')) {
        require __DIR__ . '/backend/receipts/routes.php';
    }
}

// Helper function to check if route matches
function matchRoute($uri, $pattern) {
    if (isset($_GET['action']) && strpos($_GET['action'], $pattern) !== false) return true;
    return strpos($uri, $pattern) !== false;
}

require_once __DIR__ . '/field_beneficiaries.php';
require_once __DIR__ . '/reports/ReportAudit.php';
require_once __DIR__ . '/reports/routes.php';

// ─────────────────────── CASE CLOSURE EMAIL & FEEDBACK TRIGGER ───────────────────────
function triggerCaseClosedEmail($pdo, $caseId) {
    if (empty($caseId)) return;
    try {
        // 1. Fetch case details
        $stmt = $pdo->prepare("SELECT * FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1");
        $stmt->execute([$caseId, $caseId]);
        $c = $stmt->fetch();
        if (!$c) return;

        $realCaseId = $c['id'];
        $caseNum = !empty($c['case_number']) ? $c['case_number'] : ('REQ-' . substr($realCaseId, 0, 6));
        $caseNum = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $caseNum);
        $serviceType = !empty($c['service_type']) ? $c['service_type'] : 'Elder Care & Support';
        $beneficiaryId = $c['beneficiary_id'] ?? '';
        $hospitalId = $c['hospital_id'] ?? '';
        $volunteerId = $c['assigned_volunteer_id'] ?? '';
        $patientName = !empty($c['patient_name']) ? $c['patient_name'] : '';

        // 2. Fetch beneficiary profile
        $benProf = null;
        if (!empty($beneficiaryId)) {
            $bStmt = $pdo->prepare("SELECT * FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
            $bStmt->execute([$beneficiaryId, $beneficiaryId]);
            $benProf = $bStmt->fetch();
        }

        $benName = !empty($patientName) ? $patientName : ($benProf['full_name'] ?? 'Beneficiary');
        $benEmail = $benProf['email'] ?? '';

        // 3. Fetch hospital name
        $hospName = 'ABHAYAM Partner Hospital';
        if (!empty($hospitalId)) {
            $hStmt = $pdo->prepare("SELECT name FROM hospitals WHERE id = ? LIMIT 1");
            $hStmt->execute([$hospitalId]);
            $hRow = $hStmt->fetch();
            if ($hRow && !empty($hRow['name'])) $hospName = $hRow['name'];
        }

        // 4. Fetch volunteer / field exec name
        $volunteerName = 'ABHAYAM Field Executive Team';
        if (!empty($volunteerId)) {
            $vStmt = $pdo->prepare("SELECT full_name FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
            $vStmt->execute([$volunteerId, $volunteerId]);
            $vRow = $vStmt->fetch();
            if ($vRow && !empty($vRow['full_name'])) $volunteerName = $vRow['full_name'];
        }

        // 5. Deep link to feedback / case details
        $feedbackUrl = "https://app.abhayam.in/?case_id=" . urlencode($realCaseId) . "&action=feedback";

        // 6. Build Content
        $closedContent = '
          <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars($benName) . '</strong>,</p>
          <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">
            We are pleased to inform you that your ABHAYAM service request (<strong>' . htmlspecialchars($caseNum) . '</strong>) has been <strong>successfully completed and closed</strong>.
          </p>

          <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation" style="margin: 18px 0;">
            <tr>
              <td bgcolor="#F8FAFC" style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 20px 22px;">
                <table border="0" cellpadding="6" cellspacing="0" width="100%" style="font-size: 14px;">
                  <tr>
                    <td width="42%" style="color: #64748B; font-weight: 700;">Case Number</td>
                    <td style="color: #0F172A; font-weight: 800;">' . htmlspecialchars($caseNum) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: 700;">Service Type</td>
                    <td style="color: #1E40AF; font-weight: 800;">' . htmlspecialchars($serviceType) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: 700;">Assisting Field Exec</td>
                    <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($volunteerName) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: 700;">Hospital / Center</td>
                    <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($hospName) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: 700;">Status</td>
                    <td><span style="background-color: #DCFCE7; color: #15803D; font-weight: 800; padding: 4px 10px; border-radius: 6px; font-size: 12.5px;">✓ COMPLETED &amp; DISCHARGED</span></td>
                  </tr>
                </table>
              </td>
            </tr>
          </table>

          <div style="background-color: #FEFCE8; border: 1px solid #FEF08A; border-radius: 12px; padding: 22px; text-align: center; margin: 24px 0 16px 0;">
            <p style="margin: 0 0 8px 0; font-size: 16px; font-weight: 800; color: #854D0E;">⭐ How was your experience?</p>
            <p style="margin: 0 0 18px 0; font-size: 13.5px; color: #713F12; line-height: 1.6;">
              Your feedback is very important to help us recognize our dedicated Field Executives and continuously improve our healthcare services. Please click the button below to rate your experience:
            </p>
            <a href="' . htmlspecialchars($feedbackUrl) . '" style="background-color: #D97706; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 800; font-size: 15px; display: inline-block; box-shadow: 0 4px 12px rgba(217, 119, 6, 0.35);">
              ⭐ Rate Service &amp; Give Feedback
            </a>
          </div>

          <div style="background-color: #FEF2F2; border: 1px solid #FECACA; border-radius: 12px; padding: 20px; text-align: center; margin: 16px 0 20px 0;">
            <p style="margin: 0 0 6px 0; font-size: 15px; font-weight: 800; color: #991B1B;">❤️ Support Senior Citizen Healthcare</p>
            <p style="margin: 0 0 14px 0; font-size: 13px; color: #7F1D1D; line-height: 1.5;">
              Abhayam (Bhuvana Dharmam Trust) delivers round-the-clock free emergency and elder healthcare assistance. Your noble contribution helps us save lives and serve more seniors in need.
            </p>
            <a href="https://abhayam.in/?openDonate=true" style="background-color: #DC2626; color: #FFFFFF; text-decoration: none; padding: 12px 28px; border-radius: 8px; font-weight: 800; font-size: 14px; display: inline-block; box-shadow: 0 4px 12px rgba(220, 38, 38, 0.35);">
              ❤️ Donate to Support Abhayam
            </a>
          </div>

          <p style="font-size: 13px; color: #64748B; margin: 20px 0 0 0; line-height: 1.6; text-align: center;">
            Central Support Helpline: <strong>+91 95146 92026</strong> | admin@abhayam.in
          </p>
        ';

        $html = buildAbhayamEmailTemplate('CASE COMPLETED', '#16A34A', "Service Completed · Please Rate Your Care", $closedContent);

        // Send to Beneficiary
        if (!empty($benEmail)) {
            sendAbhayamMail($benEmail, "ABHAYAM: Service Completed [{$caseNum}] - Please Rate Your Care", $html, $benName);
        }

        // Send to Emergency Contacts / Nominees if they have email
        if (!empty($beneficiaryId)) {
            $ecStmt = $pdo->prepare("SELECT email, name FROM emergency_contacts WHERE beneficiary_id = ? AND email IS NOT NULL AND email != '' LIMIT 2");
            $ecStmt->execute([$beneficiaryId]);
            $contacts = $ecStmt->fetchAll();
            foreach ($contacts as $contact) {
                if (!empty($contact['email']) && strtolower(trim($contact['email'])) !== strtolower(trim($benEmail))) {
                    sendAbhayamMail($contact['email'], "ABHAYAM: Service Completed for {$benName} [{$caseNum}]", $html, $contact['name'] ?? 'Family Nominee');
                }
            }
        }

        // ─── Automated WhatsApp Notifications for Case Completed / Discharged ───
        try {
            $benPhone = $benProf['phone'] ?? '';
            if (empty($benPhone) && preg_match('/^\d{10}$/', $beneficiaryId)) {
                $benPhone = $beneficiaryId;
            }

            // 1. WhatsApp to Beneficiary
            if (!empty($benPhone)) {
                $benWaMsg = "Service Completed - ABHAYAM\n"
                          . "Dear " . ($benName ?: 'Valued Beneficiary') . ",\n\n"
                          . "Your care request " . $caseNum . " at " . $hospName . " has been successfully completed and closed.\n\n"
                          . "• Assisting Staff: " . ($volunteerName ?: 'Field Operations Team') . "\n"
                          . "• Status: Discharged / Completed\n\n"
                          . "⭐ Feedback Link: " . $feedbackUrl . "\n\n"
                          . "🙏 Support our mission to provide dedicated elder care. Donate here:\n"
                          . "https://abhayam.in/?openDonate=true\n\n"
                          . "Central Support Helpline: +91 95146 92026 | ABHAYAM";
                sendAbhayamWhatsApp($benPhone, $benName, $benWaMsg, [
                    'event' => 'case_completed',
                    'values' => [
                        'recipient_name' => $benName ?: 'Valued Beneficiary',
                        'beneficiary_name' => $benName ?: 'Valued Beneficiary',
                        'case_number' => $caseNum,
                        'service_type' => !empty($serviceType) ? $serviceType : 'Healthcare Assistance',
                        'hospital_name' => !empty($hospName) ? $hospName : 'Abhayam Network Hospital',
                        'staff_name' => !empty($volunteerName) ? $volunteerName : 'Field Operations Team'
                    ]
                ]);
            }

            // 2. WhatsApp to Nominees & Emergency Contacts
            $nomContacts = [];
            if (!empty($beneficiaryId)) {
                $benPhoneClean = !empty($benPhone) ? preg_replace('/\D/', '', $benPhone) : '';

                // From nominee_links
                $nlStmt = $pdo->prepare("SELECT p.phone, p.full_name FROM nominee_links nl JOIN profiles p ON nl.nominee_id = p.id WHERE (nl.beneficiary_id = ? OR nl.beneficiary_id = ?) AND p.phone IS NOT NULL AND p.phone != ''");
                $nlStmt->execute([$beneficiaryId, $benPhoneClean]);
                while ($nr = $nlStmt->fetch()) {
                    $nPh = preg_replace('/\D/', '', $nr['phone']);
                    if (!empty($nPh) && $nPh !== $benPhoneClean) {
                        $nomContacts[$nPh] = $nr['full_name'] ?: 'Family Nominee';
                    }
                }

                // From emergency_contacts
                $ecStmt2 = $pdo->prepare("SELECT phone, name FROM emergency_contacts WHERE (beneficiary_id = ? OR beneficiary_id = ?) AND phone IS NOT NULL AND phone != ''");
                $ecStmt2->execute([$beneficiaryId, $benPhoneClean]);
                while ($ec2 = $ecStmt2->fetch()) {
                    $nPh = preg_replace('/\D/', '', $ec2['phone']);
                    if (!empty($nPh) && $nPh !== $benPhoneClean) {
                        $nomContacts[$nPh] = $ec2['name'] ?: 'Family Nominee';
                    }
                }

                foreach ($nomContacts as $nPh => $nName) {
                    $nomWaMsg = "Service Completed & Discharged\n"
                              . "Dear " . $nName . ",\n\n"
                              . "This is to notify you that the healthcare assistance for your family member " . ($benName ?: 'Family Member') . " has been successfully completed and safely discharged.\n\n"
                              . "📋 Case ID: " . $caseNum . "\n"
                              . "🏥 Service: " . $serviceType . "\n"
                              . "🏥 Hospital: " . $hospName . "\n"
                              . "👤 Assisted By: " . ($volunteerName ?: 'Field Operations Team') . "\n"
                              . "✅ Status: Completed & Discharged\n\n"
                              . "Thank you for trusting ABHAYAM. Please ensure all discharge medical instructions are followed.\n\n"
                              . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                    sendAbhayamWhatsApp($nPh, $nName, $nomWaMsg, [
                        'event' => 'nominee_case_completed',
                        'values' => [
                            'recipient_name' => $nName ?: 'Family Nominee',
                            'beneficiary_name' => $benName ?: 'Family Member',
                            'case_number' => $caseNum,
                            'service_type' => !empty($serviceType) ? $serviceType : 'Healthcare Assistance',
                            'hospital_name' => !empty($hospName) ? $hospName : 'Abhayam Network Hospital',
                            'staff_name' => !empty($volunteerName) ? $volunteerName : 'Field Operations Team'
                        ]
                    ]);
                }
            }
        } catch (Exception $e) {
            error_log("Error sending case closed WhatsApp: " . $e->getMessage());
        }
    } catch (Exception $e) {
        error_log("Error sending case closed email: " . $e->getMessage());
    }
}

function triggerCaseCancelledNotifications($pdo, $realCaseId, $cancelReason = '', $cancelledBy = '') {
    try {
        $stmt = $pdo->prepare("SELECT sc.*, 
            p.full_name as ben_name, p.phone as ben_phone, p.email as ben_email,
            vp.full_name as vol_name, vp.phone as vol_phone, vp.email as vol_email,
            h.name as hosp_name
            FROM sos_cases sc
            LEFT JOIN profiles p ON sc.beneficiary_id = p.id
            LEFT JOIN profiles vp ON sc.assigned_volunteer_id = vp.id
            LEFT JOIN hospitals h ON sc.hospital_id = h.id
            WHERE sc.id = ? LIMIT 1");
        $stmt->execute([$realCaseId]);
        $case = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$case) return;

        $caseNum = $case['case_number'] ?: ('REQ-' . substr($case['id'], 0, 6));
        $caseNum = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $caseNum);
        $benName = $case['ben_name'] ?: 'Valued Beneficiary';
        $benPhone = !empty($case['ben_phone']) ? preg_replace('/\D/', '', $case['ben_phone']) : '';
        $benEmail = $case['ben_email'] ?? '';
        $serviceType = $case['service_type'] ?: 'Healthcare Service';
        $hospName = $case['hosp_name'] ?: 'Designated Hospital';
        $beneficiaryId = $case['beneficiary_id'] ?? '';
        $volName = $case['vol_name'] ?? '';
        $volPhone = !empty($case['vol_phone']) ? preg_replace('/\D/', '', $case['vol_phone']) : '';

        // Extract clean cancellation reason
        $reason = trim($cancelReason);
        if (empty($reason)) {
            $notes = $case['notes'] ?? '';
            if (strpos($notes, 'Request Cancelled') !== false) {
                $reason = preg_replace('/^.*?Request Cancelled.*?:\s*/i', '', $notes);
            } elseif (strpos($notes, 'Dropped Out') !== false) {
                $reason = preg_replace('/^.*?Dropped Out.*?:\s*/i', '', $notes);
            }
        }
        if (empty($reason)) $reason = 'Requested cancellation';

        // 1. WhatsApp to Beneficiary
        if (!empty($benPhone)) {
            $benWaMsg = "⚠️ *ABHAYAM Service Request Cancelled*\n\n"
                      . "Dear " . $benName . ",\n\n"
                      . "Your healthcare service request *" . $caseNum . "* (" . $serviceType . ") at *" . $hospName . "* has been cancelled.\n\n"
                      . "✏️ Reason: " . $reason . "\n\n"
                      . "If you need medical assistance or wish to raise a new request, you can do so anytime in the ABHAYAM app.\n\n"
                      . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
            sendAbhayamWhatsApp($benPhone, $benName, $benWaMsg, ['event' => 'case_cancelled', 'values' => ['case_number' => $caseNum, 'service_type' => $serviceType, 'hospital_name' => $hospName, 'reason' => $reason]]);
        }

        // 2. WhatsApp to Nominees & Emergency Contacts
        $nomContacts = [];
        if (!empty($beneficiaryId)) {
            $nlStmt = $pdo->prepare("SELECT p.phone, p.full_name FROM nominee_links nl JOIN profiles p ON nl.nominee_id = p.id WHERE (nl.beneficiary_id = ? OR nl.beneficiary_id = ?) AND p.phone IS NOT NULL AND p.phone != ''");
            $nlStmt->execute([$beneficiaryId, $benPhone]);
            while ($nr = $nlStmt->fetch()) {
                $nPh = preg_replace('/\D/', '', $nr['phone']);
                if (!empty($nPh) && $nPh !== $benPhone) {
                    $nomContacts[$nPh] = $nr['full_name'] ?: 'Family Nominee';
                }
            }

            $ecStmt = $pdo->prepare("SELECT phone, name FROM emergency_contacts WHERE (beneficiary_id = ? OR beneficiary_id = ?) AND phone IS NOT NULL AND phone != ''");
            $ecStmt->execute([$beneficiaryId, $benPhone]);
            while ($ec = $ecStmt->fetch()) {
                $nPh = preg_replace('/\D/', '', $ec['phone']);
                if (!empty($nPh) && $nPh !== $benPhone) {
                    $nomContacts[$nPh] = $ec['name'] ?: 'Family Nominee';
                }
            }

            foreach ($nomContacts as $nPh => $nName) {
                $nomWaMsg = "⚠️ *ABHAYAM Family Care Alert - Request Cancelled*\n\n"
                          . "Dear " . $nName . ",\n\n"
                          . "The healthcare service request *" . $caseNum . "* (" . $serviceType . ") for your family member *" . $benName . "* has been cancelled.\n\n"
                          . "✏️ Reason: " . $reason . "\n\n"
                          . "Live status can be checked on the ABHAYAM app.\n\n"
                          . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                sendAbhayamWhatsApp($nPh, $nName, $nomWaMsg, ['event' => 'nominee_case_cancelled', 'values' => ['beneficiary_name' => $benName, 'case_number' => $caseNum, 'service_type' => $serviceType, 'reason' => $reason]]);
            }
        }

        // 3. WhatsApp to Assigned Field Executive (if assigned)
        if (!empty($volPhone)) {
            $volWaMsg = "⚠️ *ABHAYAM Case Allocation Cancelled*\n\n"
                      . "Hello " . ($volName ?: 'Field Executive') . ",\n\n"
                      . "The care service request *" . $caseNum . "* (" . $serviceType . ") for *" . $benName . "* at *" . $hospName . "* has been cancelled.\n\n"
                      . "✏️ Reason: " . $reason . "\n\n"
                      . "You are no longer required to attend this case.\n\n"
                      . "ABHAYAM Field Operations Team";
            sendAbhayamWhatsApp($volPhone, $volName, $volWaMsg, ['event' => 'staff_case_cancelled', 'values' => ['beneficiary_name' => $benName, 'case_number' => $caseNum, 'service_type' => $serviceType, 'hospital_name' => $hospName, 'reason' => $reason]]);
        }

        // 4. WhatsApp to Coordinators & Admins
        try {
            $coordStmt = $pdo->query("SELECT phone, full_name FROM profiles WHERE role IN ('coordinator', 'admin', 'secretary') AND is_active = 1");
            while ($coord = $coordStmt->fetch()) {
                $cPhone = preg_replace('/\D/', '', $coord['phone'] ?? '');
                if (!empty($cPhone) && strlen($cPhone) >= 10 && $cPhone !== $benPhone) {
                    $cWaMsg = "⚠️ *ABHAYAM Care Request Cancelled*\n\n"
                            . "Care request *" . $caseNum . "* (" . $serviceType . ") for *" . $benName . "* has been cancelled.\n\n"
                            . "✏️ Reason: " . $reason . "\n"
                            . (!empty($cancelledBy) ? ("👤 Cancelled By: " . $cancelledBy . "\n") : "") . "\n"
                            . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                    sendAbhayamWhatsApp($cPhone, $coord['full_name'], $cWaMsg, ['event' => 'coordinator_case_cancelled', 'values' => ['beneficiary_name' => $benName, 'case_number' => $caseNum, 'service_type' => $serviceType, 'reason' => $reason, 'cancelled_by' => $cancelledBy ?: 'Coordinator']]);
                }
            }
        } catch (Exception $e) {}

        // 5. Email to Beneficiary
        if (!empty($benEmail) && filter_var($benEmail, FILTER_VALIDATE_EMAIL)) {
            $emailContent = '
              <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars($benName) . '</strong>,</p>
              <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">
                Your healthcare service request (<strong>' . htmlspecialchars($caseNum) . '</strong>) has been <strong>cancelled</strong>.
              </p>
              <div style="background-color: #FEF2F2; border: 1px solid #FCA5A5; border-radius: 10px; padding: 16px 20px; margin: 18px 0;">
                <p style="margin: 0 0 8px 0; font-weight: bold; color: #991B1B;">Reason for Cancellation:</p>
                <p style="margin: 0; color: #7F1D1D; font-size: 14.5px;">' . htmlspecialchars($reason) . '</p>
              </div>
              <p style="margin: 16px 0; font-size: 14px; color: #4B5563;">You can raise a new service request anytime via the ABHAYAM app.</p>
              <p style="text-align: center; margin-top: 22px;">
                <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App</a>
              </p>
              <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 16px;">24/7 Helpline: +91 95146 92026 | ABHAYAM</p>
            ';
            $cancelHtml = buildAbhayamEmailTemplate('REQUEST CANCELLED', '#DC2626', "Request Cancelled · " . $caseNum, $emailContent);
            sendAbhayamMail($benEmail, "ABHAYAM: Your Request " . $caseNum . " has been Cancelled", $cancelHtml, $benName);
        }
    } catch (Exception $e) {
        error_log("Error in triggerCaseCancelledNotifications: " . $e->getMessage());
    }
}

// ─────────────────────── BENEFICIARY REGISTRATION WHATSAPP TRIGGER ───────────────────────
function triggerBeneficiaryWelcomeWhatsApp($pdo, $userId, $phone = '', $fullName = '', $benCode = null) {
    try {
        // Always resolve the registered beneficiary; never trust caller-supplied phone/name.
        $profile = abhayamWaProfile($pdo, (string)$userId);
        if (!abhayamWaRoleMatches($profile, ['beneficiary'])) return;
        $userId = $profile['id'];
        $cleanPhone = abhayamWaPhone($profile['phone'] ?? '');
        if ($cleanPhone === '') return;
        $fullName = $profile['full_name'];

        if (empty($benCode)) {
            $bStmt = $pdo->prepare("SELECT beneficiary_code FROM beneficiaries WHERE id = ? LIMIT 1");
            $bStmt->execute([$userId]);
            $bRow = $bStmt->fetch();
            if ($bRow && !empty($bRow['beneficiary_code'])) {
                $benCode = $bRow['beneficiary_code'];
            } else {
                $cStmt = $pdo->query("SELECT MAX(CAST(SUBSTRING_INDEX(beneficiary_code, '-', -1) AS UNSIGNED)) AS max_num FROM beneficiaries WHERE beneficiary_code LIKE 'BEN-%'");
                $maxNum = ($cStmt ? ($cStmt->fetch()['max_num'] ?? 0) : 0) + 1;
                $benCode = "BEN-" . date("Y") . "-" . str_pad($maxNum, 4, "0", STR_PAD_LEFT);
                $pdo->prepare("INSERT INTO beneficiaries (id, beneficiary_code) VALUES (?, ?) ON DUPLICATE KEY UPDATE beneficiary_code = COALESCE(NULLIF(beneficiary_code, ''), VALUES(beneficiary_code))")
                    ->execute([$userId, $benCode]);
            }
        }

        $bName = !empty($fullName) ? trim($fullName) : 'Valued Member';
        $welcomeWaMsg = "Welcome to ABHAYAM Elder Care\n"
                      . "Dear " . $bName . ",\n\n"
                      . "Thank you for registering with ABHAYAM Elder Healthcare & Support Network.\n\n"
                      . "Your registration is complete:\n"
                      . "• Beneficiary Name: " . $bName . "\n"
                      . "• Registered Mobile: " . $cleanPhone . "\n"
                      . "• Membership ID: " . $benCode . "\n\n"
                      . "You can now access Emergency REQ, hospital coordination, and elder care services anytime.\n"
                      . "24/7 Helpline: +91 95146 92026 | ABHAYAM Foundation";

        return abhayamWelcomeAttempt($pdo, (string)$userId, $cleanPhone, $bName, $welcomeWaMsg,
            ['beneficiary_code' => $benCode], 'sendAbhayamWhatsApp');

    } catch (Exception $e) {
        error_log("Error in triggerBeneficiaryWelcomeWhatsApp: " . $e->getMessage());
    }
}

// ─────────────────────── SERVICE REQUEST CREATED NOTIFICATION TRIGGER ───────────────────────
function triggerServiceRequestCreatedNotifications($pdo, $caseId, $body = [], $caseNum = null) {
    try {
        // 1. Fetch case details if available
        $c = null;
        if (!empty($caseId)) {
            $stmt = $pdo->prepare("SELECT * FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1");
            $stmt->execute([$caseId, $caseId]);
            $c = $stmt->fetch();
        }

        if (empty($caseNum)) {
            $caseNum = !empty($c['case_number']) ? $c['case_number'] : (!empty($body['case_number']) ? $body['case_number'] : ('REQ-' . date('Y') . '-' . rand(1000, 9999)));
        }
        $caseNum = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $caseNum);

        $beneficiaryId = !empty($c['beneficiary_id']) ? $c['beneficiary_id'] : ($body['beneficiary_id'] ?? '');
        $hospitalId = !empty($c['hospital_id']) ? $c['hospital_id'] : ($body['hospital_id'] ?? '');
        $rawNote = !empty($c['notes']) ? $c['notes'] : ($body['notes'] ?? 'Emergency Request');

        // 2. Resolve Beneficiary info
        $benName = '';
        $benPhone = '';
        $benEmail = '';

        if (!empty($body['beneficiary_phone'])) $benPhone = preg_replace('/\D/', '', $body['beneficiary_phone']);
        if (!empty($body['beneficiary_name'])) $benName = trim($body['beneficiary_name']);

        // Check notes tag: ⟦BEN|Name|Phone|Photo⟧
        if (preg_match('/⟦BEN\|([^|]+)\|([^|]+)/', $rawNote, $mTag)) {
            if (empty($benName)) $benName = trim($mTag[1]);
            if (empty($benPhone)) {
                $tagPh = preg_replace('/\D/', '', $mTag[2]);
                if (strlen($tagPh) >= 10) $benPhone = $tagPh;
            }
        }

        // Check beneficiary_id digits
        $idDigits = preg_replace('/\D/', '', $beneficiaryId);
        if (empty($benPhone) && strlen($idDigits) >= 10) {
            $benPhone = substr($idDigits, -10);
        }

        // Query profiles with fallback lookups
        $lookupIds = array_unique(array_filter([$beneficiaryId, $benPhone, $idDigits]));
        foreach ($lookupIds as $look) {
            $clean10 = strlen(preg_replace('/\D/', '', $look)) >= 10 ? substr(preg_replace('/\D/', '', $look), -10) : '';
            $pStmt = $pdo->prepare("SELECT id, full_name, phone, email FROM profiles WHERE id = ? OR phone = ? OR phone LIKE ? LIMIT 1");
            $pStmt->execute([$look, $look, "%$clean10"]);
            $pRow = $pStmt->fetch();
            if ($pRow) {
                if (empty($benName) && !empty($pRow['full_name'])) $benName = $pRow['full_name'];
                if (empty($benPhone) && !empty($pRow['phone'])) $benPhone = preg_replace('/\D/', '', $pRow['phone']);
                if (empty($benEmail) && !empty($pRow['email'])) $benEmail = $pRow['email'];
                break;
            }
        }

        if (empty($benName)) $benName = 'Valued Beneficiary';

        // 3. Resolve Hospital Name
        $hospName = 'PSG Hospitals';
        if (!empty($hospitalId)) {
            $hStmt = $pdo->prepare("SELECT name FROM hospitals WHERE id = ? LIMIT 1");
            $hStmt->execute([$hospitalId]);
            $hRow = $hStmt->fetch();
            if ($hRow) $hospName = $hRow['name'];
        }

        // 4. Resolve Service Title
        $sTitle = 'HEALTHCARE REQUEST';
        if (stripos($rawNote, 'Emergency') !== false || stripos($rawNote, 'SOS') !== false) {
            $sTitle = 'EMERGENCY SOS ALERT';
        } else if (stripos($rawNote, 'OP') !== false || stripos($rawNote, 'Outpatient') !== false) {
            $sTitle = 'OUTPATIENT (OP) ASSISTANCE';
        } else if (stripos($rawNote, 'IP') !== false || stripos($rawNote, 'Inpatient') !== false) {
            $sTitle = 'INPATIENT (IP) ADMISSION';
        } else if (stripos($rawNote, 'Tele') !== false) {
            $sTitle = 'TELE-CONSULTATION REQUEST';
        }

        // Coordinator allocation alert has its own approved template and audience.
        if (is_array($c)) {
            try {
                abhayamCoordinatorRequestAlert($pdo, $c, [
                    'case_number' => $caseNum, 'beneficiary_name' => $benName,
                    'beneficiary_phone' => $benPhone, 'hospital_name' => $hospName,
                    'service_type' => $c['service_type'] ?? ($body['service_type'] ?? $sTitle),
                ], 'sendAbhayamWhatsAppOnly');
            } catch (Throwable $e) {
                error_log('ANT coordinator request alert failed');
            }
        }

        // Push Notification to all Coordinators
        $cNumFmt = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $caseNum);
        notifyAllCoordinators($pdo, "🚨 New Request Registered (#$cNumFmt)", "New service request #$cNumFmt raised by $benName.", [
            'type' => 'new_request',
            'case_id' => $cNumFmt,
            'beneficiary_name' => $benName,
            'beneficiary_phone' => $benPhone
        ]);

        // Push Notification to Creator if created by Field Executive / Volunteer in their login
        $creatorTarget = $body['created_by'] ?? ($body['assigned_volunteer_id'] ?? null);
        if (!empty($creatorTarget)) {
            sendAbhayamFCMNotification($pdo, $creatorTarget, "🚨 New Request Registered (#$cNumFmt)", "New service request #$cNumFmt raised by $benName.", [
                'type' => 'new_request',
                'case_id' => $cNumFmt,
                'beneficiary_name' => $benName,
                'beneficiary_phone' => $benPhone
            ]);
        }

        // 5. Send WhatsApp to Beneficiary IMMEDIATELY
        if (!empty($benPhone) && strlen($benPhone) >= 10) {
            $curDate = date('d M Y');
            $apptRaw = !empty($c['appointment_at']) ? $c['appointment_at'] : (!empty($body['appointment_at']) ? $body['appointment_at'] : null);
            $apptLine = '';
            if (!empty($apptRaw)) {
                $ts = strtotime($apptRaw);
                if ($ts) {
                    $apptLine = "\n⏰ Appointment: " . date('d M Y, h:i A', $ts);
                }
            }
            $benWaMsg = "ABHAYAM Request Confirmed\n"
                      . "Dear " . $benName . ",\n\n"
                      . "Your healthcare service request has been successfully registered with ABHAYAM. Our medical coordination team is attending to your request.\n\n"
                      . "📋 Request ID: " . $caseNum . "\n"
                      . "🏥 Service Type: " . $sTitle . "\n"
                      . "🏥 Hospital Hub: " . $hospName . "\n"
                      . "📅 Date: " . $curDate . $apptLine . "\n\n"
                      . "Our assigned Field Executive will contact and assist you shortly.\n\n"
                      . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
            sendAbhayamWhatsApp($benPhone, $benName, $benWaMsg, [
                'event' => 'request_created',
                'values' => [
                    'recipient_name' => $benName ?: 'Valued Member',
                    'case_number' => $caseNum,
                    'beneficiary_name' => $benName ?: 'Valued Member',
                    'beneficiary_phone' => $benPhone,
                    'hospital_name' => !empty($hospName) ? $hospName : 'Abhayam Network Healthcare',
                    'service_type' => !empty($sTitle) ? $sTitle : 'General Care Assistance',
                    'request_date' => $curDate
                ]
            ]);
        }

        // 6. Send WhatsApp to linked Nominee(s) & Emergency Contacts
        try {
            $cleanBenPhone = preg_replace('/\D/', '', $benPhone);
            $nlStmt = $pdo->prepare("SELECT p.phone, p.full_name FROM nominee_links nl JOIN profiles p ON nl.nominee_id = p.id WHERE (nl.beneficiary_id = ? OR nl.beneficiary_id = ?)");
            $nlStmt->execute([$beneficiaryId, $cleanBenPhone]);
            while ($nr = $nlStmt->fetch()) {
                $nPh = preg_replace('/\D/', '', $nr['phone'] ?? '');
                if (!empty($nPh) && strlen($nPh) >= 10 && $nPh !== $cleanBenPhone) {
                    $nName = $nr['full_name'] ?: 'Family Member';
                    $nomWaMsg = "🚨 ABHAYAM Family Alert\n"
                              . "Dear " . $nName . ",\n\n"
                              . "A healthcare care request (" . $caseNum . ") has been initiated for your elder " . $benName . " at " . $hospName . ".\n\n"
                              . "ABHAYAM medical support team is actively assisting them.\n"
                              . "Track live progress: https://app.abhayam.in\n\n"
                              . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                    sendAbhayamWhatsApp($nPh, $nName, $nomWaMsg, [
                        'event' => 'nominee_request_created',
                        'values' => [
                            'case_number' => $caseNum,
                            'beneficiary_name' => $benName ?: 'Valued Member',
                            'beneficiary_phone' => $benPhone,
                            'hospital_name' => !empty($hospName) ? $hospName : 'Abhayam Network Healthcare',
                            'service_type' => !empty($sTitle) ? $sTitle : 'General Care Assistance'
                        ]
                    ]);
                }
            }

            $ecStmt = $pdo->prepare("SELECT name, phone FROM emergency_contacts WHERE beneficiary_id = ? OR beneficiary_id = ?");
            $ecStmt->execute([$beneficiaryId, $cleanBenPhone]);
            while ($ec = $ecStmt->fetch()) {
                $ecPh = preg_replace('/\D/', '', $ec['phone'] ?? '');
                if (!empty($ecPh) && strlen($ecPh) >= 10 && $ecPh !== $cleanBenPhone) {
                    $ecName = $ec['name'] ?: 'Emergency Contact';
                    $nomWaMsg = "🚨 ABHAYAM Family Alert\n"
                              . "Dear " . $ecName . ",\n\n"
                              . "A healthcare care request (" . $caseNum . ") has been initiated for " . $benName . " at " . $hospName . ".\n\n"
                              . "ABHAYAM medical support team is actively assisting them.\n"
                              . "Track live progress: https://app.abhayam.in\n\n"
                              . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                    sendAbhayamWhatsApp($ecPh, $ecName, $nomWaMsg, [
                        'event' => 'nominee_request_created',
                        'values' => [
                            'case_number' => $caseNum,
                            'beneficiary_name' => $benName ?: 'Valued Member',
                            'beneficiary_phone' => $benPhone,
                            'hospital_name' => !empty($hospName) ? $hospName : 'Abhayam Network Healthcare',
                            'service_type' => !empty($sTitle) ? $sTitle : 'General Care Assistance'
                        ]
                    ]);
                }
            }
        } catch (Exception $eNom) {}

        // 7. Send Emails (Admin Alert + Beneficiary Confirmation) in isolated try-catch
        try {
            $emailContent = '
              <p style="margin: 0 0 14px 0; font-size: 15px;">A new care request has been submitted and is awaiting coordinator allocation.</p>
              <div style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 18px; margin-bottom: 20px;">
                <table border="0" cellpadding="6" cellspacing="0" width="100%" style="font-size: 14px;">
                  <tr>
                    <td width="38%" style="color: #64748B; font-weight: bold;">Request Number:</td>
                    <td style="color: #0F172A; font-weight: 800;">' . htmlspecialchars($caseNum) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: bold;">Beneficiary:</td>
                    <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($benName) . ' (' . htmlspecialchars($benPhone) . ')</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: bold;">Hospital / Hub:</td>
                    <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($hospName) . '</td>
                  </tr>
                  <tr>
                    <td style="color: #64748B; font-weight: bold;">Service Type:</td>
                    <td style="color: #1E40AF; font-weight: 700;">' . htmlspecialchars($sTitle) . '</td>
                  </tr>
                  ' . (!empty($rawNote) ? '<tr><td style="color: #64748B; font-weight: bold;">Details:</td><td style="color: #0F172A;">' . htmlspecialchars($rawNote) . '</td></tr>' : '') . '
                </table>
              </div>
              <p style="margin: 0 0 16px 0; font-size: 14px; color: #374151;">Please open the Coordinator Portal to review and allocate a Field Executive.</p>
              <p style="text-align: center; margin-top: 18px;">
                <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 12px 26px; border-radius: 8px; font-weight: bold; font-size: 14px; display: inline-block;">Open ABHAYAM Control Room</a>
              </p>
              <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 16px;">24/7 Helpline: +91 95146 92026</p>
            ';
            $alertHtml = buildAbhayamEmailTemplate($sTitle, '#DC2626', "New Care Request Alert · " . $caseNum, $emailContent);
            sendAbhayamMail('admin@abhayam.in', "🚨 [New Request] " . $benName . " - " . $caseNum, $alertHtml);

            if (!empty($benEmail) && filter_var($benEmail, FILTER_VALIDATE_EMAIL)) {
                $benContent = '
                  <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars($benName) . '</strong>,</p>
                  <p style="margin: 0 0 16px 0; font-size: 15px; line-height: 1.7;">Your service request <strong>' . htmlspecialchars($caseNum) . '</strong> for <strong>' . htmlspecialchars($sTitle) . '</strong> at <strong>' . htmlspecialchars($hospName) . '</strong> has been successfully registered.</p>
                  <div style="background: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 10px; padding: 16px 18px; margin-bottom: 20px;">
                    <table style="width: 100%; font-size: 14px; line-height: 1.8;">
                      <tr>
                        <td style="color: #64748B; font-weight: bold; width: 38%;">Request Number:</td>
                        <td style="color: #0F172A; font-weight: 800;">' . htmlspecialchars($caseNum) . '</td>
                      </tr>
                      <tr>
                        <td style="color: #64748B; font-weight: bold;">Service Type:</td>
                        <td style="color: #1E40AF; font-weight: 700;">' . htmlspecialchars($sTitle) . '</td>
                      </tr>
                      <tr>
                        <td style="color: #64748B; font-weight: bold;">Hospital / Hub:</td>
                        <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($hospName) . '</td>
                      </tr>
                      ' . (!empty($rawNote) ? '<tr><td style="color: #64748B; font-weight: bold;">Details:</td><td style="color: #0F172A;">' . htmlspecialchars($rawNote) . '</td></tr>' : '') . '
                    </table>
                  </div>
                  <p style="margin: 0 0 16px 0; font-size: 14px; color: #374151;">Our care coordination team is assigning a dedicated Field Executive to assist you. You can track progress anytime in your ABHAYAM app.</p>
                  <p style="text-align: center; margin-top: 22px;">
                    <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App &amp; Track</a>
                  </p>
                  <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 16px;">24/7 Helpline: +91 95146 92026 | ABHAYAM</p>
                ';
                $benHtml = buildAbhayamEmailTemplate('REQUEST RECEIVED', '#16A34A', "Request Received · " . $caseNum, $benContent);
                sendAbhayamMail($benEmail, "ABHAYAM: Your Request " . $caseNum . " is Received", $benHtml, $benName);
            }
        } catch (Exception $eMail) {}
    } catch (Exception $e) {
        error_log("Error in triggerServiceRequestCreatedNotifications: " . $e->getMessage());
    }
}

// ─────────────────────── MAIL ENDPOINTS ───────────────────────
if (matchRoute($uri, '/mail/send') && $method === 'POST') {
    $to = $body['to'] ?? '';
    $toName = $body['to_name'] ?? '';
    $subject = $body['subject'] ?? 'ABHAYAM Notification';
    $message = $body['message'] ?? $body['html'] ?? '';
    $badge = $body['badge'] ?? 'NOTIFICATION';
    $badgeColor = $body['badge_color'] ?? '#1E40AF';
    $headline = $body['headline'] ?? $subject;

    $html = buildAbhayamEmailTemplate($badge, $badgeColor, $headline, "<p>" . nl2br(htmlspecialchars($message)) . "</p>");
    $res = sendAbhayamMail($to, $subject, $html, $toName);
    echo json_encode($res);
    exit();
}

if (matchRoute($uri, '/mail/test') && ($method === 'GET' || $method === 'POST')) {
    $to = $_GET['to'] ?? $body['to'] ?? 'admin@abhayam.in';
    $html = buildAbhayamEmailTemplate('SYSTEM VERIFIED', '#16A34A', 'Hostinger SMTP Mailer Active', '<p>Hello,</p><p>This email confirms that the <strong>ABHAYAM Hostinger SMTP Email Integration</strong> is fully operational and authenticated via <code>admin@abhayam.in</code> on port 465 SSL.</p><p>Live alerts, case updates, and login details can now be delivered automatically to coordinators, volunteers, and beneficiaries.</p>');
    $res = sendAbhayamMail($to, 'ABHAYAM SMTP Integration Verified', $html);
    echo json_encode($res);
    exit();
}

// ─────────────────────── WHATSAPP ENDPOINTS ───────────────────────
if (matchRoute($uri, '/whatsapp/send') && $method === 'POST') {
    $to = $body['to'] ?? ($body['phone'] ?? '');
    $toName = $body['to_name'] ?? ($body['name'] ?? '');
    $message = $body['message'] ?? ($body['text'] ?? '');
    $notification = ['event' => (string)($body['event'] ?? ''), 'values' => is_array($body['values'] ?? null) ? $body['values'] : []];
    // Lifecycle routes already send their own pushes. Client WhatsApp calls must not send them again.
    // Older clients also use this endpoint for in-app timeline alerts: preserve progress pushes,
    // but let the lifecycle handler own creation, assignment, completion and cancellation.
    $clientAlert = is_array($body['notification'] ?? null) ? $body['notification'] : [];
    if ($notification['event'] === '' && !empty($clientAlert['case_id'])) {
        $caseStmt = $pdo->prepare('SELECT id, status FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1');
        $caseStmt->execute([$clientAlert['case_id'], $clientAlert['case_id']]);
        $alertCase = $caseStmt->fetch(PDO::FETCH_ASSOC);
        $managed = ['triggered', 'pending', 'new', 'assigned', 'volunteer_assigned', 'closed', 'discharged', 'resolved', 'completed', 'cancelled'];
        if ($alertCase && !in_array($alertCase['status'], $managed, true)) {
            $res = sendAbhayamFCMNotification($pdo, $to, $clientAlert['title'] ?? 'Request Update',
                $clientAlert['body'] ?? $message, ['event' => 'case_status', 'case_id' => $alertCase['id'], 'status' => $alertCase['status']]);
        } else {
            $res = ['success' => true, 'status' => 'server_managed'];
        }
    } elseif (abhayamWaAudience($notification['event']) !== '') {
        $res = ['success' => true, 'status' => 'server_managed', 'delivered' => false];
    } else {
        $res = sendAbhayamWhatsAppOnly($to, $toName, $message, $notification);
    }
    echo json_encode($res);
    exit();
}

if (matchRoute($uri, '/whatsapp/test') && ($method === 'GET' || $method === 'POST')) {
    http_response_code(410);
    echo json_encode(['success' => false, 'error' => 'Use a configured event and an explicitly selected test recipient; this legacy text test is disabled.']);
    exit();
}

// ─────────────────────── FIREBASE FCM ENDPOINTS ───────────────────────
$pushRoute = rtrim($action ?: $uri, '/');
if (strpos($pushRoute, '/fcm/') === 0) {
    if (file_exists(__DIR__ . '/push/routes.php')) {
        require __DIR__ . '/push/routes.php';
    } elseif (file_exists(__DIR__ . '/backend/push/routes.php')) {
        require __DIR__ . '/backend/push/routes.php';
    }
}

if (matchRoute($uri, '/mail/alert') && $method === 'POST') {
    $to = $body['to'] ?? 'admin@abhayam.in';
    $caseNumber = $body['case_number'] ?? 'REQ-' . date('Y') . '-0001';
    $serviceType = $body['service_type'] ?? 'Emergency';
    $patientName = $body['patient_name'] ?? 'Senior Beneficiary';
    $patientPhone = $body['patient_phone'] ?? 'N/A';
    $hospitalName = $body['hospital_name'] ?? 'PSG Hospitals';
    $reason = $body['reason'] ?? 'Immediate Assistance Requested';

    $isEmg = stripos($serviceType, 'emergency') !== false;
    $badgeColor = $isEmg ? '#DC2626' : '#1E40AF';
    $badgeTitle = $isEmg ? 'EMERGENCY SOS' : strtoupper($serviceType);

    $content = '
      <div style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 18px; margin-bottom: 20px;">
        <table border="0" cellpadding="6" cellspacing="0" width="100%" style="font-size: 14px;">
          <tr>
            <td width="38%" style="color: #64748B; font-weight: bold;">Case ID:</td>
            <td style="color: #0F172A; font-weight: 800;">' . htmlspecialchars($caseNumber) . '</td>
          </tr>
          <tr>
            <td style="color: #64748B; font-weight: bold;">Service Required:</td>
            <td style="color: ' . $badgeColor . '; font-weight: 800;">' . htmlspecialchars($serviceType) . '</td>
          </tr>
          <tr>
            <td style="color: #64748B; font-weight: bold;">Beneficiary Name:</td>
            <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($patientName) . '</td>
          </tr>
          <tr>
            <td style="color: #64748B; font-weight: bold;">Contact Number:</td>
            <td style="color: #16A34A; font-weight: 700;">' . htmlspecialchars($patientPhone) . '</td>
          </tr>
          <tr>
            <td style="color: #64748B; font-weight: bold;">Assigned Hospital Hub:</td>
            <td style="color: #0F172A; font-weight: 700;">' . htmlspecialchars($hospitalName) . '</td>
          </tr>
          <tr>
            <td style="color: #64748B; font-weight: bold;">Request Details:</td>
            <td style="color: #0F172A;">' . htmlspecialchars($reason) . '</td>
          </tr>
        </table>
      </div>
      <p style="text-align: center; margin-top: 20px;">
        <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 12px 26px; border-radius: 8px; font-weight: bold; font-size: 14px; display: inline-block;">Open Control Room & Dispatch Staff</a>
      </p>
    ';

    $subject = "🚨 [$badgeTitle] $patientName - $caseNumber ($hospitalName)";
    $html = buildAbhayamEmailTemplate($badgeTitle, $badgeColor, "New Healthcare Request Triggered", $content);
    $res = sendAbhayamMail($to, $subject, $html);
    echo json_encode($res);
    exit();
}

// ─────────────────────── EMAIL 1: WELCOME EMAIL (ONLY) ───────────────────────
if ((matchRoute($uri, '/mail/welcome_user') || matchRoute($uri, '/mail/welcome')) && empty($body['password']) && $method === 'POST') {
    $to = $body['to'] ?? '';
    $fullName = $body['full_name'] ?? 'Member';
    $phone = $body['phone'] ?? '';
    $role = $body['role'] ?? 'Member';

    $content = '
      <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars(trim($fullName) !== '' ? $fullName : 'Member') . '</strong>,</p>
      <p style="margin: 0 0 14px 0; font-size: 15px; line-height: 1.7;">A very warm welcome to <strong>ABHAYAM Elder Healthcare & Support Network</strong> (Bhuvana Dharmam Trust).</p>
      <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">We are dedicated to providing compassionate, reliable, and prompt healthcare support for senior citizens and their loved ones.</p>
      <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
        <tr>
          <td bgcolor="#F8FAFC" style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 20px 22px;">
            <p style="margin: 0 0 12px 0; font-weight: 800; color: #1E40AF; font-size: 14.5px;">Services Available on ABHAYAM:</p>
            <ul style="margin: 0; padding-left: 20px; color: #334155; font-size: 14px; line-height: 1.9;">
              <li><strong>Emergency SOS</strong> &mdash; Immediate one-touch emergency response</li>
              <li><strong>Hospital OP &amp; IP Care</strong> &mdash; End-to-end guidance at partner hospitals</li>
              <li><strong>Dedicated Field Executives &amp; Volunteers</strong> assistance</li>
              <li><strong>Doctor Tele-Consultations</strong> &amp; specialized medical advice</li>
            </ul>
          </td>
        </tr>
      </table>
      <p style="margin: 18px 0 0 0; font-size: 14px; color: #475569; line-height: 1.7;">Registered Mobile Number: <strong>' . htmlspecialchars($phone) . '</strong></p>
      <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
        <tr>
          <td align="center" style="padding: 24px 0 4px 0;">
            <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App</a>
          </td>
        </tr>
      </table>
    ';

    $subject = "🎉 Welcome to ABHAYAM Elder Care & Support Network - $fullName";
    $html = buildAbhayamEmailTemplate('WELCOME', '#16A34A', "Welcome to ABHAYAM", $content);
    $res = sendAbhayamMail($to, $subject, $html, $fullName);

    // Also send WhatsApp Welcome (matches approved template abhayam_welcome_beneficiary)
    if (!empty($phone)) {
        $benCode = 'BEN-' . date('Y');
        try {
            $bStmt = $pdo->prepare("SELECT beneficiary_code FROM beneficiaries WHERE id = ? OR id = (SELECT id FROM profiles WHERE phone = ? LIMIT 1)");
            $bStmt->execute([$phone, $phone]);
            $bRow = $bStmt->fetch();
            if (!empty($bRow['beneficiary_code'])) $benCode = $bRow['beneficiary_code'];
        } catch (Exception $e) {}

        $welcomeWaMsg = "Welcome to ABHAYAM Elder Care\n"
                      . "Dear " . ($fullName ?: 'Valued Member') . ",\n\n"
                      . "Thank you for registering with ABHAYAM Elder Healthcare & Support Network.\n\n"
                      . "Your registration is complete:\n"
                      . "• Beneficiary Name: " . ($fullName ?: 'Valued Member') . "\n"
                      . "• Registered Mobile: " . $phone . "\n"
                      . "• Membership ID: " . $benCode . "\n\n"
                      . "You can now access Emergency REQ, hospital coordination, and elder care services anytime.\n"
                      . "24/7 Helpline: +91 95146 92026 | ABHAYAM Foundation";
        triggerBeneficiaryWelcomeWhatsApp($pdo, (string)$phone);
    }

    echo json_encode($res);
    exit();
}

// ─────────────────────── EMAIL 2: DEDICATED LOGIN CREDENTIALS EMAIL ───────────────────────
if ((matchRoute($uri, '/mail/credentials') || (matchRoute($uri, '/mail/welcome') && !empty($body['password']))) && $method === 'POST') {
    $to = $body['to'] ?? '';
    $fullName = $body['full_name'] ?? 'Member';
    $role = $body['role'] ?? 'Member';
    $phone = $body['phone'] ?? '';
    $password = $body['password'] ?? '123456';

    $content = '
      <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars(trim($fullName) !== '' ? $fullName : 'Member') . '</strong>,</p>
      <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">Your official account has been created on the <strong>ABHAYAM Elder Healthcare Platform</strong> with the role of <strong>' . htmlspecialchars(ucfirst($role)) . '</strong>. Below are your secure login credentials:</p>
      <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
        <tr>
          <td bgcolor="#F8FAFC" style="background-color: #F8FAFC; border: 1.5px solid #CBD5E1; border-radius: 12px; padding: 20px 22px;">
            <table border="0" cellpadding="8" cellspacing="0" width="100%" style="font-size: 14.5px;">
              <tr>
                <td width="42%" style="color: #64748B; font-weight: 700;">Login Mobile</td>
                <td style="color: #0F172A; font-weight: 800; font-size: 15px;">' . htmlspecialchars($phone) . '</td>
              </tr>
              <tr>
                <td style="color: #64748B; font-weight: 700;">Temporary Password</td>
                <td style="color: #DC2626; font-weight: 900; font-size: 16px; letter-spacing: 1.5px;">' . htmlspecialchars($password) . '</td>
              </tr>
              <tr>
                <td style="color: #64748B; font-weight: 700;">Assigned Role</td>
                <td style="color: #1E40AF; font-weight: 800;">' . htmlspecialchars(ucfirst($role)) . '</td>
              </tr>
              <tr>
                <td style="color: #64748B; font-weight: 700;">Access Portal</td>
                <td><a href="https://app.abhayam.in" style="color: #1E40AF; font-weight: 700; text-decoration: none;">https://app.abhayam.in</a></td>
              </tr>
            </table>
          </td>
        </tr>
      </table>
      <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
        <tr>
          <td align="center" style="padding: 26px 0 6px 0;">
            <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App</a>
          </td>
        </tr>
      </table>
      <p style="font-size: 13px; color: #64748B; margin: 16px 0 0 0; line-height: 1.6;"><strong>🔒 Security Advisory:</strong> For your protection, please change this temporary password after your initial login.</p>
    ';

    $subject = "🔐 Your ABHAYAM Account Login Credentials - $fullName";
    $html = buildAbhayamEmailTemplate('ACCOUNT CREDENTIALS', '#1E40AF', "Your ABHAYAM Login Credentials", $content);
    $res = sendAbhayamMail($to, $subject, $html, $fullName);
    echo json_encode($res);
    exit();
}

if (matchRoute($uri, '/diagnostic/db') && $method === 'GET') {
    $contacts = $pdo->query("SELECT * FROM emergency_contacts")->fetchAll();
    $profiles = $pdo->query("SELECT id, full_name, phone, role, hospital_id, hospital_name FROM profiles")->fetchAll();
    $volunteers = $pdo->query("SELECT * FROM volunteers")->fetchAll();
    echo json_encode(["contacts" => $contacts, "profiles" => $profiles, "volunteers" => $volunteers]);
    exit();
}

// ─────────────────────── ADMIN DATA WIPE (PRESERVES ADMIN PROFILES) ───────────────────────
if ((matchRoute($uri, '/admin/wipe_non_admin_data') || matchRoute($uri, '/admin/clear_all')) && ($method === 'POST' || $method === 'GET')) {
    $pdo->exec("TRUNCATE TABLE case_updates");
    $pdo->exec("TRUNCATE TABLE sos_cases");
    $pdo->exec("TRUNCATE TABLE emergency_contacts");
    $pdo->exec("TRUNCATE TABLE beneficiaries");
    $pdo->exec("TRUNCATE TABLE payments");
    $pdo->exec("TRUNCATE TABLE notifications");
    $pdo->exec("TRUNCATE TABLE user_sessions");
    
    $stmt = $pdo->prepare("DELETE FROM profiles WHERE role != 'admin' AND phone != '9999999999'");
    $stmt->execute();

    // Ensure Admin profile exists
    $adminStmt = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, email, role, password) VALUES ('admin_9999999999', 'ABHAYAM Admin', '9999999999', 'admin@abhayam.in', 'admin', '999999') ON DUPLICATE KEY UPDATE role = 'admin', password = '999999'");
    $adminStmt->execute();
    
    $pdo->exec("DELETE FROM volunteers WHERE role != 'admin'");

    echo json_encode([
        "success" => true,
        "message" => "All non-admin data wiped successfully from app.abhayam.in! Admin profiles preserved."
    ]);
    exit();
}

// ─────────────────────── ADMIN CREDENTIALS CRUD ───────────────────────
if (matchRoute($uri, '/admin/credentials') || matchRoute($uri, '/rest/admin/credentials') || (isset($_GET['action']) && in_array($_GET['action'], ['get_admin_credentials', 'create_admin_credential', 'update_admin_credential', 'delete_admin_credential']))) {
    $action = $_GET['action'] ?? '';
    
    // 1. GET ALL ADMINS
    if ($method === 'GET' || $action === 'get_admin_credentials') {
        $stmt = $pdo->query("SELECT id, full_name, username, phone, email, role, password, is_active, created_at FROM profiles WHERE role IN ('admin', 'super_admin', 'superadmin') ORDER BY created_at ASC");
        echo json_encode($stmt->fetchAll(PDO::FETCH_ASSOC));
        exit();
    }

    // 2. CREATE ADMIN
    if (($method === 'POST' && (empty($action) || $action === 'create_admin_credential')) && empty($body['id'])) {
        $fullName = trim($body['full_name'] ?? '');
        $username = strtolower(trim($body['username'] ?? ''));
        $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
        $email = trim($body['email'] ?? '');
        $password = trim($body['password'] ?? '');

        if (empty($fullName)) {
            http_response_code(400);
            echo json_encode(["error" => "Admin full name is required."]);
            exit();
        }
        if (empty($username) || strlen($username) < 3) {
            http_response_code(400);
            echo json_encode(["error" => "Username must be at least 3 characters."]);
            exit();
        }
        if (!preg_match('/^[a-zA-Z0-9_.-]+$/', $username)) {
            http_response_code(400);
            echo json_encode(["error" => "Username can only contain letters, numbers, underscores and dots."]);
            exit();
        }
        if (empty($password) || strlen($password) < 4) {
            http_response_code(400);
            echo json_encode(["error" => "Password must be at least 4 characters."]);
            exit();
        }

        // Check unique username
        $check = $pdo->prepare("SELECT id FROM profiles WHERE LOWER(username) = LOWER(?) LIMIT 1");
        $check->execute([$username]);
        if ($check->fetch()) {
            http_response_code(400);
            echo json_encode(["error" => "Username '$username' is already taken. Please choose another."]);
            exit();
        }

        // Check phone if provided
        if (!empty($phone)) {
            $checkPhone = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? LIMIT 1");
            $checkPhone->execute([$phone]);
            if ($checkPhone->fetch()) {
                http_response_code(400);
                echo json_encode(["error" => "Mobile number $phone is already registered with another account."]);
                exit();
            }
        }

        $id = 'admin_' . bin2hex(random_bytes(6));
        $now = gmdate('Y-m-d H:i:s');
        $stmt = $pdo->prepare("INSERT INTO profiles (id, full_name, username, phone, email, role, password, is_active, created_at) VALUES (?, ?, ?, ?, ?, 'admin', ?, 1, ?)");
        $stmt->execute([
            $id,
            $fullName,
            $username,
            !empty($phone) ? $phone : null,
            !empty($email) ? $email : null,
            $password,
            $now,
        ]);

        $newAdmin = $pdo->prepare("SELECT id, full_name, username, phone, email, role, password, is_active, created_at FROM profiles WHERE id = ?");
        $newAdmin->execute([$id]);
        echo json_encode([
            "success" => true,
            "message" => "Admin account '$username' created successfully.",
            "profile" => $newAdmin->fetch(PDO::FETCH_ASSOC),
        ]);
        exit();
    }

    // 3. UPDATE ADMIN
    if ($method === 'PUT' || $method === 'PATCH' || ($method === 'POST' && ($action === 'update_admin_credential' || !empty($body['id'])))) {
        $id = trim($body['id'] ?? $_GET['id'] ?? '');
        if (empty($id)) {
            http_response_code(400);
            echo json_encode(["error" => "Admin ID is required."]);
            exit();
        }
        $fullName = trim($body['full_name'] ?? '');
        $username = strtolower(trim($body['username'] ?? ''));
        $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
        $email = trim($body['email'] ?? '');
        $password = trim($body['password'] ?? '');

        // Verify admin exists
        $stmt = $pdo->prepare("SELECT * FROM profiles WHERE id = ? AND role IN ('admin', 'super_admin', 'superadmin')");
        $stmt->execute([$id]);
        $existing = $stmt->fetch();
        if (!$existing) {
            http_response_code(404);
            echo json_encode(["error" => "Admin user not found."]);
            exit();
        }

        if (!empty($username)) {
            if (strlen($username) < 3 || !preg_match('/^[a-zA-Z0-9_.-]+$/', $username)) {
                http_response_code(400);
                echo json_encode(["error" => "Username must be at least 3 valid characters."]);
                exit();
            }
            $check = $pdo->prepare("SELECT id FROM profiles WHERE LOWER(username) = LOWER(?) AND id != ? LIMIT 1");
            $check->execute([$username, $id]);
            if ($check->fetch()) {
                http_response_code(400);
                echo json_encode(["error" => "Username '$username' is already taken by another account."]);
                exit();
            }
        }

        if (!empty($phone)) {
            $checkPhone = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? AND id != ? LIMIT 1");
            $checkPhone->execute([$phone, $id]);
            if ($checkPhone->fetch()) {
                http_response_code(400);
                echo json_encode(["error" => "Mobile number $phone is already used by another account."]);
                exit();
            }
        }

        $fields = [];
        $params = [];
        if (!empty($fullName)) { $fields[] = "full_name = ?"; $params[] = $fullName; }
        if (!empty($username)) { $fields[] = "username = ?"; $params[] = $username; }
        if ($phone !== '') { $fields[] = "phone = ?"; $params[] = !empty($phone) ? $phone : null; }
        if ($email !== '') { $fields[] = "email = ?"; $params[] = !empty($email) ? $email : null; }
        if (!empty($password)) { $fields[] = "password = ?"; $params[] = $password; }

        if (!empty($fields)) {
            $params[] = $id;
            $pdo->prepare("UPDATE profiles SET " . implode(", ", $fields) . " WHERE id = ?")->execute($params);
        }

        $updated = $pdo->prepare("SELECT id, full_name, username, phone, email, role, password, is_active, created_at FROM profiles WHERE id = ?");
        $updated->execute([$id]);
        echo json_encode([
            "success" => true,
            "message" => "Admin account updated successfully.",
            "profile" => $updated->fetch(PDO::FETCH_ASSOC),
        ]);
        exit();
    }

    // 4. DELETE ADMIN
    if ($method === 'DELETE' || ($method === 'POST' && $action === 'delete_admin_credential')) {
        $id = trim($_GET['id'] ?? $body['id'] ?? '');
        if (empty($id)) {
            http_response_code(400);
            echo json_encode(["error" => "Admin ID is required."]);
            exit();
        }

        $count = (int)$pdo->query("SELECT COUNT(*) FROM profiles WHERE role IN ('admin', 'super_admin', 'superadmin')")->fetchColumn();
        if ($count <= 1) {
            http_response_code(400);
            echo json_encode(["error" => "Cannot delete the only remaining administrator account."]);
            exit();
        }

        $del = $pdo->prepare("DELETE FROM profiles WHERE id = ? AND role IN ('admin', 'super_admin', 'superadmin')");
        $del->execute([$id]);
        echo json_encode(["success" => true, "message" => "Admin account deleted successfully."]);
        exit();
    }
}

// ─────────────────────── AUTH REGISTRATION ───────────────────────
if (matchRoute($uri, '/auth/register') && $method === 'POST') {
    $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
    $role = $body['role'] ?? 'beneficiary';
    $password = !empty($body['password']) ? $body['password'] : '123456';
    $fullName = $body['full_name'] ?? 'User';
    $vtype = $body['volunteer_type'] ?? null;
    $id = $body['id'] ?? ("user_" . time());
    $photoUrl = optimizeAndSavePhoto($body['photo_url'] ?? null, $id);

    $email = $body['email'] ?? null;
    $address = $body['address'] ?? null;

    if (empty($phone)) {
        http_response_code(400);
        echo json_encode(["error" => "Phone number is required."]);
        exit();
    }

    // Check if user already exists
    $stmt = $pdo->prepare("SELECT id, role, full_name FROM profiles WHERE phone = ? LIMIT 1");
    $stmt->execute([$phone]);
    $existing = $stmt->fetch();
    if ($existing) {
        $staffRoles = ['volunteer', 'field_executive', 'field_exec', 'coordinator', 'admin', 'secretary'];
        $existingRole = strtolower($existing['role'] ?? '');
        $targetRole = strtolower($role ?? '');

        if ($targetRole === 'beneficiary' && in_array($existingRole, $staffRoles)) {
            http_response_code(409);
            $staffTitle = ($existingRole === 'field_exec' || $existingRole === 'field_executive') ? 'Field Executive' : ucfirst($existingRole);
            echo json_encode([
                "error" => "Phone number belongs to {$staffTitle} \"{$existing['full_name']}\". A Volunteer / Field Executive / Coordinator cannot be registered as a Beneficiary."
            ]);
            exit();
        }

        if (in_array($targetRole, $staffRoles) && $existingRole === 'beneficiary') {
            http_response_code(409);
            echo json_encode([
                "error" => "Phone number belongs to Beneficiary \"{$existing['full_name']}\". A Beneficiary cannot be registered as a Volunteer / Field Executive / Coordinator."
            ]);
            exit();
        }

        $id = $existing['id'];
        $stmt = $pdo->prepare("UPDATE profiles SET full_name = ?, email = COALESCE(NULLIF(?, ''), email), role = ?, volunteer_type = ?, address = COALESCE(NULLIF(?, ''), address), photo_url = COALESCE(NULLIF(?, ''), photo_url), password = ? WHERE id = ?");
        $stmt->execute([$fullName, $email, $role, $vtype, $address, $photoUrl, $password, $id]);
    } else {
        // Insert new profile
        $stmt = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, email, role, volunteer_type, address, photo_url, password) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)");
        $stmt->execute([$id, $fullName, $phone, $email, $role, $vtype, $address, $photoUrl, $password]);
    }

    // If role is beneficiary, ensure entry in beneficiaries table with unique sequential beneficiary_code
    if ($role === 'beneficiary') {
        try {
            $stmt = $pdo->prepare("SELECT beneficiary_code FROM beneficiaries WHERE id = ?");
            $stmt->execute([$id]);
            $bRow = $stmt->fetch();
            $benCode = $bRow['beneficiary_code'] ?? '';
            if (empty($benCode)) {
                $cStmt = $pdo->query("SELECT MAX(CAST(SUBSTRING_INDEX(beneficiary_code, '-', -1) AS UNSIGNED)) AS max_num FROM beneficiaries WHERE beneficiary_code LIKE 'BEN-%'");
                $maxNum = ($cStmt ? ($cStmt->fetch()['max_num'] ?? 0) : 0) + 1;
                $benCode = "BEN-" . date("Y") . "-" . str_pad($maxNum, 4, "0", STR_PAD_LEFT);
                $pdo->prepare("INSERT INTO beneficiaries (id, beneficiary_code) VALUES (?, ?) ON DUPLICATE KEY UPDATE beneficiary_code = COALESCE(NULLIF(beneficiary_code, ''), VALUES(beneficiary_code))")
                    ->execute([$id, $benCode]);
            }
        } catch (Exception $e) {}
    }

    $tok = issuePushSession($pdo, $id);
    $authResponse = json_encode([
        "token" => $tok,
        "token_type" => "bearer",
        "profile" => [
            "id" => $id,
            "full_name" => $fullName,
            "phone" => $phone,
            "email" => $email,
            "role" => $role,
            "volunteer_type" => $vtype,
            "photo_url" => $photoUrl
        ]
    ]);

    // Attempt the beneficiary welcome; provider acceptance is not delivery proof.
    if ($role === 'beneficiary') {
        triggerBeneficiaryWelcomeWhatsApp($pdo, $id, $phone, $fullName, $benCode ?? null);
    notifyAllCoordinators($pdo, '👤 New Beneficiary Registered', "New beneficiary {$fullName} ({$phone}) registered on ABHAYAM.", ['type' => 'new_user', 'user_id' => $id]);
    }

    sendImmediateResponseAndContinue($authResponse);

    // Send Welcome Email
    if (!empty($email)) {
        try {
            $isStaffCreated = !empty($body['created_by']) && ($body['created_by'] === 'admin' || $body['created_by'] === 'coordinator' || !empty($body['send_credentials']));
            
            if ($isStaffCreated) {
                // Admin or Coordinator created the account -> Include Login Username & Password
                $welcomeContent = '
                  <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars(trim($fullName) !== '' ? $fullName : 'Member') . '</strong>,</p>
                  <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">Your account has been created by the <strong>ABHAYAM Administration Team</strong> as a <strong>' . htmlspecialchars(ucfirst(str_replace('_', ' ', $role))) . '</strong>. Here are your login details:</p>
                  <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
                    <tr>
                      <td bgcolor="#F8FAFC" style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 20px 22px;">
                        <table border="0" cellpadding="7" cellspacing="0" width="100%" style="font-size: 14.5px;">
                          <tr>
                            <td width="44%" style="color: #64748B; font-weight: 700;">Login Mobile</td>
                            <td style="color: #0F172A; font-weight: 800;">' . htmlspecialchars($phone) . '</td>
                          </tr>
                          <tr>
                            <td style="color: #64748B; font-weight: 700;">Temporary Password</td>
                            <td style="color: #DC2626; font-weight: 800; letter-spacing: 1px;">' . htmlspecialchars($password) . '</td>
                          </tr>
                          <tr>
                            <td style="color: #64748B; font-weight: 700;">Assigned Role</td>
                            <td style="color: #1E40AF; font-weight: 800;">' . htmlspecialchars(ucfirst(str_replace('_', ' ', $role))) . '</td>
                          </tr>
                          <tr>
                            <td style="color: #64748B; font-weight: 700;">Portal</td>
                            <td><a href="https://app.abhayam.in" style="color: #1E40AF; font-weight: 700; text-decoration: none;">app.abhayam.in</a></td>
                          </tr>
                        </table>
                      </td>
                    </tr>
                  </table>
                  <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
                    <tr>
                      <td align="center" style="padding: 26px 0 4px 0;">
                        <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App</a>
                      </td>
                    </tr>
                  </table>
                  <p style="font-size: 13px; color: #64748B; margin: 16px 0 0 0; line-height: 1.6;">For your security, please change this temporary password after your first login.</p>
                ';
                $welcomeHtml = buildAbhayamEmailTemplate('ACCOUNT CREDENTIALS', '#1E40AF', "Your ABHAYAM Login Details", $welcomeContent);
                sendAbhayamMail($email, "Welcome to ABHAYAM - Account Credentials", $welcomeHtml, $fullName);
            } else {
                // User self-registered on the app -> Send warm Welcome without password
                $welcomeContent = '
                  <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . htmlspecialchars(trim($fullName) !== '' ? $fullName : 'Member') . '</strong>,</p>
                  <p style="margin: 0 0 14px 0; font-size: 15px; line-height: 1.7;">Welcome to <strong>ABHAYAM</strong> Elder Healthcare & Support Network. Your registration has been completed successfully.</p>
                  <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">You can now access elder healthcare and emergency services by logging in with your registered mobile number: <strong>' . htmlspecialchars($phone) . '</strong>.</p>
                  <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
                    <tr>
                      <td bgcolor="#F8FAFC" style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 20px 22px;">
                        <p style="margin: 0 0 12px 0; font-weight: 800; color: #1E40AF; font-size: 14.5px;">Services Available on ABHAYAM</p>
                        <ul style="margin: 0; padding-left: 20px; color: #334155; font-size: 14px; line-height: 1.9;">
                          <li><strong>Emergency SOS</strong> &mdash; one-touch dispatch</li>
                          <li><strong>Hospital OP &amp; IP</strong> &mdash; guidance &amp; coordination</li>
                          <li><strong>Field Executive &amp; Volunteer</strong> assistance at partner hospitals</li>
                          <li><strong>Doctor Tele-Consultation</strong> &amp; specialist advice</li>
                        </ul>
                      </td>
                    </tr>
                  </table>
                  <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
                    <tr>
                      <td align="center" style="padding: 26px 0 4px 0;">
                        <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">Open ABHAYAM App</a>
                      </td>
                    </tr>
                  </table>
                ';
                $welcomeHtml = buildAbhayamEmailTemplate('WELCOME', '#16A34A', "Welcome to ABHAYAM Elder Care Network", $welcomeContent);
                sendAbhayamMail($email, "Welcome to ABHAYAM - Registration Successful", $welcomeHtml, $fullName);
            }
        } catch (Exception $e) {}
    }

    if (!headers_sent()) {
        header('Content-Type: application/json');
        echo $authResponse;
    }
    exit();
}

// ─────────────────────── AUTH FORGOT & RESET PASSWORD ───────────────────────
if (matchRoute($uri, '/auth/forgot_password') && $method === 'POST') {
    $identifier = trim($body['email'] ?? $body['identifier'] ?? $body['phone'] ?? '');
    $customEmail = trim($body['email'] ?? '');
    $cleanPhone = preg_replace('/\D/', '', $identifier);
    
    // Search profile by email (case-insensitive) or phone
    $stmt = $pdo->prepare("SELECT id, full_name, phone, email, is_active FROM profiles WHERE (email != '' AND LOWER(email) = LOWER(?)) OR (email != '' AND LOWER(email) = LOWER(?)) OR (phone != '' AND phone = ?) LIMIT 1");
    $stmt->execute([$customEmail !== '' ? $customEmail : $identifier, $identifier, $cleanPhone]);
    $p = $stmt->fetch();
    
    if (!$p) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ This account does not exist or has been deleted. Please check the spelling or register for a new account."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    if (isset($p['is_active']) && ($p['is_active'] === 0 || $p['is_active'] === '0' || $p['is_active'] === false)) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ This account has been deactivated or deleted. Please contact your coordinator or register again."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    $targetEmail = !empty($p['email']) ? $p['email'] : (!empty($customEmail) ? $customEmail : '');
    
    if (empty($targetEmail)) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ No email address is linked to this account. Please contact your coordinator."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    $userId = $p['id'];
    $fullName = $p['full_name'] ?? 'ABHAYAM User';
    $userPhone = $p['phone'] ?? $cleanPhone;

    $otp = (string)rand(100000, 999999);
    $expires = date('Y-m-d H:i:s', time() + 900); // 15 mins

    // Update profile with OTP & targetEmail
    $pdo->prepare("UPDATE profiles SET password_reset_otp = ?, password_reset_expires = ?, email = ? WHERE id = ?")
        ->execute([$otp, $expires, $targetEmail, $p['id']]);

    // Send OTP email
    $accLabel = "Account: <strong>" . htmlspecialchars($targetEmail) . "</strong>";

    $greetName = trim($fullName) !== '' ? htmlspecialchars($fullName) : 'Member';
    $otpContent = '
      <p style="margin: 0 0 14px 0; font-size: 15px;">Dear <strong>' . $greetName . '</strong>,</p>
      <p style="margin: 0 0 18px 0; font-size: 15px; line-height: 1.7;">We received a request to reset the password for your <strong>ABHAYAM</strong> account (' . $accLabel . '). Use the verification code below to continue.</p>
      <table border="0" cellpadding="0" cellspacing="0" width="100%" role="presentation">
        <tr>
          <td align="center" bgcolor="#FEF2F2" style="background-color: #FEF2F2; border: 1.5px solid #FECACA; border-radius: 14px; padding: 24px 16px;">
            <p style="font-size: 12px; color: #991B1B; font-weight: 800; text-transform: uppercase; letter-spacing: 1.5px; margin: 0 0 14px 0;">Your 6-Digit Reset Code</p>
            <table border="0" cellpadding="0" cellspacing="0" align="center" role="presentation">
              <tr>
                <td align="center" bgcolor="#FFFFFF" style="background-color: #FFFFFF; border-radius: 10px; padding: 14px 26px; border: 1px dashed #DC2626;">
                  <span style="font-size: 38px; font-weight: 900; color: #DC2626; letter-spacing: 10px; font-family: \'Courier New\', monospace; line-height: 1;">' . $otp . '</span>
                </td>
              </tr>
            </table>
            <p style="font-size: 12px; color: #64748B; font-weight: 600; margin: 16px 0 0 0;">&#9203; Valid for 15 minutes &middot; Do not share this code</p>
          </td>
        </tr>
      </table>
      <p style="font-size: 13.5px; color: #64748B; margin: 18px 0 0 0; line-height: 1.6;">If you did not request this password reset, please ignore this email or contact support immediately.</p>
    ';
    $otpHtml = buildAbhayamEmailTemplate('SECURITY ALERT', '#DC2626', "Password Reset Verification Code", $otpContent);
    sendAbhayamMail($targetEmail, "ABHAYAM Password Reset OTP: $otp", $otpHtml, $fullName);

    // Mask email for display e.g. b***@gmail.com
    $parts = explode('@', $targetEmail);
    $masked = substr($parts[0], 0, 1) . '***@' . ($parts[1] ?? 'email.com');

    echo json_encode([
        "success" => true,
        "message" => "OTP sent to your email",
        "masked_email" => $masked,
        "email" => $targetEmail
    ], JSON_UNESCAPED_UNICODE);
    exit();
}

if (matchRoute($uri, '/auth/reset_password') && $method === 'POST') {
    $identifier = trim($body['email'] ?? $body['identifier'] ?? $body['phone'] ?? '');
    $customEmail = trim($body['email'] ?? '');
    $cleanPhone = preg_replace('/\D/', '', $identifier);
    $otp = trim($body['otp'] ?? '');
    $newPassword = $body['new_password'] ?? '';

    if (empty($otp) || empty($newPassword)) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ OTP and new password are required."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    $stmt = $pdo->prepare("SELECT id, role, full_name, phone, email, is_active, password_reset_otp, password_reset_expires FROM profiles WHERE (email != '' AND (LOWER(email) = LOWER(?) OR LOWER(email) = LOWER(?))) OR (phone != '' AND (phone = ? OR phone = ?)) LIMIT 1");
    $stmt->execute([$identifier, $customEmail, $identifier, $cleanPhone]);
    $p = $stmt->fetch();

    if (!$p) {
        http_response_code(404);
        echo json_encode(["error" => "⚠️ This Email Address is not registered. Please verify your email."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    if (isset($p['is_active']) && ($p['is_active'] === 0 || $p['is_active'] === '0' || $p['is_active'] === false)) {
        http_response_code(403);
        echo json_encode(["error" => "⚠️ This account has been deactivated or archived. Please contact your coordinator."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    if (empty($p['password_reset_otp']) || trim($p['password_reset_otp']) !== $otp) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ Invalid OTP code. Please check your email and enter the 6-digit code."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    if (!empty($p['password_reset_expires']) && strtotime($p['password_reset_expires']) < time()) {
        http_response_code(400);
        echo json_encode(["error" => "⚠️ OTP code has expired. Please request a new code."], JSON_UNESCAPED_UNICODE);
        exit();
    }

    // Update password and clear OTP
    $pdo->prepare("UPDATE profiles SET password = ?, password_reset_otp = NULL, password_reset_expires = NULL WHERE id = ?")->execute([$newPassword, $p['id']]);

    echo json_encode(["success" => true, "message" => "Password reset successfully. You can now login with your new password."], JSON_UNESCAPED_UNICODE);
    exit();
}

if (matchRoute($uri, '/auth/update_password') && $method === 'POST') {
    $id = trim($body['id'] ?? '');
    $phone = trim($body['phone'] ?? '');
    $rawIdentifier = $phone ?: $id;
    $cleanPhone = preg_replace('/\D/', '', $rawIdentifier);
    $last10 = strlen($cleanPhone) >= 10 ? substr($cleanPhone, -10) : $cleanPhone;
    $with91 = "91" . $last10;
    $withPlus91 = "+91" . $last10;
    $withZero = "0" . $last10;
    $newPassword = trim($body['password'] ?? $body['new_password'] ?? '');

    if (empty($newPassword)) {
        http_response_code(400);
        echo json_encode(["error" => "New password is required."]);
        exit();
    }

    $sql = "SELECT p.id, p.role, p.phone, p.full_name 
            FROM profiles p 
            LEFT JOIN beneficiaries b ON p.id = b.id 
            WHERE (p.id != '' AND (p.id = ? OR p.id = ?)) 
               OR (p.phone != '' AND (p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone LIKE ?))
               OR (p.email != '' AND LOWER(p.email) = LOWER(?))
               OR (b.beneficiary_code IS NOT NULL AND (LOWER(b.beneficiary_code) = LOWER(?) OR b.beneficiary_code LIKE ?))
            LIMIT 1";

    $stmt = $pdo->prepare($sql);
    $stmt->execute([
        $id, $rawIdentifier,
        $phone, $cleanPhone, $last10, $with91, $withPlus91, $withZero, "%$last10",
        $rawIdentifier,
        $rawIdentifier, "%" . ($cleanPhone ?: $rawIdentifier)
    ]);
    $p = $stmt->fetch();

    if ($p) {
        $invSession = $body['last_session_id'] ?? ('sess_inv_' . time());
        $pdo->prepare("UPDATE profiles SET password = ?, last_session_id = ? WHERE id = ?")->execute([$newPassword, $invSession, $p['id']]);
        echo json_encode([
            "success" => true,
            "message" => "Password updated successfully. Existing user sessions invalidated.",
            "id" => $p['id'],
            "phone" => $p['phone'],
            "full_name" => $p['full_name'],
            "role" => $p['role']
        ]);
    } else {
        http_response_code(404);
        echo json_encode(["error" => "Account not found."]);
    }
    exit();
}


// ─────────────────────── AUTH LOGIN ───────────────────────
if (matchRoute($uri, '/auth/login') && $method === 'POST') {
    $rawIdentifier = trim($body['phone'] ?? $body['identifier'] ?? $body['email'] ?? '');
    $password = trim($body['password'] ?? '');

    if (empty($rawIdentifier) || empty($password)) {
        http_response_code(400);
        echo json_encode(["error" => "Phone number / ID and password are required."]);
        exit();
    }

    $cleanPhone = preg_replace('/\D/', '', $rawIdentifier);
    $has10Digits = (strlen($cleanPhone) >= 10);
    $last10 = $has10Digits ? substr($cleanPhone, -10) : '';
    $with91 = $has10Digits ? "91" . $last10 : '';
    $withPlus91 = $has10Digits ? "+91" . $last10 : '';
    $withZero = $has10Digits ? "0" . $last10 : '';

    // Dynamically build SQL conditions based on identifier type
    $conds = [];
    $params = [];

    if ($has10Digits) {
        $conds[] = "(p.phone != '' AND (p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone = ? OR p.phone LIKE ?))";
        array_push($params, $rawIdentifier, $cleanPhone, $last10, $with91, $withPlus91, "%$last10");
    } else if (!empty($cleanPhone)) {
        $conds[] = "(p.phone != '' AND (p.phone = ? OR p.phone = ?))";
        array_push($params, $rawIdentifier, $cleanPhone);
    }

    if (strpos($rawIdentifier, '@') !== false) {
        $conds[] = "(p.email != '' AND LOWER(p.email) = LOWER(?))";
        $params[] = $rawIdentifier;
    }

    if (!empty($rawIdentifier)) {
        $conds[] = "(p.username IS NOT NULL AND p.username != '' AND LOWER(p.username) = LOWER(?))";
        $params[] = $rawIdentifier;
    }

    if (!empty($rawIdentifier)) {
        $conds[] = "(p.id != '' AND (p.id = ? OR p.id = ?))";
        array_push($params, $rawIdentifier, "user_" . ($has10Digits ? $last10 : $cleanPhone));
    }

    $isBenCodeSearch = (strpos(strtoupper($rawIdentifier), 'BEN') === 0 || strpos(strtoupper($rawIdentifier), 'ABH') === 0);
    if ($isBenCodeSearch) {
        $conds[] = "(b.beneficiary_code IS NOT NULL AND (LOWER(b.beneficiary_code) = LOWER(?) OR b.beneficiary_code LIKE ?))";
        array_push($params, $rawIdentifier, "%$rawIdentifier%");
    }

    $sql = "SELECT p.*, b.beneficiary_code 
            FROM profiles p 
            LEFT JOIN beneficiaries b ON p.id = b.id 
            WHERE (" . implode(" OR ", $conds) . ")
            LIMIT 1";

    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    $p = $stmt->fetch();

    if ($p) {
        if (enrollmentManaged($pdo, $p['id']) && !enrollmentLoginAllowed($p, $password)) {
            enrollmentFail(401, 'A valid mobile number and verified login password are required. Contact your Coordinator.');
        }
        $dbPass = trim($p['password'] ?? '');
        $role = strtolower($p['role'] ?? 'beneficiary');

        // Password matching rules:
        // 1. Password matches dbPass exactly
        // 2. dbPass is empty or unset, and default '123456' is entered
        // 3. Role is beneficiary or nominee: allow '123456' as universal fallback default password
        $isMatch = password_verify($password, $dbPass) || ($dbPass === $password)
                || (empty($dbPass) && $password === '123456')
                || ($role === 'beneficiary' && ($password === '123456' || $dbPass === '123456' || empty($dbPass)))
                || ($role === 'nominee' && ($password === '123456' || empty($dbPass)));

        if (!$isMatch) {
            http_response_code(401);
            echo json_encode(["error" => "Incorrect password. Please check your password and try again."]);
            exit();
        }

        $tok = issuePushSession($pdo, $p['id']);
        $sessionId = "sess_" . time() . "_" . rand(1000, 9999);
        try {
            $pdo->prepare("UPDATE profiles SET last_session_id = ? WHERE id = ?")->execute([$sessionId, $p['id']]);
        } catch (Exception $e) {}

        $hospId = $p['hospital_id'] ?? null;
        $hospName = $p['hospital_name'] ?? null;
        $staffRoles = ['volunteer', 'field_executive', 'field_exec', 'field_executive_volunteer', 'both'];
        if (in_array(strtolower($p['role'] ?? ''), $staffRoles)) {
            try {
                $vStmt = $pdo->prepare("SELECT hospital_id FROM volunteers WHERE id = ? LIMIT 1");
                $vStmt->execute([$p['id']]);
                $vRow = $vStmt->fetch();
                if ($vRow && !empty($vRow['hospital_id'])) {
                    $hospId = $vRow['hospital_id'];
                }
            } catch (Exception $e) {}
        }

        if (!empty($hospId)) {
            try {
                $hospIds = array_filter(array_map('trim', explode(',', $hospId)));
                if (!empty($hospIds)) {
                    $hospListRaw = $pdo->query("SELECT id, name FROM hospitals")->fetchAll();
                    $hospLookup = [];
                    foreach ($hospListRaw as $hr) {
                        $hospLookup[trim($hr['id'])] = $hr['name'];
                        $hospLookup[trim($hr['name'])] = $hr['name'];
                    }
                    $nameList = [];
                    foreach ($hospIds as $hid) {
                        if (isset($hospLookup[$hid])) {
                            $nameList[] = $hospLookup[$hid];
                        } else if (!empty($hid) && strtolower($hid) !== 'unassigned') {
                            $nameList[] = $hid;
                        }
                    }
                    if (!empty($nameList)) {
                        $hospName = implode(', ', array_unique($nameList));
                    }
                }
            } catch (Exception $e) {}
        }

        echo json_encode([
            "token" => $tok,
            "token_type" => "bearer",
            "session_id" => $sessionId,
            "profile" => [
                "id" => $p['id'],
                "full_name" => $p['full_name'],
                "username" => $p['username'] ?? null,
                "phone" => $p['phone'],
                "email" => $p['email'] ?? null,
                "role" => $p['role'],
                "volunteer_type" => $p['volunteer_type'] ?? null,
                "photo_url" => $p['photo_url'] ?? null,
                "hospital_id" => $hospId,
                "hospital_name" => $hospName
            ]
        ]);
        exit();
    }

    // If not found in profiles, check if phone belongs to a registered emergency contact / nominee (only if phone has 10 digits)
    $ec = null;
    if ($has10Digits) {
        try {
            $ecStmt = $pdo->prepare("SELECT name, relationship FROM emergency_contacts WHERE (phone = ? OR phone = ? OR phone = ? OR phone LIKE ?) LIMIT 1");
            $ecStmt->execute([$rawIdentifier, $cleanPhone, $last10, "%$last10"]);
            $ec = $ecStmt->fetch();
        } catch (Exception $e) {}

        if (!$ec) {
            try {
                $bStmt = $pdo->prepare("SELECT nominee_name, nominee_relation FROM profiles WHERE (nominee_phone = ? OR nominee_phone = ? OR nominee_phone = ? OR nominee_phone LIKE ?) LIMIT 1");
                $bStmt->execute([$rawIdentifier, $cleanPhone, $last10, "%$last10"]);
                $bNom = $bStmt->fetch();
                if ($bNom) {
                    $ec = ['name' => $bNom['nominee_name'], 'relationship' => $bNom['nominee_relation']];
                }
            } catch (Exception $e) {}
        }
    }

    if ($ec) {
        $phoneToUse = !empty($last10) ? $last10 : $rawIdentifier;
        $nomName = !empty($ec['name']) ? $ec['name'] . ' (Nominee)' : 'Nominee User';
        $nomId = "nominee_" . $phoneToUse;
        $nomPwd = !empty($password) ? $password : '123456';
        try {
            $pdo->prepare("INSERT INTO profiles (id, full_name, phone, role, password) VALUES (?, ?, ?, 'nominee', ?) ON DUPLICATE KEY UPDATE role = 'nominee', password = IF(password IS NULL OR password = '', VALUES(password), password)")
                ->execute([$nomId, $nomName, $phoneToUse, $nomPwd]);
        } catch (Exception $e) {}

        $tok = issuePushSession($pdo, $nomId);
        $sessionId = "sess_" . time() . "_" . rand(1000, 9999);
        echo json_encode([
            "token" => $tok,
            "token_type" => "bearer",
            "session_id" => $sessionId,
            "profile" => [
                "id" => $nomId,
                "full_name" => $nomName,
                "phone" => $phoneToUse,
                "role" => "nominee",
                "volunteer_type" => null,
                "photo_url" => null
            ]
        ]);
        exit();
    }

    // User not found
    http_response_code(401);
    echo json_encode(["error" => "This mobile number or ID is not registered with ABHAYAM. Please check the number or contact your coordinator."]);
    exit();
}

// ─────────────────────── PROFILE DETAILS ───────────────────────
if (matchRoute($uri, '/profiles/me') && $method === 'GET') {
    echo json_encode([
        "id" => "beneficiary_1",
        "full_name" => "Beneficiary User",
        "phone" => "8870004020",
        "role" => "beneficiary"
    ]);
    exit();
}

if (matchRoute($uri, '/profiles') || matchRoute($uri, '/rest/profiles')) {
    if ($method === 'GET') {
        // Handle database filtering by id, phone, or email query parameters
        $id = null;
        if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        }
        $phone = null;
        if (isset($_GET['phone'])) {
            $phone = str_replace('eq.', '', $_GET['phone']);
        }
        $email = null;
        if (isset($_GET['email'])) {
            $email = str_replace('eq.', '', $_GET['email']);
        }
        $role = null;
        if (isset($_GET['role'])) {
            $role = str_replace('eq.', '', $_GET['role']);
        }

        if ($id !== null) {
            $stmt = $pdo->prepare("SELECT * FROM profiles WHERE id = ? LIMIT 1");
            $stmt->execute([$id]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else if ($phone !== null) {
            $cleanP = preg_replace('/\D/', '', $phone);
            $has10P = (strlen($cleanP) >= 10);
            $last10P = $has10P ? substr($cleanP, -10) : '';
            $with91P = $has10P ? "91" . $last10P : '';
            $withPlus91P = $has10P ? "+91" . $last10P : '';
            $withZeroP = $has10P ? "0" . $last10P : '';
            if ($has10P) {
                $stmt = $pdo->prepare("SELECT * FROM profiles WHERE phone = ? OR phone = ? OR phone = ? OR phone = ? OR phone = ? OR phone = ? OR phone LIKE ? LIMIT 1");
                $stmt->execute([$phone, $cleanP, $last10P, $with91P, $withPlus91P, $withZeroP, "%$last10P"]);
            } else {
                $stmt = $pdo->prepare("SELECT * FROM profiles WHERE phone = ? OR phone = ? LIMIT 1");
                $stmt->execute([$phone, $cleanP]);
            }
            echo json_encode($stmt->fetchAll());
            exit();
        } else if ($email !== null) {
            $stmt = $pdo->prepare("SELECT * FROM profiles WHERE email = ? LIMIT 1");
            $stmt->execute([$email]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else if ($role !== null) {
            $stmt = $pdo->prepare("SELECT p.id, p.full_name, p.phone, p.email, p.role, p.volunteer_type, p.address, p.photo_url, p.is_active, p.created_at, p.nominee_name, p.nominee_phone, p.nominee_relation, b.beneficiary_code, b.age, b.sex, b.blood_group, b.existing_diseases FROM profiles p LEFT JOIN beneficiaries b ON p.id = b.id WHERE p.role = ? ORDER BY p.created_at DESC");
            $stmt->execute([$role]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else if (!empty($_GET['q'])) {
            $q = '%' . trim($_GET['q']) . '%';
            $stmt = $pdo->prepare("SELECT p.id, p.full_name, p.phone, p.email, p.role, p.volunteer_type, p.address, p.photo_url, p.is_active, p.created_at, p.nominee_name, p.nominee_phone, p.nominee_relation, b.beneficiary_code, b.age, b.sex, b.blood_group, b.existing_diseases FROM profiles p LEFT JOIN beneficiaries b ON p.id = b.id WHERE (p.phone LIKE ? OR p.full_name LIKE ? OR b.beneficiary_code LIKE ?) ORDER BY p.created_at DESC LIMIT 30");
            $stmt->execute([$q, $q, $q]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else {
            $stmt = $pdo->query("SELECT p.id, p.full_name, p.phone, p.email, p.role, p.volunteer_type, p.address, p.photo_url, p.is_active, p.created_at, p.nominee_name, p.nominee_phone, p.nominee_relation, b.beneficiary_code, b.age, b.sex, b.blood_group, b.existing_diseases FROM profiles p LEFT JOIN beneficiaries b ON p.id = b.id ORDER BY p.created_at DESC");
            echo json_encode($stmt->fetchAll());
            exit();
        }
    }
    if ($method === 'POST' || $method === 'PATCH' || $method === 'PUT') {
        $id = trim($body['id'] ?? '');
        if (empty($id) && isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        }
        $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
        if (empty($phone) && isset($_GET['phone'])) {
            $phone = str_replace('eq.', '', $_GET['phone']);
        }

        // Handle specific field updates if updating by ID or Phone (e.g. PATCH /profiles?id=eq.123 or PATCH /profiles?phone=eq.456)
        if (($method === 'PATCH' || $method === 'PUT') && (!empty($id) || !empty($phone))) {
            $updates = [];
            $params = [];
            foreach (['full_name', 'phone', 'email', 'role', 'volunteer_type', 'address', 'photo_url', 'password', 'is_active', 'nominee_name', 'nominee_phone', 'nominee_relation', 'last_session_id', 'specialty', 'qualification', 'hospital_name', 'hospital_id'] as $f) {
                if (isset($body[$f])) {
                    $val = $body[$f];
                    if ($f === 'photo_url' && !empty($val)) {
                        $val = optimizeAndSavePhoto($val, $id ?: $phone);
                    }
                    if ($f === 'is_active') {
                        $val = $val ? 1 : 0;
                    }
                    $updates[] = "`$f` = ?";
                    $params[] = $val;
                }
            }
            if (!empty($updates)) {
                if (!empty($id)) {
                    $params[] = $id;
                    $stmt = $pdo->prepare("UPDATE profiles SET " . implode(", ", $updates) . " WHERE id = ?");
                    $stmt->execute($params);
                } else {
                    $params[] = $phone;
                    $stmt = $pdo->prepare("UPDATE profiles SET " . implode(", ", $updates) . " WHERE phone = ?");
                    $stmt->execute($params);
                }

                if (isset($body['hospital_id']) || isset($body['hospital_name'])) {
                    try {
                        $vTargetId = $id;
                        if (empty($vTargetId) && !empty($phone)) {
                            $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? LIMIT 1");
                            $pStmt->execute([$phone]);
                            $vTargetId = $pStmt->fetchColumn() ?: null;
                        }
                        if (!empty($vTargetId)) {
                            $vSets = [];
                            $vParams = [];
                            if (isset($body['hospital_id'])) { $vSets[] = "hospital_id = ?"; $vParams[] = $body['hospital_id']; }
                            if (isset($body['hospital_name'])) { $vSets[] = "hospital_name = ?"; $vParams[] = $body['hospital_name']; }
                            if (!empty($vSets)) {
                                $vParams[] = $vTargetId;
                                $pdo->prepare("UPDATE volunteers SET " . implode(", ", $vSets) . " WHERE id = ?")->execute($vParams);
                            }
                        }
                    } catch (Exception $e) {}
                }

                echo json_encode(["success" => true]);
                exit();
            }
        }

        $fullName = trim($body['full_name'] ?? '');
        $email = $body['email'] ?? null;
        $role = $body['role'] ?? 'beneficiary';
        $vtype = $body['volunteer_type'] ?? null;
        $address = $body['address'] ?? null;
        $photoUrl = $body['photo_url'] ?? null;
        $isActive = isset($body['is_active']) ? ($body['is_active'] ? 1 : 0) : 1;
        $password = $body['password'] ?? null;
        $nomineeName = $body['nominee_name'] ?? null;
        $nomineePhone = $body['nominee_phone'] ?? null;
        $nomineeRel = $body['nominee_relation'] ?? $body['nominee_rel'] ?? null;
        $hospitalId = $body['hospital_id'] ?? null;
        $hospitalName = $body['hospital_name'] ?? null;

        // If ID is empty, require phone and fullName to prevent blank dummy records
        if (empty($id) && (empty($phone) || empty($fullName))) {
            http_response_code(400);
            echo json_encode(["error" => "Name and Mobile Number are required."]);
            exit();
        }

        // If updating by ID, ensure we don't insert a blank user
        if (empty($id)) {
            $id = "user_" . ($phone ?: time());
        }

        if (!empty($phone)) {
            $stmt = $pdo->prepare("SELECT id, role, full_name FROM profiles WHERE phone = ? LIMIT 1");
            $stmt->execute([$phone]);
            $existing = $stmt->fetch();
            if ($existing && $existing['id'] !== $id) {
                $staffRoles = ['volunteer', 'field_executive', 'field_exec', 'coordinator', 'admin', 'secretary'];
                $existingRole = strtolower($existing['role'] ?? '');
                $targetRole = strtolower($role ?? '');

                if ($targetRole === 'beneficiary' && in_array($existingRole, $staffRoles)) {
                    http_response_code(409);
                    $staffTitle = ($existingRole === 'field_exec' || $existingRole === 'field_executive') ? 'Field Executive' : ucfirst($existingRole);
                    echo json_encode([
                        "error" => "Phone number belongs to {$staffTitle} \"{$existing['full_name']}\". A Volunteer / Field Executive / Coordinator cannot be registered as a Beneficiary."
                    ]);
                    exit();
                }

                if (in_array($targetRole, $staffRoles) && $existingRole === 'beneficiary') {
                    http_response_code(409);
                    echo json_encode([
                        "error" => "Phone number belongs to Beneficiary \"{$existing['full_name']}\". A Beneficiary cannot be registered as a Volunteer / Field Executive / Coordinator."
                    ]);
                    exit();
                }
            }
        }

        $photoUrl = optimizeAndSavePhoto($photoUrl, $id);

        $stmt = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, email, role, volunteer_type, address, photo_url, is_active, nominee_name, nominee_phone, nominee_relation, hospital_id, hospital_name) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE full_name=IF(VALUES(full_name)!='', VALUES(full_name), full_name), role=?, volunteer_type=?, address=?, photo_url=?, is_active=?, nominee_name=IFNULL(VALUES(nominee_name), nominee_name), nominee_phone=IFNULL(VALUES(nominee_phone), nominee_phone), nominee_relation=IFNULL(VALUES(nominee_relation), nominee_relation), hospital_id=IFNULL(VALUES(hospital_id), hospital_id), hospital_name=IFNULL(VALUES(hospital_name), hospital_name)" . ($email !== null ? ", email=?" : "") . ($password !== null && !empty($password) ? ", password=?" : ""));
        $params = [
            $id, $fullName, $phone, $email, $role, $vtype, $address, $photoUrl, $isActive, $nomineeName, $nomineePhone, $nomineeRel, $hospitalId, $hospitalName,
            $role, $vtype, $address, $photoUrl, $isActive
        ];
        if ($email !== null) $params[] = $email;
        if ($password !== null && !empty($password)) $params[] = $password;
        $stmt->execute($params);

        if (!empty($hospitalId) || !empty($hospitalName)) {
            $staffRoles = ['volunteer', 'field_executive', 'field_exec', 'field_executive_volunteer', 'both'];
            if (in_array(strtolower($role), $staffRoles)) {
                try {
                    $vSets = [];
                    $vParams = [];
                    if (!empty($hospitalId)) { $vSets[] = "hospital_id = ?"; $vParams[] = $hospitalId; }
                    if (!empty($hospitalName)) { $vSets[] = "hospital_name = ?"; $vParams[] = $hospitalName; }
                    if (!empty($vSets)) {
                        $vParams[] = $id;
                        $pdo->prepare("UPDATE volunteers SET " . implode(", ", $vSets) . " WHERE id = ?")->execute($vParams);
                    }
                } catch (Exception $e) {}
            }
        }

        echo json_encode(["success" => true]);
        exit();
    }
    if ($method === 'DELETE') {
        $id = $_GET['id'] ?? ($body['id'] ?? null);
        if (!empty($id)) {
            $id = trim(str_replace('eq.', '', $id));
            $stmt = $pdo->prepare("DELETE FROM profiles WHERE id = ?");
            $stmt->execute([$id]);
            $stmt = $pdo->prepare("DELETE FROM beneficiaries WHERE id = ?");
            $stmt->execute([$id]);
            echo json_encode(["success" => true, "deleted" => $id]);
            exit();
        }
    }
}

// ─────────────────────── HOSPITALS ───────────────────────
if (matchRoute($uri, '/hospitals') || matchRoute($uri, '/rest/hospitals')) {
    if ($method === 'GET') {
        $stmt = $pdo->query("SELECT * FROM hospitals ORDER BY name ASC");
        echo json_encode($stmt->fetchAll());
        exit();
    }
    if ($method === 'POST' || $method === 'PATCH' || $method === 'PUT') {
        $id = $body['id'] ?? ($_GET['id'] ?? ('hosp_' . time()));
        $id = trim(str_replace('eq.', '', $id));
        
        $sets = [];
        $params = [];
        
        if (isset($body['name'])) { $sets[] = "`name` = ?"; $params[] = trim($body['name']); }
        if (isset($body['area'])) { $sets[] = "`area` = ?"; $params[] = trim($body['area']); }
        if (isset($body['phone'])) { $sets[] = "`phone` = ?"; $params[] = trim($body['phone']); }
        if (isset($body['address'])) { $sets[] = "`address` = ?"; $params[] = trim($body['address']); }
        if (isset($body['is_active'])) {
            $act = ($body['is_active'] === true || $body['is_active'] === 1 || $body['is_active'] === '1' || $body['is_active'] === 'true') ? 1 : 0;
            $sets[] = "`is_active` = ?";
            $params[] = $act;
        }

        $stmt = $pdo->prepare("SELECT id FROM hospitals WHERE id = ?");
        $stmt->execute([$id]);
        $exists = $stmt->fetch();

        if ($exists) {
            if (!empty($sets)) {
                $params[] = $id;
                $updateSql = "UPDATE hospitals SET " . implode(", ", $sets) . " WHERE id = ?";
                $stmt = $pdo->prepare($updateSql);
                $stmt->execute($params);
            }
        } else {
            $name = trim($body['name'] ?? 'Partner Hospital');
            $area = trim($body['area'] ?? 'Coimbatore');
            $phone = trim($body['phone'] ?? '');
            $address = trim($body['address'] ?? '');
            $isActive = isset($body['is_active']) ? (($body['is_active'] === true || $body['is_active'] === 1 || $body['is_active'] === '1' || $body['is_active'] === 'true') ? 1 : 0) : 1;
            $stmt = $pdo->prepare("INSERT INTO hospitals (id, name, area, phone, address, is_active) VALUES (?, ?, ?, ?, ?, ?)");
            $stmt->execute([$id, $name, $area, $phone, $address, $isActive]);
        }

        $stmt = $pdo->prepare("SELECT * FROM hospitals WHERE id = ?");
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        echo json_encode(["success" => true, "row" => $row, "debug" => ["id" => $id, "sets" => $sets, "params" => $params, "exists" => $exists]]);
        exit();
    }
    if ($method === 'DELETE') {
        $id = $body['id'] ?? ($_GET['id'] ?? '');
        if (!empty($id)) {
            $pdo->prepare("DELETE FROM hospitals WHERE id = ?")->execute([$id]);
        }
        echo json_encode(["success" => true]);
        exit();
    }
}

// ─────────────────────── DOCTORS (CRUD & CREDENTIALS) ───────────────────────
if (matchRoute($uri, '/doctors') || matchRoute($uri, '/rest/doctors')) {
    if ($method === 'GET') {
        $stmt = $pdo->query("SELECT id, full_name, phone, email, photo_url, specialty, qualification, hospital_name, is_active, password FROM profiles WHERE role = 'doctor' OR role = 'teleconsultant' ORDER BY full_name ASC");
        echo json_encode($stmt->fetchAll(PDO::FETCH_ASSOC));
        exit();
    }
    if ($method === 'POST') {
        $fullName = trim($body['full_name'] ?? '');
        $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
        $email = trim($body['email'] ?? '');
        $pwd = trim($body['password'] ?? '123456');
        $spec = trim($body['specialty'] ?? 'Consultant Physician');
        $qual = trim($body['qualification'] ?? 'MBBS');
        $hosp = trim($body['hospital_name'] ?? 'Abhayam Healthcare');
        $photo = trim($body['photo_url'] ?? '');

        if (empty($fullName) || empty($phone)) {
            http_response_code(400);
            echo json_encode(["error" => "Doctor name and mobile number are required."]);
            exit();
        }

        // Check if phone already exists
        $chk = $pdo->prepare("SELECT id FROM profiles WHERE phone = ?");
        $chk->execute([$phone]);
        if ($chk->fetch()) {
            http_response_code(409);
            echo json_encode(["error" => "A user or doctor with mobile number $phone already exists."]);
            exit();
        }

        $docId = 'doc_' . $phone;
        $stmt = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, email, password, role, specialty, qualification, hospital_name, photo_url, is_active) VALUES (?, ?, ?, ?, ?, 'doctor', ?, ?, ?, ?, 1)");
        $stmt->execute([$docId, $fullName, $phone, $email ?: null, $pwd, $spec, $qual, $hosp, $photo ?: null]);

        $res = $pdo->prepare("SELECT id, full_name, phone, email, photo_url, specialty, qualification, hospital_name, is_active, password FROM profiles WHERE id = ?");
        $res->execute([$docId]);
        echo json_encode($res->fetch(PDO::FETCH_ASSOC));
        exit();
    }
    if ($method === 'PATCH' || $method === 'PUT') {
        $id = trim($body['id'] ?? ($_GET['id'] ?? ''));
        if (empty($id)) {
            http_response_code(400);
            echo json_encode(["error" => "Doctor ID is required for updating."]);
            exit();
        }

        $fields = ['full_name', 'phone', 'email', 'password', 'specialty', 'qualification', 'hospital_name', 'photo_url', 'is_active'];
        $updates = [];
        $params = [];
        foreach ($fields as $f) {
            if (isset($body[$f])) {
                $val = $body[$f];
                if ($f === 'phone') $val = preg_replace('/\D/', '', $val);
                if ($f === 'is_active') $val = ($val && $val !== '0') ? 1 : 0;
                $updates[] = "`$f` = ?";
                $params[] = $val;
            }
        }
        if (!empty($updates)) {
            $params[] = $id;
            $stmt = $pdo->prepare("UPDATE profiles SET " . implode(", ", $updates) . " WHERE id = ?");
            $stmt->execute($params);
        }

        $res = $pdo->prepare("SELECT id, full_name, phone, email, photo_url, specialty, qualification, hospital_name, is_active, password FROM profiles WHERE id = ?");
        $res->execute([$id]);
        echo json_encode($res->fetch(PDO::FETCH_ASSOC));
        exit();
    }
    if ($method === 'DELETE') {
        $id = trim($_GET['id'] ?? ($body['id'] ?? ''));
        if (!empty($id)) {
            try {
                $pdo->prepare("DELETE FROM tele_consultations WHERE doctor_id = ? OR doctor_phone = ?")->execute([$id, $id]);
            } catch (Exception $e) {}
            $stmt = $pdo->prepare("DELETE FROM profiles WHERE (id = ? OR phone = ?) AND (role = 'doctor' OR role = 'teleconsultant')");
            $stmt->execute([$id, $id]);
        }
        echo json_encode(["success" => true]);
        exit();
    }
}

// ─────────────────────── TELECONSULTATION SLOTS ───────────────────────
if (matchRoute($uri, '/tele_consultations/slots')) {
    if ($method === 'GET') {
        $docId = $_GET['doctor_id'] ?? '';
        $date = $_GET['date'] ?? date('Y-m-d');
        
        // Generate slots: 09:00 AM to 04:00 PM (30 min slots - 14 slots total)
        $allSlots = [];
        $currentTs = time();
        $isToday = ($date === date('Y-m-d'));

        // Fetch booked and blocked slots for Dr. J S Bhuvaneswaran (Sole Doctor)
        $bookedSlots = [];
        $blockedSlots = [];
        $bStmt = $pdo->prepare("SELECT slot_time, status, beneficiary_name FROM tele_consultations WHERE appointment_date = ? AND status != 'cancelled'");
        $bStmt->execute([$date]);
        $rawRows = $bStmt->fetchAll(PDO::FETCH_ASSOC) ?: [];
        foreach ($rawRows as $r) {
            if ($r['status'] === 'doctor_blocked') {
                $blockedSlots[$r['slot_time']] = true;
            } else {
                $bookedSlots[$r['slot_time']] = $r['beneficiary_name'] ?: 'Booked Patient';
            }
        }

        $startH = 9;
        $endH = 16;
        for ($h = $startH; $h < $endH; $h++) {
            foreach ([0, 30] as $m) {
                $startFmt = sprintf("%02d:%02d", $h, $m);
                $endHVal = ($m === 30) ? $h + 1 : $h;
                $endMVal = ($m === 30) ? 0 : 30;
                $endFmt = sprintf("%02d:%02d", $endHVal, $endMVal);
                $slotLabel = date("h:i A", strtotime($startFmt)) . " - " . date("h:i A", strtotime($endFmt));

                $slotStartTs = strtotime("$date $startFmt:00");
                $isPassed = ($isToday && $slotStartTs <= ($currentTs + 300));

                $isBooked = isset($bookedSlots[$slotLabel]);
                $isBlocked = isset($blockedSlots[$slotLabel]);
                $isAvailable = !$isPassed && !$isBooked && !$isBlocked;

                $allSlots[] = [
                    "slot_time" => $slotLabel,
                    "start_time" => $startFmt,
                    "end_time" => $endFmt,
                    "session" => ($h < 12) ? "morning" : "afternoon",
                    "is_available" => $isAvailable,
                    "is_booked" => $isBooked,
                    "is_blocked" => $isBlocked,
                    "is_passed" => $isPassed,
                    "patient_name" => $isBooked ? $bookedSlots[$slotLabel] : null
                ];
            }
        }

        echo json_encode([
            "date" => $date,
            "doctor_id" => $docId,
            "total_slots" => count($allSlots),
            "slots" => $allSlots
        ]);
        exit();
    }
}

// ─────────────────────── TOGGLE SLOT BLOCK / AVAILABILITY ───────────────────────
if (matchRoute($uri, '/tele_consultations/toggle_slot')) {
    if ($method === 'POST') {
        $docId = $body['doctor_id'] ?? '';
        $date = $body['date'] ?? date('Y-m-d');
        $slotTime = $body['slot_time'] ?? '';

        if (empty($docId) || empty($slotTime)) {
            http_response_code(400);
            echo json_encode(["error" => "doctor_id and slot_time are required."]);
            exit();
        }

        // Check if currently blocked (Dr. J S Bhuvaneswaran - Sole Doctor)
        $docId = 'doc_bhuvaneswaran';
        $docName = 'Dr. J S Bhuvaneswaran';
        $docPhone = '9494949494';

        $chk = $pdo->prepare("SELECT id FROM tele_consultations WHERE appointment_date = ? AND slot_time = ? AND status = 'doctor_blocked'");
        $chk->execute([$date, $slotTime]);
        $existing = $chk->fetch();

        if ($existing) {
            // Unblock slot -> make available
            $del = $pdo->prepare("DELETE FROM tele_consultations WHERE id = ?");
            $del->execute([$existing['id']]);
            echo json_encode(["success" => true, "is_blocked" => false, "message" => "Slot unblocked and now available."]);
            exit();
        } else {
            // Check if already booked by a patient
            $pChk = $pdo->prepare("SELECT id FROM tele_consultations WHERE appointment_date = ? AND slot_time = ? AND status != 'cancelled' AND status != 'doctor_blocked'");
            $pChk->execute([$date, $slotTime]);
            if ($pChk->fetch()) {
                http_response_code(409);
                echo json_encode(["error" => "Cannot block a slot already booked by a patient."]);
                exit();
            }

            // Block slot
            $blkId = "blk_" . time() . "_" . rand(100, 999);
            $ins = $pdo->prepare("INSERT INTO tele_consultations (id, appointment_number, beneficiary_id, beneficiary_name, beneficiary_phone, doctor_id, doctor_name, doctor_phone, appointment_date, slot_time, duration_minutes, status, reason) VALUES (?, 'BLOCK', 'doctor', 'Blocked by Doctor', '', ?, ?, ?, ?, ?, 30, 'doctor_blocked', 'Slot blocked by doctor')");
            $ins->execute([$blkId, $docId, $docName, $docPhone, $date, $slotTime]);
            echo json_encode(["success" => true, "is_blocked" => true, "message" => "Slot marked unavailable / blocked by doctor."]);
            exit();
        }
    }
}

// ─────────────────────── BULK SET SLOTS AVAILABILITY ───────────────────────
if (matchRoute($uri, '/tele_consultations/set_slots_bulk')) {
    if ($method === 'POST') {
        $docId = $body['doctor_id'] ?? 'doc_admin';
        $date = $body['date'] ?? date('Y-m-d');
        $action = $body['action'] ?? ''; // 'all_available', 'all_blocked'

        $docId = 'doc_bhuvaneswaran';
        $docName = 'Dr. J S Bhuvaneswaran';
        $docPhone = '9494949494';
        // First remove all existing blocks on this date
        $pdo->prepare("DELETE FROM tele_consultations WHERE appointment_date = ? AND status = 'doctor_blocked'")->execute([$date]);

        if ($action === 'all_blocked') {
            $startH = 9;
            $endH = 16;
            for ($h = $startH; $h < $endH; $h++) {
                foreach ([0, 30] as $m) {
                    $startFmt = sprintf("%02d:%02d", $h, $m);
                    $endHVal = ($m === 30) ? $h + 1 : $h;
                    $endMVal = ($m === 30) ? 0 : 30;
                    $endFmt = sprintf("%02d:%02d", $endHVal, $endMVal);
                    $slotLabel = date("h:i A", strtotime($startFmt)) . " - " . date("h:i A", strtotime($endFmt));

                    $bChk = $pdo->prepare("SELECT id FROM tele_consultations WHERE appointment_date = ? AND slot_time = ? AND status != 'cancelled'");
                    $bChk->execute([$date, $slotLabel]);
                    if (!$bChk->fetch()) {
                        $blkId = "blk_" . time() . "_" . rand(100, 9999);
                        $pdo->prepare("INSERT INTO tele_consultations (id, appointment_number, beneficiary_id, beneficiary_name, beneficiary_phone, doctor_id, doctor_name, doctor_phone, appointment_date, slot_time, duration_minutes, status, reason) VALUES (?, 'BLOCK', 'doctor', 'Blocked by Doctor', '', ?, ?, ?, ?, ?, 30, 'doctor_blocked', 'Slot blocked by doctor')")->execute([$blkId, $docId, $docName, $docPhone, $date, $slotLabel]);
                    }
                }
            }
        }

        echo json_encode(["success" => true, "action" => $action]);
        exit();
    }
}

// ─────────────────────── TELECONSULTATIONS CRUD ───────────────────────
if (matchRoute($uri, '/tele_consultations') || matchRoute($uri, '/rest/tele_consultations')) {
    if ($method === 'GET') {
        $where = [];
        $params = [];

        if (!empty($_GET['id'])) {
            $cleanId = str_replace('eq.', '', $_GET['id']);
            $where[] = "tc.id = ?";
            $params[] = $cleanId;
        }
        if (!empty($_GET['doctor_id'])) {
            $cleanDoc = str_replace('eq.', '', $_GET['doctor_id']);
            $where[] = "(tc.doctor_id = ? OR tc.doctor_phone = ?)";
            $params[] = $cleanDoc;
            $params[] = $cleanDoc;
        }
        if (!empty($_GET['beneficiary_id'])) {
            $cleanBen = str_replace('eq.', '', $_GET['beneficiary_id']);
            $where[] = "(tc.beneficiary_id = ? OR tc.beneficiary_phone = ?)";
            $params[] = $cleanBen;
            $params[] = $cleanBen;
        }
        if (!empty($_GET['appointment_date'])) {
            $cleanDate = str_replace('eq.', '', $_GET['appointment_date']);
            $where[] = "tc.appointment_date = ?";
            $params[] = $cleanDate;
        }
        if (!empty($_GET['status'])) {
            $cleanStat = str_replace('eq.', '', $_GET['status']);
            $where[] = "tc.status = ?";
            $params[] = $cleanStat;
        }

        // Auto-heal / bridge: Ensure every open sos_cases row for Tele Consultation has an entry in tele_consultations
        try {
            $openTeleCases = $pdo->query("SELECT sc.*, p.full_name as b_name, p.phone as b_phone, p.email as b_email 
                                          FROM sos_cases sc
                                          LEFT JOIN profiles p ON sc.beneficiary_id = p.id
                                          WHERE (sc.notes LIKE '%Tele Consultation%' OR sc.notes LIKE '%tele%')
                                            AND sc.status != 'resolved' AND sc.status != 'cancelled' AND sc.status != 'closed'")->fetchAll(PDO::FETCH_ASSOC);
            foreach ($openTeleCases as $otc) {
                $tcRef = '';
                if (preg_match('/TC Ref:\s*(TC-\d+-\d+)/i', $otc['notes'], $m)) {
                    $tcRef = trim($m[1]);
                }
                $exists = false;
                if ($tcRef) {
                    $chk = $pdo->prepare("SELECT id FROM tele_consultations WHERE appointment_number = ?");
                    $chk->execute([$tcRef]);
                    if ($chk->fetch()) $exists = true;
                }
                if (!$exists) {
                    $bPhone = $otc['b_phone'] ?: $otc['beneficiary_id'];
                    $chk2 = $pdo->prepare("SELECT id, appointment_number, status FROM tele_consultations 
                                           WHERE (beneficiary_id = ? OR beneficiary_phone = ? OR beneficiary_id = ? OR beneficiary_phone = ?) 
                                             AND status != 'cancelled' 
                                           ORDER BY created_at DESC LIMIT 1");
                    $chk2->execute([$otc['beneficiary_id'], $bPhone, $otc['b_phone'] ?? '', $otc['beneficiary_id']]);
                    $existingTc = $chk2->fetch(PDO::FETCH_ASSOC);
                    if ($existingTc) {
                        $exists = true;
                        if (!empty($existingTc['appointment_number']) && strpos($otc['notes'], $existingTc['appointment_number']) === false) {
                            $updatedNotes = $otc['notes'] . " | TC Ref: " . $existingTc['appointment_number'];
                            $pdo->prepare("UPDATE sos_cases SET notes = ? WHERE id = ?")->execute([$updatedNotes, $otc['id']]);
                        }
                    }
                }
                if (!$exists) {
                    $bPhone = $otc['b_phone'] ?: $otc['beneficiary_id'];
                    $chkRecent = $pdo->prepare("SELECT id, appointment_number FROM tele_consultations 
                                                WHERE (beneficiary_id = ? OR beneficiary_phone = ?) 
                                                  AND created_at >= DATE_SUB(NOW(), INTERVAL 2 DAY) 
                                                ORDER BY created_at DESC LIMIT 1");
                    $chkRecent->execute([$otc['beneficiary_id'], $bPhone]);
                    $recentTc = $chkRecent->fetch(PDO::FETCH_ASSOC);
                    if ($recentTc) {
                        $exists = true;
                        if (!empty($recentTc['appointment_number']) && strpos($otc['notes'], $recentTc['appointment_number']) === false) {
                            $updatedNotes = $otc['notes'] . " | TC Ref: " . $recentTc['appointment_number'];
                            $pdo->prepare("UPDATE sos_cases SET notes = ? WHERE id = ?")->execute([$updatedNotes, $otc['id']]);
                        }
                    }
                }
                if (!$exists) {
                    $newTcId = "tc_" . time() . "_" . rand(100, 999);
                    $newTcNum = $tcRef ?: ("TC-" . date("Y") . "-" . rand(1000, 9999));
                    $bName = $otc['b_name'] ?: 'Beneficiary';
                    $bPhone = $otc['b_phone'] ?: '';
                    $bEmail = $otc['b_email'] ?: '';
                    if (empty($bName) || $bName === 'Beneficiary') {
                        if (preg_match('/⟦BEN\|([^|]+)\|([^|]*)\|/u', $otc['notes'], $bm)) {
                            $bName = trim($bm[1]);
                            if (!empty($bm[2])) $bPhone = trim($bm[2]);
                        }
                    }
                    $ins = $pdo->prepare("INSERT INTO tele_consultations 
                        (id, appointment_number, beneficiary_id, beneficiary_name, beneficiary_phone, beneficiary_email, doctor_name, hospital_name, duration_minutes, meet_link, reason, preferred_slot, status, created_at)
                        VALUES (?, ?, ?, ?, ?, ?, 'Dr. Bhuvaneswaran J S', 'PSG Hospitals, Coimbatore', 30, 'https://meet.google.com/cmc-opvv-ndz', 'Doctor Tele-Consultation Request', 'Any Time (Coordinator assigns best slot)', 'pending', ?)");
                    $ins->execute([$newTcId, $newTcNum, $otc['beneficiary_id'], $bName, $bPhone, $bEmail, $otc['triggered_at'] ?: gmdate('Y-m-d H:i:s')]);

                    $updatedNotes = $otc['notes'] . " | TC Ref: " . $newTcNum;
                    $pdo->prepare("UPDATE sos_cases SET notes = ? WHERE id = ?")->execute([$updatedNotes, $otc['id']]);
                }
            }
        } catch (Exception $e) {}

        $sql = "SELECT tc.*, 
                       bp.photo_url AS beneficiary_photo,
                       dp.photo_url AS doctor_photo,
                       dp.specialty AS doctor_specialty,
                       dp.qualification AS doctor_qualification,
                       b.age AS beneficiary_age,
                       b.blood_group AS beneficiary_blood_group,
                       b.existing_diseases AS beneficiary_conditions
                FROM tele_consultations tc
                LEFT JOIN profiles bp ON (tc.beneficiary_id = bp.id OR tc.beneficiary_phone = bp.phone)
                LEFT JOIN profiles dp ON (tc.doctor_id = dp.id OR tc.doctor_phone = dp.phone)
                LEFT JOIN beneficiaries b ON (tc.beneficiary_id = b.id) ";

        if (!empty($where)) {
            $sql .= " WHERE " . implode(" AND ", $where);
        }
        $sql .= " ORDER BY tc.appointment_date DESC, tc.created_at DESC";

        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

        foreach ($rows as &$r) {
            if (!empty($r['beneficiary_conditions']) && is_string($r['beneficiary_conditions'])) {
                $r['beneficiary_conditions'] = json_decode($r['beneficiary_conditions'], true) ?: [];
            }
        }

        echo json_encode($rows);
        exit();
    }

    if ($method === 'POST') {
        $benId = $body['beneficiary_id'] ?? '';
        $docId = $body['doctor_id'] ?? null;
        $date = $body['appointment_date'] ?? null;
        $slotTime = $body['slot_time'] ?? null;
        $reason = $body['reason'] ?? 'Routine Medical Consultation';
        $prefSlot = $body['preferred_slot'] ?? ($body['preferred_time'] ?? null);
        $status = $body['status'] ?? (empty($docId) ? 'pending' : 'scheduled');

        if (empty($benId)) {
            http_response_code(400);
            echo json_encode(["error" => "beneficiary_id is required."]);
            exit();
        }

        // Resolve Beneficiary
        $cleanBenDigits = preg_replace('/\D/', '', $benId);
        $lastBen10 = strlen($cleanBenDigits) >= 10 ? substr($cleanBenDigits, -10) : $cleanBenDigits;
        $bStmt = $pdo->prepare("SELECT id, full_name, phone, email FROM profiles WHERE id = ? OR phone = ? OR phone LIKE ? LIMIT 1");
        $bStmt->execute([$benId, $benId, "%$lastBen10"]);
        $ben = $bStmt->fetch(PDO::FETCH_ASSOC);
        $benIdResolved = $ben ? $ben['id'] : $benId;
        $benName = $ben['full_name'] ?? ($body['beneficiary_name'] ?? 'Senior Beneficiary');
        $benPhone = $ben['phone'] ?? ($body['beneficiary_phone'] ?? $cleanBenDigits);
        $benEmail = $ben['email'] ?? ($body['beneficiary_email'] ?? '');

        // Resolve Doctor if provided
        $docIdResolved = null;
        $docName = $body['doctor_name'] ?? null;
        $docPhone = $body['doctor_phone'] ?? null;
        $docEmail = $body['doctor_email'] ?? null;
        $hospName = $body['hospital_name'] ?? null;

        if (!empty($docId)) {
            $dStmt = $pdo->prepare("SELECT id, full_name, phone, email, specialty, hospital_name FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
            $dStmt->execute([$docId, $docId]);
            $doc = $dStmt->fetch(PDO::FETCH_ASSOC);
            $docIdResolved = $doc ? $doc['id'] : $docId;
            $docName = $docName ?: ($doc['full_name'] ?? 'Dr. Bhuvaneswaran J S');
            $docPhone = $docPhone ?: ($doc['phone'] ?? '');
            $docEmail = $docEmail ?: ($doc['email'] ?? 'drbhucbe@gmail.com');
            $hospName = $hospName ?: ($doc['hospital_name'] ?? 'PSG Hospitals, Coimbatore');
        } else {
            $docName = 'Dr. Bhuvaneswaran J S';
            $docEmail = 'drbhucbe@gmail.com';
            $hospName = 'PSG Hospitals, Coimbatore';
        }

        $tcId = "tc_" . time() . "_" . rand(100, 999);
        $tcNumber = "TC-" . date("Y") . "-" . rand(1000, 9999);
        $meetLink = "https://meet.google.com/cmc-opvv-ndz";

        $insStmt = $pdo->prepare("INSERT INTO tele_consultations 
            (id, appointment_number, beneficiary_id, beneficiary_name, beneficiary_phone, beneficiary_email, doctor_id, doctor_name, doctor_phone, doctor_email, hospital_name, appointment_date, slot_time, duration_minutes, meet_link, reason, preferred_slot, status) 
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 30, ?, ?, ?, ?)");
        
        $insStmt->execute([
            $tcId, $tcNumber, $benIdResolved, $benName, $benPhone, $benEmail,
            $docIdResolved, $docName, $docPhone, $docEmail, $hospName,
            $date, $slotTime, $meetLink, $reason, $prefSlot, $status
        ]);

        // If there is an open SOS case for this beneficiary without a TC Ref, link it immediately
        try {
            $openSos = $pdo->prepare("SELECT id, notes FROM sos_cases 
                                      WHERE (beneficiary_id = ? OR beneficiary_id = ?) 
                                        AND (notes LIKE '%Tele Consultation%' OR notes LIKE '%tele%') 
                                        AND notes NOT LIKE '%TC Ref:%' 
                                        AND status != 'resolved' AND status != 'cancelled' AND status != 'closed' 
                                      ORDER BY triggered_at DESC LIMIT 1");
            $openSos->execute([$benIdResolved, $benPhone]);
            $sosRow = $openSos->fetch(PDO::FETCH_ASSOC);
            if ($sosRow) {
                $updNotes = $sosRow['notes'] . " | TC Ref: " . $tcNumber;
                $pdo->prepare("UPDATE sos_cases SET notes = ? WHERE id = ?")->execute([$updNotes, $sosRow['id']]);
            }
        } catch (Exception $e) {}

        // Push In-App Notifications
        try {
            $notifStmt = $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, ?, ?, ?, ?)");
            $notifStmt->execute([
                "notif_" . time() . "_1",
                "coordinator",
                "🩺 New Teleconsultation Request · " . $tcNumber,
                "Patient $benName ($benPhone) requested teleconsultation: $reason",
                $tcId
            ]);

            $cleanBenPhone = preg_replace('/\D/', '', $benPhone);
            $clean10 = strlen($cleanBenPhone) == 12 && substr($cleanBenPhone, 0, 2) === '91' ? substr($cleanBenPhone, 2) : $cleanBenPhone;
            $clean12 = strlen($cleanBenPhone) == 10 ? '91' . $cleanBenPhone : $cleanBenPhone;

            $benTargetIds = array_unique(array_filter([
                $benIdResolved,
                $benPhone,
                $clean10,
                $clean12,
                !empty($clean10) ? 'user_' . $clean10 : '',
                !empty($clean12) ? 'user_' . $clean12 : '',
            ]));

            try {
                $nomStmt = $pdo->prepare("SELECT nominee_id FROM nominee_links WHERE beneficiary_id = ? OR beneficiary_id = ?");
                $nomStmt->execute([$benIdResolved, $benPhone]);
                $nomRows = $nomStmt->fetchAll(PDO::FETCH_ASSOC);
                foreach ($nomRows as $nr) {
                    if (!empty($nr['nominee_id'])) $benTargetIds[] = $nr['nominee_id'];
                }
            } catch (Exception $e) {}

            $benNotifTitle = "🩺 Teleconsultation Request Submitted · " . $tcNumber;
            $benNotifBody = "Your teleconsultation request has been received. Our Medical Coordinator will assign a doctor and confirm your slot soon.";

            foreach (array_unique(array_filter($benTargetIds)) as $btId) {
                $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, ?, ?, ?, ?)")
                    ->execute(["notif_" . time() . "_" . rand(100, 999), $btId, $benNotifTitle, $benNotifBody, $tcId]);
            }
        } catch (Exception $e) {}

        $resStmt = $pdo->prepare("SELECT * FROM tele_consultations WHERE id = ?");
        $resStmt->execute([$tcId]);
        $reportTc = $resStmt->fetch(PDO::FETCH_ASSOC);
        recordReportEvent($pdo, 'tele_consultations', $reportTc ?: []);
        $tcJson = json_encode($reportTc);

        // Send WhatsApp confirmation to Beneficiary
        try {
            if (!empty($benPhone)) {
                $tcSubmitWa = "🩺 *ABHAYAM Tele-Consultation Request Received*\n\n"
                            . "Dear " . ($benName ?: 'Valued Beneficiary') . ",\n\n"
                            . "Your Doctor Tele-Consultation request *" . $tcNumber . "* has been successfully submitted.\n\n"
                            . "Our Medical Coordinator is assigning a specialist doctor and will confirm your 30-minute time slot shortly.\n\n"
                            . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                sendAbhayamWhatsApp($benPhone, $benName, $tcSubmitWa, [
                    'event' => 'teleconsult_requested',
                    'values' => [
                        'appointment_number' => $tcNumber,
                        'case_number' => $tcNumber,
                        'beneficiary_name' => $benName ?: 'Valued Beneficiary',
                        'beneficiary_phone' => $benPhone,
                        'hospital_name' => 'ABHAYAM Tele-Care',
                        'service_type' => 'Doctor Tele-Consultation'
                    ]
                ]);
            }
        } catch (Exception $e) {}

        sendImmediateResponseAndContinue($tcJson);
        if (!headers_sent()) {
            echo $tcJson;
        }
        exit();
    }

    if ($method === 'PATCH' || $method === 'PUT') {
        $id = null;
        if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        } else if (!empty($body['id'])) {
            $id = $body['id'];
        }

        if (!empty($id)) {
            // Fetch previous consultation record before update to detect reschedule / status changes
            $prevTcStmt = $pdo->prepare("SELECT * FROM tele_consultations WHERE id = ?");
            $prevTcStmt->execute([$id]);
            $prevTc = $prevTcStmt->fetch(PDO::FETCH_ASSOC);

            $updates = [];
            $params = [];
            $allowed = [
                'status', 'prescription', 'doctor_notes', 'reason', 'preferred_slot',
                'doctor_id', 'doctor_name', 'doctor_phone', 'doctor_email', 'hospital_name',
                'appointment_date', 'slot_time', 'meet_link', 'cancellation_reason',
                'beneficiary_name', 'beneficiary_phone', 'beneficiary_email'
            ];
            foreach ($allowed as $f) {
                if (array_key_exists($f, $body)) {
                    $updates[] = "$f = ?";
                    $params[] = $body[$f];
                }
            }
            if (!empty($body['slot_time']) && !empty($body['appointment_date'])) {
                $cChk = $pdo->prepare("SELECT id, appointment_number, beneficiary_name FROM tele_consultations WHERE appointment_date = ? AND slot_time = ? AND status != 'cancelled' AND id != ?");
                $cChk->execute([$body['appointment_date'], $body['slot_time'], $id]);
                $conf = $cChk->fetch(PDO::FETCH_ASSOC);
                if ($conf) {
                    http_response_code(409);
                    echo json_encode([
                        "error" => "SLOT_ALREADY_BOOKED",
                        "message" => "This time slot ({$body['slot_time']}) is already booked by {$conf['beneficiary_name']} ({$conf['appointment_number']}). Please choose another slot."
                    ]);
                    exit();
                }
            }
            if (!empty($updates)) {
                $params[] = $id;
                $stmt = $pdo->prepare("UPDATE tele_consultations SET " . implode(', ', $updates) . " WHERE id = ?");
                $stmt->execute($params);
                $reportStmt = $pdo->prepare('SELECT * FROM tele_consultations WHERE id=?');
                $reportStmt->execute([$id]);
                recordReportEvent($pdo, 'tele_consultations', $reportStmt->fetch() ?: []);
            }

            // Fetch updated consultation record with joined beneficiary and profile data
            $stmt = $pdo->prepare("SELECT tc.*, 
                           bp.photo_url AS beneficiary_photo,
                           bp.email AS profile_beneficiary_email,
                           b.age AS beneficiary_age,
                           b.blood_group AS beneficiary_blood_group,
                           b.existing_diseases AS beneficiary_conditions
                    FROM tele_consultations tc
                    LEFT JOIN profiles bp ON (tc.beneficiary_id = bp.id OR tc.beneficiary_phone = bp.phone)
                    LEFT JOIN beneficiaries b ON (tc.beneficiary_id = b.id OR bp.id = b.id)
                    WHERE tc.id = ?");
            $stmt->execute([$id]);
            $tc = $stmt->fetch(PDO::FETCH_ASSOC);

            if ($tc) {
                // Ensure valid meet link
                if (empty($tc['meet_link']) || strpos($tc['meet_link'], 'zxr-oedz-qfu') !== false) {
                    $newMeet = "https://meet.google.com/cmc-opvv-ndz";
                    $pdo->prepare("UPDATE tele_consultations SET meet_link = ? WHERE id = ?")->execute(["https://meet.google.com/cmc-opvv-ndz", $id]);
                    $tc['meet_link'] = $newMeet;
                }

                // WhatsApp depends on appointment transitions, not email or linked SOS rows.
                try {
                    abhayamTeleconsultWhatsApp($pdo, $prevTc ?: [], $tc, 'sendAbhayamWhatsAppOnly');
                } catch (Throwable $e) {
                    error_log('ANT appointment WhatsApp dispatch failed');
                }

                // Detect if this is a reschedule
                $wasAlreadyScheduled = $prevTc && ($prevTc['status'] === 'scheduled' || !empty($prevTc['appointment_date']));
                $isSlotOrDateChanged = $prevTc && !empty($body['appointment_date']) && !empty($prevTc['appointment_date']) && 
                    ($body['appointment_date'] !== $prevTc['appointment_date'] || (!empty($body['slot_time']) && $body['slot_time'] !== $prevTc['slot_time']));
                $isRescheduled = ($wasAlreadyScheduled && $isSlotOrDateChanged) || (!empty($body['status']) && $body['status'] === 'rescheduled');

                // If scheduled, rescheduled, or send_email requested: Send dual confirmation/reschedule emails, WhatsApp & in-app alerts
                $sendEmail = !empty($body['send_email']) || $isRescheduled || ($tc['status'] === 'scheduled' && !empty($body['appointment_date']));
                if ($sendEmail) {
                    $tcNum = $tc['appointment_number'];
                    $benName = $tc['beneficiary_name'];
                    $benPhone = $tc['beneficiary_phone'];
                    $benEmail = !empty($tc['beneficiary_email']) ? $tc['beneficiary_email'] : ($tc['profile_beneficiary_email'] ?? '');
                    $docName = $tc['doctor_name'] ?: 'Dr. Bhuvaneswaran J S';
                    $docEmail = (!empty($tc['doctor_email']) && $tc['doctor_email'] !== 'admin@abhayam.in' && $tc['doctor_email'] !== 'doctor@abhayam.in') ? $tc['doctor_email'] : 'drbhucbe@gmail.com';
                    $hospName = $tc['hospital_name'] ?: 'PSG Hospitals, Coimbatore';
                    $aptDate = !empty($tc['appointment_date']) ? date('d M Y (D)', strtotime($tc['appointment_date'])) : 'Confirmed Date';
                    $slotTime = $tc['slot_time'] ?: 'Confirmed Slot';
                    $meetLink = !empty($tc['meet_link']) ? $tc['meet_link'] : 'https://meet.google.com/cmc-opvv-ndz';
                    $reason = $tc['reason'] ?: 'Doctor Tele-Consultation';

                    // 1. In-App Notifications for Beneficiary and Coordinator
                    try {
                        $notifTitle = $isRescheduled 
                            ? "🩺 Teleconsultation Rescheduled · " . $tcNum 
                            : "🩺 Teleconsultation Confirmed · " . $tcNum;
                        $notifBody = $isRescheduled
                            ? "Your Doctor Tele-Consultation with $docName has been rescheduled to $aptDate at $slotTime. Video call link: $meetLink (No email needed, tap to join directly)"
                            : "Your Doctor Tele-Consultation with $docName is confirmed for $aptDate at $slotTime. Video call link: $meetLink (No email needed, tap to join directly)";

                        // Look up if there is an SOS case created for this teleconsultation
                        $matchedCaseId = $id;
                        try {
                            $sosStmt = $pdo->prepare("SELECT id FROM sos_cases WHERE case_number = ? OR notes LIKE ? OR id = ? LIMIT 1");
                            $sosStmt->execute([$tcNum, "%$tcNum%", $id]);
                            $matchingCase = $sosStmt->fetch(PDO::FETCH_ASSOC);
                            if ($matchingCase && !empty($matchingCase['id'])) {
                                $matchedCaseId = $matchingCase['id'];
                            }
                        } catch (Exception $e) {
                            error_log("Error matching SOS case for teleconsultation: " . $e->getMessage());
                        }

                        $cleanBenPhone = preg_replace('/\D/', '', $benPhone);
                        $clean10 = strlen($cleanBenPhone) == 12 && substr($cleanBenPhone, 0, 2) === '91' ? substr($cleanBenPhone, 2) : $cleanBenPhone;
                        $clean12 = strlen($cleanBenPhone) == 10 ? '91' . $cleanBenPhone : $cleanBenPhone;

                        $benNotifIds = array_unique(array_filter([
                            $tc['beneficiary_id'] ?? '',
                            $benPhone,
                            $clean10,
                            $clean12,
                            !empty($clean10) ? ('user_' . $clean10) : '',
                            !empty($clean12) ? ('user_' . $clean12) : '',
                        ]));

                        try {
                            $nomStmt = $pdo->prepare("SELECT nominee_id FROM nominee_links WHERE beneficiary_id = ? OR beneficiary_id = ?");
                            $nomStmt->execute([$tc['beneficiary_id'] ?? '', $benPhone]);
                            $nomRows = $nomStmt->fetchAll(PDO::FETCH_ASSOC);
                            foreach ($nomRows as $nr) {
                                if (!empty($nr['nominee_id'])) $benNotifIds[] = $nr['nominee_id'];
                            }
                        } catch (Exception $e) {}

                        foreach (array_unique(array_filter($benNotifIds)) as $bnId) {
                            $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, ?, ?, ?, ?)")
                                ->execute(["notif_" . time() . "_" . rand(100, 999), $bnId, $notifTitle, $notifBody, $matchedCaseId]);
                        }

                        // Also notify coordinator
                        $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, 'coordinator', ?, ?, ?)")
                            ->execute(["notif_" . time() . "_" . rand(100, 999), $notifTitle, "$benName ($benPhone) scheduled with $docName for $aptDate at $slotTime. Video call link: $meetLink", $matchedCaseId]);
                    } catch (Exception $e) {
                        error_log("Error inserting schedule/reschedule in-app notification: " . $e->getMessage());
                    }

                    // Resolve beneficiary demographics (Age & Blood Group) from beneficiaries table
                    $benAge = !empty($tc['beneficiary_age']) ? $tc['beneficiary_age'] : null;
                    $benBlood = !empty($tc['beneficiary_blood_group']) ? $tc['beneficiary_blood_group'] : null;

                    if ($benAge === null || $benBlood === null) {
                        $bStmt = $pdo->prepare("SELECT b.age, b.blood_group 
                                                FROM beneficiaries b 
                                                LEFT JOIN profiles p ON b.id = p.id 
                                                WHERE b.id = ? OR p.phone = ? OR b.id = (SELECT id FROM profiles WHERE phone = ? LIMIT 1) 
                                                LIMIT 1");
                        $bStmt->execute([$tc['beneficiary_id'], $tc['beneficiary_phone'], $tc['beneficiary_phone']]);
                        $bRow = $bStmt->fetch(PDO::FETCH_ASSOC);
                        if ($bRow) {
                            if ($benAge === null && !empty($bRow['age'])) $benAge = $bRow['age'];
                            if ($benBlood === null && !empty($bRow['blood_group'])) $benBlood = $bRow['blood_group'];
                        }
                    }

                    $benAgeStr = (!empty($benAge) && $benAge !== '—') ? ($benAge . ' yrs') : '—';
                    $benBloodStr = (!empty($benBlood) && $benBlood !== '—') ? $benBlood : '—';
                    $benDemographics = "$benAgeStr · $benBloodStr";

                    // Validate beneficiary email
                    if (empty($benEmail) || !filter_var($benEmail, FILTER_VALIDATE_EMAIL)) {
                        $pStmt = $pdo->prepare("SELECT email FROM profiles WHERE (id = ? OR phone = ?) AND email LIKE '%@%.%' LIMIT 1");
                        $pStmt->execute([$tc['beneficiary_id'], $tc['beneficiary_phone']]);
                        $pRow = $pStmt->fetch(PDO::FETCH_ASSOC);
                        if (!empty($pRow['email']) && filter_var($pRow['email'], FILTER_VALIDATE_EMAIL)) {
                            $benEmail = $pRow['email'];
                        } else {
                            $benEmail = '';
                        }
                    }

                    // Resolve doctor email from doctors table if missing or default
                    if (empty($docEmail) || in_array($docEmail, ['doctor@abhayam.in', 'admin@abhayam.in'])) {
                        if (!empty($tc['doctor_id'])) {
                            $dStmt = $pdo->prepare("SELECT email FROM doctors WHERE id = ?");
                            $dStmt->execute([$tc['doctor_id']]);
                            $dRow = $dStmt->fetch(PDO::FETCH_ASSOC);
                            if (!empty($dRow['email'])) $docEmail = $dRow['email'];
                        }
                    }
                    if (empty($docEmail) || in_array($docEmail, ['doctor@abhayam.in', 'admin@abhayam.in'])) {
                        $docEmail = 'drbhucbe@gmail.com';
                    }

                    // 2. Email to Beneficiary
                    if (!empty($benEmail)) {
                        try {
                            $statusLabel = $isRescheduled ? 'RESCHEDULED' : 'CONFIRMED & SCHEDULED';
                            $statusColor = $isRescheduled ? '#D97706' : '#16A34A';
                            $introText = $isRescheduled
                                ? 'Your 30-minute Doctor Tele-Consultation has been <strong>rescheduled</strong> with a revised date and time slot. Below are your updated appointment details:'
                                : 'Your 30-minute Doctor Tele-Consultation has been confirmed and scheduled by the ABHAYAM Medical Coordinator. Below are your appointment and meeting details:';

                            $benContent = '
                              <p style="font-size: 15px; color: #1E293B; line-height: 1.6; margin-bottom: 18px;">
                                Dear <strong>' . htmlspecialchars($benName) . '</strong>,
                              </p>
                              <p style="font-size: 14.5px; color: #334155; line-height: 1.6; margin-bottom: 20px;">
                                ' . $introText . '
                              </p>
                              <div style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 18px 22px; margin-bottom: 22px;">
                                <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B; width: 40%;">Status:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: ' . $statusColor . ';">' . $statusLabel . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Appointment ID:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #0F172A;">' . htmlspecialchars($tcNum) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Age & Blood Group:</td>
                                    <td style="padding: 7px 0; font-weight: 600; color: #0F172A;">' . htmlspecialchars($benDemographics) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Assigned Doctor:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #0F766E;">' . htmlspecialchars($docName) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Hospital / Clinic:</td>
                                    <td style="padding: 7px 0; font-weight: 600; color: #0F172A;">' . htmlspecialchars($hospName) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Appointment Date:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #0F172A;">' . htmlspecialchars($aptDate) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Confirmed Time Slot:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: ' . $statusColor . ';">' . htmlspecialchars($slotTime) . ' (30 Min Max)</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Medical Complaint:</td>
                                    <td style="padding: 7px 0; color: #334155;">' . htmlspecialchars($reason) . '</td>
                                  </tr>
                                </table>
                              </div>
                              <div style="text-align: center; margin: 26px 0;">
                                <a href="' . htmlspecialchars($meetLink) . '" target="_blank" style="background-color: ' . ($isRescheduled ? '#D97706' : '#16A34A') . '; color: #FFFFFF; text-decoration: none; padding: 14px 34px; border-radius: 10px; font-weight: 700; font-size: 15px; display: inline-block; box-shadow: 0 4px 12px rgba(22, 163, 74, 0.25);">
                                  🎥 Join Google Meet Video Call
                                </a>
                                <p style="font-size: 12.5px; color: #64748B; margin-top: 10px;">Meeting Link: <a href="' . htmlspecialchars($meetLink) . '" style="color: #16A34A; word-break: break-all;">' . htmlspecialchars($meetLink) . '</a></p>
                              </div>
                              <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 20px;">ABHAYAM Tele-Care Helpline: +91 95146 92026</p>
                            ';
                            $emailBanner = $isRescheduled ? 'TELECONSULTATION RESCHEDULED' : 'TELECONSULTATION CONFIRMED';
                            $benSubject = $isRescheduled
                                ? "ABHAYAM: Your Teleconsultation Has Been Rescheduled with " . $docName . " [" . $tcNum . "]"
                                : "ABHAYAM: Your Teleconsultation Confirmed with " . $docName . " [" . $tcNum . "]";
                            $benHtml = buildAbhayamEmailTemplate($emailBanner, $statusColor, "Doctor Teleconsultation · " . $tcNum, $benContent);
                            sendAbhayamMail($benEmail, $benSubject, $benHtml, $benName);

                            // Send WhatsApp to Beneficiary (matches approved templates abhayam_teleconsultation_scheduled & abhayam_teleconsult_rescheduled)
                            if (!empty($benPhone)) {
                                if ($isRescheduled) {
                                    // Template: abhayam_teleconsult_rescheduled
                                    $benTcWa = "Appointment Rescheduled\n"
                                             . "Dear " . ($benName ?: 'Patient') . ",\n\n"
                                             . "Your Doctor Tele-Consultation appointment (ID: " . $tcNum . ") has been updated with a revised schedule.\n\n"
                                             . "🧑‍⚕️ Doctor: " . $docName . "\n"
                                             . "📅 New Date: " . $aptDate . "\n"
                                             . "⏰ New Time Slot: " . $slotTime . "\n"
                                             . "🎥 Meet Link: " . $meetLink . "\n\n"
                                             . "Please join 5 minutes prior to your slot time using the link above.\n\n"
                                             . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                                } else {
                                    // Template: abhayam_teleconsultation_scheduled
                                    $docSpecialty = !empty($tc['specialization']) ? $tc['specialization'] : 'Senior Specialist / General Physician';
                                    $benTcWa = "Doctor Consultation Confirmed\n"
                                             . "Dear " . ($benName ?: 'Patient') . ",\n\n"
                                             . "Your ABHAYAM Doctor Tele-Consultation has been successfully scheduled.\n\n"
                                             . "Appointment Details:\n"
                                             . "• Doctor: " . $docName . "\n"
                                             . "• Specialization: " . $docSpecialty . "\n"
                                             . "• Date & Time Slot: " . $aptDate . " (" . $slotTime . ")\n\n"
                                             . "Please click the link below to join the video consultation via Google Meet at your scheduled time:\n"
                                             . "🎥 Join Google Meet: " . $meetLink . "\n\n"
                                             . "Kindly keep your previous medical reports and prescriptions ready.\n\n"
                                             . "24/7 Helpline: +91 95146 92026 | ABHAYAM Healthcare";
                                }
                                $docSpec = !empty($tc['specialization']) ? $tc['specialization'] : 'General Physician';
                                $aptDateTimeStr = $aptDate . ' (' . $slotTime . ')';
                                if ($isRescheduled) {
                                    sendAbhayamWhatsApp($benPhone, $benName, $benTcWa, [
                                        'event' => 'teleconsult_rescheduled',
                                        'values' => [
                                            'recipient_name' => $benName ?: 'Valued Patient',
                                            'appointment_number' => $tcNum,
                                            'doctor_name' => $docName,
                                            'appointment_date' => $aptDate,
                                            'time_slot' => $slotTime,
                                            'meet_url' => $meetLink
                                        ]
                                    ]);
                                } else {
                                    sendAbhayamWhatsApp($benPhone, $benName, $benTcWa, [
                                        'event' => 'teleconsult_scheduled',
                                        'values' => [
                                            'appointment_number' => $tcNum,
                                            'recipient_name' => $benName ?: 'Valued Patient',
                                            'doctor_name' => $docName,
                                            'specialization' => $docSpec,
                                            'appointment_date_time' => $aptDateTimeStr
                                        ]
                                    ]);
                                }
                            }
                        } catch (Exception $e) {
                            error_log("Error sending beneficiary email: " . $e->getMessage());
                        }
                    }

                    // 3. Email to Doctor
                    if (!empty($docEmail)) {
                        try {
                            $docStatusLabel = $isRescheduled ? 'RESCHEDULED' : 'CONFIRMED & SCHEDULED';
                            $docIntro = $isRescheduled
                                ? "A patient tele-consultation appointment has been <strong>rescheduled</strong> to a new date/time slot by ABHAYAM Medical Coordinator:"
                                : "A new patient tele-consultation has been scheduled and assigned to you by ABHAYAM Medical Coordinator:";

                            $docContent = '
                              <p style="font-size: 15px; color: #1E293B; line-height: 1.6; margin-bottom: 18px;">
                                Dear <strong>' . htmlspecialchars($docName) . '</strong>,
                              </p>
                              <p style="font-size: 14.5px; color: #334155; line-height: 1.6; margin-bottom: 20px;">
                                ' . $docIntro . '
                              </p>
                              <div style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 12px; padding: 18px 22px; margin-bottom: 22px;">
                                <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B; width: 40%;">Status:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: ' . ($isRescheduled ? '#D97706' : '#16A34A') . ';">' . $docStatusLabel . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Appointment ID:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #0F172A;">' . htmlspecialchars($tcNum) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Patient Name:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #2563EB;">' . htmlspecialchars($benName) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Patient Phone:</td>
                                    <td style="padding: 7px 0; font-weight: 600; color: #0F172A;">' . htmlspecialchars($benPhone) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Age & Blood Group:</td>
                                    <td style="padding: 7px 0; color: #0F172A; font-weight: 600;">' . htmlspecialchars($benDemographics) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Appointment Date:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: #0F172A;">' . htmlspecialchars($aptDate) . '</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Confirmed Time Slot:</td>
                                    <td style="padding: 7px 0; font-weight: 700; color: ' . ($isRescheduled ? '#D97706' : '#16A34A') . ';">' . htmlspecialchars($slotTime) . ' (30 Min Max)</td>
                                  </tr>
                                  <tr>
                                    <td style="padding: 7px 0; color: #64748B;">Medical Complaint:</td>
                                    <td style="padding: 7px 0; color: #334155; font-weight: 600;">' . htmlspecialchars($reason) . '</td>
                                  </tr>
                                </table>
                              </div>
                              <div style="text-align: center; margin: 26px 0;">
                                <a href="' . htmlspecialchars($meetLink) . '" target="_blank" style="background-color: #2563EB; color: #FFFFFF; text-decoration: none; padding: 14px 34px; border-radius: 10px; font-weight: 700; font-size: 15px; display: inline-block; box-shadow: 0 4px 12px rgba(37, 99, 235, 0.25);">
                                  🎥 Join Google Meet Video Call
                                </a>
                                <p style="font-size: 12.5px; color: #64748B; margin-top: 10px;">Meeting Link: <a href="' . htmlspecialchars($meetLink) . '" style="color: #2563EB; word-break: break-all;">' . htmlspecialchars($meetLink) . '</a></p>
                              </div>
                              <p style="text-align: center; margin-top: 15px;">
                                <a href="https://app.abhayam.in" style="color: #0F172A; text-decoration: underline; font-weight: 600; font-size: 13.5px;">Open ABHAYAM Portal</a>
                              </p>
                            ';
                            $docBanner = $isRescheduled ? 'APPOINTMENT RESCHEDULED' : 'NEW PATIENT APPOINTMENT';
                            $docColor = $isRescheduled ? '#D97706' : '#2563EB';
                            $docSubject = $isRescheduled
                                ? "ABHAYAM: Appointment Rescheduled - " . $benName . " [" . $tcNum . "]"
                                : "ABHAYAM: Teleconsultation Assigned with " . $benName . " [" . $tcNum . "]";
                            $docHtml = buildAbhayamEmailTemplate($docBanner, $docColor, "Teleconsultation · " . $tcNum, $docContent);
                            sendAbhayamMail($docEmail, $docSubject, $docHtml, $docName);

                            // Send WhatsApp to Doctor
                            if (!empty($docPhone)) {
                                $docTcWa = "🩺 *ABHAYAM Doctor Appointment " . ($isRescheduled ? "Rescheduled" : "Scheduled") . "*\n\n"
                                         . "Dear " . ($docName ?: 'Doctor') . ",\n\n"
                                         . ($isRescheduled ? "A patient tele-consultation has been RESCHEDULED to a new slot:\n\n" : "A patient tele-consultation has been scheduled and assigned to you:\n\n")
                                         . "📋 Appointment ID: " . $tcNum . "\n"
                                         . "👤 Patient: " . $benName . " (" . $benPhone . ")\n"
                                         . "📅 Date: " . $aptDate . "\n"
                                         . "⏰ Time Slot: " . $slotTime . "\n"
                                         . "📝 Complaint: " . $reason . "\n\n"
                                         . "🎥 *Google Meet Video Link:*\n"
                                         . $meetLink . "\n\n"
                                         . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                                sendAbhayamWhatsApp($docPhone, $docName, $docTcWa, ['event' => $isRescheduled ? 'doctor_teleconsult_rescheduled' : 'doctor_teleconsult_scheduled', 'values' => ['appointment_number' => $tcNum, 'beneficiary_name' => $benName, 'beneficiary_phone' => $benPhone, 'appointment_date' => $aptDate, 'time_slot' => $slotTime, 'reason' => $reason, 'meet_url' => $meetLink]]);
                            }
                        } catch (Exception $e) {
                            error_log("Error sending doctor email: " . $e->getMessage());
                        }
                    }
                }

                // Automatically sync status to linked sos_cases and insert case_updates timeline entry
                try {
                    $tcStatus = strtolower($tc['status'] ?? '');
                    $newCaseStatus = null;
                    if ($tcStatus === 'completed') {
                        $newCaseStatus = 'resolved';
                    } elseif ($tcStatus === 'scheduled') {
                        $newCaseStatus = 'assigned';
                    } elseif ($tcStatus === 'cancelled') {
                        $newCaseStatus = 'cancelled';
                    }

                    if ($newCaseStatus !== null && (!empty($tc['beneficiary_id']) || !empty($tc['beneficiary_phone']))) {
                        $benId = $tc['beneficiary_id'] ?? '';
                        $benPh = $tc['beneficiary_phone'] ?? '';
                        $aptNum = $tc['appointment_number'] ?? '';

                        // Find open or matching SOS case
                        $cStmt = $pdo->prepare("SELECT id, status, notes FROM sos_cases 
                                                WHERE (beneficiary_id = ? OR beneficiary_id = ? OR notes LIKE ?) 
                                                  AND (notes LIKE '%Tele Consultation%' OR notes LIKE '%tele%') 
                                                  AND status != 'resolved' AND status != 'cancelled'
                                                ORDER BY triggered_at DESC LIMIT 3");
                        $cStmt->execute([$benId, $benPh, '%' . $aptNum . '%']);
                        $linkedCases = $cStmt->fetchAll(PDO::FETCH_ASSOC);

                        // If no active case found and this is completed, check the most recent case for this beneficiary
                        if (empty($linkedCases) && $newCaseStatus === 'resolved') {
                            $cStmt = $pdo->prepare("SELECT id, status, notes FROM sos_cases 
                                                    WHERE (beneficiary_id = ? OR beneficiary_id = ? OR notes LIKE ?) 
                                                      AND (notes LIKE '%Tele Consultation%' OR notes LIKE '%tele%') 
                                                    ORDER BY triggered_at DESC LIMIT 1");
                            $cStmt->execute([$benId, $benPh, '%' . $aptNum . '%']);
                            $linkedCases = $cStmt->fetchAll(PDO::FETCH_ASSOC);
                        }

                        foreach ($linkedCases as $lc) {
                            $currentNotes = $lc['notes'] ?? '';
                            if (!empty($aptNum) && strpos($currentNotes, $aptNum) === false) {
                                $currentNotes .= " | TC Ref: $aptNum";
                            }
                            $pdo->prepare("UPDATE sos_cases SET status = ?, notes = ? WHERE id = ?")->execute([$newCaseStatus, $currentNotes, $lc['id']]);

                            $docNameStr = $tc['doctor_name'] ?: 'Dr. J S Bhuvaneswaran';
                            $slotStr = !empty($tc['slot_time']) ? " for slot {$tc['slot_time']}" : "";
                            $dateStr = !empty($tc['appointment_date']) ? " on {$tc['appointment_date']}" : "";

                            if ($tcStatus === 'scheduled') {
                                $note = "Doctor Tele-Consultation ({$tc['appointment_number']}) scheduled with $docNameStr$slotStr$dateStr. Video call link ready.";
                            } elseif ($tcStatus === 'completed') {
                                $note = "Doctor Tele-Consultation ({$tc['appointment_number']}) marked as COMPLETED by $docNameStr.";

                                // Automated Dual Notification (Email & WhatsApp) with Donate Link for Completed Tele-Consultation
                                try {
                                    $aptNum = $tc['appointment_number'] ?? 'TC-APT';
                                    $bName = $tc['beneficiary_name'] ?: 'Valued Beneficiary';
                                    $dName = $tc['doctor_name'] ?: 'Dr. J S Bhuvaneswaran';
                                    $hName = $tc['hospital_name'] ?: 'PSG Hospitals, Coimbatore';
                                    $aDate = !empty($tc['appointment_date']) ? date('d M Y', strtotime($tc['appointment_date'])) : date('d M Y');
                                    $sTime = $tc['slot_time'] ?: '';

                                    $bPhone = !empty($tc['beneficiary_phone']) ? $tc['beneficiary_phone'] : '';
                                    $bEmail = !empty($tc['beneficiary_email']) ? $tc['beneficiary_email'] : ($tc['profile_beneficiary_email'] ?? '');

                                    if (empty($bPhone) && !empty($tc['beneficiary_id'])) {
                                        $bpStmt = $pdo->prepare("SELECT phone, email FROM profiles WHERE id = ? LIMIT 1");
                                        $bpStmt->execute([$tc['beneficiary_id']]);
                                        $bpRow = $bpStmt->fetch();
                                        if ($bpRow && !empty($bpRow['phone'])) $bPhone = $bpRow['phone'];
                                        if ($bpRow && !empty($bpRow['email']) && empty($bEmail)) $bEmail = $bpRow['email'];
                                    }

                                    // Format doctor name cleanly (avoid duplicate 'Dr. Dr.')
                                    $cleanDocName = preg_replace('/^Dr\.?\s*/i', '', $dName);

                                    // Email to Beneficiary
                                    if (!empty($bEmail) && filter_var($bEmail, FILTER_VALIDATE_EMAIL)) {
                                        $tcHtmlContent = '
                                          <p style="font-size: 15px; line-height: 1.6; color: #1E293B;">
                                            Dear <strong>' . htmlspecialchars($bName) . '</strong>,
                                          </p>
                                          <p style="font-size: 15px; line-height: 1.6; color: #334155;">
                                            Your tele-consultation with <strong>Dr. ' . htmlspecialchars($cleanDocName) . '</strong> has been successfully completed.
                                          </p>
                                          <p style="font-size: 14.5px; line-height: 1.6; color: #334155;">
                                            We hope the consultation was helpful and that you received the necessary medical guidance.
                                          </p>
                                          <div style="background-color: #F8FAFC; border: 1px solid #E2E8F0; border-radius: 10px; padding: 16px; margin: 16px 0;">
                                            <p style="margin: 0 0 8px 0; font-size: 14px; color: #1E293B;">
                                              📅 <strong>Consultation Date:</strong> ' . htmlspecialchars($aDate) . '
                                            </p>
                                            <p style="margin: 0; font-size: 14px; color: #1E293B;">
                                              🕒 <strong>Consultation Time:</strong> ' . htmlspecialchars($sTime ?: 'Completed Slot') . '
                                            </p>
                                          </div>
                                          <p style="font-size: 14.5px; line-height: 1.6; color: #334155;">
                                            Please follow the advice and instructions provided by the doctor. If you require any further assistance or support, please feel free to contact the <strong>Abhayam Team</strong>.
                                          </p>
                                          <p style="font-size: 14.5px; line-height: 1.6; color: #334155;">
                                            Thank you for choosing <strong>Abhayam</strong>. We are always here to support you and care for your well-being. 🙏
                                          </p>
                                          <div style="background-color: #FEF2F2; border: 1px solid #FECACA; border-radius: 12px; padding: 20px; text-align: center; margin: 20px 0;">
                                            <p style="margin: 0 0 6px 0; font-size: 15px; font-weight: 800; color: #991B1B;">❤️ Support Senior Citizen Healthcare</p>
                                            <p style="margin: 0 0 14px 0; font-size: 13px; color: #7F1D1D; line-height: 1.5;">
                                              Abhayam (Bhuvana Dharmam Trust) provides dedicated medical care and emergency healthcare to senior citizens. Your kind contribution helps us sustain these free services for elders.
                                            </p>
                                            <a href="https://abhayam.in/?openDonate=true" style="background-color: #DC2626; color: #FFFFFF; text-decoration: none; padding: 12px 28px; border-radius: 8px; font-weight: 800; font-size: 14px; display: inline-block; box-shadow: 0 4px 12px rgba(220, 38, 38, 0.35);">
                                              ❤️ Donate to Support Abhayam
                                            </a>
                                          </div>
                                          <p style="font-size: 14.5px; color: #1E293B; margin: 20px 0 0 0; line-height: 1.6;">
                                            <strong>With Care,<br/>Team Abhayam</strong>
                                          </p>
                                          <p style="font-size: 12.5px; color: #64748B; margin: 15px 0 0 0; text-align: center;">
                                            24/7 Helpline: <strong>+91 95146 92026</strong> | admin@abhayam.in
                                          </p>
                                        ';
                                        $mailHtml = buildAbhayamEmailTemplate('TELECONSULTATION COMPLETED', '#16A34A', "Consultation Completed · $aptNum", $tcHtmlContent);
                                        sendAbhayamMail($bEmail, "ABHAYAM: Tele-Consultation Completed with Dr. {$cleanDocName} [{$aptNum}]", $mailHtml, $bName);
                                    }

                                    // WhatsApp to Beneficiary (Exact format requested by user)
                                    if (!empty($bPhone)) {
                                        $timeStr = !empty($sTime) ? $sTime : 'Scheduled Time';
                                        $waMsg = "Dear " . $bName . ",\n\n"
                                               . "Your tele-consultation with *Dr. " . $cleanDocName . "* has been successfully completed.\n\n"
                                               . "We hope the consultation was helpful and that you received the necessary medical guidance.\n\n"
                                               . "📅 Consultation Date: " . $aDate . "\n"
                                               . "🕒 Consultation Time: " . $timeStr . "\n\n"
                                               . "Please follow the advice and instructions provided by the doctor. If you require any further assistance or support, please feel free to contact the *Abhayam Team*.\n\n"
                                               . "Thank you for choosing *Abhayam*. We are always here to support you and care for your well-being. 🙏\n\n"
                                               . "❤️ *Support Our Mission:*\n"
                                               . "To support free elder healthcare and compassionate companionship, you can donate here:\n"
                                               . "👉 https://abhayam.in/?openDonate=true\n\n"
                                               . "*With Care,*\n"
                                               . "*Team Abhayam*";
                                        sendAbhayamWhatsApp($bPhone, $bName, $waMsg, ['event' => 'teleconsult_completed', 'values' => ['appointment_number' => $aptNum, 'doctor_name' => $cleanDocName, 'appointment_date' => $aDate, 'time_slot' => $timeStr]]);
                                    }
                                } catch (Exception $e) {
                                    error_log("Error sending teleconsultation completed dual notifications: " . $e->getMessage());
                                }
                            } else {
                                $note = "Doctor Tele-Consultation ({$tc['appointment_number']}) was cancelled.";
                            }

                            $updId = "upd_" . time() . "_" . rand(100, 999);
                            $pdo->prepare("INSERT INTO case_updates (id, case_id, status, note, created_at) VALUES (?, ?, ?, ?, NOW())")
                                ->execute([$updId, $lc['id'], $newCaseStatus, $note]);
                        }
                    }
                } catch (Exception $e) {
                    error_log("Error syncing teleconsultation to sos_cases: " . $e->getMessage());
                }

                // If teleconsultation was cancelled: Send cancellation alert to Beneficiary & Doctor
                if ($tcStatus === 'cancelled') {
                    try {
                        $tcNum = $tc['appointment_number'] ?? 'TC-APT';
                        $benName = $tc['beneficiary_name'] ?: 'Valued Beneficiary';
                        $docName = $tc['doctor_name'] ?: 'Dr. J S Bhuvaneswaran';
                        $docEmail = (!empty($tc['doctor_email']) && $tc['doctor_email'] !== 'admin@abhayam.in' && $tc['doctor_email'] !== 'doctor@abhayam.in') ? $tc['doctor_email'] : 'drbhucbe@gmail.com';
                        $docPhone = $tc['doctor_phone'] ?? '';

                        $benPhoneCancel = !empty($tc['beneficiary_phone']) ? $tc['beneficiary_phone'] : '';
                        $benEmailCancel = !empty($tc['beneficiary_email']) ? $tc['beneficiary_email'] : ($tc['profile_beneficiary_email'] ?? '');

                        if (empty($benPhoneCancel) && !empty($tc['beneficiary_id'])) {
                            $bpStmt = $pdo->prepare("SELECT phone, email FROM profiles WHERE id = ? LIMIT 1");
                            $bpStmt->execute([$tc['beneficiary_id']]);
                            $bpRow = $bpStmt->fetch();
                            if ($bpRow && !empty($bpRow['phone'])) $benPhoneCancel = $bpRow['phone'];
                            if ($bpRow && !empty($bpRow['email']) && empty($benEmailCancel)) $benEmailCancel = $bpRow['email'];
                        }

                        if (empty($benEmailCancel) && !empty($benPhoneCancel)) {
                            $epStmt = $pdo->prepare("SELECT email FROM profiles WHERE phone = ? LIMIT 1");
                            $epStmt->execute([$benPhoneCancel]);
                            $epRow = $epStmt->fetch();
                            if ($epRow && !empty($epRow['email'])) $benEmailCancel = $epRow['email'];
                        }

                        $aptDateCancel = !empty($tc['appointment_date']) ? date('d M Y', strtotime($tc['appointment_date'])) : '';
                        $slotCancel = !empty($tc['slot_time']) ? $tc['slot_time'] : '';
                        $cancelReason = !empty($tc['cancellation_reason']) ? $tc['cancellation_reason'] : (!empty($body['cancellation_reason']) ? $body['cancellation_reason'] : 'Patient / Coordinator request');

                        // 1. In-App Notification to Beneficiary & Coordinator
                        try {
                            $cancelNotifTitle = "❌ Teleconsultation Cancelled · " . $tcNum;
                            $cancelNotifBody = "Your Doctor Tele-Consultation scheduled for $aptDateCancel $slotCancel has been cancelled. Reason: $cancelReason.";

                            $benIds = array_unique(array_filter([
                                $tc['beneficiary_id'] ?? '',
                                $benPhoneCancel,
                                !empty($benPhoneCancel) ? ('user_' . preg_replace('/\D/', '', $benPhoneCancel)) : '',
                            ]));
                            foreach ($benIds as $bId) {
                                $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, ?, ?, ?, ?)")
                                    ->execute(["notif_" . time() . "_" . rand(100, 999), $bId, $cancelNotifTitle, $cancelNotifBody, $id]);
                            }

                            // Also notify coordinator
                            $pdo->prepare("INSERT INTO notifications (id, user_id, title, body, case_id) VALUES (?, 'coordinator', ?, ?, ?)")
                                ->execute(["notif_" . time() . "_" . rand(100, 999), "❌ Teleconsultation Cancelled · " . $tcNum, "Teleconsultation for $benName on $aptDateCancel $slotCancel was cancelled. Reason: $cancelReason.", $id]);
                        } catch (Exception $e) {
                            error_log("Error inserting cancel in-app notifications: " . $e->getMessage());
                        }

                        // 2. Email to Beneficiary
                        if (!empty($benEmailCancel) && filter_var($benEmailCancel, FILTER_VALIDATE_EMAIL)) {
                            try {
                                $cancelContent = '
                                  <p style="font-size: 15px; color: #1E293B; line-height: 1.6; margin-bottom: 18px;">
                                    Dear <strong>' . htmlspecialchars($benName) . '</strong>,
                                  </p>
                                  <p style="font-size: 14.5px; color: #334155; line-height: 1.6; margin-bottom: 20px;">
                                    Your Doctor Tele-Consultation appointment has been cancelled. Below are the details:
                                  </p>
                                  <div style="background-color: #FEF2F2; border: 1px solid #FECACA; border-radius: 12px; padding: 18px 22px; margin-bottom: 22px;">
                                    <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
                                      <tr>
                                        <td style="padding: 7px 0; color: #64748B; width: 40%;">Status:</td>
                                        <td style="padding: 7px 0; font-weight: 700; color: #DC2626;">CANCELLED</td>
                                      </tr>
                                      <tr>
                                        <td style="padding: 7px 0; color: #64748B;">Appointment ID:</td>
                                        <td style="padding: 7px 0; font-weight: 700; color: #0F172A;">' . htmlspecialchars($tcNum) . '</td>
                                      </tr>
                                      <tr>
                                        <td style="padding: 7px 0; color: #64748B;">Originally Scheduled:</td>
                                        <td style="padding: 7px 0; font-weight: 600; color: #0F172A;">' . htmlspecialchars($aptDateCancel . ' ' . $slotCancel) . '</td>
                                      </tr>
                                      <tr>
                                        <td style="padding: 7px 0; color: #64748B;">Doctor:</td>
                                        <td style="padding: 7px 0; font-weight: 600; color: #0F172A;">' . htmlspecialchars($docName) . '</td>
                                      </tr>
                                      <tr>
                                        <td style="padding: 7px 0; color: #64748B;">Reason:</td>
                                        <td style="padding: 7px 0; color: #B91C1C; font-weight: 600;">' . htmlspecialchars($cancelReason) . '</td>
                                      </tr>
                                    </table>
                                  </div>
                                  <p style="font-size: 14px; color: #475569; line-height: 1.6; margin-bottom: 20px;">
                                    If you wish to reschedule or need further medical support, please contact our 24/7 helpline or book a new appointment in the ABHAYAM App.
                                  </p>
                                  <div style="text-align: center; margin: 24px 0;">
                                    <a href="https://app.abhayam.in" style="background-color: #0F172A; color: #FFFFFF; text-decoration: none; padding: 13px 32px; border-radius: 10px; font-weight: 700; font-size: 14.5px; display: inline-block;">
                                      Open ABHAYAM App
                                    </a>
                                  </div>
                                  <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 20px;">24/7 Helpline: +91 95146 92026 | ABHAYAM</p>
                                ';
                                $cancelHtml = buildAbhayamEmailTemplate('APPOINTMENT CANCELLED', '#DC2626', "Teleconsultation Cancelled · " . $tcNum, $cancelContent);
                                sendAbhayamMail($benEmailCancel, "❌ ABHAYAM: Your Teleconsultation Has Been Cancelled [" . $tcNum . "]", $cancelHtml, $benName);
                            } catch (Exception $e) {
                                error_log("Error sending beneficiary cancellation email: " . $e->getMessage());
                            }
                        }

                        // 3. Email to Doctor
                        if (!empty($docEmail) && filter_var($docEmail, FILTER_VALIDATE_EMAIL)) {
                            try {
                                $docCancelContent = '
                                  <p style="font-size: 15px; color: #1E293B; line-height: 1.6; margin-bottom: 18px;">
                                    Dear <strong>' . htmlspecialchars($docName) . '</strong>,
                                  </p>
                                  <p style="font-size: 14.5px; color: #334155; line-height: 1.6; margin-bottom: 20px;">
                                    The patient tele-consultation appointment <strong>' . htmlspecialchars($tcNum) . '</strong> for <strong>' . htmlspecialchars($benName) . '</strong> originally scheduled for <strong>' . htmlspecialchars($aptDateCancel . ' ' . $slotCancel) . '</strong> has been cancelled.
                                  </p>
                                  <div style="background-color: #FEF2F2; border: 1px solid #FECACA; border-radius: 12px; padding: 18px 22px; margin-bottom: 22px;">
                                    <p style="margin: 0; font-size: 14px; color: #B91C1C;"><strong>Reason:</strong> ' . htmlspecialchars($cancelReason) . '</p>
                                  </div>
                                  <p style="font-size: 12.5px; color: #64748B; text-align: center; margin-top: 20px;">ABHAYAM Tele-Care Helpline: +91 95146 92026</p>
                                ';
                                $docCancelHtml = buildAbhayamEmailTemplate('APPOINTMENT CANCELLED', '#DC2626', "Teleconsultation Cancelled · " . $tcNum, $docCancelContent);
                                sendAbhayamMail($docEmail, "ABHAYAM: Patient Appointment Cancelled - " . $benName . " [" . $tcNum . "]", $docCancelHtml, $docName);
                            } catch (Exception $e) {
                                error_log("Error sending doctor cancellation email: " . $e->getMessage());
                            }
                        }

                        // 4. WhatsApp to Beneficiary (matches template abhayam_teleconsultation_cancelled)
                        if (!empty($benPhoneCancel)) {
                            $benWaCancel = "Appointment Cancelled\n"
                                         . "Dear " . ($benName ?: 'Patient') . ",\n\n"
                                         . "Your Doctor Tele-Consultation appointment (ID: " . $tcNum . ") scheduled for "
                                         . (!empty($aptDateCancel) ? $aptDateCancel : 'your scheduled date') . " at " . (!empty($slotCancel) ? $slotCancel : 'your scheduled time') . " has been cancelled.\n\n"
                                         . "📝 Reason: " . $cancelReason . "\n\n"
                                         . "If you wish to reschedule or need further medical support, please contact our helpline or re-book through the ABHAYAM App.\n\n"
                                         . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                            sendAbhayamWhatsApp($benPhoneCancel, $benName, $benWaCancel, ['event' => 'teleconsult_cancelled', 'values' => ['appointment_number' => $tcNum, 'appointment_date' => $aptDateCancel ?: 'your scheduled date', 'time_slot' => $slotCancel ?: 'your scheduled time', 'reason' => $cancelReason]]);
                        }
                    } catch (Exception $e) {
                        error_log("Error sending teleconsultation cancellation notifications: " . $e->getMessage());
                    }
                }
            }

            sendImmediateResponseAndContinue(json_encode($tc));
            if (!headers_sent()) {
                echo json_encode($tc);
            }
            exit();
        }

        http_response_code(400);
        echo json_encode(["error" => "Missing appointment ID"]);
        exit();
    }
}

// ─────────────────────── EMERGENCY SOS CASES ───────────────────────
if (matchRoute($uri, '/sos_cases') || matchRoute($uri, '/rest/sos_cases')) {
    // Fast one-time check for columns using a lock file so we NEVER run DDL on hot poll loops
    $sosMigLock = __DIR__ . '/.sos_migrated.lock';
    if (!file_exists($sosMigLock)) {
        try {
            if (!$pdo->query("SHOW COLUMNS FROM sos_cases LIKE 'appointment_at'")->fetch()) {
                $pdo->exec("ALTER TABLE sos_cases ADD COLUMN appointment_at VARCHAR(40) NULL");
            }
            if (!$pdo->query("SHOW COLUMNS FROM sos_cases LIKE 'service_type'")->fetch()) {
                $pdo->exec("ALTER TABLE sos_cases ADD COLUMN service_type VARCHAR(100) NULL");
            }
            @file_put_contents($sosMigLock, '1');
        } catch (Throwable $e) {}
    }
    if ($method === 'DELETE') {
        $delId = null;
        if (preg_match('#/sos_cases/([^/?]+)#', $uri, $m)) {
            $delId = $m[1];
        } elseif (!empty($_GET['id'])) {
            $delId = str_replace('eq.', '', $_GET['id']);
        }
        if (!empty($delId)) {
            $stmt = $pdo->prepare("DELETE FROM case_updates WHERE case_id = ?");
            $stmt->execute([$delId]);
            $stmt = $pdo->prepare("DELETE FROM sos_cases WHERE id = ? OR case_number = ?");
            $stmt->execute([$delId, $delId]);
            echo json_encode(["success" => true, "message" => "Case $delId deleted"]);
            exit();
        }
        if (isset($_GET['clear_all']) && $_GET['clear_all'] === 'true') {
            $pdo->exec("DELETE FROM case_updates");
            $pdo->exec("DELETE FROM sos_cases");
            echo json_encode(["success" => true, "message" => "All emergency requests cleared"]);
            exit();
        }
        echo json_encode(["error" => "Specify case ID to delete"]);
        exit();
    }
    if ($method === 'GET') {
        $where = [];
        $params = [];

        // 1. Status Filter Optimization
        $statusParam = strtolower(trim((string)($_GET['status'] ?? '')));
        if ($statusParam === 'active') {
            $where[] = "sc.status IN ('triggered', 'pending', 'new', 'volunteer_assigned', 'accepted', 'in_progress', 'arrived', 'hospital_reached')";
        } elseif ($statusParam === 'completed' || $statusParam === 'closed') {
            $where[] = "sc.status IN ('completed', 'closed', 'resolved', 'discharged')";
        } elseif ($statusParam === 'cancelled') {
            $where[] = "sc.status IN ('cancelled', 'dropped')";
        } elseif ($statusParam === 'ongoing') {
            $where[] = "sc.status IN ('volunteer_assigned', 'accepted', 'in_progress', 'arrived', 'hospital_reached')";
        }

        // 2. Specific case by ID (from path or query param)
        if (preg_match('#^/sos_cases/([^/?]+)#', $uri, $m)) {
            $where[] = "sc.id = ?";
            $params[] = $m[1];
        } elseif (!empty($_GET['id'])) {
            $targetId = str_replace('eq.', '', $_GET['id']);
            $where[] = "sc.id = ?";
            $params[] = $targetId;
        }

        // 3. Date Range Filter Optimization
        if (!empty($_GET['from'])) {
            $where[] = "sc.triggered_at >= ?";
            $params[] = $_GET['from'] . ' 00:00:00';
        }
        if (!empty($_GET['to'])) {
            $where[] = "sc.triggered_at <= ?";
            $params[] = $_GET['to'] . ' 23:59:59';
        }

        // 4. Beneficiary Filter (direct eq. or query param)
        if (!empty($_GET['beneficiary_id'])) {
            $targetBenId = str_replace('eq.', '', $_GET['beneficiary_id']);
            $where[] = "(sc.beneficiary_id = ? OR p.id = ? OR p_phone.id = ? OR p.phone = ? OR p_phone.phone = ?)";
            $params[] = $targetBenId; $params[] = $targetBenId; $params[] = $targetBenId; $params[] = $targetBenId; $params[] = $targetBenId;
        }

        // 5. PostgREST .or() Filter (e.g. or=(beneficiary_id.eq.X,beneficiary_phone.eq.Y))
        if (!empty($_GET['or'])) {
            $orRaw = trim((string)$_GET['or'], '() ');
            $orTokens = explode(',', $orRaw);
            $orParts = [];
            foreach ($orTokens as $tok) {
                if (strpos($tok, '.eq.') !== false) {
                    list($field, $val) = explode('.eq.', $tok, 2);
                    $field = trim($field);
                    $val = trim($val);
                    if ($field === 'beneficiary_id' || $field === 'beneficiary_phone') {
                        $orParts[] = "(sc.beneficiary_id = ? OR p.id = ? OR p.phone = ? OR p_phone.phone = ?)";
                        $params[] = $val; $params[] = $val; $params[] = $val; $params[] = $val;
                    } elseif ($field === 'status') {
                        $orParts[] = "sc.status = ?";
                        $params[] = $val;
                    } elseif ($field === 'hospital_id') {
                        $orParts[] = "sc.hospital_id = ?";
                        $params[] = $val;
                    } elseif ($field === 'assigned_volunteer_id') {
                        $orParts[] = "(sc.assigned_volunteer_id = ? OR ap.id = ?)";
                        $params[] = $val; $params[] = $val;
                    }
                }
            }
            if (!empty($orParts)) {
                $where[] = '(' . implode(' OR ', $orParts) . ')';
            }
        }

        // 6. Assigned Volunteer Filter
        if (!empty($_GET['assigned_volunteer_id'])) {
            $targetVolId = str_replace('eq.', '', $_GET['assigned_volunteer_id']);
            $where[] = "(sc.assigned_volunteer_id = ? OR ap.id = ? OR ap.phone = ?)";
            $params[] = $targetVolId; $params[] = $targetVolId; $params[] = $targetVolId;
        }

        // 7. Hospital Filter
        if (!empty($_GET['hospital_id'])) {
            $where[] = "sc.hospital_id = ?";
            $params[] = $_GET['hospital_id'];
        }

        // 8. Search keyword
        if (!empty($_GET['search'])) {
            $q = '%' . trim($_GET['search']) . '%';
            $where[] = "(sc.case_number LIKE ? OR sc.notes LIKE ? OR p.full_name LIKE ? OR p.phone LIKE ? OR p_phone.full_name LIKE ? OR p_phone.phone LIKE ? OR h.name LIKE ? OR ap.full_name LIKE ? OR ap_phone.full_name LIKE ?)";
            $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q; $params[] = $q;
        }

        $whereClause = !empty($where) ? ('WHERE ' . implode(' AND ', $where)) : '';

        // Optional Pagination
        $limitClause = '';
        if (isset($_GET['limit'])) {
            $limit = max(1, min(200, (int)$_GET['limit']));
            $offset = max(0, (int)($_GET['offset'] ?? (isset($_GET['page']) ? ((max(1, (int)$_GET['page']) - 1) * $limit) : 0)));
            $limitClause = "LIMIT $limit OFFSET $offset";
        }

        $sql = "
            SELECT sc.id,
                   sc.case_number,
                   sc.beneficiary_id,
                   sc.assigned_volunteer_id,
                   sc.appointment_at,
                   sc.hospital_id,
                   sc.latitude,
                   sc.longitude,
                   sc.notes,
                   sc.service_type,
                   sc.status AS status,
                   sc.triggered_at,
                   COALESCE(p.full_name, p_phone.full_name, 'Senior Beneficiary') AS beneficiary_name,
                   COALESCE(p.phone, p_phone.phone) AS beneficiary_phone,
                   COALESCE(p.photo_url, p_phone.photo_url) AS beneficiary_photo_url,
                   COALESCE(b.beneficiary_code, '') AS beneficiary_code,
                   h.name AS hospital_name,
                   COALESCE(ap.full_name, ap_phone.full_name) AS assigned_staff_name,
                   COALESCE(ap.phone, ap_phone.phone) AS assigned_staff_phone,
                   COALESCE(ap.role, ap_phone.role) AS assigned_staff_role,
                   COALESCE(ap.photo_url, ap_phone.photo_url) AS assigned_staff_photo_url,
                   COALESCE(fbr_p.full_name, '') AS field_registered_by_name,
                   COALESCE(fbr_p.phone, '') AS field_registered_by_phone,
                   COALESCE(fbr_p.role, '') AS field_registered_by_role,
                   COALESCE(fbr_p.volunteer_type, '') AS field_registered_by_volunteer_type
            FROM sos_cases sc
            LEFT JOIN profiles p ON p.id = sc.beneficiary_id
            LEFT JOIN profiles p_phone ON (p.id IS NULL AND p_phone.phone = sc.beneficiary_id)
            LEFT JOIN beneficiaries b ON (b.id = sc.beneficiary_id OR (p.id IS NOT NULL AND b.id = p.id) OR (p_phone.id IS NOT NULL AND b.id = p_phone.id))
            LEFT JOIN hospitals h ON sc.hospital_id = h.id
            LEFT JOIN profiles ap ON ap.id = sc.assigned_volunteer_id
            LEFT JOIN profiles ap_phone ON (ap.id IS NULL AND ap_phone.phone = sc.assigned_volunteer_id)
            LEFT JOIN field_beneficiary_registrations fbr ON (fbr.id = sc.beneficiary_id OR fbr.id = p.id OR (p_phone.id IS NOT NULL AND fbr.id = p_phone.id))
            LEFT JOIN profiles fbr_p ON fbr_p.id = fbr.created_by
            $whereClause
            ORDER BY sc.triggered_at DESC
            $limitClause
        ";

        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);

        foreach ($rows as &$r) {
            $creatorId = '';
            $creatorName = '';
            $creatorPhone = '';
            $creatorRole = '';

            if (isset($r['notes']) && strpos($r['notes'], '⟦CREATOR|') !== false) {
                $cParts = explode('⟦CREATOR|', $r['notes']);
                $sub = explode('⟧', $cParts[1] ?? '')[0] ?? '';
                $cTokens = explode('|', $sub);
                $creatorId = $cTokens[0] ?? '';
                $creatorName = $cTokens[1] ?? '';
                $creatorPhone = $cTokens[2] ?? '';
                $creatorRole = $cTokens[3] ?? '';
            }

            if (empty($creatorName) && !empty($r['field_registered_by_name'])) {
                $creatorName = $r['field_registered_by_name'];
                $creatorPhone = $r['field_registered_by_phone'] ?? '';
                $creatorRole = !empty($r['field_registered_by_role']) ? $r['field_registered_by_role'] : 'field_executive';
            }

            $isFieldExec = false;
            $checkRole = strtolower($creatorRole);
            if (strpos($checkRole, 'field') !== false ||
                ($checkRole === 'volunteer' && ($r['field_registered_by_volunteer_type'] ?? '') === 'salaried')) {
                $isFieldExec = true;
            }

            if (!empty($creatorName)) {
                $r['created_by_name'] = $creatorName;
                $r['created_by_phone'] = $creatorPhone;
                $r['created_by_role'] = $creatorRole;
                $r['is_created_by_field_exec'] = $isFieldExec;
            }

            if (isset($r['notes']) && strpos($r['notes'], '⟦BEN|') !== false) {
                $parts = explode('⟦BEN|', $r['notes']);
                $afterBen = explode('⟧', $parts[1] ?? '', 2);
                $bParts = explode('|', $afterBen[0] ?? '');
                $name = $bParts[0] ?? '';
                $phone = $bParts[1] ?? '';
                $restOfNotes = $afterBen[1] ?? '';
                if ((empty($r['beneficiary_name']) || $r['beneficiary_name'] === 'Senior Beneficiary') && !empty($name)) {
                    $r['beneficiary_name'] = $name;
                }
                $cleanPhoneDigits = preg_replace('/\D/', '', $phone);
                if (empty($r['beneficiary_phone']) && !empty($phone) && strpos(strtoupper($phone), 'BEN-') === false && strlen($cleanPhoneDigits) >= 10) {
                    $r['beneficiary_phone'] = $phone;
                }
                if (empty($r['beneficiary_code']) && strpos(strtoupper($phone), 'BEN-') === 0) {
                    $r['beneficiary_code'] = $phone;
                }
                $r['notes'] = $parts[0] . "⟦BEN|$name|$phone|⟧" . $restOfNotes;
            }
            if (empty($r['beneficiary_phone'])) {
                $cleanDigits = preg_replace('/\D/', '', $r['beneficiary_id'] ?? '');
                if (strlen($cleanDigits) === 10) {
                    $r['beneficiary_phone'] = $cleanDigits;
                }
            }
            if (!empty($r['beneficiary_phone']) && (strpos(strtoupper($r['beneficiary_phone']), 'BEN-') === 0 || strlen(preg_replace('/\D/', '', $r['beneficiary_phone'])) < 10)) {
                $r['beneficiary_phone'] = null;
            }
            if (empty($r['beneficiary_code']) && !empty($r['beneficiary_id'])) {
                try {
                    $bcStmt = $pdo->prepare("SELECT beneficiary_code FROM beneficiaries WHERE id = ? LIMIT 1");
                    $bcStmt->execute([$r['beneficiary_id']]);
                    $bcRow = $bcStmt->fetch();
                    if ($bcRow && !empty($bcRow['beneficiary_code'])) {
                        $r['beneficiary_code'] = $bcRow['beneficiary_code'];
                    }
                } catch (Exception $e) {}
            }
            if (empty($r['beneficiary_name'])) {
                $r['beneficiary_name'] = 'Senior Beneficiary';
            }
        }
        echo json_encode($rows);
        exit();
    }
    if ($method === 'POST') {
        $caseId = !empty($body['id']) ? $body['id'] : ("case_" . time() . "_" . rand(100, 999));
        $caseNum = !empty($body['case_number']) ? $body['case_number'] : ("REQ-" . date("Y") . "-" . rand(1000, 9999));
        
        $benId = $body['beneficiary_id'] ?? '';
        $chkBen = $pdo->prepare("SELECT id FROM profiles WHERE id = ? LIMIT 1");
        $chkBen->execute([$benId]);
        $benRow = $chkBen->fetch();
        if (!$benRow) {
            $digits = preg_replace('/\D/', '', $benId);
            if (strlen($digits) >= 10) {
                $last10 = substr($digits, -10);
                $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? OR phone LIKE ? LIMIT 1");
                $pStmt->execute([$last10, "%$last10"]);
                $benRow = $pStmt->fetch();
                if ($benRow) $benId = $benRow['id'];
            }
        }
        if (!$benRow && !empty($body['notes'])) {
            if (preg_match('/⟦BEN\|([^|]+)\|([^|]+)/', $body['notes'], $mTag)) {
                $tagDigits = preg_replace('/\D/', '', $mTag[2]);
                if (strlen($tagDigits) >= 10) {
                    $last10 = substr($tagDigits, -10);
                    $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? OR phone LIKE ? LIMIT 1");
                    $pStmt->execute([$last10, "%$last10"]);
                    $benRow = $pStmt->fetch();
                    if ($benRow) $benId = $benRow['id'];
                }
            }
        }
        // If profile STILL doesn't exist, create a stub profile so MySQL foreign key constraint never fails!
        if (!$benRow) {
            $stubName = 'Senior Beneficiary';
            $stubPhone = preg_replace('/\D/', '', $benId);
            if (!empty($body['notes']) && preg_match('/⟦BEN\|([^|]+)\|([^|]+)/', $body['notes'], $mTag)) {
                $stubName = trim($mTag[1]);
                $stubPhone = preg_replace('/\D/', '', $mTag[2]);
            }
            if (empty($stubPhone) || strlen($stubPhone) < 10) $stubPhone = '9' . rand(100000000, 999999999);
            $stubId = !empty($benId) && strlen($benId) > 3 ? $benId : ('user_' . time() . '_' . rand(100, 999));
            try {
                $insStub = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, role, is_active) VALUES (?, ?, ?, 'beneficiary', 1)");
                $insStub->execute([$stubId, $stubName, $stubPhone]);
                $benId = $stubId;
            } catch (Exception $e) {
                $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? LIMIT 1");
                $pStmt->execute([$stubPhone]);
                $pRow = $pStmt->fetch();
                if ($pRow) $benId = $pRow['id'];
            }
        }

        $volId = $body['assigned_volunteer_id'] ?? null;
        if (!empty($volId)) {
            $chkVol = $pdo->prepare("SELECT id FROM profiles WHERE id = ? LIMIT 1");
            $chkVol->execute([$volId]);
            $vRow = $chkVol->fetch();
            if (!$vRow) {
                $vDigits = preg_replace('/\D/', '', $volId);
                if (strlen($vDigits) >= 10) {
                    $v10 = substr($vDigits, -10);
                    $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? OR phone LIKE ? LIMIT 1");
                    $pStmt->execute([$v10, "%$v10"]);
                    $vRow = $pStmt->fetch();
                    $volId = $vRow ? $vRow['id'] : null;
                } else {
                    $volId = null;
                }
            }
        }

        // Strict duplicate case check: A beneficiary CANNOT have multiple active/open cases!
        if (!empty($benId)) {
            $benPhoneVal = '';
            try {
                $pFetch = $pdo->prepare("SELECT phone FROM profiles WHERE id = ? LIMIT 1");
                $pFetch->execute([$benId]);
                $pRowFetch = $pFetch->fetch();
                if ($pRowFetch && !empty($pRowFetch['phone'])) {
                    $benPhoneVal = preg_replace('/\D/', '', $pRowFetch['phone']);
                }
            } catch (Exception $e) {}

            $cleanDigits = preg_replace('/\D/', '', $benId);
            $last10 = (strlen($cleanDigits) >= 10) ? substr($cleanDigits, -10) : (strlen($benPhoneVal) >= 10 ? substr($benPhoneVal, -10) : '');

            $dupSql = "SELECT sc.*, p.full_name AS ben_name, p.phone AS ben_phone 
                       FROM sos_cases sc 
                       LEFT JOIN profiles p ON (sc.beneficiary_id = p.id OR sc.beneficiary_id = CONCAT('ben_', p.phone)) 
                       WHERE (sc.beneficiary_id = ? OR sc.beneficiary_id = ?" . (!empty($last10) ? " OR p.phone LIKE ? OR sc.notes LIKE ?" : "") . ") 
                         AND LOWER(sc.status) NOT IN ('discharged', 'resolved', 'closed', 'cancelled', 'completed') 
                       ORDER BY sc.triggered_at DESC LIMIT 1";
            $dupParams = [$benId, "ben_$cleanDigits"];
            if (!empty($last10)) {
                $dupParams[] = "%$last10%";
                $dupParams[] = "%$last10%";
            }
            $dupStmt = $pdo->prepare($dupSql);
            $dupStmt->execute($dupParams);
            $existingDup = $dupStmt->fetch(PDO::FETCH_ASSOC);

            if ($existingDup) {
                http_response_code(409); // Conflict
                header('Content-Type: application/json; charset=UTF-8');
                $cNum = $existingDup['case_number'] ?? 'REQ';
                $st = strtoupper($existingDup['status'] ?? 'ACTIVE');
                echo json_encode([
                    "error" => "Beneficiary already has an active request in progress ($cNum · $st). Multiple active requests cannot be created for the same beneficiary until the previous request is completed or closed.",
                    "existing_case" => $existingDup
                ]);
                exit();
            }
        }

        $trigAt = !empty($body['triggered_at']) ? $body['triggered_at'] : gmdate('Y-m-d H:i:s');
        $apptAt = !empty($body['appointment_at']) ? $body['appointment_at'] : null;
        try {
            $stmt = $pdo->prepare("INSERT INTO sos_cases (id, case_number, beneficiary_id, latitude, longitude, hospital_id, notes, status, assigned_volunteer_id, triggered_at, appointment_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
            $stmt->execute([
                $caseId, $caseNum, $benId,
                $body['latitude'] ?? null, $body['longitude'] ?? null,
                $body['hospital_id'] ?? null, $body['notes'] ?? null, $body['status'] ?? 'triggered',
                $volId,
                $trigAt,
                $apptAt
            ]);
        } catch (Exception $e) {
            try {
                $stmt = $pdo->prepare("INSERT INTO sos_cases (id, case_number, beneficiary_id, latitude, longitude, hospital_id, notes, status, appointment_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)");
                $stmt->execute([
                    $caseId, $caseNum, $benId,
                    $body['latitude'] ?? null, $body['longitude'] ?? null,
                    $body['hospital_id'] ?? null, $body['notes'] ?? null, $body['status'] ?? 'triggered',
                    $apptAt
                ]);
            } catch (Exception $e2) {
                $stmt = $pdo->prepare("INSERT INTO sos_cases (id, case_number, beneficiary_id, latitude, longitude, hospital_id, notes, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?)");
                $stmt->execute([
                    $caseId, $caseNum, $benId,
                    $body['latitude'] ?? null, $body['longitude'] ?? null,
                    $body['hospital_id'] ?? null, $body['notes'] ?? null, $body['status'] ?? 'triggered'
                ]);
            }
        }

        try {
            $updId = "upd_" . time() . "_" . rand(100, 999);
            $stmt = $pdo->prepare("INSERT INTO case_updates (id, case_id, status, note) VALUES (?, ?, ?, ?)");
            $stmt->execute([$updId, $caseId, $body['status'] ?? 'triggered', $body['notes'] ?? 'Emergency alert triggered']);
        } catch (Exception $e) {
            try {
                $stmt = $pdo->prepare("INSERT INTO case_updates (case_id, status, note) VALUES (?, ?, ?)");
                $stmt->execute([$caseId, $body['status'] ?? 'triggered', $body['notes'] ?? 'Emergency alert triggered']);
            } catch (Exception $e2) {}
        }

        // Fetch created case and deliver response
        $stmt = $pdo->prepare("SELECT * FROM sos_cases WHERE id = ?");
        $stmt->execute([$caseId]);
        $createdCaseRow = $stmt->fetch();
        if ($createdCaseRow) {
            if (isset($createdCaseRow['notes']) && strpos($createdCaseRow['notes'], '⟦CREATOR|') !== false) {
                $cParts = explode('⟦CREATOR|', $createdCaseRow['notes']);
                $sub = explode('⟧', $cParts[1] ?? '')[0] ?? '';
                $cTokens = explode('|', $sub);
                $createdCaseRow['created_by_name'] = $cTokens[1] ?? '';
                $createdCaseRow['created_by_phone'] = $cTokens[2] ?? '';
                $createdCaseRow['created_by_role'] = $cTokens[3] ?? '';
                $createdCaseRow['is_created_by_field_exec'] = (strpos(strtolower($createdCaseRow['created_by_role']), 'field') !== false);
            }
        }
        recordReportEvent($pdo, 'sos_cases', $createdCaseRow ?: []);
        $responseOutput = json_encode($createdCaseRow);

        // Trigger WhatsApp to Beneficiary & Nominees immediately, plus notifications
        triggerServiceRequestCreatedNotifications($pdo, $caseId, $body, $caseNum);

        if (!headers_sent()) {
            header('Content-Type: application/json');
            echo $responseOutput;
        }
        exit();
    }
    if ($method === 'PATCH' || $method === 'PUT') {
        $id = null;
        if (preg_match('#^/sos_cases/([^/?]+)#', $uri, $m)) {
            $id = $m[1];
        } else if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        } else if (!empty($body['id'])) {
            $id = $body['id'];
        }
        if (!empty($id)) {
            $updates = [];
            $params = [];
            if (array_key_exists('appointment_at', $body) && $body['appointment_at'] !== null) {
                $appointment = $body['appointment_at'];
                $valid = is_string($appointment) && preg_match('/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$/', $appointment);
                try {
                    $date = $valid ? new DateTimeImmutable($appointment) : null;
                    $errors = DateTimeImmutable::getLastErrors();
                    $valid = $date && (!$errors || (!$errors['warning_count'] && !$errors['error_count'])) && $date > new DateTimeImmutable('now');
                } catch (Exception $e) {
                    $valid = false;
                }
                if (!$valid) {
                    http_response_code(422);
                    echo json_encode(['error' => 'Choose a valid future appointment date and time.']);
                    exit();
                }
            }
            foreach (['status', 'assigned_volunteer_id', 'hospital_id', 'notes', 'latitude', 'longitude', 'triggered_at', 'appointment_at', 'service_type', 'beneficiary_id'] as $f) {
                if (array_key_exists($f, $body)) {
                    $val = $body[$f];
                    if ($f === 'assigned_volunteer_id') {
                        if ($val === 'none' || $val === '' || $val === 'null') {
                            $val = null;
                        } else if (!empty($val) && preg_match('/^\d{10}$/', $val)) {
                            $pStmt = $pdo->prepare("SELECT id FROM profiles WHERE phone = ? LIMIT 1");
                            $pStmt->execute([$val]);
                            $pRow = $pStmt->fetch();
                            if ($pRow) $val = $pRow['id'];
                        }
                    }
                    $updates[] = "$f = ?";
                    $params[] = $val;
                }
            }
            if (!empty($updates)) {
                $params[] = $id;
                $params[] = $id;
                $sql = "UPDATE sos_cases SET " . implode(', ', $updates) . " WHERE id = ? OR case_number = ?";
                $beforeStmt = $pdo->prepare('SELECT status, assigned_volunteer_id FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1');
                $beforeStmt->execute([$id, $id]);
                $beforeCase = $beforeStmt->fetch(PDO::FETCH_ASSOC) ?: [];
                $stmt = $pdo->prepare($sql);
                $stmt->execute($params);

                // Send immediate response to frontend so status update / assignment is instantaneous
                $fetchStmt = $pdo->prepare("SELECT * FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1");
                $fetchStmt->execute([$id, $id]);
                $updatedRow = $fetchStmt->fetch();
                recordReportEvent($pdo, 'sos_cases', $updatedRow ?: []);
                $statusChanged = pushCaseStatusChanged($beforeCase, $updatedRow ?: []);
                // Push notification to all Coordinators on case status update
                if ($statusChanged) {
                    $updBy = $body['updated_by'] ?? ($body['assigned_volunteer_id'] ?? null);
                    notifyCoordinatorCaseUpdate($pdo, $id, $body['status'] ?? ($updatedRow['status'] ?? ''), $updBy, $body['notes'] ?? '');
                }

                // If status changed to completed/resolved/closed/discharged
                $effStatus = strtolower(trim($body['status'] ?? ($updatedRow['status'] ?? '')));
                if ($statusChanged && in_array($effStatus, ['completed', 'closed', 'discharged', 'resolved'], true)) {
                    triggerCaseClosedEmail($pdo, $id);
                }

                // If status changed to cancelled
                if ($statusChanged && $effStatus === 'cancelled') {
                    $cancelReason = $body['cancel_reason'] ?? ($body['notes'] ?? 'Requested cancellation');
                    $cancelledBy = $body['cancelled_by'] ?? null;
                    triggerCaseCancelledNotifications($pdo, $id, $cancelReason, $cancelledBy);
                }

                // If assigned_volunteer_id was assigned/changed: Send staff assigned WhatsApp alert
                if (!empty($body['assigned_volunteer_id']) &&
                    ($beforeCase['assigned_volunteer_id'] ?? '') !== ($updatedRow['assigned_volunteer_id'] ?? '')) {
                    try {
                        $caseData = $pdo->query("SELECT sc.*, p.full_name as ben_name, p.phone as ben_phone, vp.full_name as vol_name, vp.phone as vol_phone, h.name as hosp_name 
                                                 FROM sos_cases sc 
                                                 LEFT JOIN profiles p ON sc.beneficiary_id = p.id 
                                                 LEFT JOIN profiles vp ON sc.assigned_volunteer_id = vp.id 
                                                 LEFT JOIN hospitals h ON sc.hospital_id = h.id 
                                                 WHERE sc.id = " . $pdo->quote($id) . " LIMIT 1")->fetch(PDO::FETCH_ASSOC);
                        if ($caseData && !empty($caseData['vol_name'])) {
                            $cNum = $caseData['case_number'] ?: ('REQ-' . substr($caseData['id'], 0, 6));
                            $cNum = str_replace(['SOS-', 'SOS', '🆘'], ['REQ-', 'REQ', 'REQ'], $cNum);
                            $vName = $caseData['vol_name'];
                            $vPhone = $caseData['vol_phone'] ?: '';
                            $bName = $caseData['ben_name'] ?: 'Valued Beneficiary';
                            $bPhone = $caseData['ben_phone'] ?: '';
                            $hName = $caseData['hosp_name'] ?: 'Designated Hospital';
                            $sName = $caseData['service_type'] ?: 'Care Service';

                            // 1. WhatsApp & FCM Push to Field Executive (matches approved template abhayam_staff_case_assigned)
                            if (!empty($vPhone)) {
                                $staffWaMsg = "New Case Allocated to You\n"
                                            . "Hello " . $vName . ",\n\n"
                                            . "You have been allocated a care request by the Coordinator:\n\n"
                                            . "• Case ID: " . $cNum . "\n"
                                            . "• Beneficiary: " . $bName . "\n"
                                            . "• Contact: " . $bPhone . "\n"
                                            . "• Hospital: " . $hName . "\n"
                                            . "• Service:" . $sName . "\n\n"
                                            . "Please open your app to view full details and update your arrival status.\n"
                                            . "ABHAYAM Field Operations Team";
                                sendAbhayamWhatsApp($vPhone, $vName, $staffWaMsg, ['event' => 'staff_case_assigned', 'values' => ['case_number' => $cNum, 'beneficiary_name' => $bName, 'beneficiary_phone' => $bPhone, 'hospital_name' => $hName, 'service_type' => $sName]]);
                            }

                            // FCM Push Notification directly to allocated Field Executive / Volunteer
                            $assignTarget = $vPhone ?: ($body['assigned_volunteer_id'] ?? '');
                            if (empty($vPhone) && !empty($assignTarget)) {
                                sendAbhayamFCMNotification($pdo, $assignTarget, "📋 Case Allocated (#$cNum)", "Hello $vName, service request #$cNum for $bName ($bPhone) has been allocated to you.", [
                                    'type' => 'case_assigned',
                                    'case_id' => $cNum,
                                    'beneficiary_name' => $bName,
                                    'beneficiary_phone' => $bPhone
                                ]);
                            }

                            // 2. WhatsApp to Beneficiary
                            if (!empty($bPhone)) {
                                $assignWaMsg = "ABHAYAM Field Executive Assigned\n"
                                             . "Dear " . $bName . ",\n\n"
                                             . "Field Executive " . $vName . (!empty($vPhone) ? (" (" . $vPhone . ") ") : " ") . "has been assigned to your service request " . $cNum . ".\n\n"
                                             . "They are coordinating and on their way to assist you. You can track live updates in the ABHAYAM app.\n\n"
                                             . "24/7 Helpline: +91 95146 92026 | ABHAYAM";
                                sendAbhayamWhatsApp($bPhone, $bName, $assignWaMsg, ['event' => 'staff_assigned', 'values' => ['case_number' => $cNum, 'staff_name' => $vName, 'staff_phone' => $vPhone, 'hospital_name' => $hName]]);
                            }
                        }
                    } catch (Exception $e) {
                        error_log("Error sending staff assigned WhatsApp: " . $e->getMessage());
                    }
                }

                sendImmediateResponseAndContinue(json_encode($updatedRow));
            }
            if (!headers_sent()) {
                $stmt = $pdo->prepare("SELECT * FROM sos_cases WHERE id = ?");
                $stmt->execute([$id]);
                echo json_encode($stmt->fetch());
            }
            exit();
        }
        echo json_encode(["status" => "error", "message" => "Missing case ID"]);
        exit();
    }
}

// ─────────────────────── PAYMENTS / DONATIONS ───────────────────────
if (matchRoute($uri, '/payments') || matchRoute($uri, '/rest/payments')) {
    if ($method === 'DELETE') {
        $pdo->exec("DELETE FROM payments");
        echo json_encode(["success" => true, "message" => "All donation payments cleared"]);
        exit();
    }
    if ($method === 'GET') {
        // Join with profiles to get donor name/phone for display
        $stmt = $pdo->query("
            SELECT py.*,
                   p.full_name, p.phone AS donor_phone
            FROM payments py
            LEFT JOIN profiles p ON py.beneficiary_id = p.id
            ORDER BY py.created_at DESC
        ");
        $rows = $stmt->fetchAll();
        $result = array_map(function($r) {
            $r['profiles'] = [
                'full_name' => $r['full_name'],
                'phone'     => $r['donor_phone'],
            ];
            unset($r['full_name'], $r['donor_phone']);
            return $r;
        }, $rows);
        echo json_encode($result);
        exit();
    }
    if ($method === 'POST') {
        $payId = "pay_" . time();
        $stmt = $pdo->prepare("INSERT INTO payments (id, beneficiary_id, case_id, amount, method, razorpay_payment_id, note, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?)");
        $stmt->execute([
            $payId, $body['beneficiary_id'] ?? null, $body['case_id'] ?? null,
            $body['amount'] ?? 0.0, $body['method'] ?? 'UPI', $body['razorpay_payment_id'] ?? null,
            $body['note'] ?? null, $body['status'] ?? 'success'
        ]);
        echo json_encode(["id" => $payId, "success" => true]);
        exit();
    }
}

// ─────────────────────── EMERGENCY CONTACTS ───────────────────────
if (matchRoute($uri, '/emergency_contacts') || matchRoute($uri, '/rest/emergency_contacts')) {
    if ($method === 'GET') {
        $benId = null;
        if (isset($_GET['beneficiary_id'])) {
            $benId = str_replace('eq.', '', $_GET['beneficiary_id']);
        }
        $phone = null;
        if (isset($_GET['phone'])) {
            $phone = str_replace('eq.', '', $_GET['phone']);
        }

        if ($benId !== null) {
            $stmt = $pdo->prepare("SELECT * FROM emergency_contacts WHERE beneficiary_id = ? ORDER BY priority ASC");
            $stmt->execute([$benId]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else if ($phone !== null) {
            $stmt = $pdo->prepare("SELECT * FROM emergency_contacts WHERE phone = ?");
            $stmt->execute([$phone]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else {
            $stmt = $pdo->query("SELECT * FROM emergency_contacts ORDER BY priority ASC");
            echo json_encode($stmt->fetchAll());
            exit();
        }
    }
    if ($method === 'POST') {
        $id = $body['id'] ?? ("contact_" . time());
        $benId = $body['beneficiary_id'] ?? '';
        $name = $body['name'] ?? '';
        $phone = preg_replace('/\D/', '', $body['phone'] ?? '');
        $relationship = $body['relationship'] ?? '';
        $priority = $body['priority'] ?? 1;

        // Check if there is already a contact for this beneficiary and priority
        $stmt = $pdo->prepare("SELECT id FROM emergency_contacts WHERE beneficiary_id = ? AND priority = ? LIMIT 1");
        $stmt->execute([$benId, $priority]);
        $existing = $stmt->fetch();
        
        if ($existing) {
            // Update existing contact
            $stmt = $pdo->prepare("UPDATE emergency_contacts SET name = ?, phone = ?, relationship = ? WHERE id = ?");
            $stmt->execute([$name, $phone, $relationship, $existing['id']]);
            $id = $existing['id'];
        } else {
            // Insert new contact
            $stmt = $pdo->prepare("INSERT INTO emergency_contacts (id, beneficiary_id, name, phone, relationship, priority) VALUES (?, ?, ?, ?, ?, ?)");
            $stmt->execute([$id, $benId, $name, $phone, $relationship, $priority]);
        }
        echo json_encode(["success" => true, "id" => $id]);
        exit();
    }
    if ($method === 'DELETE') {
        $id = null;
        if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        }
        if ($id !== null) {
            $stmt = $pdo->prepare("DELETE FROM emergency_contacts WHERE id = ?");
            $stmt->execute([$id]);
        } else {
            $pdo->exec("DELETE FROM emergency_contacts");
        }
        echo json_encode(["success" => true]);
        exit();
    }
}

// ─────────────────────── CASE UPDATES ───────────────────────
if (matchRoute($uri, '/case_updates') || matchRoute($uri, '/rest/case_updates')) {
    if ($method === 'GET') {
        $caseId = null;
        if (isset($_GET['case_id'])) {
            $caseId = str_replace('eq.', '', $_GET['case_id']);
        }
        $order = "ASC";
        if (isset($_GET['order']) && stripos($_GET['order'], 'desc') !== false) {
            $order = "DESC";
        }
        if ($caseId !== null) {
            $stmt = $pdo->prepare("SELECT * FROM case_updates WHERE case_id = ? ORDER BY created_at $order, id $order");
            $stmt->execute([$caseId]);
            echo json_encode($stmt->fetchAll());
            exit();
        } else {
            $stmt = $pdo->query("SELECT * FROM case_updates ORDER BY created_at $order, id $order");
            echo json_encode($stmt->fetchAll());
            exit();
        }
    }
    if ($method === 'POST') {
        $caseId = $body['case_id'] ?? '';
        $status = $body['status'] ?? '';
        $note = $body['note'] ?? '';
        $updatedBy = $body['updated_by'] ?? null;

        try {
            $beforeStmt = $pdo->prepare('SELECT status FROM sos_cases WHERE id = ? LIMIT 1');
            $beforeStmt->execute([$caseId]);
            $beforeCase = $beforeStmt->fetch(PDO::FETCH_ASSOC) ?: [];
            $statusChanged = pushCaseStatusChanged($beforeCase, ['status' => $status]);
            $stmt = $pdo->prepare("INSERT INTO case_updates (case_id, status, note, updated_by) VALUES (?, ?, ?, ?)");
            $stmt->execute([$caseId, $status, $note, $updatedBy]);
            $updateId = $pdo->lastInsertId();
            
            if (!empty($caseId) && !empty($status)) {
                try {
                    $stmt2 = $pdo->prepare("UPDATE sos_cases SET status = ? WHERE id = ?");
                    $stmt2->execute([$status, $caseId]);
                } catch (Exception $e) {}
            }

            // Timeline entries also record edits; only actual status transitions send alerts.
            if ($statusChanged) notifyCoordinatorCaseUpdate($pdo, $caseId, $status, $updatedBy, $note);

            if ($statusChanged && in_array(strtolower(trim($status)), ['completed', 'closed', 'discharged', 'resolved'])) {
                triggerCaseClosedEmail($pdo, $caseId);
            }

            echo json_encode(["success" => true, "id" => $updateId]);
            exit();
        } catch (Exception $e) {
            echo json_encode(["error" => $e->getMessage()]);
            exit();
        }
    }
    if ($method === 'DELETE') {
        $id = null;
        if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        }
        $caseId = null;
        if (isset($_GET['case_id'])) {
            $caseId = str_replace('eq.', '', $_GET['case_id']);
        }
        if ($id !== null) {
            $stmt = $pdo->prepare("DELETE FROM case_updates WHERE id = ?");
            $stmt->execute([$id]);
        } else if ($caseId !== null) {
            $stmt = $pdo->prepare("DELETE FROM case_updates WHERE case_id = ?");
            $stmt->execute([$caseId]);
        } else {
            $pdo->exec("DELETE FROM case_updates");
        }
        echo json_encode(["success" => true]);
        exit();
    }
    if ($method === 'PATCH') {
        $id = null;
        if (isset($_GET['id'])) {
            $id = str_replace('eq.', '', $_GET['id']);
        }
        if (!empty($id)) {
            $sets = [];
            $vals = [];
            foreach ($body as $k => $v) {
                $sets[] = "`$k` = ?";
                $vals[] = $v;
            }
            $vals[] = $id;
            $stmt = $pdo->prepare("UPDATE case_updates SET " . implode(", ", $sets) . " WHERE id = ?");
            $stmt->execute($vals);
            echo json_encode(["success" => true, "updated" => $id]);
            exit();
        }
    }
}

// ─────────────────────── CASE RATINGS & REVIEWS ───────────────────────
if (matchRoute($uri, '/case_ratings') || matchRoute($uri, '/rest/case_ratings')) {
    if ($method === 'GET') {
        $where = [];
        $params = [];
        if (!empty($_GET['volunteer_id'])) {
            $where[] = "(cr.volunteer_id = ? OR sc.assigned_volunteer_id = ?)";
            $cleanVol = str_replace('eq.', '', $_GET['volunteer_id']);
            $params[] = $cleanVol;
            $params[] = $cleanVol;
        }
        if (!empty($_GET['case_id'])) {
            $where[] = "cr.case_id = ?";
            $params[] = str_replace('eq.', '', $_GET['case_id']);
        }
        $sql = "SELECT cr.case_id,
                       COALESCE(NULLIF(cr.volunteer_id, ''), sc.assigned_volunteer_id, '') AS volunteer_id,
                       cr.rating,
                       cr.feedback,
                       cr.created_at,
                       COALESCE(NULLIF(cr.beneficiary_id, ''), sc.beneficiary_id, '') AS beneficiary_id,
                       COALESCE(NULLIF(cr.beneficiary_name, ''), NULLIF(cr.beneficiary_name, 'None'), p.full_name, 'Senior Beneficiary') AS beneficiary_name,
                       COALESCE(NULLIF(cr.volunteer_name, ''), NULLIF(cr.volunteer_name, 'None'), vp.full_name, 'Field Executive') AS volunteer_name,
                       COALESCE(NULLIF(cr.hospital, ''), NULLIF(cr.hospital, 'None'), h.name, 'PSG Hospitals') AS hospital
                FROM case_ratings cr
                LEFT JOIN sos_cases sc ON cr.case_id = sc.id
                LEFT JOIN hospitals h ON sc.hospital_id = h.id
                LEFT JOIN profiles p ON (sc.beneficiary_id = p.id OR sc.beneficiary_id = p.phone OR cr.beneficiary_id = p.id)
                LEFT JOIN profiles vp ON (cr.volunteer_id = vp.id OR cr.volunteer_id = vp.phone OR sc.assigned_volunteer_id = vp.id OR sc.assigned_volunteer_id = vp.phone)"
                . (!empty($where) ? " WHERE " . implode(" AND ", $where) : "")
                . " ORDER BY cr.created_at DESC";
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        echo json_encode($stmt->fetchAll());
        exit();
    }
    if ($method === 'POST' || $method === 'PATCH' || $method === 'PUT') {
        $caseId = $body['case_id'] ?? ('rate_' . time());
        $volunteerId = $body['volunteer_id'] ?? '';
        $rating = floatval($body['rating'] ?? 5.0);
        $feedback = $body['feedback'] ?? '';
        $beneficiaryId = $body['beneficiary_id'] ?? null;
        $beneficiaryName = $body['beneficiary_name'] ?? null;
        $volunteerName = $body['volunteer_name'] ?? null;
        $hospital = $body['hospital'] ?? null;

        // Auto-fill missing fields from sos_cases if available
        if (!empty($caseId)) {
            try {
                $scStmt = $pdo->prepare("SELECT sc.assigned_volunteer_id, sc.hospital_id, sc.beneficiary_id, h.name AS hospital_name, p.full_name AS ben_name, vp.full_name AS vol_name 
                                         FROM sos_cases sc 
                                         LEFT JOIN hospitals h ON sc.hospital_id = h.id 
                                         LEFT JOIN profiles p ON (sc.beneficiary_id = p.id OR sc.beneficiary_id = p.phone) 
                                         LEFT JOIN profiles vp ON (sc.assigned_volunteer_id = vp.id OR sc.assigned_volunteer_id = vp.phone) 
                                         WHERE sc.id = ? LIMIT 1");
                $scStmt->execute([$caseId]);
                $scRow = $scStmt->fetch();
                if ($scRow) {
                    if (empty($volunteerId)) $volunteerId = $scRow['assigned_volunteer_id'] ?? '';
                    if (empty($beneficiaryId)) $beneficiaryId = $scRow['beneficiary_id'] ?? null;
                    if (empty($hospital) || $hospital === 'None') $hospital = $scRow['hospital_name'] ?? 'PSG Hospitals';
                    if (empty($beneficiaryName) || $beneficiaryName === 'None') $beneficiaryName = $scRow['ben_name'] ?? 'Senior Beneficiary';
                    if (empty($volunteerName) || $volunteerName === 'None') $volunteerName = $scRow['vol_name'] ?? 'Field Executive';
                }
            } catch (Exception $e) {}
        }

        $stmt = $pdo->prepare("INSERT INTO case_ratings (case_id, volunteer_id, rating, feedback, beneficiary_id, beneficiary_name, volunteer_name, hospital) 
            VALUES (?, ?, ?, ?, ?, ?, ?, ?) 
            ON DUPLICATE KEY UPDATE volunteer_id=IF(VALUES(volunteer_id)!='', VALUES(volunteer_id), volunteer_id), rating=VALUES(rating), feedback=VALUES(feedback), beneficiary_id=IFNULL(VALUES(beneficiary_id), beneficiary_id), beneficiary_name=IFNULL(VALUES(beneficiary_name), beneficiary_name), volunteer_name=IFNULL(VALUES(volunteer_name), volunteer_name), hospital=IFNULL(VALUES(hospital), hospital)");
        $stmt->execute([
            $caseId, $volunteerId, $rating, $feedback, $beneficiaryId, $beneficiaryName, $volunteerName, $hospital
        ]);

        // Deliver immediate HTTP response so the mobile app doesn't wait for SMTP
        echo json_encode(["success" => true]);
        if (function_exists('fastcgi_finish_request')) {
            fastcgi_finish_request();
        } else {
            @ob_end_flush();
            @flush();
        }

        // Auto-send thank you email on rating in background
        if (!empty($beneficiaryId)) {
            try {
                $bStmt = $pdo->prepare("SELECT full_name, email FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
                $bStmt->execute([$beneficiaryId, $beneficiaryId]);
                $bProf = $bStmt->fetch();
                if ($bProf && !empty($bProf['email'])) {
                    $stars = $rating;
                    $content = '
                      <p>Dear <strong>' . htmlspecialchars($bProf['full_name']) . '</strong>,</p>
                      <p>Thank you for submitting your rating and feedback for your recent ABHAYAM healthcare assistance.</p>
                      <div style="background-color: #FEFCE8; border: 1px solid #FEF08A; border-radius: 12px; padding: 18px; text-align: center; margin: 20px 0;">
                        <span style="font-size: 24px; color: #CA8A04;">⭐ ' . htmlspecialchars($stars) . ' / 5 Stars</span>
                        ' . (!empty($feedback) ? '<p style="margin: 10px 0 0 0; color: #713F12; font-style: italic;">"' . htmlspecialchars($feedback) . '"</p>' : '') . '
                      </div>
                      <p>Your feedback helps us continuously improve our service and ensure exceptional care for all elderly members.</p>
                    ';
                    $html = buildAbhayamEmailTemplate('FEEDBACK RECEIVED', '#CA8A04', 'Thank You for Your Feedback!', $content);
                    sendAbhayamMail($bProf['email'], "⭐ Thank You for Rating ABHAYAM Service - " . $caseId, $html);
                }
            } catch (Exception $e) {}
        }
        exit();
    }
}

// ─────────────────────── VOLUNTEERS (joined with profiles) ───────────────────────
// Dedicated route needed because supa.from('volunteers') hits /volunteers
// ─────────────────────── VOLUNTEERS (joined with profiles) ───────────────────────
// Dedicated route for supa.from('volunteers') and /rest/volunteers
if (matchRoute($uri, '/volunteers') || matchRoute($uri, '/rest/volunteers')) {
    if ($method === 'GET') {
        $hospListRaw = $pdo->query("SELECT id, name FROM hospitals")->fetchAll();
        $hospLookup = [];
        foreach ($hospListRaw as $hr) {
            $hospLookup[trim($hr['id'])] = $hr['name'];
            $hospLookup[trim($hr['name'])] = $hr['name'];
        }

        $stmt = $pdo->query("
            SELECT p.id, p.full_name, p.phone, p.role, 
                   p.photo_url AS photo_url,
                   p.is_active,
                   COALESCE(v.volunteer_type, p.volunteer_type, 'part_time') AS volunteer_type,
                   v.hospital_id AS hospital_id, 
                   COALESCE(v.is_available, 1) AS is_available, 
                   v.time_availability, 
                   COALESCE(v.preferred_area, CASE 
                       WHEN v.hospital_id IS NULL OR v.hospital_id = '' THEN 'Coimbatore (General Pool)'
                       WHEN LOWER(v.hospital_id) LIKE '%kmch%' OR LOWER(v.hospital_id) LIKE '%psg%' THEN 'Peelamedu & Avinashi Road'
                       WHEN LOWER(v.hospital_id) LIKE '%gknm%' THEN 'Pappanaickenpalayam & PN Palayam'
                       WHEN LOWER(v.hospital_id) LIKE '%srirama%' OR LOWER(v.hospital_id) LIKE '%ramakrishna%' THEN 'Siddhapudur & Gandhipuram'
                       WHEN LOWER(v.hospital_id) LIKE '%ganga%' THEN 'Mettupalayam Road & Saibaba Colony'
                       ELSE 'Coimbatore (General Pool)'
                   END) AS preferred_area,
                   v.govt_id_number,
                   h.name AS hospital_name_resolved
            FROM profiles p
            LEFT JOIN volunteers v ON p.id = v.id
            LEFT JOIN hospitals h ON (v.hospital_id = h.id OR v.hospital_id = h.name)
            WHERE (p.role = 'volunteer' OR p.role = 'field_executive' OR p.role = 'field_exec' OR p.role = 'field_executive_volunteer' OR p.role = 'both') AND (p.is_active = 1 OR p.is_active IS NULL) AND p.full_name NOT LIKE '%DELETED%' AND p.id NOT LIKE 'test_%'
            ORDER BY p.created_at DESC
        ");
        $rows = $stmt->fetchAll();
        $result = array_map(function($r) use ($hospLookup) {
            $vType = $r['volunteer_type'] ?? 'part_time';
            $rawHosp = trim($r['hospital_id'] ?? '');
            $resolvedHospName = $r['hospital_name_resolved'] ?? '';
            if (!empty($rawHosp)) {
                $ids = array_filter(array_map('trim', explode(',', $rawHosp)));
                $names = [];
                foreach ($ids as $singleId) {
                    if (isset($hospLookup[$singleId])) {
                        $names[] = $hospLookup[$singleId];
                    } else if (!empty($singleId) && strtolower($singleId) !== 'unassigned') {
                        $names[] = $singleId;
                    }
                }
                if (!empty($names)) {
                    $resolvedHospName = implode(', ', array_unique($names));
                }
            }

            $r['profiles'] = [
                'full_name' => $r['full_name'],
                'phone'     => $r['phone'],
                'role'      => $r['role'],
                'photo_url' => $r['photo_url'],
                'is_active' => (bool)$r['is_active'],
            ];
            $r['full_name'] = $r['full_name'];
            $r['phone'] = $r['phone'];
            $r['role'] = $r['role'];
            $r['hospital_name'] = $resolvedHospName;
            $r['volunteer_type'] = $vType;
            return $r;
        }, $rows);
        echo json_encode($result);
        exit();
    }
    if ($method === 'POST') {
        $items = isset($body[0]) ? $body : [$body];
        foreach ($items as $row) {
            $id = $row['id'] ?? null;
            if (!$id) continue;
            $vType = $row['volunteer_type'] ?? 'part_time';
            $hospId = $row['hospital_id'] ?? null;
            $avail = isset($row['is_available']) ? (int)$row['is_available'] : 1;
            $timeAvail = $row['time_availability'] ?? null;
            $prefArea = $row['preferred_area'] ?? null;
            $govtId = $row['govt_id_number'] ?? null;

            // Auto-convert Hospital Hub to Coverage Area if empty
            if (empty($prefArea)) {
                if (!empty($hospId)) {
                    $lowHosp = strtolower($hospId);
                    if (strpos($lowHosp, 'kmch') !== false || strpos($lowHosp, 'psg') !== false) {
                        $prefArea = 'Peelamedu & Avinashi Road';
                    } else if (strpos($lowHosp, 'gknm') !== false) {
                        $prefArea = 'Pappanaickenpalayam & PN Palayam';
                    } else if (strpos($lowHosp, 'srirama') !== false || strpos($lowHosp, 'ramakrishna') !== false) {
                        $prefArea = 'Siddhapudur & Gandhipuram';
                    } else if (strpos($lowHosp, 'ganga') !== false) {
                        $prefArea = 'Mettupalayam Road & Saibaba Colony';
                    } else {
                        $prefArea = 'Peelamedu & Avinashi Road';
                    }
                } else {
                    $prefArea = 'Coimbatore (General Pool)';
                }
            }

            $stmt = $pdo->prepare("INSERT INTO volunteers (id, volunteer_type, hospital_id, is_available, time_availability, preferred_area, govt_id_number)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON DUPLICATE KEY UPDATE volunteer_type=?, hospital_id=?, is_available=?, time_availability=?, preferred_area=?, govt_id_number=?");
            $stmt->execute([
                $id, $vType, $hospId, $avail, $timeAvail, $prefArea, $govtId,
                $vType, $hospId, $avail, $timeAvail, $prefArea, $govtId
            ]);
        }
        echo json_encode(["success" => true]);
        exit();
    }
    if ($method === 'PATCH') {
        $id = isset($_GET['id']) ? str_replace('eq.', '', $_GET['id']) : null;
        if (!$id) { http_response_code(400); echo json_encode(["error" => "id required"]); exit(); }
        $sets = []; $vals = [];
        foreach ($body as $k => $v) { $sets[] = "`$k` = ?"; $vals[] = is_array($v) ? json_encode($v) : $v; }
        if (!empty($sets)) {
            $vals[] = $id;
            $stmt = $pdo->prepare("UPDATE volunteers SET " . implode(",", $sets) . " WHERE id = ?");
            $stmt->execute($vals);
        }
        echo json_encode(["success" => true]);
        exit();
    }
}

// ─────────────────────── NOMINEE LINKS (joined with profiles) ───────────────────────
if (matchRoute($uri, '/nominee_links') && !preg_match('/\/rest\//', $uri)) {
    if ($method === 'GET') {
        $benId = isset($_GET['beneficiary_id']) ? str_replace('eq.', '', $_GET['beneficiary_id']) : null;
        if ($benId) {
            $stmt = $pdo->prepare("SELECT nl.*, p.full_name, p.phone, p.photo_url FROM nominee_links nl LEFT JOIN profiles p ON nl.nominee_id = p.id WHERE nl.beneficiary_id = ?");
            $stmt->execute([$benId]);
        } else {
            $stmt = $pdo->query("SELECT nl.*, p.full_name, p.phone, p.photo_url FROM nominee_links nl LEFT JOIN profiles p ON nl.nominee_id = p.id");
        }
        $rows = $stmt->fetchAll();
        $result = array_map(function($r) {
            $r['profiles'] = ['full_name' => $r['full_name'], 'phone' => $r['phone'], 'photo_url' => $r['photo_url']];
            unset($r['full_name'], $r['phone'], $r['photo_url']);
            return $r;
        }, $rows);
        echo json_encode($result);
        exit();
    }
    if ($method === 'POST') {
        $id = $body['id'] ?? ("nl_" . time());
        $stmt = $pdo->prepare("INSERT INTO nominee_links (id, nominee_id, beneficiary_id, relationship) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE relationship=?");
        $stmt->execute([$id, $body['nominee_id'], $body['beneficiary_id'], $body['relationship'] ?? null, $body['relationship'] ?? null]);
        echo json_encode(["success" => true, "id" => $id]);
        exit();
    }
}

// ─────────────────────── GENERIC REST-LITE ROUTER ───────────────────────
if (preg_match('/^\/rest\/([a-zA-Z0-9_]+)/', $uri, $matches)) {
    $table = $matches[1];
    
    // Check if table is allowed
    $allowed_tables = ['profiles', 'hospitals', 'beneficiaries', 'volunteers', 'emergency_contacts', 'nominee_links', 'sos_cases', 'case_updates', 'payments', 'notifications', 'case_ratings', 'tele_consultations'];
    if (!in_array($table, $allowed_tables)) {
        http_response_code(404);
        echo json_encode(["error" => "Table $table not found"]);
        exit();
    }
    
    if ($method === 'GET') {
        $where = [];
        $params = [];
        foreach ($_GET as $key => $val) {
            if ($key === 'select' || $key === 'order' || $key === 'limit' || $key === '_ts') continue;
            $clean_val = str_replace('eq.', '', $val);
            $where[] = "`$key` = ?";
            $params[] = $clean_val;
        }
        
        $selectCols = "*";
        if ($table === 'profiles' && !isset($_GET['id']) && !isset($_GET['phone'])) {
            $selectCols = "id, full_name, phone, email, role, volunteer_type, address, photo_url, is_active, created_at";
        }
        
        $sql = "SELECT $selectCols FROM `$table`";
        if (!empty($where)) {
            $sql .= " WHERE " . implode(" AND ", $where);
        }
        
        if (isset($_GET['order'])) {
            $parts = explode('.', $_GET['order']);
            $col = $parts[0];
            $dir = (isset($parts[1]) && stripos($parts[1], 'desc') !== false) ? 'DESC' : 'ASC';
            $sql .= " ORDER BY `$col` $dir";
        } else if ($table === 'notifications') {
            $sql .= " ORDER BY `created_at` DESC, `id` DESC";
        }
        
        if (isset($_GET['limit'])) {
            $sql .= " LIMIT " . intval($_GET['limit']);
        }
        
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll();
        foreach ($rows as &$row) {
            if (isset($row['existing_diseases']) && is_string($row['existing_diseases'])) {
                $decoded = json_decode($row['existing_diseases'], true);
                if (json_last_error() === JSON_ERROR_NONE) {
                    $row['existing_diseases'] = $decoded;
                }
            }
        }
        echo json_encode($rows);
        exit();
    }
    
    if ($method === 'POST') {
        $rows = isset($body[0]) ? $body : [$body];
        $inserted = [];
        
        foreach ($rows as $row) {
            if ($table === 'case_updates') {
                unset($row['id']); // Let MySQL AUTO_INCREMENT create a unique ID for each timeline update
            } else if (empty($row['id'])) {
                $row['id'] = "gen_" . uniqid();
            }
            
            if ($table === 'sos_cases' && empty($row['case_number'])) {
                $stmt = $pdo->query("SELECT COUNT(*)+1 AS c FROM sos_cases");
                $c = $stmt->fetch()['c'];
                $row['case_number'] = "REQ-" . date("Y") . "-" . str_pad($c, 4, "0", STR_PAD_LEFT);
            }
            
            if ($table === 'beneficiaries' && empty($row['beneficiary_code'])) {
                $existingStmt = $pdo->prepare("SELECT beneficiary_code FROM beneficiaries WHERE id = ? AND beneficiary_code IS NOT NULL AND beneficiary_code != '' LIMIT 1");
                $existingStmt->execute([$row['id']]);
                $existingRow = $existingStmt->fetch();
                if ($existingRow && !empty($existingRow['beneficiary_code'])) {
                    $row['beneficiary_code'] = $existingRow['beneficiary_code'];
                } else {
                    $cStmt = $pdo->query("SELECT MAX(CAST(SUBSTRING_INDEX(beneficiary_code, '-', -1) AS UNSIGNED)) AS max_num FROM beneficiaries WHERE beneficiary_code LIKE 'BEN-%'");
                    $maxNum = ($cStmt ? ($cStmt->fetch()['max_num'] ?? 0) : 0) + 1;
                    $row['beneficiary_code'] = "BEN-" . date("Y") . "-" . str_pad($maxNum, 4, "0", STR_PAD_LEFT);
                }
            }
            
            $cols = array_keys($row);
            $phs = array_fill(0, count($cols), "?");
            
            if ($table === 'case_updates') {
                $sql = "INSERT INTO `$table` (" . implode(",", array_map(fn($c) => "`$c`", $cols)) . ") 
                        VALUES (" . implode(",", $phs) . ")";
            } else {
                $upds = [];
                foreach ($cols as $col) {
                    $upds[] = "`$col` = VALUES(`$col`)";
                }
                
                $sql = "INSERT INTO `$table` (" . implode(",", array_map(fn($c) => "`$c`", $cols)) . ") 
                        VALUES (" . implode(",", $phs) . ") 
                        ON DUPLICATE KEY UPDATE " . implode(",", $upds);
            }
            
            $vals = [];
            foreach ($cols as $col) {
                $val = $row[$col];
                if (is_array($val)) {
                    $vals[] = json_encode($val);
                } else {
                    $vals[] = $val;
                }
            }
            
            $stmt = $pdo->prepare($sql);
            $stmt->execute($vals);
            
            if ($table === 'case_updates') {
                $lastId = $pdo->lastInsertId();
                $stmt = $pdo->prepare("SELECT * FROM `$table` WHERE id = ?");
                $stmt->execute([$lastId]);
                $insertedRow = $stmt->fetch();
                $inserted[] = $insertedRow;
            } else {
                $stmt = $pdo->prepare("SELECT * FROM `$table` WHERE id = ?");
                $stmt->execute([$row['id']]);
                $insertedRow = $stmt->fetch();
                $inserted[] = $insertedRow;
            }

            if ($table === 'sos_cases') recordReportEvent($pdo, 'sos_cases', $insertedRow ?: []);

            // Auto-send WhatsApp Welcome when Beneficiary profile or beneficiary row is created/upserted
            if (($table === 'beneficiaries' || $table === 'profiles') && !empty($row['id'])) {
                $rRole = strtolower($row['role'] ?? '');
                if ($table === 'beneficiaries' || $rRole === 'beneficiary') {
                    triggerBeneficiaryWelcomeWhatsApp($pdo, $row['id'], $row['phone'] ?? '', $row['full_name'] ?? '', $row['beneficiary_code'] ?? null);
                }
            }

            // sos_cases notifications will be triggered in background after sendImmediateResponseAndContinue

            // Auto-send thank you email on rating
            if ($table === 'case_ratings' && !empty($row['beneficiary_id'])) {
                try {
                    $bStmt = $pdo->prepare("SELECT full_name, email FROM profiles WHERE id = ? OR phone = ? LIMIT 1");
                    $bStmt->execute([$row['beneficiary_id'], $row['beneficiary_id']]);
                    $bProf = $bStmt->fetch();
                    if ($bProf && !empty($bProf['email'])) {
                        $stars = $row['rating'] ?? '5';
                        $fb = $row['feedback'] ?? '';
                        $content = '
                          <p>Dear <strong>' . htmlspecialchars($bProf['full_name']) . '</strong>,</p>
                          <p>Thank you for submitting your rating and feedback for your recent ABHAYAM healthcare assistance.</p>
                          <div style="background-color: #FEFCE8; border: 1px solid #FEF08A; border-radius: 12px; padding: 18px; text-align: center; margin: 20px 0;">
                            <span style="font-size: 24px; color: #CA8A04;">⭐ ' . htmlspecialchars($stars) . ' / 5 Stars</span>
                            ' . (!empty($fb) ? '<p style="font-size: 13.5px; color: #713F12; margin: 8px 0 0 0; font-style: italic;">"' . htmlspecialchars($fb) . '"</p>' : '') . '
                          </div>
                          <p>Your feedback helps our volunteers and medical coordinators continuously improve our care.</p>
                          <p>Thank you for trusting ABHAYAM!</p>
                        ';
                        $html = buildAbhayamEmailTemplate('FEEDBACK RECEIVED', '#EAB308', "Thank You For Your Feedback!", $content);
                        sendAbhayamMail($bProf['email'], "ABHAYAM: Thank You for Your Feedback", $html, $bProf['full_name']);
                    }
                } catch (Exception $e) {}
            }

            // Auto-send case closed & feedback request email
            if ($table === 'case_updates' && !empty($row['case_id']) && !empty($row['status'])) {
                if (in_array(strtolower(trim($row['status'])), ['completed', 'closed', 'discharged', 'resolved'])) {
                    triggerCaseClosedEmail($pdo, $row['case_id']);
                }
            }
                        if ($table === 'profiles') {
                foreach ($rows as $row) {
                    if (($row['role'] ?? '') === 'beneficiary') {
                        $bName = $row['full_name'] ?? 'Beneficiary';
                        $bPhone = $row['phone'] ?? '';
                        notifyAllCoordinators($pdo, '👤 New Beneficiary Registered', "New beneficiary $bName ($bPhone) registered on ABHAYAM.", ['type' => 'new_user']);
                    }
                }
            }
        }
        
        if ($table === 'sos_cases') {
            $respJson = json_encode(count($rows) === 1 ? $inserted[0] : $inserted);
            sendImmediateResponseAndContinue($respJson);

            // Execute notifications in background so client receives response instantly
            foreach ($inserted as $insCase) {
                if (!empty($insCase['id'])) {
                    $cStatus = strtolower(trim($insCase['status'] ?? 'triggered'));
                    if (!in_array($cStatus, ['closed', 'discharged', 'resolved', 'cancelled', 'completed'])) {
                        triggerServiceRequestCreatedNotifications($pdo, $insCase['id'], $insCase, $insCase['case_number'] ?? null);
                    } else {
                        triggerCaseClosedEmail($pdo, $insCase['id']);
                    }
                }
            }
            exit();
        }

        echo json_encode(count($rows) === 1 ? $inserted[0] : $inserted);
        exit();
    }
    
    if ($method === 'PATCH') {
        $where = [];
        $params = [];
        foreach ($_GET as $key => $val) {
            if ($key === 'select' || $key === 'order' || $key === 'limit' || $key === '_ts') continue;
            $clean_val = str_replace('eq.', '', $val);
            $where[] = "`$key` = ?";
            $params[] = $clean_val;
        }
        
        $sets = [];
        $vals = [];
        foreach ($body as $key => $val) {
            $sets[] = "`$key` = ?";
            if (is_array($val)) {
                $vals[] = json_encode($val);
            } else {
                $vals[] = $val;
            }
        }
        
        if (!empty($sets) && !empty($where)) {
            $sql = "UPDATE `$table` SET " . implode(",", $sets) . " WHERE " . implode(" AND ", $where);
            $stmt = $pdo->prepare($sql);
            $stmt->execute(array_merge($vals, $params));

            // If sos_cases update, send immediate response after triggers complete
            if ($table === 'sos_cases') {
                $targetCaseId = isset($_GET['id']) ? str_replace('eq.', '', $_GET['id']) : ($body['id'] ?? null);

                // Push notification to all Coordinators on PATCH status update
                if (!empty($body['status']) && !empty($targetCaseId)) {
                    notifyCoordinatorCaseUpdate($pdo, $targetCaseId, $body['status'], $body['updated_by'] ?? null, $body['notes'] ?? '');
                }

                // Auto-send case closed email on PATCH sos_cases
                if (!empty($body['status']) && in_array(strtolower(trim($body['status'])), ['completed', 'closed', 'discharged', 'resolved'])) {
                    if (!empty($targetCaseId)) {
                        triggerCaseClosedEmail($pdo, $targetCaseId);
                    }
                }
                // Auto-send case cancelled notifications on PATCH sos_cases
                if (!empty($body['status']) && strtolower(trim($body['status'])) === 'cancelled') {
                    if (!empty($targetCaseId)) {
                        $cancelReason = $body['cancel_reason'] ?? ($body['notes'] ?? 'Requested cancellation');
                        $cancelledBy = $body['cancelled_by'] ?? null;
                        triggerCaseCancelledNotifications($pdo, $targetCaseId, $cancelReason, $cancelledBy);
                    }
                }
                sendImmediateResponseAndContinue(json_encode(["success" => true]));
                exit();
            }

            echo json_encode(["success" => true]);
        } else {
            http_response_code(400);
            echo json_encode(["error" => "Invalid PATCH parameters"]);
        }
        exit();
    }
    
    if ($method === 'DELETE') {
        $where = [];
        $params = [];
        foreach ($_GET as $key => $val) {
            if ($key === 'select' || $key === 'order' || $key === 'limit' || $key === '_ts') continue;
            $clean_val = str_replace('eq.', '', $val);
            $where[] = "`$key` = ?";
            $params[] = $clean_val;
        }
        
        if (!empty($where)) {
            $sql = "DELETE FROM `$table` WHERE " . implode(" AND ", $where);
            $stmt = $pdo->prepare($sql);
            $stmt->execute($params);
            echo json_encode(["success" => true]);
        } else {
            http_response_code(400);
            echo json_encode(["error" => "Invalid DELETE parameters"]);
        }
        exit();
    }
}

echo json_encode([
    "status" => "ok",
    "service" => "ABHAYAM Native Hostinger PHP Backend (V2)",
    "request_uri" => $_SERVER['REQUEST_URI'] ?? null,
    "parsed_uri" => $uri ?? null,
    "path_info" => $_SERVER['PATH_INFO'] ?? null,
    "method" => $method ?? null
]);
