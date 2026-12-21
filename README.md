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

## Demo Accounts

| Role | Email | Password |
| --- | --- | --- |
| Student | student@uum.edu | student123 |
| Lecturer | lecturer@uum.edu | lecturer123 |
| Admin | admin@uum.edu | admin123 |

## Run

```powershell
flutter pub get
flutter run -d chrome
```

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