<?php
/** Portable OOXML export, no server-side Office installation or ZIP extension required. */
final class ReportXlsx {
    static function col(int $i): string { $s=''; do { $s=chr(65+$i%26).$s; $i=intdiv($i,26)-1; } while($i>=0); return $s; }
    static function zip(array $files): string {
        $body=''; $directory=''; $offset=0;
        foreach ($files as $name=>$content) {
            $crc=crc32($content); $size=strlen($content); $length=strlen($name);
            $entry=pack('VvvvvvVVVvv',0x04034b50,20,0,0,0,33,$crc,$size,$size,$length,0).$name.$content;
            $directory.=pack('VvvvvvvVVVvvvvvVV',0x02014b50,20,20,0,0,0,33,$crc,$size,$size,$length,0,0,0,0,0,$offset).$name;
            $body.=$entry; $offset+=strlen($entry);
        }
        return $body.$directory.pack('VvvvvVVv',0x06054b50,0,0,count($files),count($files),strlen($directory),strlen($body),0);
    }
    static function sheet(array $rows, bool $drawing=false, bool $isSummary=false, string $sheetName=''): string {
        $colsXml = '<cols><col min="1" max="1" width="38" customWidth="1"/><col min="2" max="40" width="22" customWidth="1"/></cols>';
        if ($sheetName === 'Requests') {
            $colsXml = '<cols><col min="1" max="1" width="16" customWidth="1"/><col min="2" max="2" width="45" customWidth="1"/><col min="3" max="3" width="22" customWidth="1"/><col min="4" max="4" width="35" customWidth="1"/><col min="5" max="5" width="18" customWidth="1"/><col min="6" max="6" width="16" customWidth="1"/><col min="7" max="8" width="25" customWidth="1"/></cols>';
        } elseif ($sheetName === 'Feedback') {
            $colsXml = '<cols><col min="1" max="1" width="22" customWidth="1"/><col min="2" max="2" width="18" customWidth="1"/><col min="3" max="3" width="35" customWidth="1"/><col min="4" max="4" width="14" customWidth="1"/><col min="5" max="5" width="55" customWidth="1"/></cols>';
        } elseif ($sheetName === 'Attention') {
            $colsXml = '<cols><col min="1" max="1" width="16" customWidth="1"/><col min="2" max="2" width="20" customWidth="1"/><col min="3" max="3" width="22" customWidth="1"/><col min="4" max="4" width="35" customWidth="1"/><col min="5" max="5" width="18" customWidth="1"/><col min="6" max="6" width="16" customWidth="1"/><col min="7" max="8" width="25" customWidth="1"/><col min="9" max="10" width="14" customWidth="1"/></cols>';
        }
        $xml='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetViews><sheetView workbookViewId="0" showGridLines="1"/></sheetViews>'.$colsXml.'<sheetData>';
        foreach ($rows as $i=>$row) {
            $rowStyle = $row['style'] ?? 0;
            $rawValues = $row['values'] ?? $row;
            if (!is_array($rawValues)) $rawValues = [$rawValues];
            $values = array_values($rawValues);
            
            // Determine row height
            $ht = 22;
            if ($rowStyle === 4) $ht = 34; // KPI values
            elseif ($rowStyle === 3) $ht = 26; // KPI headers
            elseif ($rowStyle === 2) $ht = 28; // Section titles
            elseif ($rowStyle === 1) $ht = 24; // Table headers
            
            $xml .= '<row r="'.($i+1).'" ht="'.$ht.'" customHeight="1">';
            foreach ($values as $j=>$v) {
                $ref = self::col($j).($i+1);
                
                // Determine cell style:
                $cellStyle = $rowStyle;
                if ($rowStyle === 1) {
                    // Table header: Col A is left-aligned (style 1), Col B+ is centered (style 5)
                    $cellStyle = ($j === 0) ? 1 : 5;
                } elseif ($rowStyle === 3) {
                    // KPI Header: all centered (style 3)
                    $cellStyle = 3;
                } elseif ($rowStyle === 4) {
                    // KPI Value: all centered (style 4)
                    $cellStyle = 4;
                } elseif ($rowStyle === 7) {
                    // Total / Summary row: Col A is left-aligned (style 7), Col B+ is centered (style 8)
                    $cellStyle = ($j === 0) ? 7 : 8;
                } elseif ($rowStyle === 2 || $rowStyle === 9) {
                    // Section title or note
                    $cellStyle = $rowStyle;
                } else {
                    // Regular data row (style 0)
                    if ($isSummary) {
                        $cellStyle = ($j === 0) ? 0 : 6;
                    } else {
                        // Data sheets: Col A left-aligned, other columns centered unless long text
                        $cellStyle = ($j === 0 || strlen((string)$v) > 25) ? 0 : 6;
                    }
                }
                
                if (is_int($v) || is_float($v)) {
                    $xml .= '<c r="'.$ref.'" s="'.$cellStyle.'"><v>'.$v.'</v></c>';
                } else {
                    $xml .= '<c r="'.$ref.'" s="'.$cellStyle.'" t="inlineStr"><is><t xml:space="preserve">'.ReportView::e($v??'n.a.').'</t></is></c>';
                }
            }
            $xml .= '</row>';
        }
        return $xml.'</sheetData><pageMargins left="0.3" right="0.3" top="0.4" bottom="0.4" header="0.2" footer="0.2"/><pageSetup orientation="landscape" paperSize="9" fitToWidth="1" fitToHeight="0"/>'.($drawing?'<drawing r:id="rId1"/>':'').'</worksheet>';
    }
    static function chart(array $chart,int $start): string {
        $xml='<?xml version="1.0" encoding="UTF-8"?><c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>'.ReportView::e($chart['title']).'</a:t></a:r></a:p></c:rich></c:tx></c:title><c:plotArea><c:layout/><c:barChart><c:barDir val="col"/><c:grouping val="clustered"/>';
        $n=count($chart['categories']);
        foreach ($chart['series'] as $j=>$series) {
            $col=self::col($j+1);
            $xml.='<c:ser><c:idx val="'.$j.'"/><c:order val="'.$j.'"/><c:tx><c:v>'.ReportView::e($series['name']).'</c:v></c:tx><c:spPr><a:solidFill><a:srgbClr val="'.ReportView::COLORS[$j%6].'"/></a:solidFill></c:spPr><c:cat><c:strRef><c:f>ChartData!$A$'.($start+1).':$A$'.($start+$n).'</c:f><c:strCache><c:ptCount val="'.$n.'"/>';
            foreach ($chart['categories'] as $i=>$label) $xml.='<c:pt idx="'.$i.'"><c:v>'.ReportView::e($label).'</c:v></c:pt>';
            $xml.='</c:strCache></c:strRef></c:cat><c:val><c:numRef><c:f>ChartData!$'.$col.'$'.($start+1).':$'.$col.'$'.($start+$n).'</c:f><c:numCache><c:formatCode>0</c:formatCode><c:ptCount val="'.$n.'"/>';
            foreach ($series['values'] as $i=>$v) $xml.='<c:pt idx="'.$i.'"><c:v>'.$v.'</c:v></c:pt>';
            $xml.='</c:numCache></c:numRef></c:val></c:ser>';
        }
        return $xml.'<c:axId val="1"/><c:axId val="2"/></c:barChart><c:catAx><c:axId val="1"/><c:scaling><c:orientation val="minMax"/></c:scaling><c:axPos val="b"/><c:crossAx val="2"/><c:tickLblPos val="nextTo"/></c:catAx><c:valAx><c:axId val="2"/><c:scaling><c:orientation val="minMax"/></c:scaling><c:axPos val="l"/><c:majorGridlines/><c:numFmt formatCode="0" sourceLinked="0"/><c:crossAx val="1"/><c:crosses val="autoZero"/></c:valAx></c:plotArea><c:legend><c:legendPos val="b"/></c:legend><c:plotVisOnly val="1"/></c:chart></c:chartSpace>';
    }
    static function build(array $r): string {
        $rows=[
            ['style'=>2,'values'=>['Abhayam - Report: '.$r['from'].' to '.$r['to']]],
            ['style'=>9,'values'=>['Dates in IST. Actual saved records.']],
            [],
            ['style'=>3,'values'=>['Total Requests','Completion Rate','Beneficiaries','Reviews']],
            ['style'=>4,'values'=>[$r['summary']['total'],ReportView::percent($r['summary']['completion_rate']),$r['beneficiaries'],$r['reviews']]],
            [],
            ['style'=>2,'values'=>['1. Request Status Summary, Request Types and Hospitals']]
        ];
        $positions=[7]; for($i=0;$i<18;$i++) $rows[]=[];
        foreach (ReportView::sections($r) as $i=>$section) {
            if ($i===3) {
                $rows[]=[];
                $rows[]=['style'=>2,'values'=>['2. Parameters, Request Distribution and Review Distribution']];
                $positions[]=count($rows);
                for($n=0;$n<18;$n++) $rows[]=[];
            }
            $rows[]=['style'=>2,'values'=>[$section['title']]];
            $rows[]=['style'=>1,'values'=>$section['headers']];
            foreach ($section['rows'] as $row) {
                $firstCol = is_array($row) ? ($row[0] ?? '') : '';
                if (in_array($firstCol, ['Total Requests', 'Completion Rate', 'Requests', 'Beneficiary Registrations', 'Reviews', 'Change'])) {
                    $rows[] = ['style' => 7, 'values' => $row];
                } else {
                    $rows[] = $row;
                }
            }
            $rows[]=[];
        }
        foreach ($r['notes'] as $note) $rows[]=['style'=>9,'values'=>[$note]];
        $sheets=[
            'Report'=>$rows,
            'Requests'=>array_merge([['style'=>1,'values'=>['ID','Request','Received (IST)','Hospital','Type','Status','Field Executive','Coordinator']]],array_map('array_values',$r['requests'])),
            'Feedback'=>array_merge([['style'=>1,'values'=>['Date (IST)','Request','Hospital','Rating / 5','Feedback']]],array_map('array_values',$r['feedback'])),
            'Attention'=>array_merge([['style'=>1,'values'=>['ID','Request','Received (IST)','Hospital','Type','Status','Field Executive','Coordinator','Age (hours)','Escalated']]],array_map(fn($x)=>array_values(array_replace($x,['escalated'=>$x['escalated']?'Yes':'No'])),$r['attention']))
        ];
        $chartRows=[]; $starts=[]; $charts=ReportView::charts($r);
        foreach ($charts as $chart) {
            $starts[]=count($chartRows)+1; $chartRows[]=array_merge(['Category'],array_column($chart['series'],'name'));
            foreach ($chart['categories'] as $i=>$name) $chartRows[]=array_merge([$name],array_map(fn($s)=>$s['values'][$i],$chart['series']));
            $chartRows[]=[];
        }
        $sheets['ChartData']=$chartRows;
        
        $main='http://schemas.openxmlformats.org/spreadsheetml/2006/main';
        $rel='http://schemas.openxmlformats.org/officeDocument/2006/relationships';
        $pkg='http://schemas.openxmlformats.org/package/2006/relationships';
        
        $files=['_rels/.rels'=>'<Relationships xmlns="'.$pkg.'"><Relationship Id="rId1" Type="'.$rel.'/officeDocument" Target="xl/workbook.xml"/></Relationships>'];
        $book='<workbook xmlns="'.$main.'" xmlns:r="'.$rel.'"><sheets>'; $rels='<Relationships xmlns="'.$pkg.'">';
        $types='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>';
        
        $i=0;
        foreach ($sheets as $name=>$sheetRows) {
            $i++;
            $book.='<sheet name="'.$name.'" sheetId="'.$i.'" r:id="rId'.$i.'"/>';
            $rels.='<Relationship Id="rId'.$i.'" Type="'.$rel.'/worksheet" Target="worksheets/sheet'.$i.'.xml"/>';
            $types.='<Override PartName="/xl/worksheets/sheet'.$i.'.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>';
            $files['xl/worksheets/sheet'.$i.'.xml']=self::sheet($sheetRows,$i===1,$i===1,$name);
        }
        $files['xl/workbook.xml']=$book.'</sheets></workbook>';
        $files['xl/_rels/workbook.xml.rels']=$rels.'<Relationship Id="styles" Type="'.$rel.'/styles" Target="styles.xml"/></Relationships>';
        
        // Comprehensive stylesheet with fonts, fills, borders, and proper alignments
        $files['xl/styles.xml'] = '<styleSheet xmlns="'.$main.'">'
            . '<fonts count="6">'
                . '<font><sz val="11"/><name val="Arial"/><color rgb="FF264653"/></font>' // 0: Normal
                . '<font><b/><sz val="11"/><name val="Arial"/><color rgb="FFFFFFFF"/></font>' // 1: Header bold white
                . '<font><b/><sz val="13"/><name val="Arial"/><color rgb="FF264653"/></font>' // 2: Section title 13pt bold
                . '<font><b/><sz val="16"/><name val="Arial"/><color rgb="FF2A9D8F"/></font>' // 3: KPI Value 16pt bold teal
                . '<font><b/><sz val="11"/><name val="Arial"/><color rgb="FF264653"/></font>' // 4: Summary bold
                . '<font><sz val="9"/><name val="Arial"/><color rgb="FF6B7280"/></font>' // 5: Notes/Subtitle
            . '</fonts>'
            . '<fills count="6">'
                . '<fill><patternFill patternType="none"/></fill>' // 0: none
                . '<fill><patternFill patternType="gray125"/></fill>' // 1: gray125
                . '<fill><patternFill patternType="solid"><fgColor rgb="FF264653"/></patternFill></fill>' // 2: dark slate
                . '<fill><patternFill patternType="solid"><fgColor rgb="FF2A9D8F"/></patternFill></fill>' // 3: teal
                . '<fill><patternFill patternType="solid"><fgColor rgb="FFF4F6F8"/></patternFill></fill>' // 4: light card fill
                . '<fill><patternFill patternType="solid"><fgColor rgb="FFE9ECEF"/></patternFill></fill>' // 5: accent gray
            . '</fills>'
            . '<borders count="4">'
                . '<border><left/><right/><top/><bottom/><diagonal/></border>' // 0: none
                . '<border><left style="thin"><color rgb="FFE0E0E0"/></left><right style="thin"><color rgb="FFE0E0E0"/></right><top style="thin"><color rgb="FFE0E0E0"/></top><bottom style="thin"><color rgb="FFE0E0E0"/></bottom><diagonal/></border>' // 1: cell border
                . '<border><left style="thin"><color rgb="FF264653"/></left><right style="thin"><color rgb="FF264653"/></right><top style="thin"><color rgb="FF264653"/></top><bottom style="thin"><color rgb="FF264653"/></bottom><diagonal/></border>' // 2: header border
                . '<border><left style="thin"><color rgb="FF2A9D8F"/></left><right style="thin"><color rgb="FF2A9D8F"/></right><top style="thin"><color rgb="FF2A9D8F"/></top><bottom style="medium"><color rgb="FF2A9D8F"/></bottom><diagonal/></border>' // 3: KPI border
            . '</borders>'
            . '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
            . '<cellXfs count="10">'
                // 0: Normal data cell, Col A (left aligned)
                . '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
                // 1: Table header, Col A (left aligned)
                . '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
                // 2: Section title (left aligned, no border)
                . '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
                // 3: KPI Header (CENTER aligned, teal)
                . '<xf numFmtId="0" fontId="1" fillId="3" borderId="3" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
                // 4: KPI Value (CENTER aligned, 16pt bold teal, light background)
                . '<xf numFmtId="0" fontId="3" fillId="4" borderId="3" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
                // 5: Table header, Col B, C, D... (CENTER aligned)
                . '<xf numFmtId="0" fontId="1" fillId="2" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
                // 6: Data cell, Col B, C, D... Numbers & percentages (CENTER aligned)
                . '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
                // 7: Summary row label, Col A (left aligned, bold, subtle fill)
                . '<xf numFmtId="0" fontId="4" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
                // 8: Summary row data, Col B, C... (CENTER aligned, bold, subtle fill)
                . '<xf numFmtId="0" fontId="4" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
                // 9: Notes / subtitle (left aligned, 9pt gray, no border)
                . '<xf numFmtId="0" fontId="5" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>'
            . '</cellXfs>'
            . '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
            . '</styleSheet>';
            
        $drawing='<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'; $dr='<Relationships xmlns="'.$pkg.'">';
        foreach ($charts as $j=>$chart) {
            $id=$j+1; $row=$positions[$j];
            $drawing.='<xdr:twoCellAnchor><xdr:from><xdr:col>0</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>'.$row.'</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:to><xdr:col>8</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>'.($row+17).'</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to><xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="'.$id.'" name="Chart '.$id.'"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:r="'.$rel.'" r:id="rId'.$id.'"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>';
            $dr.='<Relationship Id="rId'.$id.'" Type="'.$rel.'/chart" Target="../charts/chart'.$id.'.xml"/>';
            $files['xl/charts/chart'.$id.'.xml']=self::chart($chart,$starts[$j]);
            $types.='<Override PartName="/xl/charts/chart'.$id.'.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/>';
        }
        $files['xl/drawings/drawing1.xml']=$drawing.'</xdr:wsDr>';
        $files['xl/drawings/_rels/drawing1.xml.rels']=$dr.'</Relationships>';
        $files['xl/worksheets/_rels/sheet1.xml.rels']='<Relationships xmlns="'.$pkg.'"><Relationship Id="rId1" Type="'.$rel.'/drawing" Target="../drawings/drawing1.xml"/></Relationships>';
        $files['[Content_Types].xml']=$types.'<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/></Types>';
        return self::zip($files);
    }
}
