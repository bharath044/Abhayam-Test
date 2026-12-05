<?php
require_once __DIR__ . '/Fcm.php';
require_once __DIR__ . '/Dedup.php';
require_once __DIR__ . '/NotificationPolicy.php';

function pushSchema($pdo): void {
    static $ready = false;
    if ($ready) return;
    $pdo->exec("CREATE TABLE IF NOT EXISTS push_delivery_claims (
      claim_key CHAR(64) PRIMARY KEY,
      expires_at BIGINT NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    $pdo->exec("CREATE TABLE IF NOT EXISTS push_sessions (
      token_hash CHAR(64) PRIMARY KEY,
      user_id VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
      expires_at DATETIME NOT NULL,
      INDEX(user_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $pdo->exec("CREATE TABLE IF NOT EXISTS push_devices (
      token_hash CHAR(64) PRIMARY KEY,
      device_token TEXT NOT NULL,
      user_id VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL,
      session_hash CHAR(64) NOT NULL,
      updated_at DATETIME NOT NULL,
      INDEX(user_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    $pdo->exec("CREATE TABLE IF NOT EXISTS push_logs (
      id INT AUTO_INCREMENT PRIMARY KEY,
      target VARCHAR(191) NOT NULL,
      title VARCHAR(255) NOT NULL,
      body TEXT NOT NULL,
      event VARCHAR(100),
      devices_found INT DEFAULT 0,
      status VARCHAR(50) NOT NULL,
      fcm_result LONGTEXT,
      created_at DATETIME NOT NULL,
      INDEX(target),
      INDEX(created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

    try { $pdo->exec("ALTER TABLE push_sessions CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"); } catch (Exception $e) {}
    try { $pdo->exec("ALTER TABLE push_devices CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"); } catch (Exception $e) {}
    try { $pdo->exec("ALTER TABLE push_sessions MODIFY user_id VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL"); } catch (Exception $e) {}
    try { $pdo->exec("ALTER TABLE push_devices MODIFY user_id VARCHAR(191) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NOT NULL"); } catch (Exception $e) {}

    $ready = true;
}

function issuePushSession($pdo, string $userId): string {
    pushSchema($pdo);
    $token = bin2hex(random_bytes(32));
    $pdo->prepare('INSERT INTO push_sessions (token_hash, user_id, expires_at) VALUES (?, ?, ?)')->execute([
        hash('sha256', $token), $userId, gmdate('Y-m-d H:i:s', time() + 30 * 86400)]);
    return $token;
}

function pushSessionUser($pdo, string $authorization): ?string {
    if (!preg_match('/^Bearer\s+([a-f0-9]{64})$/i', trim($authorization), $m)) return null;
    pushSchema($pdo);
    $stmt = $pdo->prepare('SELECT s.user_id FROM push_sessions s JOIN profiles p ON p.id = s.user_id WHERE s.token_hash = ? AND s.expires_at > ?');
    $stmt->execute([hash('sha256', $m[1]), gmdate('Y-m-d H:i:s')]);
    $userId = $stmt->fetchColumn();
    return $userId !== false ? (string)$userId : null;
}

function pushPhoneVariants(string $target): array {
    $digits = preg_replace('/\D/', '', $target);
    $values = [$target];
    if (!preg_match('/^[+\d\s()-]+$/', $target)) return $values;
    if (strlen($digits) === 12 && substr($digits, 0, 2) === '91') $digits = substr($digits, 2);
    if (strlen($digits) === 11 && $digits[0] === '0') $digits = substr($digits, 1);
    if (strlen($digits) === 10) $values = array_merge($values, [$digits, '91' . $digits, '+91' . $digits]);
    return array_values(array_unique($values));
}

function logPushDispatch($pdo, $target, $title, $body, $extraData, $ret) {
    try {
        pushSchema($pdo);
        $event = (string)($extraData['event'] ?? ($extraData['type'] ?? 'general'));
        $stmt = $pdo->prepare("INSERT INTO push_logs (target, title, body, event, devices_found, status, fcm_result, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)");
        $stmt->execute([
            (string)$target,
            (string)$title,
            (string)$body,
            $event,
            (int)($ret['devices'] ?? 0),
            (string)($ret['status'] ?? 'unknown'),
            json_encode($ret),
            date('Y-m-d H:i:s')
        ]);
    } catch (Throwable $e) {}
    return $ret;
}

function sendAbhayamFCMNotification($pdo, $target, $title, $body, $extraData = []): array {
    try {
        pushSchema($pdo);
        $digits = preg_replace('/\D/', '', (string)$target);
        if (strlen($digits) === 12 && substr($digits, 0, 2) === '91') $digits = substr($digits, 2);
        if (strlen($digits) === 11 && $digits[0] === '0') $digits = substr($digits, 1);
        $cleanTarget = (strlen($digits) === 10) ? $digits : (string)$target;

        $phones = pushPhoneVariants($cleanTarget);
        $marks = implode(',', array_fill(0, count($phones), '?'));
        
        $stmt = $pdo->prepare("SELECT DISTINCT d.token_hash, d.device_token FROM push_devices d JOIN push_sessions s ON s.token_hash = d.session_hash AND s.user_id = d.user_id LEFT JOIN profiles p ON p.id = d.user_id WHERE (p.id = ? OR p.phone IN ($marks) OR d.user_id = ? OR d.user_id IN ($marks)) AND d.updated_at > ? AND s.expires_at > ?");
        $params = array_merge([$cleanTarget], $phones, [$cleanTarget], $phones, [gmdate('Y-m-d H:i:s', time() - 30 * 86400), gmdate('Y-m-d H:i:s')]);
        $stmt->execute($params);
        $devices = $stmt->fetchAll(PDO::FETCH_ASSOC);

        if (!$devices) {
            return logPushDispatch($pdo, $cleanTarget, $title, $body, $extraData, ['success' => false, 'status' => 'not_registered', 'devices' => 0]);
        }
        static $sender;
        if (!$sender) {
            $path = getenv('FIREBASE_SERVICE_ACCOUNT_FILE') ?: (getenv('GOOGLE_APPLICATION_CREDENTIALS') ?: '/home/abhayam/firebase-service-account.json');
            if (!$path || !is_readable($path)) {
                return logPushDispatch($pdo, $cleanTarget, $title, $body, $extraData, ['success' => false, 'status' => 'not_configured', 'devices' => count($devices)]);
            }
            $credentials = json_decode(file_get_contents($path), true);
            if (($credentials['type'] ?? '') !== 'service_account' || ($credentials['project_id'] ?? '') !== 'abhayam-67fa1') {
                return logPushDispatch($pdo, $cleanTarget, $title, $body, $extraData, ['success' => false, 'status' => 'invalid_service_account', 'devices' => count($devices)]);
            }
            $sender = new FcmSender($credentials);
        }
        $eventKey = pushEventIdentity($pdo, (array)$extraData, (string)$title, (string)$body);
        $pdo->prepare('DELETE FROM push_delivery_claims WHERE expires_at < ?')->execute([time() - 86400]);
        $results = [];
        foreach ($devices as $device) {
            try {
                if (!pushClaimDelivery($pdo, $device['token_hash'], $eventKey)) {
                    $results[] = ['success' => false, 'status' => 'deduplicated'];
                    continue;
                }
                $result = $sender->send($device['device_token'], $title, $body, $extraData);
                if (!empty($result['unregistered'])) {
                    $pdo->prepare('DELETE FROM push_devices WHERE token_hash = ?')->execute([$device['token_hash']]);
                }
            } catch (Throwable $e) {
                $result = ['success' => false, 'status' => 'error'];
            }
            $results[] = $result;
        }
        $accepted = count(array_filter($results, function ($r) { return !empty($r['success']); }));
        $deduplicated = count(array_filter($results, function ($r) { return ($r['status'] ?? '') === 'deduplicated'; }));
        $ret = [
            'success' => $accepted > 0 || $deduplicated === count($devices),
            'status' => $accepted > 0 ? 'accepted' : ($deduplicated === count($devices) ? 'deduplicated' : 'failed'),
            'deduplicated' => $deduplicated,
            'accepted' => $accepted,
            'devices' => count($devices),
            'results' => $results
        ];
        return logPushDispatch($pdo, $target, $title, $body, $extraData, $ret);
    } catch (Throwable $e) {
        error_log('FCM send failed: ' . get_class($e) . ' ' . $e->getMessage());
        $errRet = ['success' => false, 'status' => 'error', 'error' => $e->getMessage(), 'devices' => 0];
        return logPushDispatch($pdo, $target, $title, $body, $extraData, $errRet);
    }
}
