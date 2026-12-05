<?php
// WhatsApp-only routing. Never choose a contact by partial digits or message text.
function abhayamWaPhone($value): string
{
    $raw = trim((string)$value);
    if (!preg_match('/^[+0-9 ()-]+$/D', $raw)) return '';
    $phone = preg_replace('/\D/', '', $raw);
    if (strlen($phone) === 11 && $phone[0] === '0') $phone = substr($phone, 1);
    if (strlen($phone) === 10) $phone = '91' . $phone;
    return preg_match('/^91[6-9][0-9]{9}$/D', $phone) ? $phone : '';
}

function abhayamWaProfile($pdo, string $reference): ?array
{
    if ($reference === '') return null;
    $stmt = $pdo->prepare('SELECT * FROM profiles WHERE id = ?');
    $stmt->execute([$reference]);
    $row = $stmt->fetch(PDO::FETCH_ASSOC);
    if ($row) return $row;
    $phone = abhayamWaPhone($reference);
    if ($phone === '') return null;
    $normalized = "REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(phone, '+', ''), ' ', ''), '-', ''), '(', ''), ')', '')";
    $stmt = $pdo->prepare("SELECT * FROM profiles WHERE $normalized IN (?, ?, ?)");
    $stmt->execute([$phone, substr($phone, 2), '0' . substr($phone, 2)]);
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
    // An ambiguous shared phone must be corrected, never resolved with LIMIT 1.
    return count($rows) === 1 ? $rows[0] : null;
}

if (!function_exists('pushCaseStatusChanged')) {
    function pushCaseStatusChanged(array $before, array $after): bool
    {
        $bStatus = strtolower(trim($before['status'] ?? ''));
        $aStatus = strtolower(trim($after['status'] ?? ''));
        return $aStatus !== '' && $bStatus !== $aStatus;
    }
}

function abhayamWaRoleMatches(?array $profile, array $roles): bool
{
    return $profile && (int)($profile['is_active'] ?? 1) === 1
        && in_array(strtolower(trim($profile['role'] ?? '')), $roles, true);
}

function abhayamWaAudience(string $event): string
{
    $groups = [
        'beneficiary' => ['welcome', 'request_created', 'service_request_created', 'other_service_created',
            'case_completed', 'other_service_completed', 'case_cancelled', 'service_request_cancelled', 'other_service_cancelled', 'staff_assigned'],
        'nominee' => ['nominee_request_created', 'nominee_case_completed', 'nominee_case_cancelled'],
        'staff' => ['staff_case_assigned', 'staff_case_cancelled'],
        'coordinator' => ['coordinator_request_created', 'coordinator_case_cancelled'],
        'patient' => ['teleconsult_requested', 'teleconsult_scheduled', 'teleconsult_rescheduled',
            'teleconsult_completed', 'teleconsult_cancelled', 'teleconsultation_cancelled'],
        'doctor' => ['doctor_teleconsult_scheduled', 'doctor_teleconsult_rescheduled', 'doctor_teleconsult_cancelled'],
        'donor' => ['donation_receipt'],
    ];
    foreach ($groups as $audience => $events) if (in_array($event, $events, true)) return $audience;
    return '';
}

function abhayamWaCase($pdo, string $reference): ?array
{
    if ($reference === '') return null;
    $stmt = $pdo->prepare('SELECT * FROM sos_cases WHERE id = ? OR case_number IN (?, ?)');
    $stmt->execute([$reference, $reference, preg_replace('/^REQ-/', 'SOS-', $reference)]);
    $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
    return count($rows) === 1 ? $rows[0] : null;
}

function abhayamWaCaseNotification($pdo, string $event, array $values): array
{
    if (!in_array(abhayamWaAudience($event), ['beneficiary', 'nominee', 'staff', 'coordinator'], true)
        || $event === 'welcome' || $event === 'donation_receipt') return [$event, $values];
    $case = abhayamWaCase($pdo, (string)($values['case_number'] ?? ''));
    if (!$case) return [$event, $values];
    $service = trim($case['service_type'] ?? '');
    if (preg_match('/(?:^|\|)\s*Service:\s*([^|⟦]+)/u', $case['notes'] ?? '', $match)) $service = trim($match[1]);
    if ($service !== '') $values['service_type'] = $service;
    if (in_array(strtolower($service), ['other', 'others', 'other service', 'other services'], true)) {
        $event = ['request_created' => 'other_service_created', 'case_completed' => 'other_service_completed',
            'case_cancelled' => 'other_service_cancelled'][$event] ?? $event;
        $values['hospital_name'] = 'Not applicable';
    }
    $profile = abhayamWaProfile($pdo, (string)($case['beneficiary_id'] ?? ''));
    if (abhayamWaRoleMatches($profile, ['beneficiary'])) {
        $values['beneficiary_name'] = $profile['full_name'];
        $values['beneficiary_phone'] = abhayamWaPhone($profile['phone']);
    }
    return [$event, $values];
}

function abhayamWaRecipientAllowed($pdo, string $event, string $phone, array $values): bool
{
    $target = abhayamWaPhone($phone);
    $audience = abhayamWaAudience($event);
    if ($target === '' || $audience === '') return false;
    if ($event === 'donation_receipt') {
        return true;
    }
    if ($event === 'welcome') {
        $profile = abhayamWaProfile($pdo, $target);
        return abhayamWaRoleMatches($profile, ['beneficiary']);
    }
    if ($audience === 'patient' || $audience === 'doctor') {
        $ref = (string)($values['appointment_number'] ?? '');
        if ($ref === '') return false;
        $stmt = $pdo->prepare('SELECT * FROM tele_consultations WHERE id = ? OR appointment_number = ?');
        $stmt->execute([$ref, $ref]);
        $rows = $stmt->fetchAll(PDO::FETCH_ASSOC);
        if (count($rows) !== 1) return false;
        $row = $rows[0];
        $status = strtolower(trim($row['status'] ?? ''));
        if (strpos($event, 'completed') !== false && $status !== 'completed') return false;
        if (strpos($event, 'cancelled') !== false && $status !== 'cancelled') return false;
        if (in_array($event, ['teleconsult_scheduled', 'teleconsult_rescheduled', 'doctor_teleconsult_scheduled', 'doctor_teleconsult_rescheduled'], true)
            && !in_array($status, ['scheduled', 'rescheduled'], true)) return false;
        $prefix = $audience === 'patient' ? 'beneficiary' : 'doctor';
        $profile = abhayamWaProfile($pdo, (string)($row[$prefix . '_id'] ?? ''));
        return abhayamWaRoleMatches($profile, $prefix === 'doctor' ? ['doctor', 'teleconsultant'] : ['beneficiary'])
            && abhayamWaPhone($profile['phone']) === $target;
    }
    $case = abhayamWaCase($pdo, (string)($values['case_number'] ?? ''));
    if (!$case) return false;
    $status = strtolower(trim($case['status'] ?? ''));
    if (strpos($event, 'completed') !== false && !in_array($status, ['completed', 'discharged', 'closed', 'resolved'], true)) return false;
    if (strpos($event, 'cancelled') !== false && !in_array($status, ['cancelled', 'canceled'], true)) return false;
    if (strpos($event, 'created') !== false && !in_array($status, ['triggered', 'pending', 'new'], true)) return false;
    if ($audience === 'coordinator') {
        $profile = abhayamWaProfile($pdo, $target);
        return abhayamWaRoleMatches($profile, ['coordinator', 'secretary']);
    }
    if ($audience === 'staff') {
        $profile = abhayamWaProfile($pdo, (string)($case['assigned_volunteer_id'] ?? ''));
        return abhayamWaRoleMatches($profile, ['field_executive', 'volunteer', 'field_executive_volunteer', 'both'])
            && abhayamWaPhone($profile['phone']) === $target;
    }
    $beneficiary = abhayamWaProfile($pdo, (string)($case['beneficiary_id'] ?? ''));
    if (!abhayamWaRoleMatches($beneficiary, ['beneficiary'])) return false;
    $benPhone = abhayamWaPhone($beneficiary['phone']);
    if ($audience === 'beneficiary') return $benPhone === $target;
    if ($benPhone === $target) return false;
    $references = array_values(array_unique(array_filter([
        $case['beneficiary_id'], $beneficiary['id'], $benPhone, substr($benPhone, 2),
    ])));
    $slots = implode(',', array_fill(0, count($references), '?'));
    $stmt = $pdo->prepare("SELECT p.* FROM nominee_links nl JOIN profiles p ON p.id = nl.nominee_id WHERE nl.beneficiary_id IN ($slots)");
    $stmt->execute($references);
    foreach ($stmt->fetchAll(PDO::FETCH_ASSOC) as $profile) {
        if (abhayamWaRoleMatches($profile, ['nominee']) && abhayamWaPhone($profile['phone']) === $target) return true;
    }
    $stmt = $pdo->prepare("SELECT phone FROM emergency_contacts WHERE beneficiary_id IN ($slots)");
    $stmt->execute($references);
    foreach ($stmt->fetchAll(PDO::FETCH_ASSOC) as $contact) {
        if (abhayamWaPhone($contact['phone']) === $target) return true;
    }
    return false;
}

function abhayamWaFindClient(array $data, string $phone): ?string
{
    $target = abhayamWaPhone($phone);
    if ($target === '') return null;
    $ids = [];
    foreach ($data['data']['results'] ?? $data['results'] ?? [] as $item) {
        $client = $item['client'] ?? [];
        if (abhayamWaPhone($client['mobile'] ?? '') === $target && !empty($client['id'])) {
            $ids[(string)$client['id']] = true;
        }
    }
    return !empty($ids) ? (string)array_key_first($ids) : null;
}
