<?php
require_once __DIR__ . '/Templates.php';
require_once __DIR__ . '/Events.php';
function check($ok, $label) { if (!$ok) throw new RuntimeException($label); echo "PASS: $label\n"; }
function rejects($fn, $reason) {
    try { $fn(); } catch (RuntimeException $e) { check($e->getMessage() === $reason, $reason); return; }
    throw new RuntimeException('Expected rejection: ' . $reason);
}
// Fictional approved records exercise the contract; no real contacts or sends.
$catalog = ['staff_assigned' => [
    'template' => ['name' => 'test_staff_assigned', 'id' => '123', 'language' => 'en_US',
        'category' => 'UTILITY', 'status' => 'APPROVED', 'components' => [
            ['type' => 'BODY', 'text' => 'Dear {{1}}, {{2}} is assigned to request {{3}}. Contact {{2}}.'],
            ['type' => 'BUTTONS', 'buttons' => [['type' => 'URL', 'text' => 'View', 'url' => 'https://example.com/{{1}}']]],
        ]],
    'bindings' => ['body' => ['1' => 'recipient_name', '2' => 'staff_name', '3' => 'case_number'],
        'button_0' => ['1' => 'case_number']],
]];
$values = ['recipient_name' => 'Test Recipient', 'staff_name' => 'Test Staff', 'case_number' => 'REQ-TEST'];
$payload = abhayamTemplatePayload('staff_assigned', $values, $catalog);
check($payload['type'] === 'template' && !isset($payload['message_text']), 'Never sends free-form text with template metadata');
check($payload['template'] === 'test_staff_assigned' && $payload['template_id'] === '123', 'Exact approved name and ID');
$components = json_decode($payload['components'], true);
check(array_column($components[0]['parameters'], 'text') === array_values($values), 'Body variables have approved order and repeated variables appear once');
check($components[1]['sub_type'] === 'url' && $components[1]['index'] === '0', 'Dynamic URL button parameters');
$preview = json_decode($payload['preview_template'], true);
check($preview['components'][0]['text'] === 'Dear Test Recipient, Test Staff is assigned to request REQ-TEST. Contact Test Staff.', 'Preview matches substitutions');
check($catalog['staff_assigned']['template']['components'][0]['text'][5] === '{', 'Catalog not mutated');
rejects(fn() => abhayamTemplatePayload('case_completed', $values, $catalog), 'template_event_not_configured');
rejects(fn() => abhayamTemplatePayload('staff_assigned', [], $catalog), 'template_value_missing');
$missing = $catalog;
unset($missing['staff_assigned']['bindings']['body']['3']);
rejects(fn() => abhayamTemplatePayload('staff_assigned', $values, $missing), 'template_binding_count_mismatch');
$pending = $catalog;
$pending['staff_assigned']['template']['status'] = 'PENDING';
rejects(fn() => abhayamTemplatePayload('staff_assigned', $values, $pending), 'template_not_approved_or_incomplete');
$unknown = $catalog;
$unknown['staff_assigned']['bindings']['footer'] = ['1' => 'recipient_name'];
rejects(fn() => abhayamTemplatePayload('staff_assigned', $values, $unknown), 'template_unused_bindings');
$named = ['named' => ['template' => ['name' => 'named', 'id' => '456', 'language' => 'en_US',
    'category' => 'UTILITY', 'status' => 'APPROVED', 'components' => [['type' => 'BODY', 'text' => 'Dear {{name}}']]],
    'bindings' => ['body' => ['name' => 'recipient_name']]]];
$namedPayload = json_decode(abhayamTemplatePayload('named', $values, $named)['components'], true);
check($namedPayload[0]['parameters'][0]['parameter_name'] === 'name', 'Named template variables supported');
$accepted = abhayamWhatsAppResult(['success' => true, 'code' => 201, 'data' => ['data' => ['message_id' => 'mock-id']]]);
check($accepted['success'] && $accepted['status'] === 'accepted' && !$accepted['delivered'], 'Acceptance never claims delivery');
foreach ([
    ['success' => false, 'code' => 400, 'data' => ['error' => ['code' => 131047]]],
    ['success' => true, 'code' => 200, 'data' => ['message_id' => 'mock', 'status' => 'failed', 'error' => ['code' => 131026]]],
    ['success' => true, 'data' => ['success' => false, 'data' => ['id' => 'mock']]],
] as $failure) {
    check(!abhayamWhatsAppResult($failure)['success'], 'HTTP/provider failure is not success');
}
check(abhayamWhatsAppResult(['success' => true, 'data' => []])['status'] === 'unknown', 'Missing message ID is ambiguous, not delivered');
foreach ([0, 500, 503] as $code) {
    check(abhayamWhatsAppResult(['success' => false, 'code' => $code])['status'] === 'unknown',
        'Transport timeout/server error requires review before retry');
}
putenv('ANT_WHATSAPP_TEMPLATES_FILE');
check(isset(abhayamWhatsAppCatalog()['welcome']), 'Default catalog loads verified welcome configuration');
putenv('ANT_WHATSAPP_TEMPLATES_FILE=' . __DIR__ . '/verified-templates.json');
$verified = abhayamWhatsAppCatalog();
$completion = abhayamTemplatePayload('teleconsult_completed', [
    'recipient_name' => 'Test Patient', 'appointment_number' => 'TC-TEST-100',
    'doctor_name' => 'Test Doctor', 'appointment_date' => '23 Sep 2026',
    'time_slot' => '10:00 AM - 10:30 AM',
], $verified);
check($completion['template'] === 'teleconsultation_completed'
    && $completion['template_id'] === '1248261011713274'
    && $completion['language'] === 'en_US', 'Screenshot-confirmed completion template identity');
$completionBody = json_decode($completion['components'], true);
check(count($completionBody) === 1 && $completionBody[0]['type'] === 'body'
    && array_column($completionBody[0]['parameters'], 'text') === [
        'Test Patient', 'TC-TEST-100', 'Test Doctor', '23 Sep 2026', '10:00 AM - 10:30 AM',
    ], 'Completion sends all five variables in the approved order');
rejects(fn() => abhayamTemplatePayload('teleconsult_completed', [
    'recipient_name' => 'Test Patient', 'doctor_name' => 'Test Doctor',
    'appointment_date' => '23 Sep 2026', 'time_slot' => '10:00 AM',
], $verified), 'template_value_missing');
rejects(fn() => abhayamTemplatePayload('unknown_event', $values, $verified), 'template_event_not_configured');
$eventChecks = [
    'staff_assigned' => ['abhayam_staff_assigned_to_beneficiary', '2294971697742429',
        ['recipient_name', 'case_number', 'staff_name', 'staff_phone', 'hospital_name']],
    'staff_case_assigned' => ['abhayam_staff_case_assigned', '1633172841857719',
        ['recipient_name', 'case_number', 'beneficiary_name', 'beneficiary_phone', 'hospital_name', 'service_type']],
    'coordinator_request_created' => ['abhayam_request_created', '1407152858185981',
        ['case_number', 'beneficiary_name', 'beneficiary_phone', 'hospital_name', 'service_type']],
    'welcome' => ['abhayam_welcome_beneficiary', '1609873100583893',
        ['recipient_name', 'recipient_name', 'recipient_phone', 'beneficiary_code']],
    'teleconsult_cancelled' => ['abhayam_teleconsult_cancelled', '1388696552882781',
        ['recipient_name', 'appointment_number', 'appointment_date', 'time_slot', 'reason']],
    'teleconsult_rescheduled' => ['abhayam_teleconsult_rescheduled', '1091133296667163',
        ['recipient_name', 'appointment_number', 'doctor_name', 'appointment_date', 'time_slot', 'meet_url']],
    'nominee_case_completed' => ['abhayam_nominee_case_discharged', '1398013109188770',
        ['recipient_name', 'beneficiary_name', 'case_number', 'service_type', 'hospital_name', 'staff_name']],
];
foreach ($eventChecks as $event => [$name, $id, $fields]) {
    $eventValues = [];
    foreach ($fields as $field) $eventValues[$field] = 'test_' . $field;
    $built = abhayamTemplatePayload($event, $eventValues, $verified);
    check($built['template'] === $name && $built['template_id'] === $id, $event . ' exact approved identity');
    $body = json_decode($built['components'], true);
    check(count($body) === 1 && array_column($body[0]['parameters'], 'text') === array_map(fn($key) => $eventValues[$key], $fields),
        $event . ' approved variable order');
    foreach ($fields as $field) {
        $missingValue = $eventValues;
        unset($missingValue[$field]);
        rejects(fn() => abhayamTemplatePayload($event, $missingValue, $verified), 'template_value_missing');
    }
}
// Exercise coordinator recipient selection with a real SQL query, but no network.
$db = new PDO('sqlite::memory:');
$db->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
$db->exec('CREATE TABLE profiles (phone TEXT, full_name TEXT, role TEXT, is_active INTEGER)');
$insert = $db->prepare('INSERT INTO profiles VALUES (?, ?, ?, ?)');
foreach ([
    ['9000000001', 'Active coordinator', 'coordinator', 1],
    ['+91 9000000001', 'Duplicate account', 'coordinator', 1],
    ['9000000002', 'Inactive coordinator', 'coordinator', 0],
    ['9000000003', 'Beneficiary', 'beneficiary', 1],
    ['9000000004', 'Field executive', 'volunteer', 1],
    ['invalid', 'Invalid phone', 'coordinator', 1],
] as $row) $insert->execute($row);
$sends = [];
$recordSend = function ($phone, $name, $message, $notification) use (&$sends, $verified) {
    $sends[] = [$phone, abhayamTemplatePayload($notification['event'], $notification['values'], $verified)];
};
$caseValues = ['case_number' => 'REQ-TEST', 'beneficiary_name' => 'Test Patient',
    'beneficiary_phone' => '9000000009', 'hospital_name' => 'Test Hospital', 'service_type' => 'OP'];
abhayamCoordinatorRequestAlert($db, ['status' => 'triggered', 'assigned_volunteer_id' => null], $caseValues, $recordSend);
check(count($sends) === 1 && $sends[0][0] === '919000000001', 'Coordinator alert excludes other roles, inactive users and duplicate phone formats');
check($sends[0][1]['template'] === 'abhayam_request_created', 'Coordinator alert uses its own template');
foreach (['resolved', 'cancelled', 'discharged', 'completed', 'assigned'] as $status) {
    abhayamCoordinatorRequestAlert($db, ['status' => $status], $caseValues, $recordSend);
}
abhayamCoordinatorRequestAlert($db, ['status' => 'triggered', 'assigned_volunteer_id' => 'staff-1'], $caseValues, $recordSend);
check(abhayamTemplatePayload('request_created', $caseValues, $verified)['template'] === 'abhayam_request_created', 'request_created uses approved template');
$pending = json_decode(file_get_contents(__DIR__ . '/pending-templates.json'), true);
foreach ($pending as $event => $_) {
    rejects(fn() => abhayamTemplatePayload($event, $values, $pending), 'template_configuration_incomplete');
}
putenv('ANT_WHATSAPP_TEMPLATES_FILE');
$api = file_get_contents(dirname(__DIR__) . '/api_v2.php');
check(strpos($api, '$templateMap') === false && strpos($api, '$msgUpper') === false, 'Keyword-based template guessing removed');
check(strpos($api, "'event' => 'staff_assigned'") !== false && strpos($api, "'event' => 'staff_case_assigned'") !== false, 'Beneficiary and staff assignment events distinct');
echo "All WhatsApp offline tests passed. No messages sent.\n";
