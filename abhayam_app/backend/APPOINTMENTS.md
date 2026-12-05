# Field executive appointments

The assignment screen can optionally save a future appointment date and time.
Existing immediate/emergency assignments continue without an appointment.

## Storage and deployment

- Deploy the updated `api_v2.php` before the new web build.
- `sos_cases.appointment_at` is nullable `VARCHAR(40)`. Values are UTC ISO 8601
  timestamps ending in `Z`; the app displays and filters in the device's local time.
- New databases receive the column in table creation. Existing databases receive
  it through the targeted, additive migration at the `/sos_cases` route. The
  database account must have ALTER permission for the first request.
- If migrations are managed manually, add the column once before deployment:
  `ALTER TABLE sos_cases ADD COLUMN appointment_at VARCHAR(40) NULL;`
- Assignment and appointment are saved in the same UPDATE. An omitted field
  preserves the existing appointment; explicit null clears it. Invalid/past
  appointment changes return HTTP 422 before any assignment fields are updated.
- Old cases remain unscheduled. They are excluded from Today's appointments.

## User flow

1. Open Assign Field Exec from Dashboard, Assign Cases, or the case detail.
2. Choose appointment date and time, then assign the staff member.
3. Appointment appears on coordinator case cards and the shared case detail.
4. Choose Today's appointments on Dashboard or Assign Cases. This uses the
   appointment calendar date, independently of when the request was created.
   Other status, service, and search filters still apply. On Assign Cases, the
   request-created date controls are hidden while appointment filtering is active.
5. Use Reassign to change/clear a scheduled appointment and save with assignment.

## Verification

Automated tests: `case_appointment_test.dart`, `dashboard_assignment_sync_test.dart`,
`case_edit_store_test.dart`, `case_detail_scroll_refresh_test.dart`.

After deployment, verify with a test case created yesterday but scheduled today:
confirm it appears under Today's appointments, remains saved after reload and
on another login, and disappears from today's filter when moved to tomorrow.
Confirm immediate assignment works with no appointment. Production persistence
requires the backend deployment; a web-only deployment is insufficient.
