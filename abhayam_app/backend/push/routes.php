<?php
$route = $pushRoute;
$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
$userId = pushSessionUser($pdo, $authorization);
if (!$userId) {
    http_response_code(401);
    echo json_encode(['success' => false, 'error' => 'Sign in again to enable notifications']);
    exit;
}
if ($method !== 'POST') {
    http_response_code(405);
    echo json_encode(['success' => false, 'error' => 'POST required']);
    exit;
}
$sessionHash = hash('sha256', trim(substr(trim($authorization), 7)));
if (in_array($route, ['/fcm/save-token', '/fcm/remove-token'], true)) {
    $token = $body['fcm_token'] ?? '';
    if (!is_string($token) || strlen($token) < 10 || strlen($token) > 4096) {
        http_response_code(422);
        echo json_encode(['success' => false, 'error' => 'Invalid device token']);
        exit;
    }
    $tokenHash = hash('sha256', $token);
    if ($route === '/fcm/save-token') {
        $pdo->prepare('INSERT INTO push_devices (token_hash, device_token, user_id, session_hash, updated_at) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE device_token = VALUES(device_token), user_id = VALUES(user_id), session_hash = VALUES(session_hash), updated_at = VALUES(updated_at)')
            ->execute([$tokenHash, $token, $userId, $sessionHash, gmdate('Y-m-d H:i:s')]);
    } else {
        $pdo->prepare('DELETE FROM push_devices WHERE token_hash = ? AND user_id = ? AND session_hash = ?')->execute([$tokenHash, $userId, $sessionHash]);
    }
    echo json_encode(['success' => true]);
} elseif ($route === '/fcm/logout') {
    $pdo->prepare('DELETE FROM push_devices WHERE session_hash = ? AND user_id = ?')->execute([$sessionHash, $userId]);
    $pdo->prepare('DELETE FROM push_sessions WHERE token_hash = ? AND user_id = ?')->execute([$sessionHash, $userId]);
    echo json_encode(['success' => true]);
} elseif ($route === '/fcm/test') {
    echo json_encode(sendAbhayamFCMNotification($pdo, $userId, 'ABHAYAM notification test', 'Push notifications are connected.'));
} else {
    http_response_code(404);
    echo json_encode(['success' => false, 'error' => 'Unknown push endpoint']);
}
exit;
