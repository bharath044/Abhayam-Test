<?php
function recordReportEvent(PDO $pdo,string $source,array $row): void {
    if (empty($row['id'])) return;
    try {
        $auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        if (empty($auth) && function_exists('apache_request_headers')) {
            $h = apache_request_headers();
            $auth = $h['Authorization'] ?? $h['authorization'] ?? '';
        }
        $actor=pushSessionUser($pdo,$auth);
        $stmt=$pdo->prepare('SELECT status,actor_id FROM report_request_events WHERE source=? AND request_id=? ORDER BY id DESC LIMIT 1');
        $stmt->execute([$source,$row['id']]); $last=$stmt->fetch();
        if ($last && $last['status']===($row['status']??'pending') && $last['actor_id']===$actor) return;
        $pdo->prepare('INSERT INTO report_request_events (source,request_id,status,actor_id,recorded_at) VALUES (?,?,?,?,?)')->execute([$source,$row['id'],$row['status']??'pending',$actor,gmdate('Y-m-d H:i:s')]);
    } catch (Throwable $e) { error_log('Report audit: '.$e->getMessage()); }
}
