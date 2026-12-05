<?php
declare(strict_types=1);

final class ReceiptPdf
{
    public static function number(int $sequence): string
    {
        return 'ABH/RCPT/' . str_pad((string)$sequence, 4, '0', STR_PAD_LEFT);
    }

    public static function render(array $receipt): string
    {
        $candidates = [
            dirname(__DIR__) . '/vendor/autoload.php',
            dirname(__DIR__, 2) . '/vendor/autoload.php',
            __DIR__ . '/../vendor/autoload.php',
            __DIR__ . '/vendor/autoload.php',
            dirname(__DIR__) . '/backend/vendor/autoload.php',
            (isset($_SERVER['DOCUMENT_ROOT']) ? $_SERVER['DOCUMENT_ROOT'] . '/vendor/autoload.php' : ''),
            (isset($_SERVER['DOCUMENT_ROOT']) ? $_SERVER['DOCUMENT_ROOT'] . '/backend/vendor/autoload.php' : ''),
        ];
        $autoload = null;
        foreach ($candidates as $cand) {
            if (!empty($cand) && file_exists($cand)) {
                $autoload = $cand;
                break;
            }
        }
        if (!$autoload) {
            throw new RuntimeException('Vendor autoload.php could not be found for PDF generation.');
        }
        require_once $autoload;

        $tempDir = sys_get_temp_dir() . '/abhayam-receipt-pdf';
        if (!is_dir($tempDir)) {
            @mkdir($tempDir, 0777, true);
        }

        $pdf = new \Mpdf\Mpdf([
            'format' => [297, 209.34], 'margin_left' => 0, 'margin_right' => 0,
            'margin_top' => 0, 'margin_bottom' => 0,
            'tempDir' => $tempDir,
            'default_font' => 'dejavusans', 'autoScriptToLang' => true,
            'autoLangToFont' => true,
        ]);
        $pdf->SetTitle('Abhayam Receipt ' . $receipt['receipt_number']);
        $pdf->SetAuthor('Bhuvana Dharmam Trust');
        $pdf->SetSourceFile(__DIR__ . '/assets/abhayam-receipt-template.pdf');
        $page = $pdf->ImportPage(1);
        $pdf->UseTemplate($page, 0, 0, 297, 209.34);
        $escape = static fn($value) => htmlspecialchars((string)$value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
        $box = static function($value, float $x, float $y, float $w, float $h, int $size = 10) use ($pdf, $escape): void {
            $pdf->WriteFixedPosHTML('<div style="font-size:' . $size . 'pt;line-height:1.25;color:#111">' . nl2br($escape($value)) . '</div>', $x, $y, $w, $h, 'shrink');
        };
        // Keep the supplied trust artwork/registration/footer; fill its blank fields safely.
        $rcptNo = !empty($receipt['receipt_number']) ? (string)$receipt['receipt_number'] : 'ABH/RCPT/0001';
        $box($rcptNo, 244, 13.5, 50, 7, 11);

        $pdf->SetFillColor(255, 255, 255);
        $pdf->Rect(231, 19, 61, 7, 'F');
        $dateFormatted = date('d/m/Y');
        if (!empty($receipt['issued_at'])) {
            try {
                $dateFormatted = (new DateTimeImmutable((string)$receipt['issued_at'], new DateTimeZone('Asia/Kolkata')))->format('d/m/Y');
            } catch (Throwable $dtErr) {}
        }
        $box($dateFormatted, 233, 20, 59, 7, 11);

        $addressText = (string)($receipt['donor_address'] ?? '');
        $addressLines = array_filter(
            explode("\n", $addressText),
            static fn($line) => !preg_match('/admin@abhayam\.in/i', $line) && !preg_match('/Payment reference/i', $line)
        );
        $cleanAddress = trim(implode("\n", $addressLines));
        if (empty($cleanAddress) || strtolower($cleanAddress) === 'null') {
            $cleanAddress = 'Coimbatore, Tamil Nadu';
        }
        $box($cleanAddress, 213, 33, 77, 29, 10);

        $dName = !empty($receipt['donor_name']) ? (string)$receipt['donor_name'] : 'Donor / Supporter';
        $box($dName, 89, 72.8, 73, 7, 10);

        $dPhone = !empty($receipt['donor_phone']) ? (string)$receipt['donor_phone'] : '9843015419';
        $box($dPhone, 187, 72.8, 99, 7, 10);

        $dPurpose = !empty($receipt['purpose']) ? (string)$receipt['purpose'] : 'Elder Medical & Healthcare Support';
        $box($dPurpose, 13, 103, 219, 25, 13);

        $amtPaise = isset($receipt['amount_paise']) ? (int)$receipt['amount_paise'] : 10000;
        $amtFormatted = 'INR ' . number_format($amtPaise / 100, 2);
        $box($amtFormatted, 244, 103, 49, 15, 13);

        // Replace the template's list of methods with the verified payment method.
        $pdf->SetFillColor(217, 217, 217);
        $pdf->Rect(68, 161, 139, 11, 'F');
        $payMethod = !empty($receipt['payment_method']) ? strtoupper((string)$receipt['payment_method']) : 'ONLINE';
        $box($payMethod . ' (Razorpay)', 70, 165, 132, 8, 12);
        $box($amtFormatted, 249, 165, 45, 8, 12);
        // Wipe bottom area cleanly to reposition Address and eliminate signature block
        $pdf->SetFillColor(255, 255, 255);
        $pdf->Rect(10, 174, 277, 35, 'F');

        // Address block (repositioned cleanly above footer notice)
        $addressHtml = '<div style="font-size:10pt;font-weight:bold;color:#111;margin-bottom:2px;">Address</div>'
            . '<div style="font-size:9pt;color:#222;line-height:1.35;">'
            . '004 B 4, Sreevatsa Global Village, Chinna Vedampatty, Coimbatore - 641 049.<br/>'
            . 'Ph: <strong>+91 98430 15419</strong>; Email: <strong>drbhucbe@gmail.com</strong>'
            . '</div>';
        $pdf->WriteFixedPosHTML($addressHtml, 13, 176, 180, 18, 'shrink');

        // Centered notice at end of page below address: "This is a computer-generated receipt and does not require a signature"
        $notice = 'This is a computer-generated receipt and does not require a signature';
        $pdf->WriteFixedPosHTML(
            '<div style="font-size:8.5pt;font-weight:600;color:#475569;text-align:center;letter-spacing:0.3px;width:100%;">'
            . htmlspecialchars($notice) .
            '</div>',
            10, 200, 277, 6, 'shrink'
        );
        return $pdf->Output('', 'S');
    }
}
