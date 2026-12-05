<?php
// Field registration uses the existing bearer sessions; never trust a caller role.
function enrollmentFail(int $status, string $message): void {
    http_response_code($status);
    echo json_encode(['error' => $message]);
    exit;
}
function enrollmentActor($pdo): array {
    $auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
    if (empty($auth) && function_exists('apache_request_headers')) {
        $headers = apache_request_headers();
        $auth = $headers['Authorization'] ?? $headers['authorization'] ?? '';
    }
    $id = pushSessionUser($pdo, $auth);
    if (!$id) enrollmentFail(401, 'Please sign in again.');
    $stmt = $pdo->prepare('SELECT id, role, volunteer_type, is_active FROM profiles WHERE id = ?');
    $stmt->execute([$id]);
    $actor = $stmt->fetch();
    if (!$actor || !$actor['is_active']) enrollmentFail(403, 'Account is inactive.');
    return $actor;
}
function enrollmentPhone($value, bool $optional = false): ?string {
    $value = trim((string)$value);
    if ($value === '' && $optional) return null;
    if (!preg_match('/^(?:\+91[ -]?)?([6-9][0-9]{9})$/', $value, $m)) {
        throw new InvalidArgumentException('Enter a valid 10-digit mobile number.');
    }
    return $m[1];
}
function enrollmentPhoneInUse($pdo, ?string $phone, string $except = ''): bool {
    if ($phone === null) return false;
    $stmt = $pdo->prepare("SELECT id FROM profiles WHERE id <> ? AND phone IN (?, ?, ?, ?, ?) LIMIT 1");
    $stmt->execute([$except, $phone, '91' . $phone, '+91' . $phone, '0' . $phone, '+91 ' . $phone]);
    return (bool)$stmt->fetchColumn();
}
function enrollmentIsField(string $role, ?string $volunteerType = null): bool {
    return in_array($role, ['field_executive', 'field_exec', 'field_executive_volunteer', 'both'], true)
        || ($role === 'volunteer' && $volunteerType === 'salaried');
}
function enrollmentIsManager(string $role): bool {
    return in_array($role, ['admin', 'coordinator', 'secretary'], true);
}
function enrollmentManaged($pdo, string $id): bool {
    $stmt = $pdo->prepare('SELECT id FROM field_beneficiary_registrations WHERE id = ?');
    $stmt->execute([$id]);
    return (bool)$stmt->fetchColumn();
}
function enrollmentLoginAllowed(array $profile, string $password): bool {
    try { enrollmentPhone($profile['phone'] ?? ''); } catch (InvalidArgumentException $e) { return false; }
    return password_verify($password, $profile['password'] ?? '');
}

// Protect legacy profile/beneficiary routes as well as the new screen.
$profileRoute = strpos($uri, '/profiles') !== false || strpos($_GET['action'] ?? '', '/profiles') !== false;
$beneficiaryRoute = strpos($uri, '/rest/beneficiaries') !== false || strpos($_GET['action'] ?? '', '/rest/beneficiaries') !== false;
if ($profileRoute || $beneficiaryRoute) {
    $actor = enrollmentActor($pdo);
    $manager = enrollmentIsManager($actor['role']);
    $targetId = (string)($body['id'] ?? $_GET['id'] ?? '');
    if (strpos($targetId, 'eq.') === 0) $targetId = substr($targetId, 3);
    $staff = $manager || enrollmentIsField($actor['role'], $actor['volunteer_type'] ?? null) || $actor['role'] === 'volunteer';
    if ($method === 'GET') {
        if (!$staff && $targetId !== $actor['id']) enrollmentFail(403, 'You may only view your own profile.');
    } else {
        if (!$manager && ($targetId !== $actor['id'] || isset($body['role']) || $method === 'DELETE')) {
            enrollmentFail(403, 'Use the authorized beneficiary registration screen.');
        }
        // Require an explicit target so broad legacy updates cannot bypass this check.
        if ($targetId === '') enrollmentFail(400, 'An explicit record ID is required.');
        if (enrollmentManaged($pdo, $targetId)) {
            foreach (['phone', 'password', 'role', 'id', 'beneficiary_code'] as $key) {
                if (array_key_exists($key, $body) && !($key === 'id' && $body[$key] === $targetId)) {
                    enrollmentFail(403, 'Use Field-registered beneficiaries to update the mobile number and login password.');
                }
            }
            if (!$manager) enrollmentFail(403, 'Admin or Coordinator access required to update this record.');
        }
    }
}
if ((strpos($uri, '/auth/register') !== false || strpos($_GET['action'] ?? '', '/auth/register') !== false) && $method === 'POST') {
    $requestedRole = $body['role'] ?? 'beneficiary';
    if (!in_array($requestedRole, ['beneficiary', 'nominee'], true)) {
        $actor = enrollmentActor($pdo);
        if (!enrollmentIsManager($actor['role'])) enrollmentFail(403, 'Admin or Coordinator access required to create staff.');
    }
    // Registration must never overwrite an existing account or its login restrictions.
    $stmt = $pdo->prepare('SELECT id FROM profiles WHERE id = ? OR phone = ? LIMIT 1');
    $stmt->execute([$body['id'] ?? '', preg_replace('/\D/', '', $body['phone'] ?? '')]);
    if ($stmt->fetchColumn()) enrollmentFail(409, 'Account already exists. Update the existing record instead.');
}

if (preg_match('#^/field-beneficiaries(?:/([^/]+))?/?$#', $uri, $enrollmentRoute)) {
    $actor = enrollmentActor($pdo);
    $manager = enrollmentIsManager($actor['role']);
    $field = enrollmentIsField($actor['role'], $actor['volunteer_type'] ?? null);
    $target = $enrollmentRoute[1] ?? null;
    try {
        if ($method === 'GET' && !$target) {
            if (!$manager) enrollmentFail(403, 'Admin or Coordinator access required.');
            $rows = $pdo->query("SELECT p.id, p.full_name, p.phone, p.address, b.beneficiary_code, b.age, b.sex, b.blood_group, r.created_at, r.created_by, cp.full_name AS created_by_name, cp.phone AS created_by_phone, cp.role AS created_by_role, cp.volunteer_type AS created_by_volunteer_type FROM field_beneficiary_registrations r JOIN profiles p ON p.id = r.id JOIN beneficiaries b ON b.id = p.id LEFT JOIN profiles cp ON cp.id = r.created_by ORDER BY r.created_at DESC")->fetchAll();
            echo json_encode($rows);
            exit;
        }
        if ($method === 'POST' && !$target) {
            if (!$field && !$manager) enrollmentFail(403, 'Only Field Executives or Coordinators can use this registration.');
            $name = trim((string)($body['full_name'] ?? ''));
            if ($name === '' || strlen($name) > 150) enrollmentFail(400, 'Enter a beneficiary name (maximum 150 bytes).');
            $phone = enrollmentPhone($body['phone'] ?? '', ($body['mobile_unavailable'] ?? false) === true);
            $password = (string)($body['password'] ?? '');
            if ($phone !== null && strlen($password) < 8) enrollmentFail(400, 'Set a login password of at least 8 characters.');
            if (enrollmentPhoneInUse($pdo, $phone)) enrollmentFail(409, 'This mobile number is already registered.');
            $id = 'ben_' . bin2hex(random_bytes(16));
            // Sequential Beneficiary ID format: BEN-YYYY-NNNN (consistent with and without mobile number)
            $cStmt = $pdo->query("SELECT MAX(CAST(SUBSTRING_INDEX(beneficiary_code, '-', -1) AS UNSIGNED)) AS max_num FROM beneficiaries WHERE beneficiary_code LIKE 'BEN-%' OR beneficiary_code LIKE 'ABH-%'");
            $maxNum = ($cStmt ? ($cStmt->fetch()['max_num'] ?? 0) : 0) + 1;
            if ($maxNum < 1) $maxNum = 1;
            $code = "BEN-" . date("Y") . "-" . str_pad($maxNum, 4, "0", STR_PAD_LEFT);
            $pdo->beginTransaction();
            $stmt = $pdo->prepare("INSERT INTO profiles (id, full_name, phone, role, address, password) VALUES (?, ?, ?, 'beneficiary', ?, ?)");
            $stmt->execute([$id, $name, $phone, trim((string)($body['address'] ?? '')), password_hash($phone === null ? bin2hex(random_bytes(32)) : $password, PASSWORD_DEFAULT)]);
            $pdo->prepare('INSERT INTO beneficiaries (id, beneficiary_code, age, sex, blood_group) VALUES (?, ?, ?, ?, ?)')->execute([$id, $code, $body['age'] ?? null, $body['sex'] ?? null, $body['blood_group'] ?? null]);
            $pdo->prepare('INSERT INTO field_beneficiary_registrations (id, created_by, mobile_unavailable_at_registration) VALUES (?, ?, ?)')->execute([$id, $actor['id'], $phone === null ? 1 : 0]);
            $pdo->commit();
            http_response_code(201);
            echo json_encode(['id' => $id, 'beneficiary_code' => $code, 'phone' => $phone]);
            exit;
        }
        if (($method === 'PATCH' || $method === 'PUT') && $target) {
            if (!$manager) enrollmentFail(403, 'Admin or Coordinator access required.');
            $phone = enrollmentPhone($body['phone'] ?? '');
            $password = (string)($body['password'] ?? '');
            if (strlen($password) < 8) enrollmentFail(400, 'Set a login password of at least 8 characters.');
            if (enrollmentPhoneInUse($pdo, $phone, $target)) enrollmentFail(409, 'This mobile number is already registered.');
            $pdo->beginTransaction();
            $stmt = $pdo->prepare('SELECT p.id FROM profiles p JOIN field_beneficiary_registrations r ON r.id = p.id WHERE p.id = ? FOR UPDATE');
            $stmt->execute([$target]);
            if (!$stmt->fetch()) { $pdo->rollBack(); enrollmentFail(404, 'Beneficiary not found.'); }
            $pdo->prepare('UPDATE profiles SET phone = ?, password = ? WHERE id = ?')->execute([$phone, password_hash($password, PASSWORD_DEFAULT), $target]);
            $pdo->prepare('UPDATE field_beneficiary_registrations SET mobile_updated_by = ?, mobile_updated_at = CURRENT_TIMESTAMP WHERE id = ?')->execute([$actor['id'], $target]);
            $pdo->prepare('DELETE FROM push_sessions WHERE user_id = ?')->execute([$target]);
            $pdo->commit();
            echo json_encode(['id' => $target, 'success' => true]);
            exit;
        }
        enrollmentFail(405, 'Method not allowed.');
    } catch (InvalidArgumentException $e) {
        enrollmentFail(400, $e->getMessage());
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) $pdo->rollBack();
        enrollmentFail($e->getCode() === '23000' ? 409 : 500, $e->getCode() === '23000' ? 'This mobile number is already registered. Update the existing beneficiary instead.' : 'Unable to save beneficiary. Please contact the administrator.');
    }
}
