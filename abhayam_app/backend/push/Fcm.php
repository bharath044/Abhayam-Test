<?php
// HTTP v1 only. Credentials must live outside the public web directory.
final class FcmSender {
    private $request;
    private $credentials;
    private $accessToken;
    private $expiresAt = 0;

    public function __construct(array $credentials, ?callable $request = null) {
        $this->credentials = $credentials;
        $this->request = $request ?: [self::class, 'http'];
    }

    public static function http(string $url, array $headers, string $body): array {
        if (!function_exists('curl_init')) throw new RuntimeException('FCM requires PHP cURL');
        $ch = curl_init($url);
        curl_setopt_array($ch, [CURLOPT_POST => true, CURLOPT_POSTFIELDS => $body,
            CURLOPT_HTTPHEADER => $headers, CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 15,
            CURLOPT_SSL_VERIFYPEER => true, CURLOPT_SSL_VERIFYHOST => 2]);
        $raw = curl_exec($ch);
        $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $failed = $raw === false;
        curl_close($ch);
        if ($failed) throw new RuntimeException('FCM transport failed; delivery outcome unknown');
        return ['status' => $status, 'body' => json_decode($raw, true) ?: []];
    }

    private static function b64(string $value): string {
        return rtrim(strtr(base64_encode($value), '+/', '-_'), '=');
    }

    private function bearer(): string {
        if ($this->accessToken && $this->expiresAt > time() + 60) return $this->accessToken;
        foreach (['project_id', 'client_email', 'private_key'] as $key) {
            if (empty($this->credentials[$key])) throw new RuntimeException('Firebase service account is not configured');
        }
        if (!preg_match('/^[a-z0-9-]+$/', $this->credentials['project_id'])) throw new RuntimeException('Invalid Firebase project');
        $now = time();
        $unsigned = self::b64(json_encode(['alg' => 'RS256', 'typ' => 'JWT'])) . '.' . self::b64(json_encode([
            'iss' => $this->credentials['client_email'], 'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
            'aud' => 'https://oauth2.googleapis.com/token', 'iat' => $now, 'exp' => $now + 3600]));
        if (!openssl_sign($unsigned, $signature, $this->credentials['private_key'], OPENSSL_ALGO_SHA256)) {
            throw new RuntimeException('Unable to sign Firebase service account assertion');
        }
        $res = ($this->request)('https://oauth2.googleapis.com/token', ['Content-Type: application/x-www-form-urlencoded'],
            http_build_query(['grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer', 'assertion' => $unsigned . '.' . self::b64($signature)]));
        if ($res['status'] !== 200 || empty($res['body']['access_token'])) throw new RuntimeException('Firebase OAuth authorization failed');
        $this->accessToken = $res['body']['access_token'];
        $this->expiresAt = $now + (int)($res['body']['expires_in'] ?? 3600);
        return $this->accessToken;
    }

    public function send(string $token, string $title, string $body, array $data = []): array {
        $bearer = $this->bearer();
        $strings = [];
        foreach ($data as $k => $v) if (is_scalar($v)) $strings[$k] = (string)$v;
        $message = ['token' => $token, 'notification' => ['title' => $title, 'body' => $body],
            'android' => ['priority' => 'HIGH', 'ttl' => '3600s', 'notification' => [
                'channel_id' => 'abhayam_updates', 'icon' => 'ic_stat_abhayam', 'color' => '#FFFFFF', 'sound' => 'default', 'visibility' => 'PRIVATE']]];
        if ($strings) $message['data'] = $strings;
        $res = ($this->request)('https://fcm.googleapis.com/v1/projects/' . $this->credentials['project_id'] . '/messages:send',
            ['Authorization: Bearer ' . $bearer, 'Content-Type: application/json'], json_encode(['message' => $message]));
        $error = $res['body']['error'] ?? [];
        $code = $error['status'] ?? '';
        foreach ($error['details'] ?? [] as $detail) {
            if (($detail['@type'] ?? '') === 'type.googleapis.com/google.firebase.fcm.v1.FcmError') $code = $detail['errorCode'] ?? $code;
        }
        $accepted = $res['status'] >= 200 && $res['status'] < 300 && !empty($res['body']['name']);
        return ['success' => $accepted, 'status' => $accepted ? 'accepted' : 'failed',
            'message_id' => $accepted ? $res['body']['name'] : null,
            'error_code' => $accepted ? null : ($code ?: 'FCM_HTTP_' . $res['status']),
            'unregistered' => $code === 'UNREGISTERED'];
    }
}
