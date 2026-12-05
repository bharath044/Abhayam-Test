<?php
function sendAbhayamMail($to, $subject, $htmlBody, $toName = '', $attachments = []) {
    $smtp_host = "smtp.hostinger.com";
    $smtp_port = 465;
    $smtp_user = "admin@abhayam.in";
    $smtp_pass = "Abhayam12#";
    $from_name = "ABHAYAM Elder Care";

    if (!filter_var($to, FILTER_VALIDATE_EMAIL)) return ["success" => false, "error" => "Recipient email is invalid"];

    $timeout = 4;
    $socket = @fsockopen("ssl://" . $smtp_host, $smtp_port, $errno, $errstr, $timeout);
    if (!$socket) {
        return ["success" => false, "error" => "Socket connection failed: $errstr ($errno)"];
    }

    stream_set_timeout($socket, 15);
    $read = function() use ($socket) {
        $data = "";
        while ($str = fgets($socket, 515)) {
            $data .= $str;
            if (substr($str, 3, 1) == " ") break;
        }
        return $data;
    };

    $write = function($cmd) use ($socket) {
        fputs($socket, $cmd . "\r\n");
    };

    $read();
    $serverName = !empty($_SERVER['SERVER_NAME']) ? $_SERVER['SERVER_NAME'] : 'abhayam.in';
    $write("EHLO " . $serverName);
    $read();

    $write("AUTH LOGIN");
    $read();
    $write(base64_encode($smtp_user));
    $read();
    $write(base64_encode($smtp_pass));
    $authRes = $read();

    if (strpos($authRes, "235") === false) {
        fclose($socket);
        return ["success" => false, "error" => "SMTP Auth failed: " . trim($authRes)];
    }

    $write("MAIL FROM: <$smtp_user>");
    $read();
    $write("RCPT TO: <$to>");
    $rcptRes = $read();
    if (!preg_match('/^25[01]/', $rcptRes)) {
        fclose($socket);
        return ["success" => false, "error" => "SMTP recipient rejected"];
    }
    $write("DATA");
    if (strpos($read(), '354') !== 0) {
        fclose($socket);
        return ["success" => false, "error" => "SMTP message rejected"];
    }

    $headers = "From: =?UTF-8?B?" . base64_encode($from_name) . "?= <$smtp_user>\r\n";
    $headers .= "To: " . ($toName ? "=?UTF-8?B?" . base64_encode($toName) . "?= <$to>" : "<$to>") . "\r\n";
    $headers .= "Subject: =?UTF-8?B?" . base64_encode($subject) . "?=\r\n";
    $headers .= "Date: " . date("r") . "\r\n";
    $headers .= "MIME-Version: 1.0\r\n";
    require_once __DIR__ . '/receipts/ReceiptMime.php';
    $message = buildReceiptMime($htmlBody, $attachments);
    $data = $headers . $message . "\r\n.\r\n";
    $written = 0;
    while ($written < strlen($data)) {
        $count = fwrite($socket, substr($data, $written));
        if (!$count) { fclose($socket); return ['success'=>false,'uncertain'=>true,'error'=>'SMTP write outcome unknown']; }
        $written += $count;
    }
    $dataRes = $read();

    $write("QUIT");
    $read();
    fclose($socket);

    if (strpos($dataRes, "250") !== false) {
        return ["success" => true];
    } else {
        return ["success" => false, "uncertain" => empty($dataRes), "error" => "Delivery response: " . trim($dataRes)];
    }
}

