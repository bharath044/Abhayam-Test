<?php
function buildReceiptMime(string $html, array $attachments = []): string
{
    if (!$attachments) return "Content-Type: text/html; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n" . chunk_split(base64_encode($html));
    $boundary = 'abhayam_' . bin2hex(random_bytes(16));
    $body = 'Content-Type: multipart/mixed; boundary="' . $boundary . '"' . "\r\n\r\n";
    $body .= '--' . $boundary . "\r\nContent-Type: text/html; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n" . chunk_split(base64_encode($html));
    foreach ($attachments as $attachment) {
        $filename = preg_replace('/[^A-Za-z0-9_.-]/', '_', $attachment['filename']);
        $mime = ($attachment['mime'] ?? 'application/pdf') === 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' : 'application/pdf';
        $body .= '--' . $boundary . "\r\nContent-Type: $mime; name=\"$filename\"\r\nContent-Disposition: attachment; filename=\"$filename\"\r\nContent-Transfer-Encoding: base64\r\n\r\n" . chunk_split(base64_encode($attachment['content']));
    }
    return $body . '--' . $boundary . "--\r\n";
}
