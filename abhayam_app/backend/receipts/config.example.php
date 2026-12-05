<?php
// Copy to config.local.php on the server. Never commit live secrets.
return [
    'razorpay_key_id' => getenv('RAZORPAY_KEY_ID') ?: '',
    'razorpay_key_secret' => getenv('RAZORPAY_KEY_SECRET') ?: '',
    'razorpay_webhook_secret' => getenv('RAZORPAY_WEBHOOK_SECRET') ?: '',
    'public_api_url' => getenv('RECEIPT_PUBLIC_API_URL') ?: 'https://app.abhayam.in/api_v2.php',
    'worker_secret' => getenv('RECEIPT_WORKER_SECRET') ?: '',
    'ant_public_key' => getenv('ANT_PUBLIC_KEY') ?: '',
    'ant_secret_key' => getenv('ANT_SECRET_KEY') ?: '',
    'ant_receipt_template' => getenv('ANT_RECEIPT_TEMPLATE') ?: '',
    'ant_receipt_template_id' => getenv('ANT_RECEIPT_TEMPLATE_ID') ?: '',
    'ant_receipt_language' => getenv('ANT_RECEIPT_LANGUAGE') ?: 'en',
];
