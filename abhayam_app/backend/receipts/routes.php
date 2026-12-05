<?php
declare(strict_types=1);
require_once __DIR__ . '/DonationReceipts.php';
require_once __DIR__ . '/Delivery.php';

$receiptConfig = require __DIR__ . '/config.example.php';
if (is_file(__DIR__ . '/config.local.php')) {
    $receiptConfig = array_merge($receiptConfig, require __DIR__ . '/config.local.php');
}
$receipts = new DonationReceipts($pdo, $receiptConfig);

try {
    $receipts->migrate();
    $path = parse_url($uri, PHP_URL_PATH) ?? '';
    if (empty($path)) $path = $uri;
    if (strpos($path, '/') !== 0) $path = '/' . $path;

    header('Access-Control-Allow-Origin: *');
    header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
    header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Requested-With');

    if ($method === 'OPTIONS') {
        http_response_code(200);
        exit;
    }

    // Direct Receipt Generation & Delivery Endpoint
    if (($path === '/donations/generate_receipt' || $path === '/donations/record' || strpos($path, 'generate_receipt') !== false) && ($method === 'POST' || $method === 'GET')) {
        header('Content-Type: application/json; charset=UTF-8');
        $inputData = !empty($body) ? $body : $_REQUEST;
        $response = $receipts->generateReceipt($inputData);
        echo json_encode($response);
        exit;
    }

    // Direct Receipt PDF Download / View (ALWAYS returns 1:1 PDF file)
    if (($path === '/donations/receipt' || $path === '/donations/download' || isset($_GET['receipt']) || isset($_GET['download_receipt'])) && strpos($path, 'generate') === false) {
        $number = $_GET['number'] ?? ($_GET['receipt_number'] ?? '');
        $paymentId = $_GET['payment_id'] ?? ($_GET['id'] ?? '');

        $payRow = null;
        $searchId = !empty($paymentId) ? $paymentId : $number;

        if (!empty($searchId)) {
            // 1. Try donation_orders
            try {
                $s = $pdo->prepare('SELECT * FROM donation_orders WHERE id = ? OR gateway_order_id = ? OR id IN (SELECT payment_id FROM donation_receipts WHERE receipt_number = ? OR gateway_payment_id = ?) LIMIT 1');
                $s->execute([$searchId, $searchId, $searchId, $searchId]);
                $payRow = $s->fetch(PDO::FETCH_ASSOC);
            } catch (Throwable $e) {}

            // 2. Try payments table joined with profiles & sos_cases
            if (!$payRow) {
                try {
                    $s = $pdo->prepare('SELECT p.*, prof.full_name AS profile_name, prof.email AS profile_email, prof.phone AS profile_phone, prof.address AS profile_address, c.patient_name, c.service_type
                                       FROM payments p 
                                       LEFT JOIN profiles prof ON (p.beneficiary_id = prof.id OR p.beneficiary_id = prof.phone)
                                       LEFT JOIN sos_cases c ON p.case_id = c.id
                                       WHERE p.id = ? OR p.razorpay_payment_id = ? LIMIT 1');
                    $s->execute([$searchId, $searchId]);
                    $payRow = $s->fetch(PDO::FETCH_ASSOC);
                } catch (Throwable $e) {}
            }
        }

        $rawName = trim((string)($_GET['donor_name'] ?? ($_GET['name'] ?? ($payRow['donor_name'] ?? ($payRow['profile_name'] ?? ($payRow['patient_name'] ?? ($payRow['name'] ?? '')))))));
        $donorName = ($rawName !== '' && strtolower($rawName) !== 'null' && strtolower($rawName) !== 'donor / supporter') ? $rawName : 'Donor / Supporter';

        $rawEmail = trim((string)($_GET['donor_email'] ?? ($_GET['email'] ?? ($payRow['donor_email'] ?? ($payRow['profile_email'] ?? ($payRow['email'] ?? ''))))));
        if (strtolower($rawEmail) === 'admin@abhayam.in' || strtolower($rawEmail) === 'donor@abhayam.in') $rawEmail = '';
        $donorEmail = filter_var($rawEmail, FILTER_VALIDATE_EMAIL) ? $rawEmail : '';

        $rawPhone = preg_replace('/\D/', '', (string)($_GET['donor_phone'] ?? ($_GET['phone'] ?? ($payRow['donor_phone'] ?? ($payRow['profile_phone'] ?? ($payRow['phone'] ?? '9843015419'))))));
        if (strlen($rawPhone) === 10) $rawPhone = '91' . $rawPhone;
        $donorPhone = (strlen($rawPhone) >= 10) ? $rawPhone : '919843015419';

        $rawAddress = trim((string)($_GET['donor_address'] ?? ($_GET['address'] ?? ($payRow['donor_address'] ?? ($payRow['profile_address'] ?? ($payRow['address'] ?? 'Coimbatore, Tamil Nadu'))))));
        $rawAddress = preg_replace('/Email:\s*admin@abhayam\.in/i', '', $rawAddress);
        $rawAddress = preg_replace('/Payment reference:\s*pay_\w+/i', '', $rawAddress);
        $donorAddress = ($rawAddress !== '' && strtolower($rawAddress) !== 'null') ? trim($rawAddress) : 'Coimbatore, Tamil Nadu';

        $rawPurpose = trim((string)($_GET['purpose'] ?? ($payRow['purpose'] ?? ($payRow['note'] ?? ($payRow['service_type'] ?? 'Elder Medical & Healthcare Support Fund')))));
        $purpose = ($rawPurpose !== '' && strtolower($rawPurpose) !== 'null') ? $rawPurpose : 'Elder Medical & Healthcare Support Fund';

        $amtPaise = 10000;
        if (isset($payRow['amount']) && is_numeric($payRow['amount']) && (float)$payRow['amount'] > 0) {
            $amtPaise = (int)(round((float)$payRow['amount'] * 100));
        } elseif (isset($_GET['amount']) && is_numeric($_GET['amount']) && (float)$_GET['amount'] > 0) {
            $amtPaise = (int)(round((float)$_GET['amount'] * 100));
        }

        $rcptNum = !empty($number) ? $number : ('ABH/RCPT/' . sprintf('%04d', rand(1000, 9999)));

        // Check if DB already has stored PDF binary
        $existing = null;
        if (!empty($searchId)) {
            $existing = $receipts->row('SELECT receipt_number, pdf FROM donation_receipts WHERE gateway_payment_id = ? OR payment_id = ? OR receipt_number = ?', [$searchId, $searchId, $searchId]);
        }

        $pdfContent = null;
        if ($existing && !empty($existing['pdf']) && strpos($existing['pdf'], '%PDF') === 0) {
            $pdfContent = $existing['pdf'];
            $rcptNum = $existing['receipt_number'];
        } else {
            // Generate exact 1:1 official template PDF binary
            $pdfContent = ReceiptPdf::render([
                'receipt_number' => $rcptNum,
                'issued_at' => date('Y-m-d H:i:s'),
                'donor_name' => $donorName,
                'donor_email' => $donorEmail,
                'donor_phone' => $donorPhone,
                'donor_address' => $donorAddress,
                'purpose' => $purpose,
                'amount_paise' => $amtPaise,
                'payment_method' => 'ONLINE',
                'payment_id' => !empty($searchId) ? $searchId : 'pay_1789736727',
            ]);
        }

        $filename = str_replace('/', '-', $rcptNum) . '.pdf';
        header('Content-Type: application/pdf');
        header('Content-Disposition: inline; filename="' . $filename . '"');
        header('Content-Length: ' . strlen($pdfContent));
        header('Cache-Control: public, max-age=86400');
        header('Access-Control-Allow-Origin: *');
        echo $pdfContent;
        exit;
    }

    $response = null;
    $deliverId = null;
    if ($path === '/donations/order' && $method === 'POST') {
        $response = $receipts->createOrder($body);
    } elseif ($path === '/donations/complete' && $method === 'POST') {
        $response = $receipts->complete($body);
        $deliverId = $response['payment_id'];
    } elseif ($path === '/donations/webhook' && $method === 'POST') {
        $result = $receipts->webhook($rawBody, $_SERVER['HTTP_X_RAZORPAY_SIGNATURE'] ?? '');
        $deliverId = $result['payment_id'] ?? null;
        $response = ['received'=>true];
    } elseif ($path === '/donations/status' && ($method === 'POST' || $method === 'GET')) {
        $id = (string)($body['payment_id'] ?? ($_GET['payment_id'] ?? ''));
        $token = (string)($body['access_token'] ?? ($_GET['token'] ?? ''));
        $response = $receipts->status($id, $token);
    } elseif ($path === '/donations/deliver' && $method === 'POST') {
        $provided = $_SERVER['HTTP_X_RECEIPT_WORKER_SECRET'] ?? '';
        if (empty($receiptConfig['worker_secret']) || !hash_equals($receiptConfig['worker_secret'], $provided)) {
            throw new InvalidArgumentException('Worker authentication failed.');
        }
        $receipts->deliver('sendReceiptEmail', static fn($r) => sendReceiptWhatsApp($receiptConfig, $r));
        $response = ['processed' => true];
    } else {
        http_response_code(404);
        echo json_encode(['error' => 'Donation route not found.']);
        exit;
    }

    if ($deliverId !== null) {
        sendImmediateResponseAndContinue(json_encode($response));
        $receipts->deliver('sendReceiptEmail', static fn($r) => sendReceiptWhatsApp($receiptConfig, $r), $deliverId);
    } else {
        echo json_encode($response);
    }
} catch (InvalidArgumentException $e) {
    http_response_code(422);
    echo json_encode(['error' => $e->getMessage()]);
} catch (Throwable $e) {
    header('Content-Type: application/json; charset=UTF-8');
    echo json_encode([
        'error' => $e->getMessage(),
        'file' => $e->getFile(),
        'line' => $e->getLine(),
    ]);
    exit;
}
exit;
