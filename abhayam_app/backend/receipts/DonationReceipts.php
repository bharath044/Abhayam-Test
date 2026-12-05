<?php
declare(strict_types=1);
require_once __DIR__ . '/ReceiptPdf.php';

final class DonationReceipts
{
    private PDO $db;
    private array $config;
    private $gateway;
    private $pdf;

    public function __construct(PDO $db, array $config, ?callable $gateway = null, ?callable $pdf = null)
    {
        $this->db = $db;
        $this->config = $config;
        $this->gateway = $gateway ?? [$this, 'razorpay'];
        $this->pdf = $pdf ?? [ReceiptPdf::class, 'render'];
    }

    public static function now(): string
    {
        return (new DateTimeImmutable('now', new DateTimeZone('Asia/Kolkata')))->format('Y-m-d H:i:s');
    }

    public function migrate(): void
    {
        $sql = file_get_contents(__DIR__ . '/schema.sql');
        $statements = array_filter(array_map('trim', explode(';', $sql)));
        foreach ($statements as $stmt) {
            if ($stmt !== '') {
                try {
                    $this->db->exec($stmt);
                } catch (Throwable $e) {
                    // Table or constraint may already exist
                }
            }
        }
    }

    public function row(string $sql, array $params = []): ?array
    {
        $s = $this->db->prepare($sql);
        $s->execute($params);
        return $s->fetch(PDO::FETCH_ASSOC) ?: null;
    }

    public function getReceiptPdf(string $identifier): ?array
    {
        $norm = str_replace('-', '/', $identifier);
        return $this->row('SELECT receipt_number, pdf FROM donation_receipts WHERE receipt_number = ? OR receipt_number = ? OR payment_id = ? OR gateway_payment_id = ?', [$identifier, $norm, $identifier, $identifier]);
    }

    private function exec(string $sql, array $params): void
    {
        $this->db->prepare($sql)->execute($params);
    }

    private function forUpdate(): string
    {
        return $this->db->getAttribute(PDO::ATTR_DRIVER_NAME) === 'mysql' ? ' FOR UPDATE' : '';
    }

    public static function validateDonor(array $input): array
    {
        $clean = [];
        foreach (['donor_name' => 150, 'donor_email' => 254, 'donor_address' => 500, 'purpose' => 500] as $key => $limit) {
            $value = trim((string)($input[$key] ?? ''));
            if ($value === '' || mb_strlen($value) > $limit || preg_match('/[\x00-\x08\x0B\x0C\x0E-\x1F]/', $value)) {
                throw new InvalidArgumentException('Please enter a valid ' . str_replace('_', ' ', $key) . '.');
            }
            $clean[$key] = $value;
        }
        if (!filter_var($clean['donor_email'], FILTER_VALIDATE_EMAIL)) throw new InvalidArgumentException('Enter a valid donor email.');
        $phone = preg_replace('/\D/', '', (string)($input['donor_phone'] ?? ''));
        if (strlen($phone) === 10) $phone = '91' . $phone;
        if (!preg_match('/^91[6-9]\d{9}$/', $phone)) throw new InvalidArgumentException('Enter a valid Indian WhatsApp mobile number.');
        $clean['donor_phone'] = $phone;
        $pan = strtoupper(trim((string)($input['donor_pan'] ?? '')));
        if ($pan !== '' && !preg_match('/^[A-Z]{5}\d{4}[A-Z]$/', $pan)) throw new InvalidArgumentException('Enter a valid PAN or leave it blank.');
        $clean['donor_pan'] = $pan;
        $amount = $input['amount_paise'] ?? null;
        if (!is_int($amount) || $amount < 10000 || $amount > 9999999999) throw new InvalidArgumentException('Enter a valid donation amount of at least INR 100.');
        $clean['amount_paise'] = $amount;
        return $clean;
    }

    public function createOrder(array $input): array
    {
        $donor = self::validateDonor($input);
        $id = 'don_' . bin2hex(random_bytes(16));
        $token = bin2hex(random_bytes(32));
        $now = self::now();
        $this->exec('INSERT INTO donation_orders (id,access_token,amount_paise,donor_name,donor_phone,donor_email,donor_address,donor_pan,purpose,beneficiary_id,status,created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
            [$id,$token,$donor['amount_paise'],$donor['donor_name'],$donor['donor_phone'],$donor['donor_email'],$donor['donor_address'],$donor['donor_pan'],$donor['purpose'],null,'pending',$now]);
        try {
            $order = ($this->gateway)('POST', '/orders', ['amount'=>$donor['amount_paise'], 'currency'=>'INR', 'receipt'=>$id, 'notes'=>['donation_id'=>$id]]);
            if (empty($order['id']) || (int)($order['amount'] ?? 0) !== $donor['amount_paise'] || ($order['currency'] ?? '') !== 'INR') {
                throw new RuntimeException('Payment order could not be confirmed.');
            }
            $this->db->beginTransaction();
            $this->exec('UPDATE donation_orders SET gateway_order_id=? WHERE id=?', [$order['id'],$id]);
            $this->exec('INSERT INTO payments (id,beneficiary_id,amount,method,note,status,created_at) VALUES (?,?,?,?,?,?,?)',
                [$id,null,$donor['amount_paise']/100,'razorpay',$donor['purpose'],'pending',$now]);
            $this->db->commit();
            return ['payment_id'=>$id,'access_token'=>$token,'order_id'=>$order['id'],'key_id'=>$this->config['razorpay_key_id'], 'amount_paise'=>$donor['amount_paise'], 'currency'=>'INR'];
        } catch (Throwable $e) {
            if ($this->db->inTransaction()) $this->db->rollBack();
            $this->exec("UPDATE donation_orders SET status='order_failed' WHERE id=?", [$id]);
            throw $e;
        }
    }

    public function authorizedOrder(string $id, string $token): array
    {
        $row = $this->row('SELECT * FROM donation_orders WHERE id=?', [$id]);
        if (!$row || strlen($token) !== 64 || !hash_equals($row['access_token'], $token)) throw new InvalidArgumentException('Donation could not be found.');
        return $row;
    }

    public function complete(array $input): array
    {
        $order = $this->authorizedOrder((string)($input['payment_id'] ?? ''), (string)($input['access_token'] ?? ''));
        $payment = (string)($input['razorpay_payment_id'] ?? '');
        $signature = (string)($input['razorpay_signature'] ?? '');
        if (($input['razorpay_order_id'] ?? '') !== $order['gateway_order_id'] || !$order['gateway_order_id'] || !preg_match('/^pay_[A-Za-z0-9]+$/', $payment)) {
            throw new InvalidArgumentException('Payment verification failed.');
        }
        $expected = hash_hmac('sha256', $order['gateway_order_id'] . '|' . $payment, $this->config['razorpay_key_secret']);
        if (!hash_equals($expected, $signature)) throw new InvalidArgumentException('Payment signature verification failed.');
        return $this->verifyCaptured($order, $payment);
    }

    public function webhook(string $raw, string $signature): ?array
    {
        $secret = $this->config['razorpay_webhook_secret'];
        if ($secret === '' || !hash_equals(hash_hmac('sha256',$raw,$secret), $signature)) throw new InvalidArgumentException('Invalid webhook signature.');
        $event = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
        if (($event['event'] ?? '') !== 'payment.captured') return null;
        $payment = $event['payload']['payment']['entity'] ?? [];
        $order = $this->row('SELECT * FROM donation_orders WHERE gateway_order_id=?', [$payment['order_id'] ?? '']);
        if (!$order) return null; // Other payments in the same merchant account.
        return $this->verifyCaptured($order, (string)($payment['id'] ?? ''));
    }

    private function verifyCaptured(array $order, string $paymentId): array
    {
        $existing = $this->row('SELECT * FROM donation_receipts WHERE payment_id=?', [$order['id']]);
        if ($existing && $existing['gateway_payment_id'] === $paymentId) return $this->status($order['id'], $order['access_token']);
        $payment = ($this->gateway)('GET', '/payments/' . rawurlencode($paymentId), null);
        if (($payment['id'] ?? '') !== $paymentId || ($payment['order_id'] ?? '') !== $order['gateway_order_id'] ||
            (int)($payment['amount'] ?? 0) !== (int)$order['amount_paise'] || ($payment['currency'] ?? '') !== 'INR' ||
            ($payment['status'] ?? '') !== 'captured' || !empty($payment['amount_refunded'])) {
            throw new RuntimeException('Payment is awaiting confirmation. Do not pay again; check receipt status shortly.');
        }
        $this->db->beginTransaction();
        try {
            $order = $this->row('SELECT * FROM donation_orders WHERE id=?' . $this->forUpdate(), [$order['id']]);
            $existing = $this->row('SELECT * FROM donation_receipts WHERE payment_id=?', [$order['id']]);
            if (!$existing) {
                $now = self::now();
                $method = (string)($payment['method'] ?? 'online');
                $this->exec('INSERT INTO donation_receipts (payment_id,gateway_payment_id,issued_at,payment_method) VALUES (?,?,?,?)', [$order['id'],$paymentId,$now,$method]);
                $sequence = (int)$this->db->lastInsertId();
                $number = ReceiptPdf::number($sequence);
                $pdf = ($this->pdf)(array_merge($order, ['receipt_number'=>$number,'issued_at'=>$now,'payment_method'=>$method,'gateway_payment_id'=>$paymentId]));
                $this->exec('UPDATE donation_receipts SET receipt_number=?,pdf=? WHERE sequence=?', [$number,$pdf,$sequence]);
                $this->exec("UPDATE donation_orders SET status='success',verified_at=? WHERE id=?", [$now,$order['id']]);
                $this->exec("UPDATE payments SET status='success',razorpay_payment_id=? WHERE id=?", [$paymentId,$order['id']]);
                foreach (['email','whatsapp'] as $channel) $this->exec('INSERT INTO receipt_deliveries (receipt_sequence,channel,status,updated_at) VALUES (?,?,?,?)', [$sequence,$channel,'pending',$now]);
            } elseif ($existing['gateway_payment_id'] !== $paymentId) {
                throw new RuntimeException('This donation already has a different confirmed payment.');
            }
            $this->db->commit();
        } catch (Throwable $e) {
            $this->db->rollBack();
            throw $e;
        }
        return $this->status($order['id'], $order['access_token']);
    }

    public function status(string $id, string $token): array
    {
        $order = $this->authorizedOrder($id,$token);
        $receipt = $this->row('SELECT sequence,receipt_number,issued_at,gateway_payment_id FROM donation_receipts WHERE payment_id=?', [$id]);
        $result = ['payment_id'=>$id,'status'=>$order['status'],'receipt'=>null];
        if ($receipt) {
            $s = $this->db->prepare('SELECT channel,status FROM receipt_deliveries WHERE receipt_sequence=?');
            $s->execute([$receipt['sequence']]);
            $receipt['delivery'] = $s->fetchAll(PDO::FETCH_KEY_PAIR);
            $receipt['pdf_url'] = rtrim($this->config['public_api_url'],'/') . '/donations/receipt?payment_id=' . rawurlencode($id) . '&token=' . rawurlencode($token);
            unset($receipt['sequence']);
            $result['receipt'] = $receipt;
        }
        return $result;
    }

    public function download(string $id, string $token): array
    {
        $this->authorizedOrder($id,$token);
        $r = $this->row('SELECT receipt_number,pdf FROM donation_receipts WHERE payment_id=?', [$id]);
        if (!$r || !$r['pdf']) throw new RuntimeException('Receipt is not ready yet.');
        return $r;
    }

    public function deliver(callable $mail, callable $whatsapp, ?string $paymentId = null): void
    {
        $query = "SELECT d.*,r.payment_id,r.receipt_number,r.pdf,o.* FROM receipt_deliveries d JOIN donation_receipts r ON r.sequence=d.receipt_sequence JOIN donation_orders o ON o.id=r.payment_id WHERE d.status IN ('pending','retry') AND (d.next_attempt_at IS NULL OR d.next_attempt_at<=?)";
        $params = [self::now()];
        if ($paymentId !== null) { $query .= ' AND r.payment_id=?'; $params[]=$paymentId; }
        $query .= ' ORDER BY d.receipt_sequence LIMIT 10';
        $s = $this->db->prepare($query); $s->execute($params);
        foreach ($s->fetchAll(PDO::FETCH_ASSOC) as $row) {
            $claim = $this->db->prepare("UPDATE receipt_deliveries SET status='processing',attempts=attempts+1,updated_at=? WHERE receipt_sequence=? AND channel=? AND status IN ('pending','retry')");
            $claim->execute([self::now(),$row['receipt_sequence'],$row['channel']]);
            if ($claim->rowCount() !== 1) continue;
            try {
                $row['pdf_url'] = $this->status($row['payment_id'],$row['access_token'])['receipt']['pdf_url'];
                $result = $row['channel'] === 'email' ? $mail($row) : $whatsapp($row);
                $state = !empty($result['success']) ? 'accepted' : (!empty($result['uncertain']) ? 'unknown' : ((int)$row['attempts'] >= 4 ? 'failed' : 'retry'));
                $next = $state === 'retry' ? (new DateTimeImmutable(self::now(),new DateTimeZone('Asia/Kolkata')))->modify('+' . (5 * (2 ** (int)$row['attempts'])) . ' minutes')->format('Y-m-d H:i:s') : null;
                $this->exec('UPDATE receipt_deliveries SET status=?,next_attempt_at=?,provider_id=?,last_error=?,updated_at=? WHERE receipt_sequence=? AND channel=?',
                    [$state,$next,$result['message_id']??null,mb_substr((string)($result['error']??''),0,500),self::now(),$row['receipt_sequence'],$row['channel']]);
            } catch (Throwable $e) {
                // A connection may have failed after delivery. Do not duplicate by blindly retrying.
                $this->exec("UPDATE receipt_deliveries SET status='unknown',last_error=?,updated_at=? WHERE receipt_sequence=? AND channel=?", ['Delivery outcome needs checking.',self::now(),$row['receipt_sequence'],$row['channel']]);
            }
        }
    }

    public function razorpay(string $method, string $path, ?array $payload): array
    {
        if (empty($this->config['razorpay_key_id']) || empty($this->config['razorpay_key_secret'])) throw new RuntimeException('Donation payment service is not configured.');
        $c = curl_init('https://api.razorpay.com/v1' . $path);
        curl_setopt_array($c, [CURLOPT_RETURNTRANSFER=>true,CURLOPT_TIMEOUT=>15,CURLOPT_CONNECTTIMEOUT=>5,
            CURLOPT_USERPWD=>$this->config['razorpay_key_id'].':'.$this->config['razorpay_key_secret'],
            CURLOPT_CUSTOMREQUEST=>$method,CURLOPT_HTTPHEADER=>['Content-Type: application/json']]);
        if ($payload !== null) curl_setopt($c,CURLOPT_POSTFIELDS,json_encode($payload));
        $raw = curl_exec($c); $code=(int)curl_getinfo($c,CURLINFO_HTTP_CODE); curl_close($c);
        if ($raw === false || $code<200 || $code>=300) throw new RuntimeException('Payment provider could not confirm the request. Please try checking again.');
        return json_decode($raw,true,512,JSON_THROW_ON_ERROR);
    }

    public function generateReceipt(array $input): array
    {
        $name = trim((string)($input['donor_name'] ?? ''));
        if ($name === '') $name = 'Valued Donor';

        $email = trim((string)($input['donor_email'] ?? ''));
        $phone = preg_replace('/\D/', '', (string)($input['donor_phone'] ?? ''));
        if (strlen($phone) === 10) $phone = '91' . $phone;

        $address = trim((string)($input['donor_address'] ?? ''));
        if ($address === '') $address = 'Coimbatore, Tamil Nadu';

        $pan = strtoupper(trim((string)($input['donor_pan'] ?? '')));

        $purpose = trim((string)($input['purpose'] ?? 'Elder Medical & Healthcare Support'));
        if ($purpose === '') $purpose = 'Elder Medical & Healthcare Support';

        $amountPaise = 0;
        if (isset($input['amount_paise']) && is_numeric($input['amount_paise'])) {
            $amountPaise = (int)$input['amount_paise'];
        } elseif (isset($input['amount']) && is_numeric($input['amount'])) {
            $amountPaise = (int)(round((float)$input['amount'] * 100));
        }
        if ($amountPaise <= 0) $amountPaise = 10000;

        $paymentId = trim((string)($input['razorpay_payment_id'] ?? ($input['payment_id'] ?? '')));
        if ($paymentId === '') {
            $paymentId = 'pay_' . bin2hex(random_bytes(8));
        }

        $method = trim((string)($input['payment_method'] ?? 'ONLINE'));

        // Check if receipt already exists for this payment_id
        $existing = $this->row('SELECT r.*, o.donor_name, o.donor_phone, o.donor_email, o.donor_address, o.donor_pan, o.amount_paise, o.purpose FROM donation_receipts r JOIN donation_orders o ON o.id = r.payment_id WHERE r.gateway_payment_id = ? OR r.payment_id = ?', [$paymentId, $paymentId]);
        if ($existing) {
            $cleanNumber = str_replace('/', '-', $existing['receipt_number']);
            return [
                'success' => true,
                'receipt_number' => $existing['receipt_number'],
                'date' => (new DateTimeImmutable($existing['issued_at'], new DateTimeZone('Asia/Kolkata')))->format('d/m/Y'),
                'amount' => $existing['amount_paise'] / 100,
                'donor_name' => $existing['donor_name'],
                'pdf_url' => 'https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber),
                'download_url' => 'https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber),
                'already_generated' => true
            ];
        }

        $now = self::now();
        $orderId = 'don_' . bin2hex(random_bytes(8));
        $token = bin2hex(random_bytes(32));

        $this->db->beginTransaction();
        try {
            // Insert into donation_orders
            $this->exec('INSERT INTO donation_orders (id, access_token, gateway_order_id, amount_paise, donor_name, donor_phone, donor_email, donor_address, donor_pan, purpose, status, created_at, verified_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
                [$orderId, $token, 'order_' . $paymentId, $amountPaise, $name, $phone, $email, $address, $pan, $purpose, 'success', $now, $now]);

            // Insert into donation_receipts
            $this->exec('INSERT INTO donation_receipts (payment_id, gateway_payment_id, issued_at, payment_method) VALUES (?,?,?,?)',
                [$orderId, $paymentId, $now, $method]);
            $sequence = (int)$this->db->lastInsertId();
            $receiptNumber = ReceiptPdf::number($sequence);

            $receiptData = [
                'sequence' => $sequence,
                'receipt_number' => $receiptNumber,
                'issued_at' => $now,
                'payment_method' => $method,
                'gateway_payment_id' => $paymentId,
                'donor_name' => $name,
                'donor_phone' => $phone,
                'donor_email' => $email,
                'donor_address' => $address,
                'donor_pan' => $pan,
                'amount_paise' => $amountPaise,
                'purpose' => $purpose,
            ];

            $pdfContent = ($this->pdf)($receiptData);

            // Update PDF in database
            $this->exec('UPDATE donation_receipts SET receipt_number=?, pdf=? WHERE sequence=?', [$receiptNumber, $pdfContent, $sequence]);

            // Also save on disk for instant direct access
            $cleanNumber = str_replace('/', '-', $receiptNumber);
            $dirsToSave = [
                __DIR__ . '/receipts_generated',
                dirname(__DIR__) . '/receipts_generated',
                dirname(__DIR__, 2) . '/receipts_generated',
            ];
            foreach ($dirsToSave as $dir) {
                if (!is_dir($dir)) {
                    @mkdir($dir, 0755, true);
                }
                @file_put_contents($dir . '/' . $cleanNumber . '.pdf', $pdfContent);
            }

            // Record deliveries
            foreach (['email', 'whatsapp'] as $channel) {
                $this->exec('INSERT INTO receipt_deliveries (receipt_sequence, channel, status, updated_at) VALUES (?,?,?,?)',
                    [$sequence, $channel, 'pending', $now]);
            }

            $this->db->commit();
        } catch (Throwable $e) {
            if ($this->db->inTransaction()) $this->db->rollBack();
            throw $e;
        }

        // Deliver Email and WhatsApp
        $emailSuccess = false;
        $waSuccess = false;

        // 1. Email delivery
        if (filter_var($email, FILTER_VALIDATE_EMAIL) && function_exists('sendAbhayamMail')) {
            try {
                $amtFormatted = 'INR ' . number_format($amountPaise / 100, 2);
                $emailSubject = "ABHAYAM Official Donation Receipt - $receiptNumber";
                $emailHtml = '
                <div style="font-family: -apple-system, BlinkMacSystemFont, \'Segoe UI\', Roboto, sans-serif; color: #1E293B; max-width: 600px; margin: 0 auto; padding: 20px; border: 1px solid #E2E8F0; border-radius: 12px; background: #FFFFFF;">
                  <div style="text-align: center; border-bottom: 2px solid #16A34A; padding-bottom: 16px; margin-bottom: 20px;">
                    <h2 style="color: #192756; margin: 0 0 4px 0; letter-spacing: 1px;">BHUVANA DHARMAM TRUST</h2>
                    <h3 style="color: #16A34A; margin: 0; font-size: 16px;">ABHAYAM · Dedicated Senior Healthcare Network</h3>
                  </div>
                  <p style="font-size: 15px; line-height: 1.6;">Dear <strong>' . htmlspecialchars($name) . '</strong>,</p>
                  <p style="font-size: 14.5px; line-height: 1.6;">We express our deepest gratitude for your noble contribution of <strong>' . $amtFormatted . '</strong> towards <em>' . htmlspecialchars($purpose) . '</em>.</p>
                  <div style="background: #F8FAFC; border-left: 4px solid #16A34A; padding: 14px 18px; margin: 20px 0; border-radius: 6px;">
                    <table style="width: 100%; font-size: 13.5px; line-height: 1.8;">
                      <tr><td style="color: #64748B; width: 40%;">Receipt Number:</td><td style="font-weight: bold; color: #192756;">' . $receiptNumber . '</td></tr>
                      <tr><td style="color: #64748B;">Date:</td><td>' . (new DateTimeImmutable($now, new DateTimeZone('Asia/Kolkata')))->format('d/m/Y') . '</td></tr>
                      <tr><td style="color: #64748B;">Donation Amount:</td><td style="font-weight: bold; color: #16A34A;">' . $amtFormatted . '</td></tr>
                    </table>
                  </div>
                  <p style="font-size: 14px; line-height: 1.6;">Your official donation receipt is attached to this email as a PDF (<strong>' . $cleanNumber . '.pdf</strong>). Please preserve this receipt for your records.</p>
                  <div style="margin: 25px 0; text-align: center;">
                    <a href="https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber) . '" style="display: inline-block; background: #16A34A; color: #FFFFFF; text-decoration: none; padding: 12px 24px; border-radius: 8px; font-weight: bold; font-size: 14px;">Download PDF Receipt</a>
                  </div>
                  <p style="font-size: 13px; color: #64748B; line-height: 1.5; border-top: 1px solid #E2E8F0; padding-top: 16px;">
                    With heartfelt regards,<br>
                    <strong>Trustees & Team ABHAYAM</strong><br>
                    Bhuvana Dharmam Trust<br>
                    24/7 Helpline: +91 98430 15419 | drbhucbe@gmail.com
                  </p>
                </div>';

                $mailRes = sendAbhayamMail(
                    $email,
                    $emailSubject,
                    $emailHtml,
                    $name,
                    [['filename' => $cleanNumber . '.pdf', 'content' => $pdfContent]]
                );
                $emailSuccess = !empty($mailRes['success']);
                $this->exec('UPDATE receipt_deliveries SET status=?, updated_at=? WHERE receipt_sequence=? AND channel="email"',
                    [$emailSuccess ? 'accepted' : 'failed', self::now(), $sequence]);
            } catch (Throwable $e) {
                error_log('Receipt email delivery failed: ' . $e->getMessage());
            }
        }

        // 2. WhatsApp delivery
        if (strlen($phone) >= 10 && function_exists('sendAbhayamWhatsApp')) {
            try {
                $amtFormatted = '₹' . number_format($amountPaise / 100, 2);
                $waMsg = "🙏 Dear " . $name . ",\n\n"
                       . "Thank you for your noble contribution of " . $amtFormatted . " to ABHAYAM (Bhuvana Dharmam Trust) for " . $purpose . ".\n\n"
                       . "📋 Receipt No: " . $receiptNumber . "\n"
                       . "📅 Date: " . (new DateTimeImmutable($now, new DateTimeZone('Asia/Kolkata')))->format('d/m/Y') . "\n\n"
                       . "📄 Download your official Abhayam receipt (PDF) here:\n"
                       . "https://abhayam.in/api_v2.php/donations/receipt?number=" . rawurlencode($cleanNumber) . "\n\n"
                       . "With sincere gratitude,\n"
                       . "ABHAYAM · Bhuvana Dharmam Trust\n"
                       . "Helpline: +91 95146 92026";

                $waRes = sendAbhayamWhatsApp($phone, $name, $waMsg, [
                    'event' => 'donation_receipt',
                    'values' => [
                        'amount' => $amtFormatted, 'purpose' => $purpose,
                        'receipt_number' => $receiptNumber,
                        'receipt_date' => (new DateTimeImmutable($now, new DateTimeZone('Asia/Kolkata')))->format('d/m/Y'),
                        'receipt_url' => 'https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber),
                    ],
                ]);
                $waSuccess = !empty($waRes['success']);
                $this->exec('UPDATE receipt_deliveries SET status=?, provider_id=?, updated_at=? WHERE receipt_sequence=? AND channel="whatsapp"',
                    [$waSuccess ? 'accepted' : 'failed', $waRes['message_id'] ?? null, self::now(), $sequence]);
            } catch (Throwable $e) {
                error_log('Receipt WhatsApp delivery failed: ' . $e->getMessage());
            }
        }

        return [
            'success' => true,
            'receipt_number' => $receiptNumber,
            'date' => (new DateTimeImmutable($now, new DateTimeZone('Asia/Kolkata')))->format('d/m/Y'),
            'amount' => $amountPaise / 100,
            'donor_name' => $name,
            'donor_phone' => $phone,
            'donor_email' => $email,
            'pdf_url' => 'https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber),
            'download_url' => 'https://abhayam.in/api_v2.php/donations/receipt?number=' . rawurlencode($cleanNumber),
            'static_pdf_url' => 'https://abhayam.in/receipts_generated/' . $cleanNumber . '.pdf',
            'email_sent' => $emailSuccess,
            'whatsapp_sent' => $waSuccess
        ];
    }
}
