# Field Executive beneficiary registration

## Deployment

1. Back up the MySQL database and apply `migrations/20261017_field_beneficiaries.sql` before deploying the PHP files. It makes `profiles.phone` nullable while preserving its unique index, and creates enrollment/audit metadata. Both the updated API and its `field_beneficiaries.php` include must be deployed together.
2. Build/deploy the Flutter app with the updated Field Executive, Admin, and Coordinator screens.
3. Smoke-test with real Field Executive and Admin/Coordinator bearer sessions. No production deployment or database migration has been performed by this change.

## Behavior

- Field Executive (including combined Field Executive/Volunteer) dashboards expose Create Beneficiary. Other roles cannot call the new creation endpoint.
- Mobile Number Not Available permits a blank mobile number. A supplied number is always validated. Names are not deduplicated. Server-generated 128-bit random IDs identify each record independently of its name and mobile number.
- Profiles and beneficiary rows are inserted in one transaction. No beneficiary session is issued by staff registration. Missing mobile numbers are stored as SQL NULL, never dummy numbers.
- Admin: Accounts → Field-registered beneficiaries / Add mobile. Coordinator: Add member menu → Field-registered beneficiaries / Add mobile. These users can list records and update a mobile number on the original ID, with a new login password. Existing sessions are revoked on this update.
- These records use password verification, matching the current application's authentication method. They do not introduce SMS OTP. A valid phone and the correct hashed password are required at login; the legacy universal/default-password fallback cannot unlock these records. Staff should communicate the chosen password securely to the beneficiary.
- Records remain in the existing profiles/beneficiaries tables, so existing role-based report counts include them even when phone is NULL.
- Profile/beneficiary API reads now require a bearer session. Non-staff reads require the caller's own ID; writes require an explicit ID and appropriate authorization. New field enrollment identity/mobile/password changes must use the dedicated management endpoint. Registration no longer overwrites existing accounts. Check older clients that relied on unauthenticated profile reads or registration-as-update before rollout.

## Validation

`C:\xampp\php\php.exe backend/tests/field_beneficiaries_test.php` (from the Flutter project directory).

The tests use SQLite with a test-only adapter for MySQL's FOR UPDATE clause. They cover role denial, missing/invalid mobile numbers, same-name records with independent IDs, hashed password verification, mobile conflict handling, stable IDs on update, report visibility, and legacy-write denial. MySQL migration and concurrent transaction behavior require staging verification.
