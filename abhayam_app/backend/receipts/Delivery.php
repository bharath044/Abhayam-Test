<?php
declare(strict_types=1);

/** ANT payload follows the public ANT CRM WhatsApp client (multipart attachment;
 * template components include a DOCUMENT header). Provider acceptance is not delivery. */
function antReceiptRequest(array $config, string $path, array $payload, bool $multipart = false): array
{
    if (empty($config['ant_public_key']) || empty($config['ant_secret_key'])) return ['success'=>false,'error'=>'ANT CRM receipt credentials are not configured.'];
    $c = curl_init('https://api.antcrm.co/api/v1/' . $path);
    curl_setopt_array($c, [CURLOPT_POST=>true,CURLOPT_RETURNTRANSFER=>true,CURLOPT_TIMEOUT=>20,CURLOPT_CONNECTTIMEOUT=>5,
        CURLOPT_USERPWD=>$config['ant_public_key'].':'.$config['ant_secret_key'],
        CURLOPT_HTTPHEADER=>$multipart ? ['Accept: application/json'] : ['Content-Type: application/json','Accept: application/json'],
        CURLOPT_POSTFIELDS=>$multipart ? $payload : json_encode($payload)]);
    $raw=curl_exec($c); $code=(int)curl_getinfo($c,CURLINFO_HTTP_CODE); $errno=curl_errno($c); curl_close($c);
    if ($raw === false) return ['success'=>false,'uncertain'=>!in_array($errno,[CURLE_COULDNT_RESOLVE_HOST,CURLE_COULDNT_CONNECT]),'error'=>'ANT CRM connection did not return a confirmed result.'];
    $body=json_decode($raw,true) ?? [];
    return ['success'=>$code>=200 && $code<300 && empty($body['error']) && ($body['success']??true)!==false,
        'data'=>$body, 'error'=>($code>=200 && $code<300 && empty($body['error'])) ? '' : 'ANT CRM rejected receipt (HTTP '.$code.').'];
}

function receiptWhatsAppPayload(array $config, array $receipt): array
{
    $filename=str_replace('/','-',$receipt['receipt_number']).'.pdf';
    if (!empty($config['ant_receipt_template'])) {
        return ['type'=>'template','template'=>$config['ant_receipt_template'],
            'language'=>$config['ant_receipt_language']??'en',
            'template_id'=>$config['ant_receipt_template_id']??'', 'category'=>'UTILITY',
            'components'=>json_encode([
                ['type'=>'header','parameters'=>[['type'=>'document','document'=>['link'=>$receipt['pdf_url'],'filename'=>$filename]]]],
                ['type'=>'body','parameters'=>[
                    ['type'=>'text','text'=>$receipt['donor_name']],
                    ['type'=>'text','text'=>$receipt['receipt_number']],
                    ['type'=>'text','text'=>number_format((int)$receipt['amount_paise']/100,2)],
                ]],
            ]), 'fe_reference_id'=>'receipt-'.$receipt['receipt_sequence']];
    }
    return ['type'=>'document','attachment'=>new CURLStringFile($receipt['pdf'],$filename,'application/pdf'),
        'fe_reference_id'=>'receipt-'.$receipt['receipt_sequence']];
}

function sendReceiptWhatsApp(array $config, array $receipt): array
{
    // Automatic receipts must work outside the customer-service conversation window.
    // Keep them queued until the document-header utility template is approved/configured.
    if (empty($config['ant_receipt_template']) || empty($config['ant_receipt_template_id'])) {
        return ['success'=>false,'error'=>'Configure the approved ANT CRM document receipt template.'];
    }
    $lead=antReceiptRequest($config,'leads/',['client'=>['mobile'=>$receipt['donor_phone'],'first_name'=>$receipt['donor_name']]]);
    $client=$lead['data']['data']['client']['id']??($lead['data']['client']['id']??null);
    if (!$lead['success'] || !$client) return ['success'=>false,'error'=>'ANT CRM recipient could not be resolved.'];
    $response=antReceiptRequest($config,'whatsapp/messages/?client='.rawurlencode((string)$client),receiptWhatsAppPayload($config,$receipt),true);
    $id=$response['data']['data']['message_id']??($response['data']['message_id']??null);
    // No success toast based only on a transport HTTP 200.
    if ($response['success'] && !$id) return ['success'=>false,'uncertain'=>true,'error'=>'ANT CRM returned no message ID; confirm the receipt in CRM before resending.'];
    return ['success'=>$response['success'],'message_id'=>$id,'uncertain'=>$response['uncertain']??false,'error'=>$response['error']??''];
}

function sendReceiptEmail(array $receipt): array
{
    $name=htmlspecialchars($receipt['donor_name'],ENT_QUOTES|ENT_SUBSTITUTE,'UTF-8');
    $number=htmlspecialchars($receipt['receipt_number'],ENT_QUOTES|ENT_SUBSTITUTE,'UTF-8');
    $html='<p>Dear '.$name.',</p><p>Thank you for your donation of INR '.number_format((int)$receipt['amount_paise']/100,2).
        ' to Bhuvana Dharmam Trust.</p><p>Your Abhayam receipt <strong>'.$number.'</strong> is attached as a PDF.</p><p>With gratitude,<br>Abhayam</p>';
    return sendAbhayamMail($receipt['donor_email'],'Abhayam Donation Receipt '.$receipt['receipt_number'],$html,$receipt['donor_name'],
        [['filename'=>str_replace('/','-',$receipt['receipt_number']).'.pdf','content'=>$receipt['pdf']]]);
}
