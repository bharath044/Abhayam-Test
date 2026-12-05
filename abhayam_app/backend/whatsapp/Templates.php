<?php
// Automated notifications must use an approved template, including inside the
// service window. Never downgrade a failed template to a free-form message.
function abhayamWhatsAppCatalog(): array
{
    $path = getenv('ANT_WHATSAPP_TEMPLATES_FILE');
    if (!$path || !is_readable($path)) {
        $defaultPath = __DIR__ . '/verified-templates.json';
        if (file_exists($defaultPath) && is_readable($defaultPath)) {
            $path = $defaultPath;
        } else {
            throw new RuntimeException('template_configuration_missing');
        }
    }
    $catalog = json_decode(file_get_contents($path), true, 512, JSON_THROW_ON_ERROR);
    if (!is_array($catalog)) throw new RuntimeException('template_configuration_invalid');
    return $catalog;
}

function abhayamTemplatePayload(string $event, array $values, array $catalog): array
{
    $entry = $catalog[$event] ?? null;
    if (!is_array($entry)) throw new RuntimeException('template_event_not_configured');
    if (($entry['enabled'] ?? true) !== true) throw new RuntimeException('template_configuration_incomplete');
    $template = $entry['template'] ?? [];
    if (($template['status'] ?? '') !== 'APPROVED'
        || !preg_match('/^[a-z0-9_]+$/D', $template['name'] ?? '')
        || !preg_match('/^[0-9]+$/D', (string)($template['id'] ?? ''))
        || empty($template['language']) || empty($template['category'])
        || empty($template['components'])
        || !in_array('BODY', array_column($template['components'], 'type'), true)) {
        throw new RuntimeException('template_not_approved_or_incomplete');
    }
    $bindings = $entry['bindings'] ?? [];
    $payloadComponents = [];
    $preview = $template;
    $usedBindings = [];
    $render = function (string $text, string $componentKey) use ($bindings, $values, &$usedBindings): array {
        preg_match_all('/\{\{([a-zA-Z0-9_]+)\}\}/', $text, $matches);
        $slots = array_values(array_unique($matches[1]));
        if ($slots && ctype_digit((string)$slots[0])) {
            sort($slots, SORT_NUMERIC);
            if (array_map('strval', $slots) !== array_map('strval', range(1, count($slots)))) {
                throw new RuntimeException('template_variable_sequence_invalid');
            }
        }
        $mapping = $bindings[$componentKey] ?? [];
        if (count($mapping) !== count($slots)) throw new RuntimeException('template_binding_count_mismatch');
        if ($mapping) $usedBindings[] = $componentKey;
        $parameters = [];
        $replacements = [];
        foreach ($slots as $slot) {
            $key = $mapping[$slot] ?? null;
            if (!is_string($key) || !array_key_exists($key, $values) || !is_scalar($values[$key])) {
                throw new RuntimeException('template_value_missing');
            }
            $value = trim(preg_replace('/\s+/u', ' ', (string)$values[$key]));
            if ($value === '') throw new RuntimeException('template_value_empty');
            $parameter = ['type' => 'text', 'text' => $value];
            if (!ctype_digit((string)$slot)) $parameter['parameter_name'] = (string)$slot;
            $parameters[] = $parameter;
            $replacements['{{' . $slot . '}}'] = $value;
        }
        return [strtr($text, $replacements), $parameters];
    };
    foreach ($template['components'] as $i => $component) {
        $type = strtolower($component['type'] ?? '');
        if ($type === 'body' || $type === 'header') {
            if ($type === 'header' && strtoupper($component['format'] ?? 'TEXT') !== 'TEXT') {
                throw new RuntimeException('template_media_requires_separate_sender');
            }
            [$text, $parameters] = $render($component['text'] ?? '', $type);
            $preview['components'][$i]['text'] = $text;
            if ($parameters) $payloadComponents[] = ['type' => $type, 'parameters' => $parameters];
        } elseif ($type === 'buttons') {
            foreach ($component['buttons'] ?? [] as $j => $button) {
                if (strtoupper($button['type'] ?? '') === 'URL') {
                    [$url, $parameters] = $render($button['url'] ?? '', 'button_' . $j);
                    $preview['components'][$i]['buttons'][$j]['url'] = $url;
                    if ($parameters) $payloadComponents[] = [
                        'type' => 'button', 'sub_type' => 'url', 'index' => (string)$j,
                        'parameters' => $parameters,
                    ];
                } elseif (!in_array(strtoupper($button['type'] ?? ''), ['PHONE_NUMBER', 'QUICK_REPLY'], true)) {
                    throw new RuntimeException('template_button_not_supported');
                }
            }
        } elseif ($type !== 'footer') {
            throw new RuntimeException('template_component_not_supported');
        }
    }
    if (array_diff(array_keys($bindings), $usedBindings)) throw new RuntimeException('template_unused_bindings');
    // ANT's sender uses multipart fields. These two fields contain JSON strings,
    // not a nested Meta Cloud API template object attached to type=text.
    return [
        'type' => 'template',
        'template' => $template['name'],
        'template_id' => (string)$template['id'],
        'language' => $template['language'],
        'category' => $template['category'],
        'components' => json_encode($payloadComponents, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
        'preview_template' => json_encode($preview, JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
    ];
}

function abhayamWhatsAppResult(array $response): array
{
    if (empty($response['success']) && (empty($response['code']) || (int)$response['code'] >= 500)) {
        return ['success' => false, 'status' => 'unknown', 'delivered' => false,
            'error' => 'provider_outcome_unknown'];
    }
    $data = $response['data']['data'] ?? $response['data'] ?? [];
    if (!is_array($data)) $data = [];
    $status = strtolower((string)($data['status'] ?? ''));
    $error = $data['error'] ?? $data['errors'] ?? $response['data']['error'] ?? null;
    if (empty($response['success']) || $error || ($data['success'] ?? true) === false
        || ($response['data']['success'] ?? true) === false
        || in_array($status, ['failed', 'failure', 'error', 'undelivered', 'rejected'], true)) {
        $code = is_array($error) ? ($error['code'] ?? null) : null;
        return ['success' => false, 'status' => 'failed', 'delivered' => false,
            'error' => 'provider_rejected', 'provider_code' => $code,
            'http_code' => $response['code'] ?? null];
    }
    $id = $data['message_id'] ?? $data['id'] ?? null;
    if (!$id) return ['success' => false, 'status' => 'unknown', 'delivered' => false,
        'error' => 'provider_message_id_missing'];
    // HTTP acceptance is not a WhatsApp delivery receipt. Check ANT delivery
    // status/webhooks before reporting delivered or retrying an ambiguous send.
    return ['success' => true, 'status' => 'accepted', 'delivered' => false, 'message_id' => $id];
}
