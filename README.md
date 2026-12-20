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
