# Student Consultation Booking System

A browser-based Flutter web application for student consultation booking.

## Features

- Role-based login for students, lecturers and administrators
- Lecturer consultation slot creation
- Student slot search and filtering
- Consultation booking and cancellation
- Lecturer approval, rejection and completion workflow
- Double-booking prevention for active requests
- Face-to-Face and Online consultation types
- Administrator account management, records and report summaries
- Admin report generation as a downloadable PDF for printing

## Run

```powershell
flutter pub get
flutter run -d chrome --dart-define=AUTH_API_URL=http://localhost/Student%20Consultation%20Booking%20System/api/auth.php
```

## MySQL database (XAMPP)

For a fresh database, import [database/schema.sql](database/schema.sql) using
phpMyAdmin's **Import** tab. It creates the `students`, `lecturers`, `admins`,
`consultation_slots`, `consultation_requests`, `auth_tokens`, and
`consultation_reminders` tables.

If the earlier `users` table already exists, import
[database/migrate_users_to_role_tables.sql](database/migrate_users_to_role_tables.sql)
once instead. It copies each role into its own table, updates the booking
foreign keys, and then removes the old `users` table. Back up the database
before running a migration. After either setup, import
[database/migrate_consultation_persistence.sql](database/migrate_consultation_persistence.sql)
once if the database was created before consultation persistence was added.
Then import
[database/seed_demo_accounts.sql](database/seed_demo_accounts.sql) to add or
reset the local demo accounts and sample consultation data:

| Account | Login ID | Password |
| --- | --- | --- |
| Student A | `290001` | `student123` |
| Student B | `290002` | `student123` |
| Lecturer A | `L001` | `lecturer123` |
| Lecturer B | `L002` | `lecturer123` |
| Lecturer C | `L003` | `lecturer123` |
| Admin | `admin@uum.edu` | `admin123` |

The seed stores password hashes and is safe to re-import for these demo
accounts. It also adds sample slots for all three lecturers and a pending
booking by Student A. These shared demo passwords are for local testing only;
change them before exposing the system outside a local demo.

The Flutter login and registration screens use [api/auth.php](api/auth.php).
XAMPP's PHP needs the `pdo_mysql` extension enabled. The API defaults to the
local XAMPP database with the `root` account and a blank password; configure
`DB_HOST`, `DB_NAME`, `DB_USER`, and `DB_PASSWORD` environment variables if
your local MySQL settings differ. Do not commit real database credentials.

Students register and sign in with their matric number; lecturers use their
staff ID; admins continue to sign in with their email. Passwords are stored as
PHP password hashes. Lecturer self-registration does not verify employment,
so add an institutional verification process before using it in production.

The Flutter app now loads its people, consultation slots, bookings, lecturer
messages, and reminder dismissal state from MySQL through
[api/consultations.php](api/consultations.php). Approving a booking creates
24-hour and 30-minute reminder records for the student and lecturer; delivery
and dismissal timestamps are saved so dismissed reminders are not shown again.
Reminder timing is derived from the approved booking rather than stored as a
separate schedule.
Consultation API requests use short-lived bearer tokens created at login.
GitHub stores the application source and schema, not the live XAMPP database.

## Test

```powershell
flutter test
flutter analyze
```

## Status Workflow

`Pending -> Approved -> Completed`

`Pending -> Rejected`

`Pending or Approved -> Cancelled`

Rejection or cancellation releases the slot. A completed slot remains closed.

## D4 Code and Contributor Evidence

The compulsory D4 implementation is maintained in [lib/main.dart](lib/main.dart), with automated cases in [test/widget_test.dart](test/widget_test.dart) and evidence in [tests/README.md](tests/README.md).

Modified areas:

- Pending, Approved, Completed, Rejected and Cancelled transitions
- Active-slot double-booking prevention and completed-slot closure
- Online meeting-link and Face-to-Face location validation
- Booking topic, schedule and status-change authorization feedback
- Test evidence for successful, invalid and unauthorized workflows

GitHub responsibility is recorded through the file commit history and pull-request authorship. Changes should be committed to a named feature branch and submitted as a pull request so the responsible GitHub account is visible in the repository.