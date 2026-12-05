<?php
require_once __DIR__ . '/bootstrap.php';
function check($condition, $label) { if (!$condition) throw new RuntimeException($label); echo "PASS: $label\n"; }
$key = openssl_pkey_new(['private_key_bits' => 2048, 'private_key_type' => OPENSSL_KEYTYPE_RSA]);
openssl_pkey_export($key, $privateKey);
$credentials = ['project_id' => 'test-project', 'client_email' => 'test@test-project.iam.gserviceaccount.com', 'private_key' => $privateKey];
$oauthCalls = 0;
$sends = [];
$response = ['status' => 200, 'body' => ['name' => 'projects/test-project/messages/one']];
$transport = function ($url, $headers, $body) use (&$oauthCalls, &$sends, &$response, $key) {
    if ($url === 'https://oauth2.googleapis.com/token') {
        $oauthCalls++;
        parse_str($body, $form);
        $jwt = explode('.', $form['assertion']);
        $decode = function($value) { return base64_decode(strtr($value, '-_', '+/')); };
        $claims = json_decode($decode($jwt[1]), true);
        check($claims['scope'] === 'https://www.googleapis.com/auth/firebase.messaging', 'OAuth scope');
        check(openssl_verify($jwt[0] . '.' . $jwt[1], $decode($jwt[2]), openssl_pkey_get_details($key)['key'], OPENSSL_ALGO_SHA256) === 1, 'JWT RS256 signature');
        return ['status' => 200, 'body' => ['access_token' => 'mock-oauth', 'expires_in' => 3600]];
    }
    check($url === 'https://fcm.googleapis.com/v1/projects/test-project/messages:send', 'HTTP v1 endpoint');
    check(in_array('Authorization: Bearer mock-oauth', $headers), 'OAuth bearer header');
    $sends[] = json_decode($body, true);
    return $response;
};
$sender = new FcmSender($credentials, $transport);
$r = $sender->send('mock-device', 'Title', 'Body', ['case_id' => 7]);
check($r['status'] === 'accepted' && $r['success'], 'Accepted is distinct from delivered');
check($sends[0]['message']['data']['case_id'] === '7', 'FCM data values are strings');
check($sends[0]['message']['android']['notification']['channel_id'] === 'abhayam_updates', 'Android channel matches app');
$response = ['status' => 404, 'body' => ['error' => ['status' => 'NOT_FOUND', 'details' => [[
    '@type' => 'type.googleapis.com/google.firebase.fcm.v1.FcmError', 'errorCode' => 'UNREGISTERED']]]]];
$r = $sender->send('expired-device', 'Title', 'Body');
check(!$r['success'] && $r['unregistered'], 'Expired device is eligible for removal');
check($oauthCalls === 1, 'Reuse valid OAuth token');
$response = ['status' => 200, 'body' => ['error' => ['status' => 'INVALID_ARGUMENT']]];
check(!$sender->send('mock-device', 'Title', 'Body')['success'], 'HTTP 200 with provider error is not success');
try { (new FcmSender([], $transport))->send('x', 'x', 'x'); check(false, 'Missing credentials rejected'); }
catch (RuntimeException $e) { check($e->getMessage() === 'Firebase service account is not configured', 'Missing credentials fail clearly'); }
check(in_array('9876543210', pushPhoneVariants('+91 9876543210')), 'International phone matches local profile');
check(pushPhoneVariants('user_9876543210') === ['user_9876543210'], 'User ids are not normalized as phone numbers');
check(pushSessionUser(null, 'Bearer token_legacy') === null, 'Unverifiable legacy sessions rejected');
check(pushSessionUser(null, '') === null, 'Unauthenticated token registration rejected');
// Exercise lookup/session expiry with a real in-memory SQL database.
class PushTestDatabase extends PDO {
    public function __construct() { parent::__construct('sqlite::memory:'); $this->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION); }
    public function exec(string $sql): int|false {
        $sql = str_replace([' ENGINE=InnoDB', ', INDEX(user_id)'], '', $sql);
        $sql = preg_replace('/ CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci| DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci|,\s*INDEX\(user_id\)/', '', $sql);
        return parent::exec($sql);
    }
}
$db = new PushTestDatabase();
$db->exec('CREATE TABLE profiles (id VARCHAR(191), phone VARCHAR(30))');
$db->prepare('INSERT INTO profiles VALUES (?, ?)')->execute(['person-1', '9876543210']);
$auth = issuePushSession($db, 'person-1');
check(strlen($auth) === 64 && pushSessionUser($db, 'Bearer ' . $auth) === 'person-1', 'Issued session authenticates its owner');
check($db->query('SELECT token_hash FROM push_sessions')->fetchColumn() === hash('sha256', $auth), 'Database stores session hash only');
check(pushSessionUser($db, 'Bearer ' . str_repeat('0', 64)) === null, 'Unknown bearer rejected');
$db->prepare('INSERT INTO push_devices VALUES (?, ?, ?, ?, ?)')->execute([
    hash('sha256', 'fake-device'), 'fake-device', 'person-1', hash('sha256', $auth), gmdate('Y-m-d H:i:s')]);
putenv('FIREBASE_SERVICE_ACCOUNT_FILE');
putenv('GOOGLE_APPLICATION_CREDENTIALS');
check(sendAbhayamFCMNotification($db, '+919876543210', 'Test', 'Test')['status'] === 'not_configured', 'Country-code target resolves registered device');
check(sendAbhayamFCMNotification($db, 'person-2', 'Test', 'Test')['status'] === 'not_registered', 'Different user cannot receive another user device alert');
$db->exec("UPDATE push_sessions SET expires_at = '2000-01-01 00:00:00'");
check(pushSessionUser($db, 'Bearer ' . $auth) === null, 'Expired session rejected');
check(sendAbhayamFCMNotification($db, 'person-1', 'Test', 'Test')['status'] === 'not_registered', 'Expired session device excluded from delivery');
$db->exec('CREATE TABLE sos_cases (id TEXT PRIMARY KEY, case_number TEXT, status TEXT, assigned_volunteer_id TEXT)');
$db->exec("INSERT INTO sos_cases VALUES ('case-one', 'REQ-TEST-1', 'volunteer_assigned', 'staff-one')");
$created = pushEventIdentity($db, ['event' => 'request_created', 'case_id' => 'REQ-TEST-1'], 'Registered', 'Beneficiary copy');
$createdAlias = pushEventIdentity($db, ['type' => 'new_request', 'case_id' => 'case-one'], 'New case', 'Coordinator copy');
check($created === $createdAlias, 'Case number and row ID share one creation event despite different titles');
$assigned = pushEventIdentity($db, ['event' => 'staff_assigned', 'case_id' => 'REQ-TEST-1'], 'Staff assigned', 'One');
$assignedAlias = pushEventIdentity($db, ['type' => 'case_updated', 'case_id' => 'case-one'], 'Assignment update', 'Two');
check($assigned === $assignedAlias, 'Assignment timeline and server callback identify the same event');
check($created !== $assigned, 'Creation and assignment remain distinct notifications');
check(pushClaimDelivery($db, 'device-one', $assigned, 1000), 'First delivery is claimed');
check(!pushClaimDelivery($db, 'device-one', $assignedAlias, 1001), 'Repeated callback on same device is suppressed');
check(pushClaimDelivery($db, 'device-two', $assigned, 1001), 'Second registered device still receives the event');
check(pushClaimDelivery($db, 'device-one', $created, 1001), 'Different lifecycle event is not suppressed');
$db->exec("UPDATE sos_cases SET assigned_volunteer_id = 'staff-two' WHERE id = 'case-one'");
$reassigned = pushEventIdentity($db, ['event' => 'staff_assigned', 'case_id' => 'case-one'], 'Assigned', 'New staff');
check($reassigned !== $assigned && pushClaimDelivery($db, 'device-one', $reassigned, 1002), 'Reassignment to another executive is delivered immediately');
$db->exec("UPDATE sos_cases SET status = 'arrived' WHERE id = 'case-one'");
$progress = pushEventIdentity($db, ['type' => 'case_updated', 'case_id' => 'case-one'], 'Update', 'Arrived');
check($progress !== $assigned && pushClaimDelivery($db, 'device-one', $progress, 1003), 'Subsequent progress status is delivered');
check(pushClaimDelivery($db, 'device-one', $assigned, 1120), 'Burst suppression expires for a later legitimate repeated event');
check(pushEventIdentity($db, [], 'Message', 'One') !== pushEventIdentity($db, [], 'Message', 'Two'), 'Unrelated message contents are never conflated');
check(pushEventIdentity($db, ['event' => 'teleconsult_scheduled', 'appointment_id' => 'TC-1'], 'Scheduled', 'Doctor') !==
    pushEventIdentity($db, ['event' => 'teleconsult_scheduled', 'appointment_id' => 'TC-2'], 'Scheduled', 'Doctor'),
    'Different appointments with identical text both send');
// Verify integration guardrails without executing the live API or sending messages.
check(!pushCaseStatusChanged(['status' => 'closed'], ['status' => 'closed', 'notes' => 'Edit notes']), 'Editing a completed request does not replay completion alerts');
check(!pushCaseStatusChanged(['status' => 'CANCELLED'], ['status' => ' cancelled ']), 'Saving the same cancellation does not notify again');
check(!pushCaseStatusChanged(['status' => 'arrived'], ['status' => 'arrived']), 'Repeated timeline status does not notify');
check(pushCaseStatusChanged(['status' => 'triggered'], ['status' => 'volunteer_assigned']), 'Real assignment transition notifies');
check(pushCaseStatusChanged(['status' => 'arrived'], ['status' => 'closed']), 'Real completion transition notifies');
check(!pushCaseStatusChanged([], ['status' => 'closed']), 'Unknown case does not create a status alert');
$notification = resolveNotificationTitleAndBody(['event' => 'request_created', 'values' => ['case_number' => 'REQ-TEST']], 'Doctor consultation, cancel previous appointment');
check(strpos($notification['title'], 'New Request Registered') !== false, 'Entered medical words cannot change a request-created alert into another event');
$notification = resolveNotificationTitleAndBody(['event' => 'teleconsult_rescheduled'], 'Request completed, staff assigned');
check($notification['title'] === 'Teleconsultation Rescheduled', 'Reschedule uses its explicit event rather than message keywords');
$notification = resolveNotificationTitleAndBody([], 'doctor assigned emergency completed');
check($notification['title'] === 'ABHAYAM Notification', 'Unclassified text cannot invent a teleconsultation or completion event');
$api = file_get_contents(dirname(__DIR__) . '/api_v2.php');
check(strpos($api, 'https://fcm.googleapis.com/fcm/send') === false, 'Legacy FCM sender removed');
$start = strpos($api, 'function sendAbhayamWhatsApp(');
$end = strpos($api, 'function sendAbhayamWhatsAppOnly(', $start);
$wrapper = substr($api, $start, $end - $start);
check(strpos($wrapper, 'sendAbhayamFCMNotification(') < strpos($wrapper, 'sendAbhayamWhatsAppOnly('), 'Push dispatch precedes WhatsApp transport');
echo "All push checks passed. No network requests made.\n";
