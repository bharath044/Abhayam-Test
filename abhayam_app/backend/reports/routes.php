<?php
require_once __DIR__.'/ReportService.php';
require_once __DIR__.'/ReportView.php';
require_once __DIR__.'/ReportXlsx.php';
if (strpos($uri, '/reports') === 0 || strpos($uri, 'reports') === 0 || ($action ?? '') === 'reports_cron') {
    $normUri = '/' . ltrim($uri, '/');

    // Automated or on-demand cron report delivery runner
    if ($normUri === '/reports/cron' || $normUri === '/reports/run' || $normUri === '/reports/trigger' || ($action ?? '') === 'reports_cron') {
        require_once __DIR__ . '/ReportScheduler.php';
        require_once __DIR__ . '/../mail.php';
        $forceKind = (string)($_GET['force'] ?? $_GET['kind'] ?? '');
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
        ], JSON_PRETTY_PRINT);
        exit();
    }

    // Short-lived, single-use download tickets avoid exposing the bearer session to a browser URL.
    if ($normUri === '/reports/download' && $method === 'GET') {
        $ticket=(string)($_GET['ticket']??'');
        if (!preg_match('/^[a-f0-9]{64}$/',$ticket)) enrollmentFail(404,'Download not found.');
        $pdo->beginTransaction();
        $stmt=$pdo->prepare('SELECT * FROM report_downloads WHERE token_hash=? AND expires_at > UTC_TIMESTAMP() FOR UPDATE');
        $stmt->execute([hash('sha256',$ticket)]); $download=$stmt->fetch();
        if (!$download) { $pdo->rollBack(); enrollmentFail(410,'Download expired. Please export the report again.'); }
        $pdo->prepare('DELETE FROM report_downloads WHERE token_hash=?')->execute([hash('sha256',$ticket)]); $pdo->commit();
        header('Content-Type: '.$download['mime']); header('Content-Disposition: attachment; filename="'.$download['filename'].'"');
        header('X-Content-Type-Options: nosniff'); header('Referrer-Policy: no-referrer');
        echo $download['content']; exit;
    }
    $actor=enrollmentActor($pdo);
    if (!enrollmentIsManager($actor['role'])) enrollmentFail(403,'Admin or Coordinator access required.');
    try {
        if ($normUri==='/reports/settings') {
            if ($actor['role']!=='admin') enrollmentFail(403,'Only Admin can manage email reporting.');
            try {
                $cols = $pdo->query('SHOW COLUMNS FROM report_settings')->fetchAll(PDO::FETCH_COLUMN);
                if (!in_array('daily_time', $cols, true)) {
                    $pdo->exec("ALTER TABLE report_settings ADD COLUMN daily_time VARCHAR(10) NOT NULL DEFAULT '20:00'");
                }
                if (!in_array('weekly_day', $cols, true)) {
                    $pdo->exec("ALTER TABLE report_settings ADD COLUMN weekly_day VARCHAR(15) NOT NULL DEFAULT 'saturday'");
                }
                if (!in_array('weekly_time', $cols, true)) {
                    $pdo->exec("ALTER TABLE report_settings ADD COLUMN weekly_time VARCHAR(10) NOT NULL DEFAULT '19:00'");
                }
            } catch (Exception $e) {}

            if ($method==='GET') {
                $settings=$pdo->query('SELECT * FROM report_settings WHERE id=1')->fetch();
                if (!$settings) throw new RuntimeException('Apply the reporting migration first.');
                $settings['recipients']=$pdo->query('SELECT id,email,name,daily_enabled,weekly_enabled FROM report_recipients ORDER BY created_at,id')->fetchAll();
                $settings['deliveries']=$pdo->query('SELECT kind,schedule_date,recipient_email,status,attempts,last_error,attempted_at,sent_at FROM report_deliveries ORDER BY attempted_at DESC LIMIT 100')->fetchAll();
                $dailyTime = $settings['daily_time'] ?? '20:00';
                $weeklyDay = strtolower($settings['weekly_day'] ?? 'saturday');
                $weeklyTime = $settings['weekly_time'] ?? '19:00';
                $settings['daily_time'] = $dailyTime;
                $settings['weekly_day'] = $weeklyDay;
                $settings['weekly_time'] = $weeklyTime;
                $settings['schedule']=['daily'=>"Every day, {$dailyTime} IST",'weekly'=>"Every {$weeklyDay}, {$weeklyTime} IST"];
                echo json_encode($settings); exit;
            }
            if ($method==='PATCH'||$method==='PUT') {
                $hours=filter_var($body['attention_hours']??48,FILTER_VALIDATE_INT);
                if ($hours===false||$hours<1||$hours>8760) enrollmentFail(400,'Attention threshold must be between 1 and 8760 hours.');
                $dailyTime = preg_match('/^\d{1,2}:\d{2}$/', $body['daily_time'] ?? '') ? $body['daily_time'] : '20:00';
                $weeklyDay = strtolower(trim((string)($body['weekly_day'] ?? 'saturday')));
                if (!in_array($weeklyDay, ['monday','tuesday','wednesday','thursday','friday','saturday','sunday'], true)) $weeklyDay = 'saturday';
                $weeklyTime = preg_match('/^\d{1,2}:\d{2}$/', $body['weekly_time'] ?? '') ? $body['weekly_time'] : '19:00';

                $pdo->prepare('UPDATE report_settings SET daily_enabled=?,weekly_enabled=?,attention_hours=?,daily_time=?,weekly_day=?,weekly_time=? WHERE id=1')->execute([
                    !empty($body['daily_enabled'])?1:0,
                    !empty($body['weekly_enabled'])?1:0,
                    $hours,
                    $dailyTime,
                    $weeklyDay,
                    $weeklyTime
                ]);
                echo json_encode(['success'=>true,'daily_time'=>$dailyTime,'weekly_day'=>$weeklyDay,'weekly_time'=>$weeklyTime]); exit;
            }
        }
        if (preg_match('#^/reports/recipients(?:/([a-f0-9]{32}))?$#',$normUri,$match)) {
            if ($actor['role']!=='admin') enrollmentFail(403,'Only Admin can manage report recipients.');
            $id=$match[1]??null;
            if ($method==='DELETE' && $id) {
                $pdo->prepare('DELETE FROM report_recipients WHERE id=?')->execute([$id]); echo json_encode(['success'=>true]); exit;
            }
            if (($method==='POST'&&!$id)||(($method==='PATCH'||$method==='PUT')&&$id)) {
                $email=strtolower(trim((string)($body['email']??''))); $name=trim((string)($body['name']??''));
                if (strlen($email)>254||!filter_var($email,FILTER_VALIDATE_EMAIL)||strlen($name)>150) enrollmentFail(400,'Enter a valid email and a name up to 150 characters.');
                $daily=!empty($body['daily_enabled'])?1:0; $weekly=!empty($body['weekly_enabled'])?1:0;
                if ($id) $pdo->prepare('UPDATE report_recipients SET email=?,name=?,daily_enabled=?,weekly_enabled=? WHERE id=?')->execute([$email,$name,$daily,$weekly,$id]);
                else { $id=bin2hex(random_bytes(16)); $pdo->prepare('INSERT INTO report_recipients (id,email,name,daily_enabled,weekly_enabled,created_by) VALUES (?,?,?,?,?,?)')->execute([$id,$email,$name,$daily,$weekly,$actor['id']]); }
                echo json_encode(['success'=>true,'id'=>$id]); exit;
            }
        }
        if ($normUri==='/reports/summary' && $method==='GET') {
            [$start,$end]=ReportService::range((string)($_GET['from']??''),(string)($_GET['to']??''));
            $hours=(int)($pdo->query('SELECT attention_hours FROM report_settings WHERE id=1')->fetchColumn()?:48);
            $report=ReportService::build(ReportService::load($pdo),$start,$end,$hours); $report['kind']='custom';
            $format=$_GET['format']??'json';
            if ($format==='json') { $report['sections']=ReportView::sections($report); $report['charts']=ReportView::charts($report); echo json_encode($report,JSON_INVALID_UTF8_SUBSTITUTE); exit; }
            if (!in_array($format,['pdf','xlsx'],true)) enrollmentFail(400,'Choose PDF or Excel.');
            $content=$format==='pdf'?ReportView::pdf($report):ReportXlsx::build($report);
            $filename='Abhayam_Report_'.$report['from'].'_'.$report['to'].'.'.$format;
            $ticket=bin2hex(random_bytes(32));
            $pdo->exec('DELETE FROM report_downloads WHERE expires_at <= UTC_TIMESTAMP()');
            $pdo->prepare('INSERT INTO report_downloads (token_hash,filename,mime,content,expires_at) VALUES (?,?,?,?,DATE_ADD(UTC_TIMESTAMP(),INTERVAL 5 MINUTE))')->execute([
                hash('sha256',$ticket),$filename,$format==='pdf'?'application/pdf':'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',$content]);
            echo json_encode(['filename'=>$filename,'download_path'=>'/reports/download?ticket='.$ticket]); exit;
        }
        enrollmentFail(405,'Unsupported report operation.');
    } catch (InvalidArgumentException $e) { enrollmentFail(400,$e->getMessage()); }
    catch (Throwable $e) {
        error_log('Reporting: '.$e->getMessage());
        enrollmentFail($e->getCode()==='23000'?409:500,$e->getCode()==='23000'?'That email address is already added.':'Report operation failed. Check reporting setup and server logs.');
    }
}
