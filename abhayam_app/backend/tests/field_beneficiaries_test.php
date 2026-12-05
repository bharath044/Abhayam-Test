<?php
if (($argv[1] ?? '') === 'scenario') {
    $case = $argv[2];
    // SQLite serializes writes; strip MySQL's row-lock syntax in this test adapter.
    $pdo = new class('sqlite::memory:') extends PDO {
        public function prepare($query, $options = []): PDOStatement|false {
            return parent::prepare(str_replace(' FOR UPDATE', '', $query), $options);
        }
    };
    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
    $pdo->exec('CREATE TABLE profiles (id TEXT PRIMARY KEY, full_name TEXT, phone TEXT UNIQUE, role TEXT, address TEXT, password TEXT, is_active INTEGER DEFAULT 1)');
    $pdo->exec('CREATE TABLE beneficiaries (id TEXT PRIMARY KEY, beneficiary_code TEXT UNIQUE)');
    $pdo->exec('CREATE TABLE field_beneficiary_registrations (id TEXT PRIMARY KEY, created_by TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP, mobile_updated_by TEXT, mobile_updated_at TEXT, mobile_unavailable_at_registration INTEGER)');
    $pdo->exec('CREATE TABLE push_sessions (user_id TEXT)');
    $pdo->exec("INSERT INTO profiles (id, full_name, phone, role) VALUES ('actor', 'Staff', '9876543210', 'field_executive'), ('existing', 'Same Name', NULL, 'beneficiary')");
    $pdo->exec("INSERT INTO beneficiaries VALUES ('existing', 'BEN-EXISTING')");
    $pdo->exec("INSERT INTO field_beneficiary_registrations (id,created_by) VALUES ('existing','actor')");
    function pushSessionUser($pdo, $header) { return $header === 'valid' ? 'actor' : null; }
    $_SERVER['HTTP_AUTHORIZATION'] = 'valid';
    $uri = '/field-beneficiaries'; $method = 'POST';
    $body = ['full_name' => 'Same Name', 'phone' => '', 'mobile_unavailable' => true];
    if ($case === 'anonymous') $_SERVER['HTTP_AUTHORIZATION'] = '';
    if ($case === 'volunteer') $pdo->exec("UPDATE profiles SET role='volunteer' WHERE id='actor'");
    if ($case === 'admin_create') $pdo->exec("UPDATE profiles SET role='admin' WHERE id='actor'");
    if ($case === 'invalid_optional') $body['phone'] = '123';
    if ($case === 'required') $body['mobile_unavailable'] = false;
    if ($case === 'with_mobile') { $body['phone'] = '9123456789'; $body['password'] = 'SafePassword9'; }
    if (in_array($case, ['update', 'duplicate_update', 'field_update', 'report'])) {
        if ($case !== 'field_update') $pdo->exec("UPDATE profiles SET role='admin' WHERE id='actor'");
        $uri .= '/existing'; $method = 'PATCH';
        $body = ['phone' => $case === 'duplicate_update' ? '9876543210' : '9123456789', 'password' => 'SafePassword9'];
        if ($case === 'report') { $uri = '/field-beneficiaries'; $method = 'GET'; }
    }
    if ($case === 'legacy_bypass') { $uri = '/rest/profiles'; $method = 'PATCH'; $_GET['id'] = 'eq.existing'; $body = ['phone' => '9123456789']; }
    ob_start();
    register_shutdown_function(function () use ($pdo) {
        $response = json_decode(ob_get_clean(), true);
        echo json_encode(['status' => http_response_code() ?: 200, 'response' => $response,
            'profiles' => $pdo->query('SELECT id, phone, full_name, password FROM profiles')->fetchAll(),
            'beneficiaries' => $pdo->query('SELECT * FROM beneficiaries')->fetchAll()]);
    });
    require __DIR__ . '/../field_beneficiaries.php';
    exit;
}
function check($ok, $message) { if (!$ok) throw new RuntimeException($message); }
foreach (['anonymous'=>401, 'volunteer'=>403, 'admin_create'=>403, 'invalid_optional'=>400, 'required'=>400,
          'no_mobile'=>201, 'with_mobile'=>201, 'update'=>200, 'duplicate_update'=>409, 'field_update'=>403, 'report'=>200, 'legacy_bypass'=>403] as $case => $status) {
    $raw = shell_exec(escapeshellarg(PHP_BINARY) . ' ' . escapeshellarg(__FILE__) . ' scenario ' . escapeshellarg($case));
    $result = json_decode($raw, true);
    check(($result['status'] ?? null) === $status, "$case: unexpected response $raw");
    if ($case === 'no_mobile' || $case === 'with_mobile') {
        check(count($result['profiles']) === 3, "$case: existing same-name record overwritten");
        check($result['beneficiaries'][0]['id'] !== $result['beneficiaries'][1]['id'], 'IDs must be independent');
        check($result['beneficiaries'][0]['beneficiary_code'] !== $result['beneficiaries'][1]['beneficiary_code'], 'Codes must be unique');
        check($case !== 'no_mobile' || $result['profiles'][2]['phone'] === null, 'Missing phone must be NULL');
    }
    if ($case === 'update') {
        check(count($result['profiles']) === 2, 'Update created a duplicate');
        check($result['profiles'][1]['phone'] === '9123456789', 'Mobile not saved');
        check($result['beneficiaries'][0]['beneficiary_code'] === 'BEN-EXISTING', 'Update changed beneficiary ID');
        check(password_verify('SafePassword9', $result['profiles'][1]['password']), 'Password is not securely hashed');
    }
    if ($case === 'duplicate_update') check($result['profiles'][1]['phone'] === null, 'Conflict did not roll back');
    if ($case === 'report') check(count($result['response']) === 1 && $result['response'][0]['phone'] === null, 'Report excluded missing mobile');
    echo "PASS $case\n";
}
$uri = '/unit-test'; $method = 'GET';
require __DIR__ . '/../field_beneficiaries.php';
$profile = ['phone' => null, 'password' => password_hash('SafePassword9', PASSWORD_DEFAULT)];
check(!enrollmentLoginAllowed($profile, 'SafePassword9'), 'No-mobile login must fail');
$profile['phone'] = '9123456789';
check(!enrollmentLoginAllowed($profile, '123456'), 'Default-password bypass must fail');
check(!enrollmentLoginAllowed($profile, 'wrong'), 'Wrong password must fail');
check(enrollmentLoginAllowed($profile, 'SafePassword9'), 'Valid credentials must pass');
echo "PASS login verification\n";
