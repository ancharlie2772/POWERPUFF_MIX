import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/material.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_consultation_booking_system/auth_api.dart';
import 'package:student_consultation_booking_system/main.dart';

void main() {
  testWidgets('Login screen is displayed', (WidgetTester tester) async {
    await tester.pumpWidget(const ConsultationApp());
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Student matric number'), findsOneWidget);
    expect(find.text('Register a new account'), findsOneWidget);
    expect(find.textContaining('Demo accounts'), findsNothing);
  });

  testWidgets('Student can open a consultation request dialog', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(ConsultationApp(authApi: _studentAuthApi()));

    await tester.enterText(find.byType(TextField).at(0), '290001');
    await tester.enterText(find.byType(TextField).at(1), 'student123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();

    expect(find.text('Request Consultation'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Project discussion');
    await tester.tap(find.text('Submit request'));
    await tester.pumpAndSettle();
    expect(
      find.text('Consultation request submitted with Pending status.'),
      findsOneWidget,
    );
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Student can register an account', (WidgetTester tester) async {
    await tester.pumpWidget(ConsultationApp(authApi: _registrationAuthApi()));
    await tester.ensureVisible(find.text('Register a new account'));
    await tester.tap(find.text('Register a new account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(2), 'New Student');
    await tester.enterText(
      find.byType(TextField).at(3),
      'new.student@example.edu',
    );
    await tester.enterText(find.byType(TextField).at(4), '290099');
    await tester.enterText(find.byType(TextField).at(5), 'secure-password');
    await tester.enterText(find.byType(TextField).at(6), 'secure-password');
    await tester.ensureVisible(find.text('Register').last);
    await tester.tap(find.text('Register').last);
    await tester.pumpAndSettle();

    expect(
      find.text('Registration successful. You can now log in.'),
      findsOneWidget,
    );
  });

  test('Student cannot double book an active slot', () {
    final state = AppState();
    state.login('student2@uum.edu', 'student123');
    final result = state.requestBooking(
      slotId: 'slot-1',
      topic: 'Second booking',
      mode: ConsultationMode.online,
    );
    expect(result, 'This consultation slot is no longer available.');
  });

  test('Pending request follows the allowed status workflow', () {
    final state = AppState();
    state.login('lecturer@uum.edu', 'lecturer123');
    expect(state.canTransition('request-1', BookingStatus.approved), isTrue);
    expect(state.setRequestStatus('request-1', BookingStatus.approved), isTrue);
    expect(state.canTransition('request-1', BookingStatus.completed), isTrue);
    expect(
      state.setRequestStatus('request-1', BookingStatus.completed),
      isTrue,
    );
    expect(state.slotIsActive('slot-1'), isTrue);
  });

  test('Cancellation and rejection release a slot', () {
    final state = AppState();
    state.login('lecturer@uum.edu', 'lecturer123');
    expect(state.setRequestStatus('request-1', BookingStatus.rejected), isTrue);
    expect(state.slotIsActive('slot-1'), isFalse);

    final studentState = AppState();
    studentState.login('student@uum.edu', 'student123');
    expect(
      studentState.requestBooking(
        slotId: 'slot-2',
        topic: 'Project review',
        mode: ConsultationMode.faceToFace,
      ),
      isNull,
    );
    expect(
      studentState.setRequestStatus(
        'request-${studentState.requests.length}',
        BookingStatus.cancelled,
      ),
      isTrue,
    );
    expect(studentState.slotIsActive('slot-2'), isFalse);
  });

  test('Invalid login and missing booking topic are rejected', () {
    final state = AppState();
    expect(state.login('unknown@uum.edu', 'wrong'), isNull);

    state.login('student@uum.edu', 'student123');
    expect(
      state.requestBooking(
        slotId: 'slot-2',
        topic: ' ',
        mode: ConsultationMode.faceToFace,
      ),
      'Topic is required.',
    );
  });

  test('Students cannot request a consultation slot in the past', () {
    final state = AppState();
    state.slots.add(
      ConsultationSlot(
        id: 'past-slot',
        lecturerId: 'lecturer-1',
        date: DateTime.now().subtract(const Duration(days: 1)),
        startTime: '09:00',
        endTime: '09:30',
        mode: ConsultationMode.online,
        meetingLink: 'https://example.com/meeting',
      ),
    );
    state.login('student@uum.edu', 'student123');

    expect(
      state.requestBooking(
        slotId: 'past-slot',
        topic: 'Old slot',
        mode: ConsultationMode.online,
      ),
      'This consultation slot has already passed.',
    );
  });

  test('Slot form validates schedule and consultation details', () {
    final state = AppState();
    state.login('lecturer@uum.edu', 'lecturer123');

    expect(
      state.createSlot(
        date: DateTime(2027, 1, 10),
        startTime: '10:30',
        endTime: '10:00',
        mode: ConsultationMode.online,
        meetingLink: 'https://example.com/meeting',
      ),
      'End time must be after start time.',
    );
    expect(
      state.createSlot(
        date: DateTime(2027, 1, 10),
        startTime: '10:00',
        endTime: '10:30',
        mode: ConsultationMode.faceToFace,
        location: ' ',
      ),
      'A physical location is required.',
    );
    expect(
      state.createSlot(
        date: DateTime(2027, 1, 10),
        startTime: '10:00',
        endTime: '10:30',
        mode: ConsultationMode.online,
        meetingLink: 'not-a-link',
      ),
      'A valid http or https meeting link is required.',
    );
  });

  test('Only the owning student or lecturer can change a request', () {
    final state = AppState();
    state.login('student2@uum.edu', 'student123');
    expect(
      state.setRequestStatus('request-1', BookingStatus.cancelled),
      isFalse,
    );

    state.login('lecturer2@uum.edu', 'lecturer123');
    expect(
      state.setRequestStatus('request-1', BookingStatus.approved),
      isFalse,
    );
  });

  test('Lecturers can publish consultation messages and cancel meetings', () {
    final state = AppState();
    state.login('lecturer@uum.edu', 'lecturer123');

    expect(
      state.updateLecturerMessage(
        'request-1',
        'Postponed to 10:00 AM; please use the same meeting link.',
      ),
      isTrue,
    );
    expect(
      state.requests.first.lecturerMessage,
      'Postponed to 10:00 AM; please use the same meeting link.',
    );
    expect(
      state.setRequestStatus('request-1', BookingStatus.cancelled),
      isTrue,
    );

    state.login('student2@uum.edu', 'student123');
    expect(state.updateLecturerMessage('request-1', 'Not authorized'), isFalse);
  });

  test('Approved meetings trigger 24-hour and 30-minute reminders once', () {
    final state = AppState();
    state.login('lecturer@uum.edu', 'lecturer123');
    expect(state.setRequestStatus('request-1', BookingStatus.approved), isTrue);
    state.login('student@uum.edu', 'student123');
    final start = consultationStart(state.slotById('slot-1'));

    expect(
      state
          .checkUpcomingReminders(
            start
                .subtract(const Duration(hours: 24))
                .add(const Duration(minutes: 1)),
          )
          .single
          .due,
      const Duration(hours: 24),
    );
    expect(
      state.checkUpcomingReminders(
        start.subtract(const Duration(hours: 23, minutes: 58)),
      ),
      isEmpty,
    );
    expect(
      state
          .checkUpcomingReminders(start.subtract(const Duration(minutes: 29)))
          .single
          .due,
      const Duration(minutes: 30),
    );
  });

  test('Calendar event contains both configured reminder alarms', () {
    final state = AppState();
    final event = buildConsultationCalendarEvent(
      request: state.requests.first,
      slot: state.slotById('slot-1'),
      student: state.userById('student-1'),
      lecturer: state.userById('lecturer-1'),
    );

    expect(event, contains('TRIGGER:-P1D'));
    expect(event, contains('TRIGGER:-PT30M'));
    expect(event, contains('https://example.com/meeting-a'));
  });

  test('Admin report generates a PDF containing consultation data', () async {
    final bytes = await generateConsultationReportPdf(AppState());

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}

AuthApi _studentAuthApi() {
  return AuthApi(
    client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['action'], 'login');
      expect(body['role'], 'student');
      expect(body['identifier'], '290001');
      return http.Response(
        jsonEncode({
          'user': {
            'id': 'student-1',
            'name': 'Student A',
            'email': 'student@uum.edu',
            'matric_no': '290001',
            'role': 'student',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

AuthApi _registrationAuthApi() {
  return AuthApi(
    client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['action'], 'register');
      expect(body['role'], 'student');
      expect(body['identifier'], '290099');
      expect(body['email'], 'new.student@example.edu');
      return http.Response(
        jsonEncode({'message': 'Registration successful.'}),
        201,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}
