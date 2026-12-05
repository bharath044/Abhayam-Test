# ANT CRM automatic notifications

## Rollout gate — configuration still required

The default catalog is `verified-templates.json`. An optional
`ANT_WHATSAPP_TEMPLATES_FILE` selects a server-side JSON catalog; inspect the
effective catalog before any later deployment so an older override cannot retain
incorrect mappings. Missing or disabled events return `not_configured`, with no
unrelated template or text fallback. `verified-templates.json` contains the `teleconsult_completed`
event, transcribed from the user's ANT screenshots supplied on 23 September 2026:
`teleconsultation_completed`, ID `1248261011713274`, `UTILITY`, `APPROVED`, `en_US`.
Its five body variables are recipient name, appointment number, doctor, date and
time slot, in that order. The static preview text is transcribed from the rendered
preview; ANT/Meta uses the approved template itself for actual delivery.

The subsequent screenshots also confirm these records and their body order:

| Event | Approved template | ID | Body variables in order |
| --- | --- | --- | --- |
| `teleconsult_cancelled` | `abhayam_teleconsult_cancelled` | `1388696552882781` | Recipient, appointment ID, date, slot, reason |
| `teleconsult_rescheduled` | `abhayam_teleconsult_rescheduled` | `1091133296667163` | Recipient, appointment ID, doctor, date, slot, Meet URL |
| `nominee_case_completed` | `abhayam_nominee_case_discharged` | `1398013109188770` | Recipient, beneficiary, case ID, service, hospital, staff |
| `staff_assigned` | `abhayam_staff_assigned_to_beneficiary` | `2294971697742429` | Recipient, case ID, staff name, staff phone, hospital |
| `staff_case_assigned` | `abhayam_staff_case_assigned` | `1633172841857719` | Recipient, case ID, beneficiary, beneficiary phone, hospital, service |
| `coordinator_request_created` | `abhayam_request_created` | `1407152858185981` | Case ID, beneficiary, beneficiary phone, hospital, service |
| `welcome` | `abhayam_welcome_beneficiary` | `1609873100583893` | Recipient, recipient again, registered phone, membership ID |

ID `1388696552882781` is **cancellation**, not completion. The earlier guessed
mapping was incorrect.

**The verified catalog covers eight events, including both assignment audiences,
welcome, and coordinator allocation alerts. It does not yet cover every automatic
message.** No live send or deployment has been performed to verify this mapping.

`abhayam_request_created` is specifically a coordinator allocation alert. It must
not replace the beneficiary confirmation `abhayam_service_request_created`.
`Events.php` sends the coordinator event only for unassigned new/pending/triggered
cases to active coordinator profiles, once per normalized phone per invocation.
It does not provide cross-request idempotency or automatic delivery retries.

`pending-templates.json` preserves the remaining screenshot details with
`enabled: false`. The sender rejects these even if that file is configured:

- `abhayam_service_request_created`: body order is recipient, case ID, service,
  hospital, date. Need its exact ID. Earlier list row `abhayam_request_crea…`
  has a different prefix; its ID cannot safely be reused.
- `abhayam_teleconsultation_scheduled`: four body variables (recipient, doctor,
  specialty, combined date/time), plus a **Join Google Meet button**. Need
  the approved button type and, if URL, its URL and static/dynamic setting. The
  preview alone does not establish these. Do not substitute a body link or omit
  the button. The event now supplies combined date/time.
- `abhayam_nominee_request_alert`: six variables (recipient, beneficiary, case,
  service, hospital, reason). Its text says the team **has been dispatched**,
  while the existing event fires at request creation before assignment. Needs a
  pre-assignment template or a verified dispatch trigger, and service/reason
  values wired at that trigger. Do not send a false dispatch confirmation.

The 28 September screenshots and pasted text confirm four more bodies, whose
full IDs are still hidden or absent:

| Event | Template awaiting full ID | Body values in order |
| --- | --- | --- |
| `request_created` | `abhayam_service_request_created` | Recipient, case, service, hospital, date |
| `case_completed` | `abhayam_case_completed_feedback` | Recipient, case, hospital, staff |
| `other_service_created` | `abhayam_care_request_submitted` | Recipient, case, service, case, service, date |
| `other_service_completed` | `abhayam_care_service_completed` | Recipient, case, case, service, staff |

Repeated case/service values occupy separate numbered slots in the approved
bodies and must all be supplied. The care-service completion preview's missing
closing parenthesis is preserved rather than silently editing approved text.
Other-service cancellation, ordinary case cancellation, doctor alerts and a
pre-scheduling teleconsult request acknowledgement still need matching approved
templates. A patient teleconsult cancellation template cannot substitute for
these messages.

## Recipient and lifecycle checks (28 September local audit)

- Recipient phones must exactly match a registered case/appointment relationship.
  Beneficiary templates go to its beneficiary, staff allocation to the assigned
  field executive/volunteer, coordinator allocation alerts to active
  coordinator/secretary profiles, and family alerts to linked nominees or
  registered emergency contacts. Unknown/ambiguous references fail closed.
- ANT contact lookup uses exact normalized mobile numbers. Partial phone matches
  and UUID extraction from arbitrary provider errors have been removed.
- Welcome uses the registered beneficiary details. Only provider acceptance with
  a message ID records `welcome_wa_accepted`; a rejected attempt is retryable on
  a later trigger. Unknown outcomes and old `welcome_whatsapp` records require
  delivery review before replay. There is no automatic resend queue.
  Existing installations missing `notifications.type` receive that nullable
  column before the attempt; new installations include it in the table schema.
- Teleconsult WhatsApp follows appointment transitions independently of email
  availability and linked SOS cases. Unchanged saves do not repeat it; date,
  time, doctor or Meet-link changes after scheduling select rescheduling.
- Legacy client lifecycle WhatsApp calls return `server_managed`; the backend
  lifecycle handlers own these sends, preventing client/server duplicates.
- Other-service completion in the app writes `resolved`, which the existing
  case-completion hook handles. Other-service events use their own catalog keys.
- Mail and FCM implementation files were not changed. Existing teleconsult push
  calls remain at their original locations, separated from WhatsApp dispatch.

No deployment or live send was performed. Offline tests establish routing and
payload behavior, not provider acceptance or delivery. General case events do
not yet have durable cross-request deduplication. Review ANT delivery logs before
replaying missed messages, especially historical welcome records.

The old sender sent `type: text` with an extra nested `template` object. This is
still a text message and fails outside the customer service window. It also chose
templates by searching words such as `REQUEST` before `ASSIGNED` or `COMPLETED`.
The new sender receives an explicit event and named values from the action.

## Configuration format

Copy the template's exact `name`, `id` (as a string), `language`, `category`,
`status`, and `components` from ANT. Map each approved placeholder to one of the
event values. This is a **fictional structural example**, not a usable template:

```json
{
  "staff_assigned": {
    "template": {
      "name": "replace_with_verified_approved_name",
      "id": "123",
      "language": "en_US",
      "category": "UTILITY",
      "status": "APPROVED",
      "components": [
        {"type": "BODY", "text": "Dear {{1}}, {{2}} is assigned to request {{3}}."}
      ]
    },
    "bindings": {
      "body": {"1": "recipient_name", "2": "staff_name", "3": "case_number"}
    }
  }
}
```

All events receive `recipient_name` and `recipient_phone` from the sender.
Inspect each `sendAbhayamWhatsApp` call's `values` for its other available fields.

Events wired in PHP and/or Flutter:

- `welcome`, `request_created`, `nominee_request_created`
- `staff_assigned` (beneficiary), `staff_case_assigned` (field executive)
- `case_completed`, `nominee_case_completed`
- `case_cancelled`, `nominee_case_cancelled`, `staff_case_cancelled`, `coordinator_case_cancelled`
- `teleconsult_requested`, `teleconsult_scheduled`, `teleconsult_rescheduled`
- `doctor_teleconsult_scheduled`, `doctor_teleconsult_rescheduled`
- `teleconsult_completed`, `teleconsult_cancelled`
- `donation_receipt` (current receipt-link notification; a PDF document-header
  template needs a separate media sender and is not implemented here)

Not every event is known to have an approved template. Missing events must be
configured with a semantically matching approved template, never an unrelated
request-created template. Text headers, positional/named body variables, static
buttons and dynamic URL buttons are supported. Other component formats fail
explicitly. Do not put a whole arbitrary message in one variable to bypass
template approval.

## Transport and verification

ANT's public web sender uses multipart `type=template`, `template` (name),
`template_id`, `language`, `category`, JSON `components`, JSON `preview_template`.
Source inspected: `https://app.antcrm.co/static/js/424.fd5266cf.chunk.js`.
The backend uses these fields against the existing ANT public messages endpoint.
**Public API acceptance of this format still needs a controlled live check**;
browser UI source alone is not proof of the public API contract.

1. Configure the verified catalog and PHP cURL/CA trust on the correct API host.
2. In a separately authorized rollout, deploy the backend module, API and verified
   catalog together. These current fixes do not require an APK rebuild.
3. With an explicitly selected test recipient, trigger a single assignment
   outside the 24-hour window. Verify ANT recorded a template message, the
   returned message ID, and actual delivery on the recipient's WhatsApp.
4. Repeat the necessary event coverage (beneficiary/staff/completion/teleconsult),
   checking variable order. Avoid retrying an ambiguous request automatically.

`success=true, status=accepted, delivered=false` means ANT accepted the API
request. It does **not** claim delivery. Later Meta rejections must be checked in
ANT delivery status or a separately verified webhook integration. No webhook or
automatic retry queue is installed by this patch. The legacy GET `/whatsapp/test`
route is disabled; opening a link should not send a message to a default number.

Local checks (no messages sent):

```text
php backend/whatsapp/tests.php
php backend/whatsapp/recipient_tests.php
php -l backend/api_v2.php
```

FCM is dispatched before WhatsApp and remains independent of template setup.
