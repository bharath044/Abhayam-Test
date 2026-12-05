<?php
// Editing notes or re-saving a record must not replay lifecycle notifications.
if (!function_exists('pushCaseStatusChanged')) {
    function pushCaseStatusChanged(array $before, array $after): bool {
        $old = strtolower(trim((string)($before['status'] ?? '')));
        $new = strtolower(trim((string)($after['status'] ?? '')));
        return $old !== '' && $new !== '' && $old !== $new;
    }
}

function resolveNotificationTitleAndBody(array $notification, string $messageText): array {
    if (!empty($notification['title']) && !empty($notification['body'])) {
        return ['title' => $notification['title'], 'body' => $notification['body']];
    }

    $event = $notification['event'] ?? '';
    $vals = $notification['values'] ?? [];

    switch ($event) {
        case 'staff_assigned':
            $case = $vals['case_number'] ?? 'Request';
            $staff = $vals['staff_name'] ?? 'Medical Staff';
            return [
                'title' => "🏥 Staff Assigned (Case #$case)",
                'body' => "Staff $staff has been assigned to your request #$case."
            ];
        case 'staff_case_assigned':
            $case = $vals['case_number'] ?? 'Request';
            $ben = $vals['beneficiary_name'] ?? 'Beneficiary';
            return [
                'title' => "📋 New Case Assigned (#$case)",
                'body' => "You have been assigned to Case #$case for $ben."
            ];
        case 'request_created':
        case 'sos_alert':
            $case = $vals['case_number'] ?? 'Request';
            return [
                'title' => "🚨 New Request Registered (#$case)",
                'body' => "Your ABHAYAM service request #$case has been registered successfully."
            ];
        case 'nominee_request_created':
            $case = $vals['case_number'] ?? 'Request';
            $ben = $vals['beneficiary_name'] ?? 'Family Member';
            return [
                'title' => "🛡️ Family Alert (Case #$case)",
                'body' => "Service request #$case created for your family member $ben."
            ];
        case 'case_completed':
            $case = $vals['case_number'] ?? 'Request';
            return [
                'title' => "✅ Request Completed (#$case)",
                'body' => "Your ABHAYAM request #$case has been completed successfully."
            ];
        case 'nominee_case_completed':
            $case = $vals['case_number'] ?? 'Request';
            $ben = $vals['beneficiary_name'] ?? 'Family Member';
            return [
                'title' => "✅ Family Request Completed (#$case)",
                'body' => "Request #$case for your family member $ben has been completed."
            ];
        case 'case_cancelled':
            $case = $vals['case_number'] ?? 'Request';
            return [
                'title' => "❌ Request Cancelled (#$case)",
                'body' => "Service request #$case has been cancelled."
            ];
        case 'teleconsult_scheduled':
            $doc = $vals['doctor_name'] ?? 'Doctor';
            return [
                'title' => "🩺 Teleconsultation Scheduled",
                'body' => "Your video consultation with Dr. $doc has been scheduled."
            ];
        case 'teleconsult_completed':
            return [
                'title' => "🩺 Teleconsultation Completed",
                'body' => "Your teleconsultation session has been completed."
            ];
        case 'teleconsult_cancelled':
            return [
                'title' => "❌ Teleconsultation Cancelled",
                'body' => "Your teleconsultation appointment was cancelled."
            ];
        case 'welcome':
            return [
                'title' => "🎉 Welcome to ABHAYAM",
                'body' => "Your ABHAYAM registration is successful. Tap to view your account."
            ];
    }

    $cleanText = trim(strip_tags($messageText));
    $title = 'ABHAYAM Notification';
    // Never classify a notification from words typed into a medical reason or note.
    $eventTitles = [
        'coordinator_request_created' => 'New Care Request',
        'teleconsult_requested' => 'Teleconsultation Requested',
        'teleconsult_rescheduled' => 'Teleconsultation Rescheduled',
        'doctor_teleconsult_scheduled' => 'Teleconsultation Scheduled',
        'doctor_teleconsult_rescheduled' => 'Teleconsultation Rescheduled',
        'nominee_case_cancelled' => 'Family Request Cancelled',
        'staff_case_cancelled' => 'Assigned Request Cancelled',
        'coordinator_case_cancelled' => 'Request Cancelled',
        'donation_receipt' => 'Donation Receipt',
    ];
    $title = $eventTitles[$event] ?? $title;

    $body = mb_strlen($cleanText) > 120 ? mb_substr($cleanText, 0, 117) . '...' : $cleanText;
    return ['title' => $title, 'body' => $body];
}


