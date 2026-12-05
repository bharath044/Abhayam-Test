<?php
final class ReportView {
    const COLORS = ['264653','2A9D8F','E9C46A','E76F51','7E57C2','457B9D'];
    static function e($s): string { return htmlspecialchars((string)$s, ENT_QUOTES | ENT_XML1, 'UTF-8'); }
    static function percent($v): string { return $v===null?'n.a.':number_format($v*100,1).'%'; }
    static function sections(array $r): array {
        $months=array_keys($r['months']); $heads=array_column(array_values($r['months']),'label');
        $sections=[];
        $rows=[];
        foreach (['completed'=>'Completed','pending'=>'Ongoing','cancelled'=>'Cancelled','total'=>'Total Requests'] as $key=>$label) {
            $rows[]=array_merge([$label],array_map(fn($m)=>$m[$key],array_values($r['months'])),[$r['summary'][$key]]);
        }
        $rows[]=array_merge(['Completion Rate'],array_map(fn($m)=>self::percent($m['completion_rate']),array_values($r['months'])),[self::percent($r['summary']['completion_rate'])]);
        $sections[]=['title'=>'Request Status Summary','headers'=>array_merge(['Status'],$heads,['Total']),'rows'=>$rows];
        $rows=[];
        foreach (ReportService::TYPES as $type) $rows[]=array_merge([$type],array_map(fn($m)=>$m['types'][$type],array_values($r['months'])),[$r['types'][$type]]);
        $sections[]=['title'=>'Request Types Summary','headers'=>array_merge(['Request Type'],$heads,['Total']),'rows'=>$rows];
        $cs = $r['category_status'] ?? [];
        $sections[] = [
            'title' => 'Requests Category - Status Distribution',
            'headers' => ['Status', 'OP', 'IP', 'Emergency', 'Others', 'Tel-Cons', 'Total'],
            'rows' => [
                ['Completed', $cs['OP']['completed']??0, $cs['IP']['completed']??0, $cs['Emergency']['completed']??0, $cs['Others']['completed']??0, $cs['Tele-consultation']['completed']??0, $r['summary']['completed']??0],
                ['Ongoing', $cs['OP']['pending']??0, $cs['IP']['pending']??0, $cs['Emergency']['pending']??0, $cs['Others']['pending']??0, $cs['Tele-consultation']['pending']??0, $r['summary']['pending']??0],
                ['Cancelled', $cs['OP']['cancelled']??0, $cs['IP']['cancelled']??0, $cs['Emergency']['cancelled']??0, $cs['Others']['cancelled']??0, $cs['Tele-consultation']['cancelled']??0, $r['summary']['cancelled']??0],
                ['Total Requests', $cs['OP']['total']??0, $cs['IP']['total']??0, $cs['Emergency']['total']??0, $cs['Others']['total']??0, $cs['Tele-consultation']['total']??0, $r['summary']['total']??0],
            ]
        ];
        $sections[]=['title'=>'Request Types @ Hospitals','headers'=>array_merge(['Hospital'],ReportService::HOSPITAL_TYPES,['Total']),
            'rows'=>array_map(function($h){
                $hTypes = [];
                $hTotal = 0;
                foreach (ReportService::HOSPITAL_TYPES as $ht) {
                    $val = (int)($h['types'][$ht] ?? 0);
                    $hTypes[] = $val;
                    $hTotal += $val;
                }
                return array_merge([$h['name']], $hTypes, [$hTotal]);
            },$r['hospitals'])];
        $rows=[];
        foreach (['beneficiaries'=>'Beneficiary Registrations','without_mobile'=>'Without Mobile Numbers','total'=>'Requests','reviews'=>'Reviews'] as $key=>$label) {
            $rows[]=array_merge([$label],array_map(fn($m)=>$m[$key],array_values($r['months'])),[$key==='total'?$r['summary']['total']:$r[$key]]);
        }
        $sections[]=['title'=>'Parameters','headers'=>array_merge(['Parameter'],$heads,['Total']),'rows'=>$rows];
        foreach (['months'=>'Request Distribution @ Hospitals','review_months'=>'Review Distribution @ Hospitals'] as $key=>$title) {
            $sections[]=['title'=>$title,'headers'=>array_merge(['Hospital'],$heads,['Total']),
                'rows'=>array_map(fn($h)=>array_merge([$h['name']],array_map(fn($m)=>$h[$key][$m]??0,$months),[$key==='months'?$h['total']:$h['reviews']]),$r['hospitals'])];
        }
        $sections[]=['title'=>'Hospital-wise Ratings','headers'=>['Hospital','Reviews','Ratings 4-5','Ratings 3-<4','Ratings 1-<3','Average / 5'],
            'rows'=>array_map(fn($h)=>array_merge([$h['name'],$h['reviews']],array_values($h['rating_bands']),[$h['average_rating']??'n.a.']),$r['hospitals'])];
        foreach (['hospitals'=>'Hospital-wise Performance','field_executives'=>'Field Executive-wise Performance','coordinators'=>'Coordinator-wise Performance'] as $key=>$title) {
            $sections[]=['title'=>$title,'headers'=>['Name','Total','Completed','Pending','Cancelled','Completion %'],
                'rows'=>array_map(fn($g)=>[$g['name'],$g['total'],$g['completed'],$g['pending'],$g['cancelled'],self::percent($g['total']?$g['completed']/$g['total']:null)],$r[$key])];
        }
        $sections[]=['title'=>'Completion Time and Activity','headers'=>['Metric','Value'],'rows'=>[
            ['Average completion time (hours)',$r['average_completion_hours']??'n.a.'],['Completed requests with timing captured',$r['timed_completions']],
            ['Completions recorded during period (all received dates)',$r['completed_in_period']],['Average feedback rating / 5',$r['average_rating']??'n.a.']]];
        if (isset($r['previous'])) {
            $rows=[];
            foreach (['total'=>'Total Requests','completed'=>'Completed','pending'=>'Pending','cancelled'=>'Cancelled'] as $key=>$label)
                $rows[]=[$label,$r['previous']['summary'][$key],$r['summary'][$key],$r['summary'][$key]-$r['previous']['summary'][$key]];
            $rows[]=['Completion %',self::percent($r['previous']['summary']['completion_rate']),self::percent($r['summary']['completion_rate']),''];
            $rows[]=['Beneficiary Registrations',$r['previous']['beneficiaries'],$r['beneficiaries'],$r['beneficiaries']-$r['previous']['beneficiaries']];
            $rows[]=['Reviews',$r['previous']['reviews'],$r['reviews'],$r['reviews']-$r['previous']['reviews']];
            $sections[]=['title'=>'Previous Week vs Current Week','headers'=>['Metric','Previous Week','Current Week','Change'],'rows'=>$rows];
        }
        return $sections;
    }
    static function charts(array $r): array {
        $months=array_values($r['months']);
        $first=['title'=>'Requests Overview','categories'=>['Completed','Ongoing','Cancelled','OP','IP','Emergency','Tele-consultation','Others'],'series'=>[]];
        $second=['title'=>'Parameters, Request Distribution & Review Distribution','categories'=>['Beneficiaries','Requests','Reviews'],'series'=>[]];
        foreach ($months as $m) {
            $first['series'][]=['name'=>$m['label'],'values'=>array_merge([$m['completed'],$m['pending'],$m['cancelled']],array_values($m['types']))];
            $second['series'][]=['name'=>$m['label'],'values'=>[$m['beneficiaries'],$m['total'],$m['reviews']]];
        }
        return [$first,$second];
    }
    static function svg(array $chart): string {
        $width=1000; $height=310; $series=$chart['series']; $n=count($chart['categories']);
        $max=1; foreach ($series as $s) $max=max($max,...$s['values']);
        $out='<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="310" viewBox="0 0 1000 310"><rect width="1000" height="310" fill="white"/>';
        $out.='<text x="20" y="22" font-family="Arial" font-size="16" fill="#264653">'.self::e($chart['title']).'</text>';
        for ($i=0;$i<=4;$i++) { $y=245-$i*46; $out.='<line x1="45" y1="'.$y.'" x2="980" y2="'.$y.'" stroke="#E6E6E6"/><text x="3" y="'.($y+4).'" font-size="10">'.round($max*$i/4).'</text>'; }
        $group=930/max(1,$n); $bar=min(32,($group-12)/max(1,count($series)));
        foreach ($chart['categories'] as $i=>$label) {
            foreach ($series as $j=>$s) {
                $v=$s['values'][$i]; $h=184*$v/$max; $x=48+$i*$group+$j*$bar;
                $barW = max(1,$bar-2);
                $out.='<rect x="'.$x.'" y="'.(245-$h).'" width="'.$barW.'" height="'.$h.'" fill="#'.self::COLORS[$j%6].'"/>';
                if ($v > 0) {
                    $centerX = $x + ($barW / 2);
                    $valY = (245 - $h) - 4;
                    $out.='<text x="'.$centerX.'" y="'.$valY.'" font-family="Arial" font-size="10.5" font-weight="bold" text-anchor="middle" fill="#1E293B">'.$v.'</text>';
                }
            }
            $out.='<text x="'.(48+$i*$group).'" y="265" font-family="Arial" font-size="10">'.self::e($label).'</text>';
        }
        foreach ($series as $j=>$s) { $x=45+$j*100; $out.='<rect x="'.$x.'" y="285" width="10" height="10" fill="#'.self::COLORS[$j%6].'"/><text x="'.($x+15).'" y="294" font-size="10">'.self::e($s['name']).'</text>'; }
        return $out.'</svg>';
    }
    static function table(array $headers,array $rows): string {
        $out='<table><thead><tr>'; foreach ($headers as $h) $out.='<th>'.self::e($h).'</th>'; $out.='</tr></thead><tbody>';
        foreach ($rows as $row) { $out.='<tr>'; foreach ($row as $v) $out.='<td>'.self::e($v??'n.a.').'</td>'; $out.='</tr>'; }
        if (!$rows) $out.='<tr><td colspan="'.count($headers).'">No records in this period.</td></tr>';
        return $out.'</tbody></table>';
    }
    static function html(array $r, bool $email=false): string {
        $s=$r['summary']; $title='Abhayam - '.($r['kind']==='daily'?'Daily Activity':($r['kind']==='weekly'?'Weekly Performance':'Monthly')).' Report';
        $out='<html><head><meta charset="utf-8"><style>body{font-family:Arial,sans-serif;color:#264653;font-size:10pt}h1{font-size:18pt;margin:0 0 8px}h2{font-size:12pt;margin:20px 0 8px}p{color:#595959}table{border-collapse:collapse;width:100%;margin:8px 0 18px;table-layout:auto}th{background:#264653;color:white;padding:7px;text-align:left}td{padding:6px;border-bottom:1px solid #ddd;word-wrap:break-word}tr:nth-child(even){background:#f4f8f7}tr{page-break-inside:avoid}.kpi th{background:#2A9D8F}.kpi td{font-size:16pt;font-weight:bold}thead{display:table-header-group}.chart{margin:10px 0}.notes{font-size:9pt;color:#595959}.page-break{page-break-before:always}</style></head><body>';
        $out.='<h1>'.self::e($title).'</h1><p>'.self::e($r['from'].' to '.$r['to']).' (IST). Cutoff: '.self::e($r['cutoff']).'</p><div class="kpi">';
        $out.=self::table(['Total Requests','Completed','Pending','Completion %'],[[$s['total'],$s['completed'],$s['pending'],self::percent($s['completion_rate'])]]).'</div>';
        $out.='<p>Beneficiary registrations: '.$r['beneficiaries'].' | Without mobile: '.$r['without_mobile'].' | Cancelled: '.$s['cancelled'].' | Reviews: '.$r['reviews'].'</p>';
        if ($email) return $out.'<p>Detailed report attached. Requests received in this period are grouped by their recorded status. Long-pending requests across all received dates: '.count($r['attention']).'.</p></body></html>';
        $charts=self::charts($r);
        foreach (self::sections($r) as $i=>$section) {
            if ($i===0 || $i===3) $out.='<div class="chart">'.self::svg($charts[$i===0?0:1]).'</div>';
            $out.='<h2>'.self::e($section['title']).'</h2>'.self::table($section['headers'],$section['rows']);
        }
        if (!empty($r['attention'])) {
            $out.='<div class="page-break"></div>';
            $out.='<h2>Pending Requests Requiring Attention ('.$r['attention_hours'].'+ hours or escalated)</h2>'.self::table(['Request','Received (IST)','Hospital','Type','Field Executive','Coordinator','Age (hours)','Escalated'],array_map(fn($x)=>[$x['number'],$x['received_at'],$x['hospital'],$x['type'],$x['field_executive'],$x['coordinator'],$x['age_hours'],$x['escalated']?'Yes':'No'],$r['attention']));
        }
        if (!empty($r['feedback'])) {
            $out.='<div class="page-break"></div>';
            $out.='<h2>Feedback / Reviews</h2>'.self::table(['Date (IST)','Request','Hospital','Rating / 5','Feedback'],array_map(fn($x)=>array_values($x),$r['feedback']));
        }
        if (!empty($r['requests'])) {
            $out.='<div class="page-break"></div>';
            $out.='<h2>Request Details</h2>'.self::table(['Request','Received (IST)','Hospital','Type','Status','Field Executive','Coordinator'],array_map(fn($x)=>[$x['number'],$x['received_at'],$x['hospital'],$x['type'],$x['status'],$x['field_executive'],$x['coordinator']],$r['requests']));
        }
        foreach ($r['notes'] as $note) $out.='<p class="notes">'.self::e($note).'</p>';
        return $out.'</body></html>';
    }
    static function pdf(array $r): string {
        require_once __DIR__.'/../vendor/autoload.php';
        $tmp=sys_get_temp_dir().'/abhayam-report-pdf'; if (!is_dir($tmp)) mkdir($tmp,0700,true);
        $pdf=new \Mpdf\Mpdf(['tempDir'=>$tmp,'format'=>'A4-L','default_font'=>'dejavusans','margin_left'=>12,'margin_right'=>12,'margin_top'=>12,'margin_bottom'=>15]);
        $pdf->SetTitle('Abhayam Report'); $pdf->SetFooter('Abhayam | '.$r['from'].' to '.$r['to'].' | {PAGENO} / {nbpg}');
        $pdf->WriteHTML(self::html($r)); return $pdf->Output('', 'S');
    }
}
