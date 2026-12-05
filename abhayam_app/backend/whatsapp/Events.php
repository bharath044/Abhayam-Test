<?php
require_once __DIR__ . '/Recipients.php';

function abhayamEnsureWelcomeSchema($pdo): void
{
    $mysql = $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'mysql';
    $columns = $pdo->query($mysql ? 'SHOW COLUMNS FROM notifications' : 'PRAGMA table_info(notifications)')
        ->fetchAll(PDO::FETCH_ASSOC);
    if (in_array('type', array_column($columns, $mysql ? 'Field' : 'name'), true)) return;
    try {
        $pdo->exec('ALTER TABLE notifications ADD COLUMN type VARCHAR(50) NULL');
    } catch (PDOException $e) {
        // Another registration may have added the column concurrently.
        if (!$mysql || (int)($e->errorInfo[1] ?? 0) !== 1060) throw $e;
    }
}

function abhayamTeleconsultWhatsApp($pdo, array $before, array $after, callable $send): void
{
    $status = strtolower(trim($after['status'] ?? ''));
    $oldStatus = strtolower(trim($before['status'] ?? ''));
    $event = '';
    if ($status === 'completed' && $oldStatus !== 'completed') $event = 'teleconsult_completed';
    if ($status === 'cancelled' && $oldStatus !== 'cancelled') $event = 'teleconsult_cancelled';
    if (in_array($status, ['scheduled', 'rescheduled'], true)) {
        $wasScheduled = in_array($oldStatus, ['scheduled', 'rescheduled'], true);
        $changed = false;
        foreach (['appointment_date', 'slot_time', 'doctor_id', 'meet_link'] as $key) {
            if (($before[$key] ?? '') !== ($after[$key] ?? '')) $changed = true;
        }
        if (!$wasScheduled) $event = 'teleconsult_scheduled';
        elseif ($changed) $event = 'teleconsult_rescheduled';
    }
    if ($event === '') return;
    $patient = abhayamWaProfile($pdo, (string)($after['beneficiary_id'] ?? ''));
    if (!abhayamWaRoleMatches($patient, ['beneficiary'])) return;
    $doctor = abhayamWaProfile($pdo, (string)($after['doctor_id'] ?? ''));
    $date = trim($after['appointment_date'] ?? '');
    $slot = trim($after['slot_time'] ?? '');
    $values = [
        'appointment_number' => $after['appointment_number'] ?? '',
        'doctor_name' => $doctor['full_name'] ?? ($after['doctor_name'] ?? ''),
        'specialization' => $doctor['specialty'] ?? '',
        'appointment_date' => $date,
        'time_slot' => $slot,
        'appointment_date_time' => trim($date . ' ' . $slot),
        'meet_url' => $after['meet_link'] ?? '',
        'reason' => $event === 'teleconsult_cancelled'
            ? ($after['cancellation_reason'] ?? '') : ($after['reason'] ?? ''),
        'beneficiary_name' => $patient['full_name'],
        'beneficiary_phone' => $patient['phone'],
    ];
    $send($patient['phone'], $patient['full_name'], '', ['event' => $event, 'values' => $values]);
    if (in_array($event, ['teleconsult_scheduled', 'teleconsult_rescheduled'], true)
        && abhayamWaRoleMatches($doctor, ['doctor', 'teleconsultant'])) {
        $send($doctor['phone'], $doctor['full_name'], '', ['event' => 'doctor_' . $event, 'values' => $values]);
    }
}

// Record only a provider acceptance, never a failed attempt, as a welcome send.
// Ambiguous responses require review before retrying to avoid duplicate sends.
function abhayamWelcomeAttempt($pdo, string $userId, string $phone, string $name,
    string $message, array $values, callable $send): array
{
    // Older installations created notifications without the type used below.
    // Check before sending, so an absent column cannot lose the acceptance record.
    abhayamEnsureWelcomeSchema($pdo);
    $lock = 'wa_welcome_' . substr(hash('sha256', $userId), 0, 40);
    $mysql = $pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'mysql';
    if ($mysql) {
        $stmt = $pdo->prepare('SELECT GET_LOCK(?, 0)');
        $stmt->execute([$lock]);
        if ((int)$stmt->fetchColumn() !== 1) return ['success' => false, 'status' => 'in_progress'];
    }
    try {
        $stmt = $pdo->prepare("SELECT type FROM notifications WHERE user_id = ? AND type IN ('welcome_wa_accepted', 'welcome_wa_unknown', 'welcome_whatsapp') LIMIT 1");
        $stmt->execute([$userId]);
        $existing = $stmt->fetch(PDO::FETCH_ASSOC);
        if ($existing) return ['success' => false, 'status' => $existing['type'] === 'welcome_wa_accepted'
            ? 'already_accepted' : 'requires_delivery_review'];
        $result = $send($phone, $name, $message, ['event' => 'welcome', 'values' => $values]);
        $accepted = !empty($result['success']) && ($result['status'] ?? '') === 'accepted' && !empty($result['message_id']);
        $unknown = ($result['status'] ?? '') === 'unknown';
        if ($accepted || $unknown) {
            $stmt = $pdo->prepare('INSERT INTO notifications (id, user_id, title, body, type, is_read, created_at) VALUES (?, ?, ?, ?, ?, 1, CURRENT_TIMESTAMP)');
            $stmt->execute([
                $lock, $userId, $accepted ? 'Welcome WhatsApp Accepted' : 'Welcome WhatsApp Requires Review',
                json_encode(['message_id' => $result['message_id'] ?? null, 'delivered' => false]),
                $accepted ? 'welcome_wa_accepted' : 'welcome_wa_unknown',
            ]);
        }
        return $result;
    } finally {
        if ($mysql) {
            $stmt = $pdo->prepare('SELECT RELEASE_LOCK(?)');
            $stmt->execute([$lock]);
        }
    }
}
// This alert asks a coordinator to allocate staff; it must never be sent to a
// beneficiary or for a case that already has staff allocated.
function abhayamCoordinatorRequestAlert($pdo, array $case, array $values, callable $send): void
{
    if (!empty($case['assigned_volunteer_id'])
        || !in_array(strtolower(trim($case['status'] ?? '')), ['triggered', 'pending', 'new'], true)) {
        return;
    }
    $recipients = $pdo->query("SELECT phone, full_name FROM profiles WHERE LOWER(role) IN ('coordinator', 'secretary') AND is_active = 1");
    $seen = [];
    while ($row = $recipients->fetch(PDO::FETCH_ASSOC)) {
        $phone = preg_replace('/\D/', '', $row['phone'] ?? '');
        if (strlen($phone) === 11 && $phone[0] === '0') $phone = substr($phone, 1);
        if (strlen($phone) === 10) $phone = '91' . $phone;
        if (!preg_match('/^91\d{10}$/D', $phone) || isset($seen[$phone])) continue;
        $seen[$phone] = true;
        $send($phone, $row['full_name'] ?: 'Coordinator', '', [
            'event' => 'coordinator_request_created', 'values' => $values,
        ]);
    }
}
