<?php
require_once __DIR__.'/ReportService.php';
require_once __DIR__.'/ReportView.php';
require_once __DIR__.'/ReportXlsx.php';
final class ReportScheduler {
    static function due(DateTimeImmutable $now, array $settings = []): array {
        $now=$now->setTimezone(ReportService::ist()); $today=$now->setTime(0,0); $due=[];
        $dailyTime = $settings['daily_time'] ?? '20:00';
        [$dHour, $dMin] = array_pad(array_map('intval', explode(':', $dailyTime)), 2, 0);
        if ($now >= $today->setTime($dHour, $dMin)) {
            $due['daily']=[$today, $today->setTime($dHour, $dMin)];
        }

        $dayMap = ['sunday'=>0, 'monday'=>1, 'tuesday'=>2, 'wednesday'=>3, 'thursday'=>4, 'friday'=>5, 'saturday'=>6];
        $weeklyDay = strtolower(trim((string)($settings['weekly_day'] ?? 'saturday')));
        $targetDay = $dayMap[$weeklyDay] ?? 6;
        $weeklyTime = $settings['weekly_time'] ?? '19:00';
        [$wHour, $wMin] = array_pad(array_map('intval', explode(':', $weeklyTime)), 2, 0);

        if ((int)$now->format('w') === $targetDay && $now >= $today->setTime($wHour, $wMin)) {
            $due['weekly']=[$today->modify('-7 days'), $today];
        }
        return $due;
    }
    static function subject(string $kind,DateTimeImmutable $now): string {
        return $kind==='daily'?'Abhayam – Daily Activity Report – '.$now->setTimezone(ReportService::ist())->format('d/m/Y'):'Abhayam – Weekly Performance Report';
    }
    static function run(PDO $pdo,DateTimeImmutable $now,callable $mailer, ?string $forceKind = null): array {
        // A single database lock serializes overlapping cron workers, including attachment creation.
        if (!(int)$pdo->query("SELECT GET_LOCK('abhayam_report_scheduler',0)")->fetchColumn()) return ['locked'=>true];
        $result=[];
        try {
            $settings=$pdo->query('SELECT * FROM report_settings WHERE id=1')->fetch(PDO::FETCH_ASSOC);
            if (!$settings) throw new RuntimeException('Reporting migration has not been applied.');
            $data=null;
            $dueList = [];
            if ($forceKind !== null) {
                $today = $now->setTime(0, 0);
                if ($forceKind === 'daily' || $forceKind === 'all') {
                    $dueList['daily'] = [$today, $now];
                }
                if ($forceKind === 'weekly' || $forceKind === 'all') {
                    $dueList['weekly'] = [$today->modify('-7 days'), $today];
                }
            } else {
                $dueList = self::due($now, $settings ?: []);
            }

            foreach ($dueList as $kind=>[$start,$end]) {
                if ($forceKind === null && !$settings[$kind.'_enabled']) continue;
                $recipients=$pdo->query('SELECT * FROM report_recipients WHERE '.$kind.'_enabled=1')->fetchAll(PDO::FETCH_ASSOC);
                if (!$recipients) { $result[$kind]='no_recipients'; continue; }
                $data=$data??ReportService::load($pdo);
                $report=ReportService::build($data,$start,$end,(int)$settings['attention_hours']); $report['kind']=$kind;
                if ($kind==='weekly') $report['previous']=ReportService::build($data,$start->modify('-7 days'),$start,(int)$settings['attention_hours']);
                $attachments=null;
                foreach ($recipients as $recipient) {
                    $date=$now->setTimezone(ReportService::ist())->format('Y-m-d');
                    if ($forceKind === null) {
                        $query=$pdo->prepare('SELECT * FROM report_deliveries WHERE kind=? AND schedule_date=? AND recipient_email=?');
                        $query->execute([$kind,$date,$recipient['email']]); $previous=$query->fetch(PDO::FETCH_ASSOC);
                        if ($previous && in_array($previous['status'],['sent','sending','uncertain','suppressed'],true)) continue;
                        if ($previous && ((int)$previous['attempts']>=3 || (ReportService::time($previous['attempted_at'])->getTimestamp()+3600)>$now->getTimestamp())) continue;
                    }
                    $id=bin2hex(random_bytes(16));
                    $utc=$now->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
                    $pdo->prepare("INSERT INTO report_deliveries (id,kind,schedule_date,recipient_email,status,attempts,attempted_at) VALUES (?,?,?,?,'preparing',1,?)")->execute([$id,$kind,$date,$recipient['email'],$utc]);
                    $sending=false;
                    try {
                        if ($attachments===null) {
                            $attachments=[['filename'=>'Abhayam_'.$kind.'_'.$date.'.pdf','mime'=>'application/pdf','content'=>ReportView::pdf($report)]];
                            if ($kind==='weekly') $attachments[]=['filename'=>'Abhayam_weekly_'.$date.'.xlsx','mime'=>'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','content'=>ReportXlsx::build($report)];
                        }
                        $pdo->prepare("UPDATE report_deliveries SET status='sending' WHERE id=?")->execute([$id]); $sending=true;
                        $sent=$mailer($recipient['email'],self::subject($kind,$now),ReportView::html($report,true),$recipient['name'],$attachments);
                        $status=!empty($sent['success'])?'sent':(!empty($sent['uncertain'])?'uncertain':'failed');
                        $error=$sent['error']??($sent['note']??null);
                    } catch (Throwable $e) { $status=$sending?'uncertain':'failed'; $error=$e->getMessage(); $attachments=null; }
                    $pdo->prepare('UPDATE report_deliveries SET status=?,last_error=?,sent_at=? WHERE id=?')->execute([$status,substr((string)$error,0,1000),$status==='sent'?$utc:null,$id]);
                    $result[$kind][$recipient['email']]=$status;
                }
            }
        } finally { $pdo->query("SELECT RELEASE_LOCK('abhayam_report_scheduler')"); }
        return $result;
    }
}
