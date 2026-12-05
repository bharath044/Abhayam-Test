<?php
require_once __DIR__ . '/Events.php';
function verify($ok, string $label): void {
    if (!$ok) throw new RuntimeException($label);
    echo "PASS: $label\n";
}
$db = new PDO('sqlite::memory:');
$db->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
$db->exec('CREATE TABLE profiles (id TEXT, phone TEXT, full_name TEXT, role TEXT, is_active INTEGER)');
$db->exec('CREATE TABLE sos_cases (id TEXT, case_number TEXT, beneficiary_id TEXT, assigned_volunteer_id TEXT, status TEXT, service_type TEXT, notes TEXT)');
$db->exec('CREATE TABLE tele_consultations (id TEXT, appointment_number TEXT, beneficiary_id TEXT, doctor_id TEXT, status TEXT)');
$db->exec('CREATE TABLE nominee_links (beneficiary_id TEXT, nominee_id TEXT)');
$db->exec('CREATE TABLE emergency_contacts (beneficiary_id TEXT, phone TEXT)');
$db->exec('CREATE TABLE notifications (id TEXT PRIMARY KEY, user_id TEXT, title TEXT, body TEXT, is_read INTEGER, created_at TEXT)');
$profiles = [
    ['ben-a', '9000000001', 'Patient A', 'beneficiary', 1],
    ['ben-b', '+91 9000000002', 'Patient B', 'beneficiary', 1],
    ['fe-a', '9000000003', 'Assigned Staff', 'field_executive', 1],
    ['fe-b', '9000000004', 'Unassigned Staff', 'volunteer', 1],
    ['co-a', '9000000005', 'Coordinator', 'coordinator', 1],
    ['admin', '9000000006', 'Admin', 'admin', 1],
    ['nom-a', '9000000007', 'Linked Family', 'nominee', 1],
    ['nom-b', '9000000008', 'Other Family', 'nominee', 1],
    ['doc-a', '9000000009', 'Assigned Doctor', 'doctor', 1],
    ['doc-b', '9000000010', 'Other Doctor', 'doctor', 1],
    ['off', '9000000011', 'Inactive Coordinator', 'coordinator', 0],
];
$stmt = $db->prepare('INSERT INTO profiles VALUES (?, ?, ?, ?, ?)');
foreach ($profiles as $p) $stmt->execute($p);
$db->exec("INSERT INTO sos_cases VALUES ('case-a', 'REQ-A', 'ben-a', 'fe-a', 'triggered', 'Others', 'Service: Others | Requirement: Home nurse')");
$db->exec("INSERT INTO tele_consultations VALUES ('tc-a', 'TC-A', 'ben-a', 'doc-a', 'scheduled')");
$db->exec("INSERT INTO nominee_links VALUES ('ben-a','nom-a')");
$db->exec("INSERT INTO emergency_contacts VALUES ('ben-a','9000000012')");
$v = ['case_number' => 'REQ-A'];
$t = ['appointment_number' => 'TC-A'];
foreach (['request_created', 'other_service_created', 'staff_assigned'] as $event) {
    verify(abhayamWaRecipientAllowed($db, $event, '9000000001', $v), "$event goes to related beneficiary");
    foreach (['9000000002', '9000000003', '9000000005'] as $phone) {
        verify(!abhayamWaRecipientAllowed($db, $event, $phone, $v), "$event rejects unrelated recipient $phone");
    }
}
verify(abhayamWaRecipientAllowed($db, 'staff_case_assigned', '9000000003', $v), 'Assigned staff receives own allocation');
foreach (['9000000001','9000000004','9000000005'] as $phone) {
    verify(!abhayamWaRecipientAllowed($db, 'staff_case_assigned', $phone, $v), 'Staff allocation rejects patient, unassigned staff and coordinator');
}
verify(abhayamWaRecipientAllowed($db, 'coordinator_request_created', '9000000005', $v), 'Allocation-needed alert permits coordinator');
foreach (['9000000001','9000000003','9000000006','9000000011'] as $phone) {
    verify(!abhayamWaRecipientAllowed($db, 'coordinator_request_created', $phone, $v), 'Allocation-needed excludes other roles and inactive accounts');
}
verify(abhayamWaRecipientAllowed($db, 'nominee_request_created', '9000000007', $v), 'Family recipient must be linked to case beneficiary');
verify(abhayamWaRecipientAllowed($db, 'nominee_request_created', '9000000012', $v), 'Explicit emergency contact relationship accepted');
verify(!abhayamWaRecipientAllowed($db, 'nominee_request_created', '9000000008', $v), 'Unrelated nominee rejected');
verify(abhayamWaRecipientAllowed($db, 'teleconsult_scheduled', '9000000001', $t), 'Appointment confirmation goes to its beneficiary');
verify(!abhayamWaRecipientAllowed($db, 'teleconsult_scheduled', '9000000009', $t), 'Patient template rejected for doctor');
verify(abhayamWaRecipientAllowed($db, 'doctor_teleconsult_scheduled', '9000000009', $t), 'Doctor event bound to appointment doctor');
verify(!abhayamWaRecipientAllowed($db, 'doctor_teleconsult_scheduled', '9000000010', $t), 'Other doctor rejected');
verify(!abhayamWaRecipientAllowed($db, 'case_completed', '9000000001', $v), 'No completion message on open request');
$db->exec("UPDATE sos_cases SET status='completed'");
verify(abhayamWaRecipientAllowed($db, 'case_completed', '9000000001', $v), 'Completion accepted only for completed case beneficiary');
verify(!abhayamWaRecipientAllowed($db, 'case_cancelled', '9000000001', $v), 'No cancellation message on completed request');
$db->exec("UPDATE sos_cases SET status='cancelled'");
verify(abhayamWaRecipientAllowed($db, 'other_service_cancelled', '9000000001', $v), 'Other service cancellation has its own recipient event');
foreach (['request_created'=>'other_service_created','case_completed'=>'other_service_completed','case_cancelled'=>'other_service_cancelled'] as $source=>$expected) {
    [$event,$values] = abhayamWaCaseNotification($db, $source, $v + ['beneficiary_name'=>'Wrong Name']);
    verify($event === $expected && $values['beneficiary_name'] === 'Patient A' && $values['hospital_name'] === 'Not applicable', 'Other service uses correct event and authoritative beneficiary');
}
verify(abhayamWaRecipientAllowed($db, 'welcome', '9000000001', []), 'Welcome only for registered beneficiary');
verify(!abhayamWaRecipientAllowed($db, 'welcome', '9000000003', []), 'No beneficiary welcome for staff');
verify(abhayamWaProfile($db, 'uuid-9000000001-abcd') === null, 'UUID digits never become a phone number');
verify(abhayamWaProfile($db, 'unknown-id') === null, 'Unknown ID does not match every phone');
verify(abhayamWaPhone('+91 (90000) 00001') === '919000000001', 'Phone formats normalize consistently');
$clients=['data'=>['results'=>[
    ['client'=>['id'=>'wrong','mobile'=>'9190000000019']],
    ['client'=>['id'=>'correct','mobile'=>'+91 9000000001']],
]]];
verify(abhayamWaFindClient($clients, '9000000001') === 'correct', 'ANT resolution requires exact normalized phone');
$clients['data']['results'][]=['client'=>['id'=>'duplicate','mobile'=>'9000000001']];
verify(abhayamWaFindClient($clients, '9000000001') === 'correct', 'Duplicate lead entries resolve to matching client ID in ANT CRM');
$calls=0;
$fail=function() use (&$calls) { $calls++; return ['success'=>false,'status'=>'failed']; };
abhayamWelcomeAttempt($db, 'ben-a','9000000001','Patient A','Welcome',[],$fail);
verify(in_array('type', array_column($db->query('PRAGMA table_info(notifications)')->fetchAll(PDO::FETCH_ASSOC), 'name'), true),
    'Welcome supports older notification schema without type');
verify((int)$db->query('SELECT COUNT(*) FROM notifications')->fetchColumn() === 0, 'Failed welcome is not marked sent');
$ok=function() use (&$calls) { $calls++; return ['success'=>true,'status'=>'accepted','message_id'=>'test-id','delivered'=>false]; };
abhayamWelcomeAttempt($db, 'ben-a','9000000001','Patient A','Welcome',[],$ok);
abhayamWelcomeAttempt($db, 'ben-a','9000000001','Patient A','Welcome',[],$ok);
verify($calls===2, 'Failed welcome can retry, accepted welcome does not resend');
$row=$db->query('SELECT * FROM notifications')->fetch(PDO::FETCH_ASSOC);
verify($row['type']==='welcome_wa_accepted' && json_decode($row['body'],true)['delivered']===false, 'Welcome acceptance is not reported as delivery');
$unknown=function() use (&$calls) { $calls++; return ['success'=>false,'status'=>'unknown']; };
abhayamWelcomeAttempt($db, 'ben-b','9000000002','Patient B','Welcome',[],$unknown);
abhayamWelcomeAttempt($db, 'ben-b','9000000002','Patient B','Welcome',[],$ok);
verify($calls===3, 'Ambiguous welcome requires review, not automatic resend');
$db->exec("INSERT INTO notifications (id, user_id, title, body, type, is_read, created_at) VALUES ('legacy', 'legacy-beneficiary', 'Welcome WhatsApp Sent', 'Old unverified attempt', 'welcome_whatsapp', 1, CURRENT_TIMESTAMP)");
$legacy = abhayamWelcomeAttempt($db, 'legacy-beneficiary','9000000013','Legacy Patient','Welcome',[],$ok);
verify($calls===3 && $legacy['status']==='requires_delivery_review', 'Legacy sent markers are not treated as delivery proof or blindly replayed');
$appointment = ['appointment_number'=>'TC-A', 'beneficiary_id'=>'ben-a', 'doctor_id'=>'doc-a',
    'status'=>'scheduled', 'appointment_date'=>'2026-10-01', 'slot_time'=>'10:00 AM',
    'meet_link'=>'https://meet.google.com/test'];
$sent=[];
$record=function($phone,$name,$message,$notification) use (&$sent) { $sent[]=[$phone,$notification]; };
abhayamTeleconsultWhatsApp($db, ['status'=>'requested'], $appointment, $record);
verify(count($sent)===2 && $sent[0][0]==='9000000001' && $sent[0][1]['event']==='teleconsult_scheduled'
    && $sent[1][0]==='9000000009' && $sent[1][1]['event']==='doctor_teleconsult_scheduled', 'Scheduled messages have distinct patient/doctor events without email');
abhayamTeleconsultWhatsApp($db, $appointment, $appointment, $record);
verify(count($sent)===2, 'Saving unchanged appointment or resending email does not repeat WhatsApp');
$changed=$appointment; $changed['slot_time']='11:00 AM';
abhayamTeleconsultWhatsApp($db, $appointment, $changed, $record);
verify(count($sent)===4 && $sent[2][1]['event']==='teleconsult_rescheduled', 'Time-only changes trigger reschedule');
$completed=$changed; $completed['status']='completed';
abhayamTeleconsultWhatsApp($db, $changed, $completed, $record);
verify(count($sent)===5 && $sent[4][1]['event']==='teleconsult_completed', 'Completion independent of linked SOS case and email');
abhayamTeleconsultWhatsApp($db, $completed, $completed, $record);
verify(count($sent)===5, 'Editing completed appointment does not resend completion');
$cancelled=$appointment; $cancelled['status']='cancelled'; $cancelled['cancellation_reason']='Patient unavailable';
abhayamTeleconsultWhatsApp($db, $appointment, $cancelled, $record);
verify(count($sent)===6 && $sent[5][1]['event']==='teleconsult_cancelled'
    && $sent[5][1]['values']['reason']==='Patient unavailable', 'Cancellation includes actual cancellation reason');
echo "All WhatsApp recipient tests passed. No messages sent.\n";
