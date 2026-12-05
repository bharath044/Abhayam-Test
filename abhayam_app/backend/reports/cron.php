<?php
// ABHAYAM Automated Reporting Cron Worker
// Supports CLI: php reports/cron.php [daily|weekly|all]
// Supports Web / cURL: curl -s "https://test.abhayam.in/reports/cron.php?force=daily"

@ini_set('display_errors', 0);
@error_reporting(0);
date_default_timezone_set('Asia/Kolkata');
ignore_user_abort(true);
set_time_limit(300);

require_once __DIR__ . '/ReportService.php';
require_once __DIR__ . '/ReportScheduler.php';
require_once __DIR__ . '/../mail.php';

$dsn = getenv('ABHAYAM_REPORT_DB_DSN');
$user = getenv('ABHAYAM_REPORT_DB_USER');
$password = getenv('ABHAYAM_REPORT_DB_PASSWORD');

if (!$dsn || !$user || !$password) {
    $isTest = (isset($_SERVER['HTTP_HOST']) && strpos($_SERVER['HTTP_HOST'], 'test.abhayam.in') !== false)
           || (isset($_SERVER['SERVER_NAME']) && strpos($_SERVER['SERVER_NAME'], 'test.abhayam.in') !== false)
           || (isset($_SERVER['DOCUMENT_ROOT']) && strpos($_SERVER['DOCUMENT_ROOT'], 'test.abhayam.in') !== false)
           || (PHP_SAPI === 'cli');

    if ($isTest) {
        $db_name = "u846163676_Abhayam11";
        $db_user = "u846163676_abhayam_123";
        $db_pass = "Bharath@7777";
    } else {
        $db_name = "u846163676_Abhayam";
        $db_user = "u846163676_App";
        $db_pass = "Abhayam@777";
    }
    $dsn = "mysql:host=localhost;dbname=$db_name;charset=utf8mb4";
    $user = $db_user;
    $password = $db_pass;
}

try {
    $pdo = new PDO($dsn, $user, $password, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    $pdo->exec("SET time_zone = '+00:00'");

    $forceKind = (string)($_GET['force'] ?? $_GET['kind'] ?? ($argv[1] ?? ''));
    $force = !empty($forceKind);
    $now = new DateTimeImmutable('now', ReportService::ist());
    $settings = $pdo->query('SELECT * FROM report_settings WHERE id=1')->fetch(PDO::FETCH_ASSOC);

    $res = ReportScheduler::run($pdo, $now, 'sendAbhayamMail', $force ? $forceKind : null);

    header('Content-Type: application/json');
    echo json_encode([
        'success' => true,
        'time_ist' => $now->format('Y-m-d H:i:s'),
        'scheduled_due' => ReportScheduler::due($now, $settings ?: []),
        'result' => $res,
    ], JSON_PRETTY_PRINT) . "\n";
} catch (Throwable $e) {
    if (PHP_SAPI === 'cli') {
        fwrite(STDERR, "Reporting cron: " . $e->getMessage() . "\n");
        exit(1);
    } else {
        header('Content-Type: application/json');
        http_response_code(500);
        echo json_encode(['success' => false, 'error' => $e->getMessage()]);
        exit();
    }
}
