<?php
// Event identity is based on explicit lifecycle metadata, never medical-message keywords.
function pushEventIdentity($pdo, array $data, string $title, string $body): string {
    $event = (string)(!empty($data['event']) ? $data['event'] : ($data['type'] ?? ''));
    $caseId = (string)($data['case_id'] ?? '');
    $state = (string)($data['status'] ?? '');
    $staff = (string)($data['staff_id'] ?? '');
    if ($caseId !== '') {
        $query = $pdo->prepare('SELECT id, status, assigned_volunteer_id FROM sos_cases WHERE id = ? OR case_number = ? LIMIT 1');
        $query->execute([$caseId, $caseId]);
        $case = $query->fetch(PDO::FETCH_ASSOC);
        if ($case) {
            $caseId = (string)$case['id'];
            $state = strtolower(trim((string)$case['status']));
            $staff = (string)($case['assigned_volunteer_id'] ?? '');
        }
    }
    $aliases = [
        'new_request' => 'created', 'request_created' => 'created', 'sos_alert' => 'created',
        'nominee_request_created' => 'created', 'coordinator_request_created' => 'created',
        'staff_assigned' => 'assigned', 'staff_case_assigned' => 'assigned', 'case_assigned' => 'assigned',
        'case_closed' => 'completed', 'case_completed' => 'completed', 'nominee_case_completed' => 'completed',
        'case_cancelled' => 'cancelled', 'staff_case_cancelled' => 'cancelled',
        'nominee_case_cancelled' => 'cancelled', 'coordinator_case_cancelled' => 'cancelled',
    ];
    $event = $aliases[$event] ?? $event;
    if ($caseId !== '' && $event !== '') {
        if (in_array($event, ['case_updated', 'case_status'], true)) {
            if (in_array($state, ['triggered', 'pending', 'new'], true)) $event = 'created';
            elseif (in_array($state, ['assigned', 'volunteer_assigned'], true)) $event = 'assigned';
            elseif (in_array($state, ['closed', 'discharged', 'resolved', 'completed'], true)) $event = 'completed';
            elseif ($state === 'cancelled') $event = 'cancelled';
            else $event = 'status:' . $state;
        }
        $parts = [$event, $caseId];
        if ($event === 'assigned' || strpos($event, 'status:') === 0) $parts[] = $staff;
    } else {
        // Unrelated messages retain distinct content; only exact repeats are suppressed.
        $parts = [$event, $caseId, $title, $body, $data];
    }
    return hash('sha256', json_encode($parts));
}

function pushClaimDelivery($pdo, string $deviceHash, string $eventKey, ?int $now = null): bool {
    $now = $now ?? time();
    $key = hash('sha256', $deviceHash . ':' . $eventKey);
    // Atomic across simultaneous phone/user-id callbacks and separate PHP workers.
    $update = $pdo->prepare('UPDATE push_delivery_claims SET expires_at = ? WHERE claim_key = ? AND expires_at <= ?');
    $update->execute([$now + 120, $key, $now]);
    if ($update->rowCount() > 0) return true;
    try {
        $pdo->prepare('INSERT INTO push_delivery_claims (claim_key, expires_at) VALUES (?, ?)')->execute([$key, $now + 120]);
        return true;
    } catch (PDOException $error) {
        if ((string)$error->getCode() === '23000' || (string)$error->getCode() === '23505') return false;
        throw $error;
    }
}
