# ABHAYAM Backend — Node.js + Express + MySQL

REST API with JWT auth (bcrypt passwords), backed by MySQL.

## Prerequisites
- Node.js 18+
- MySQL 8+ running locally (or a connection you can reach)

## Setup

```bash
cd backend
npm install
cp .env.example .env        # then edit DB_PASSWORD etc.
npm run migrate             # creates the `abhayam` DB + all tables
npm run seed                # (optional) hospitals + demo accounts
npm run dev                 # starts http://localhost:4000  (nodemon)
# or: npm start
```

## Demo logins (after seed)
| Role         | Phone       | Password |
|--------------|-------------|----------|
| Admin        | 9111111111  | admin1   |
| Coordinator  | 9000000002  | coord1   |
| Field Exec   | 9500011111  | field1   |
| Volunteer    | 9500022222  | vol1     |
| Beneficiary  | 8870004020  | benef1   |
| Nominee      | 9000000008  | nomin1   |

## API (all JSON; protected routes need `Authorization: Bearer <token>`)

Auth
- `POST /auth/register` `{ phone, password, full_name, role, volunteer_type? }` → `{ token, profile }`
- `POST /auth/login` `{ phone, password }` → `{ token, profile }`
- `GET  /auth/me`

Data
- `GET/PATCH /profiles`, `GET /profiles/:id`
- `GET /beneficiaries/:id`, `PUT /beneficiaries/:id`
- `GET /volunteers`, `PATCH /volunteers/:id`   (assign hospital)
- `GET/POST /hospitals`, `DELETE /hospitals/:id`
- `GET/POST /emergency_contacts`, `GET /nominee_links`
- `GET/POST /sos_cases`, `PATCH /sos_cases/:id`, `GET /case_updates?case_id=`
- `GET/POST /payments`
- `GET/POST /notifications`, `PATCH /notifications/:id/read`

## Notes
- IDs are UUIDs (`CHAR(36)`), generated in Node.
- Registering a **nominee** auto-links to any beneficiary who listed that phone
  as an emergency contact (and vice-versa when a contact is added).
- `sos_cases` auto-generates `REQ-YYYY-NNNN` case numbers.
