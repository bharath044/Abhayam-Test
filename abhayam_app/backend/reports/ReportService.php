<?php
/** Shared calculation layer for screen, PDF, Excel and scheduled emails. */
final class ReportService {
    const TYPES = ['OP', 'IP', 'Emergency', 'Tele-consultation', 'Others'];
    const HOSPITAL_TYPES = ['OP', 'IP', 'Emergency'];
    static function ist(): DateTimeZone { return new DateTimeZone('Asia/Kolkata'); }
    static function date(string $value): DateTimeImmutable {
        $date = DateTimeImmutable::createFromFormat('!Y-m-d', $value, self::ist());
        if (!$date || $date->format('Y-m-d') !== $value) throw new InvalidArgumentException('Enter valid From and To dates.');
        return $date;
    }
    static function range(string $from, string $to): array {
        $start = self::date($from); $end = self::date($to)->modify('+1 day');
        if ($end <= $start || $end > $start->modify('+3 years')) throw new InvalidArgumentException('Choose an ordered date range of up to three years.');
        return [$start, $end];
    }
    static function time($value): ?DateTimeImmutable {
        if (!$value) return null;
        try { return (new DateTimeImmutable((string)$value, new DateTimeZone('UTC')))->setTimezone(self::ist()); }
        catch (Exception $e) { return null; }
    }
    static function status($value): string {
        $s = strtolower(trim((string)$value));
        if (in_array($s, ['closed','discharged','resolved','completed'], true)) return 'completed';
        if (in_array($s, ['cancelled','canceled','rejected'], true)) return 'cancelled';
        return 'pending';
    }
    static function type(array $row): string {
        if (($row['_source'] ?? '') === 'tele_consultations') return 'Tele-consultation';
        $s = strtolower(trim((string)($row['service_type'] ?? $row['request_type'] ?? '')));
        if ($s==='') $s=strtolower((string)($row['notes']??''));
        if (strpos($s, 'tele') !== false) return 'Tele-consultation';
        if (preg_match('/\bip\b|in.?patient|admission|hospital stay|critical care/', $s)) return 'IP';
        if (preg_match('/\bop\b|out.?patient|routine doctor visit|hospital checkup|specialist consultation|diagnostic scan|physiotherapy/', $s)) return 'OP';
        if (strpos($s, 'emergency') !== false || $s === 'sos' || $s==='') return 'Emergency';
        return 'Others';
    }
    static function emptyStats(): array { return ['total'=>0,'completed'=>0,'pending'=>0,'cancelled'=>0]; }
    static function add(array &$stats, string $status): void { $stats['total']++; $stats[$status]++; }
    static function load(PDO $pdo): array {
        $data = [];
        // SELECT * accommodates legacy optional fields without inventing missing values.
        // These records stay server-side; API responses contain only report fields.
        foreach (['profiles','hospitals','sos_cases','tele_consultations','case_ratings','case_updates'] as $table) {
            $data[$table] = $pdo->query("SELECT * FROM `$table`")->fetchAll(PDO::FETCH_ASSOC);
        }
        $data['report_request_events']=$pdo->query('SELECT * FROM report_request_events ORDER BY recorded_at,id')->fetchAll(PDO::FETCH_ASSOC);
        $flags=$pdo->query('SELECT id,mobile_unavailable_at_registration FROM field_beneficiary_registrations')->fetchAll(PDO::FETCH_KEY_PAIR);
        foreach ($data['profiles'] as &$p) if (isset($flags[$p['id']])) $p['mobile_unavailable_at_registration']=$flags[$p['id']];
        unset($p);
        return $data;
    }
    static function build(array $data, DateTimeImmutable $start, DateTimeImmutable $end, int $attentionHours = 48): array {
        $profiles = []; $hospitals = []; $history = []; $caseById = [];
        foreach ($data['profiles'] as $p) { $profiles[$p['id']] = $p; if (!empty($p['phone'])) $profiles[$p['phone']] = $p; }
        foreach ($data['hospitals'] as $h) $hospitals[$h['id']] = $h['name'];
        foreach ($data['case_updates'] as $u) $history[$u['case_id']][] = $u;
        foreach ($data['report_request_events']??[] as $event) $history[$event['request_id']][]=['created_at'=>$event['recorded_at'],'status'=>$event['status'],'updated_by'=>$event['actor_id']];
        foreach ($history as &$updates) usort($updates, fn($a,$b) => strcmp($a['created_at'], $b['created_at']));
        unset($updates);
        $requests = []; $linkedTele = []; $linkedNumbers=[]; $teleByNumber=[];
        foreach ($data['tele_consultations'] as $tc) $teleByNumber[$tc['appointment_number']??$tc['id']]=$tc;
        foreach ($data['sos_cases'] as $r) {
            if (preg_match('/TC Ref:\s*([^\s|]+)/u',$r['notes']??'',$match)) {
                $linkedNumbers[$match[1]]=true;
                if (isset($teleByNumber[$match[1]])) { $tc=$teleByNumber[$match[1]]; $r['service_type']='Tele-consultation'; $r['status']=$tc['status']; $r['completed_at']=$tc['completed_at']??($r['completed_at']??null); }
            }
            $r['_source'] = 'sos_cases'; $requests[] = $r;
            if (!empty($r['tele_consultation_id'])) $linkedTele[$r['tele_consultation_id']] = true;
            $caseById[$r['id']] = $r;
        }
        foreach ($data['tele_consultations'] as $r) {
            if (($r['status']??'')==='doctor_blocked' || ($r['appointment_number']??'')==='BLOCK' || isset($linkedNumbers[$r['appointment_number']??''])) continue;
            // Only explicit links identify duplicates; names/dates are not reliable keys.
            if (isset($linkedTele[$r['id']]) || (!empty($r['case_id']) && isset($caseById[$r['case_id']])) || isset($caseById[$r['id']])) continue;
            $r['_source'] = 'tele_consultations'; $requests[] = $r; $caseById[$r['id']] = $r;
        }
        $r = ['from'=>$start->format('Y-m-d'), 'to'=>$end->modify('-1 second')->format('Y-m-d'),
            'cutoff'=>$end->format(DateTimeInterface::ATOM), 'timezone'=>'Asia/Kolkata', 'summary'=>self::emptyStats(),
            'months'=>[], 'types'=>array_fill_keys(self::TYPES,0), 'hospitals'=>[], 'field_executives'=>[], 'coordinators'=>[],
            'beneficiaries'=>0,'without_mobile'=>0,'reviews'=>0,'rated_reviews'=>0,'average_rating'=>null,
            'average_completion_hours'=>null,'timed_completions'=>0,'completed_in_period'=>0,
            'attention'=>[], 'feedback'=>[], 'requests'=>[], 'attention_hours'=>$attentionHours,
            'category_status' => [
                'OP' => self::emptyStats(),
                'IP' => self::emptyStats(),
                'Emergency' => self::emptyStats(),
                'Others' => self::emptyStats(),
                'Tele-consultation' => self::emptyStats(),
            ],
            'notes'=>['Request status totals use requests received within the selected dates. Reviews and registrations use their own creation dates.',
                'Dates and cutoffs are India Standard Time. Missing ratings, completion timestamps and coordinator attribution remain unavailable.',
                'Statuses use captured history where available; records without history use the current saved status.']];
        for ($m=$start->modify('first day of this month')->setTime(0,0); $m<$end; $m=$m->modify('+1 month')) {
            $r['months'][$m->format('Y-m')] = self::emptyStats() + ['label'=>$m->format('M Y'),'beneficiaries'=>0,'without_mobile'=>0,'reviews'=>0,'types'=>array_fill_keys(self::TYPES,0)];
        }
        $hospitalName = function(array $row) use ($hospitals): string {
            $type = self::type($row);
            if ($type === 'Tele-consultation') return 'Tele-consultation';
            if ($type === 'Others') return 'Direct / Other Services';
            if (empty($row['hospital_name']) && preg_match('/Hospital:\s*([^|⟦]+)/u',$row['notes']??'',$match)) $row['hospital_name']=trim($match[1]);
            $name = $hospitals[$row['hospital_id'] ?? ''] ?? (trim((string)($row['hospital_name'] ?? $row['hospital'] ?? '')));
            if ($name !== '') return $name;
            return 'Not recorded';
        };
        $group = function(array &$groups, string $key, string $label, string $status): void {
            if (!isset($groups[$key])) $groups[$key] = self::emptyStats() + ['name'=>$label];
            self::add($groups[$key],$status);
        };
        foreach ($requests as $request) {
            $created = self::time($request['triggered_at'] ?? $request['created_at'] ?? null);
            if (!$created || $created >= $end) continue;
            $status = self::status($request['status'] ?? ''); $completed = self::time($request['completed_at'] ?? $request['closed_at'] ?? null);
            $coordId = $request['coordinator_id'] ?? $request['assigned_coordinator_id'] ?? '';
            $creator = $profiles[$request['created_by'] ?? ''] ?? null;
            if (!$coordId && $creator && in_array($creator['role'], ['coordinator','secretary'],true)) $coordId=$creator['id'];
            foreach ($history[$request['id']] ?? [] as $u) {
                $at = self::time($u['created_at']); if (!$at || $at >= $end) continue;
                $status=self::status($u['status']);
                if ($status==='completed') $completed=$at;
                $actor=$profiles[$u['updated_by'] ?? ''] ?? null;
                if (!$coordId && $actor && in_array($actor['role'],['coordinator','secretary'],true)) $coordId=$actor['id'];
            }
            if ($status==='completed' && $completed && $completed >= $start && $completed < $end) $r['completed_in_period']++;
            $hospital=$hospitalName($request); $type=self::type($request);
            $staffId=(string)($request['assigned_volunteer_id'] ?? '');
            $staffName=$profiles[$staffId]['full_name'] ?? ($request['assigned_volunteer_name'] ?? 'Not assigned');
            $coordName=$profiles[$coordId]['full_name'] ?? 'Not recorded';
            $detail=['id'=>$request['id'],'number'=>$request['case_number'] ?? $request['appointment_number'] ?? $request['id'],
                'received_at'=>$created->format('d/m/Y H:i'),'hospital'=>$hospital,'type'=>$type,'status'=>$status,
                'field_executive'=>$staffName,'coordinator'=>$coordName];
            if ($status==='pending' && (($end->getTimestamp()-$created->getTimestamp()) >= $attentionHours*3600 || !empty($request['is_escalated']) || strtolower($request['status'] ?? '')==='escalated')) {
                $r['attention'][]=$detail+['age_hours'=>round(($end->getTimestamp()-$created->getTimestamp())/3600,1),'escalated'=>!empty($request['is_escalated']) || strtolower($request['status'] ?? '')==='escalated'];
            }
            if ($created<$start) continue;
            $month=$created->format('Y-m'); self::add($r['summary'],$status); self::add($r['months'][$month],$status);
            $r['types'][$type]++; $r['months'][$month]['types'][$type]++; $r['requests'][]=$detail;
            if (isset($r['category_status'][$type])) self::add($r['category_status'][$type], $status);
            $isHospitalType = in_array($type, self::HOSPITAL_TYPES, true);
            $isKnownHospital = $isHospitalType && !empty($hospital) && $hospital !== 'Not recorded' && $hospital !== 'Direct / Other Services' && $hospital !== 'Tele-consultation';
            if ($isKnownHospital) {
                if (!isset($r['hospitals'][$hospital])) $r['hospitals'][$hospital]=self::emptyStats()+['name'=>$hospital,'types'=>array_fill_keys(self::HOSPITAL_TYPES,0),'reviews'=>0,'rated_reviews'=>0,'rating_sum'=>0,'rating_bands'=>['4 - 5'=>0,'3'=>0,'1 - 2'=>0],'months'=>[]];
                self::add($r['hospitals'][$hospital],$status); $r['hospitals'][$hospital]['types'][$type]++;
                $r['hospitals'][$hospital]['months'][$month]=($r['hospitals'][$hospital]['months'][$month]??0)+1;
            }
            if (!empty($staffId) && strtolower($staffName) !== 'not assigned' && strtolower($staffName) !== 'unassigned') {
                $group($r['field_executives'],$staffId,$staffName,$status);
            }
            if (!empty($coordId) && strtolower($coordName) !== 'not recorded' && strtolower($coordName) !== 'unrecorded') {
                $group($r['coordinators'],$coordId,$coordName,$status);
            }
            if ($status==='completed' && $completed && $completed >= $created && $completed<$end) {
                $r['timed_completions']++; $r['_duration_sum']=($r['_duration_sum']??0)+($completed->getTimestamp()-$created->getTimestamp())/3600;
            }
        }
        foreach ($data['profiles'] as $p) {
            $at=self::time($p['created_at']??null);
            if (($p['role']??'')!=='beneficiary' || !$at || $at<$start || $at >= $end) continue;
            $r['beneficiaries']++; $r['months'][$at->format('Y-m')]['beneficiaries']++;
            $missing=array_key_exists('mobile_unavailable_at_registration',$p)?(bool)$p['mobile_unavailable_at_registration']:trim((string)($p['phone']??''))==='';
            if ($missing) { $r['without_mobile']++; $r['months'][$at->format('Y-m')]['without_mobile']++; }
        }
        $ratingSum=0;
        foreach ($data['case_ratings'] as $review) {
            $at=self::time($review['created_at']??null); if (!$at || $at<$start || $at >= $end) continue;
            $hospital=$hospitalName($caseById[$review['case_id']]??$review);
            $rating=is_numeric($review['rating']??null)?(float)$review['rating']:null;
            if ($rating!==null && ($rating<1 || $rating>5)) $rating=null;
            $r['reviews']++; $r['months'][$at->format('Y-m')]['reviews']++;
            if ($rating!==null) { $ratingSum+=$rating; $r['rated_reviews']++; }
            $reviewCase = $caseById[$review['case_id']] ?? $review;
            $reviewType = self::type($reviewCase);
            $isHospitalType = in_array($reviewType, self::HOSPITAL_TYPES, true);
            $isKnownHospital = $isHospitalType && !empty($hospital) && $hospital !== 'Not recorded' && $hospital !== 'Direct / Other Services' && $hospital !== 'Tele-consultation';
            if ($isKnownHospital) {
                if (!isset($r['hospitals'][$hospital])) $r['hospitals'][$hospital]=self::emptyStats()+['name'=>$hospital,'types'=>array_fill_keys(self::HOSPITAL_TYPES,0),'reviews'=>0,'rated_reviews'=>0,'rating_sum'=>0,'rating_bands'=>['4 - 5'=>0,'3'=>0,'1 - 2'=>0],'months'=>[]];
                $h=&$r['hospitals'][$hospital]; $h['reviews']++;
                $h['review_months'][$at->format('Y-m')]=($h['review_months'][$at->format('Y-m')]??0)+1;
                if ($rating!==null) {
                    $h['rating_sum']+=$rating; $h['rated_reviews']++;
                    $h['rating_bands'][$rating>=4?'4 - 5':($rating>=3?'3':'1 - 2')]++;
                }
                unset($h);
            }
            $r['feedback'][]=['date'=>$at->format('d/m/Y H:i'),'request'=>$review['case_id'],'hospital'=>$hospital,'rating'=>$rating,'feedback'=>$review['feedback']??''];
        }
        $r['summary']['completion_rate']=$r['summary']['total']?$r['summary']['completed']/$r['summary']['total']:null;
        foreach ($r['months'] as &$m) $m['completion_rate']=$m['total']?$m['completed']/$m['total']:null;
        unset($m);
        foreach ($r['hospitals'] as &$h) $h['average_rating']=$h['rated_reviews']?round($h['rating_sum']/$h['rated_reviews'],2):null;
        unset($h);
        $r['average_rating']=$r['rated_reviews']?round($ratingSum/$r['rated_reviews'],2):null;
        if ($r['timed_completions']) $r['average_completion_hours']=round($r['_duration_sum']/$r['timed_completions'],2);
        unset($r['_duration_sum']);
        usort($r['attention'],fn($a,$b)=>$b['age_hours']<=>$a['age_hours']);
        foreach (['hospitals','field_executives','coordinators'] as $key) { uasort($r[$key],fn($a,$b)=>$b['total']<=>$a['total']); $r[$key]=array_values($r[$key]); }
        return $r;
    }
}
