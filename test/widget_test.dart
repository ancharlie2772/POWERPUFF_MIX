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

  testWidgets('Logging in and out keeps the app scope mounted', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(ConsultationApp(authApi: _studentAuthApi()));

    await tester.enterText(find.byType(TextField).at(0), '290001');
    await tester.enterText(find.byType(TextField).at(1), 'student123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Available Slots'), findsOneWidget);

    AppScope.of(tester.element(find.byType(RoleShell))).logout();
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  test('Demo directory contains two students and all three lecturers', () {
    final state = AppState();

    expect(
      state.users.where((user) => user.role == UserRole.student).length,
      2,
    );
    expect(
      state.users.where((user) => user.role == UserRole.lecturer).length,
      3,
    );
    expect(
      state.slots.map((slot) => slot.lecturerId).toSet(),
      containsAll(['lecturer-1', 'lecturer-2', 'lecturer-3']),
    );
  });

  test('Persisted reminders honor the nearest reminder threshold', () async {
    final start = DateTime(2027, 1, 1, 10);
    final api = AuthApi(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('auth.php')) {
          return http.Response(
            jsonEncode({
              'token': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
              'user': {
                'id': 'student-7',
                'name': 'Student A',
                'email': 'student@uum.edu',
                'role': 'student',
              },
            }),
            200,
          );
        }
        expect(body['action'], 'load');
        return http.Response(
          jsonEncode({
            'users': [
              {
                'id': 'student-7',
                'name': 'Student A',
                'email': 'student@uum.edu',
                'role': 'student',
              },
              {
                'id': 'lecturer-4',
                'name': 'Dr. Lecturer A',
                'email': '',
                'role': 'lecturer',
              },
            ],
            'slots': [
              {
                'id': 'slot-9',
                'lecturer_id': 'lecturer-4',
                'date': '2027-01-01',
                'start_time': '10:00',
                'end_time': '10:30',
                'mode': 'online',
                'meeting_link': 'https://example.com/meeting',
                'location': null,
              },
            ],
            'requests': [
              {
                'id': 'request-8',
                'student_id': 'student-7',
                'slot_id': 'slot-9',
                'topic': 'Project discussion',
                'mode': 'online',
                'status': 'approved',
                'lecturer_message': '',
              },
            ],
            'reminders': [
              {
                'id': '12',
                'request_id': 'request-8',
                'type': '24h',
                'due_at': start
                    .subtract(const Duration(hours: 24))
                    .toIso8601String(),
              },
              {
                'id': '13',
                'request_id': 'request-8',
                'type': '30m',
                'due_at': start
                    .subtract(const Duration(minutes: 30))
                    .toIso8601String(),
              },
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    final login = await api.login(
      role: 'student',
      identifier: '290007',
      password: 'secure-password',
    );
    final state = AppState(authApi: api);
    await state.authenticateUser(
      AppUser(
        id: login['id'] as String,
        name: login['name'] as String,
        email: login['email'] as String,
        password: '',
        role: UserRole.student,
      ),
    );

    final reminders = state.checkUpcomingReminders(
      start.subtract(const Duration(minutes: 10)),
    );

    expect(reminders, hasLength(1));
    expect(reminders.single.id, '13');
    expect(reminders.single.due, const Duration(minutes: 30));
  });

  test(
    'Student is notified when a lecturer message arrives on refresh',
    () async {
      var loadCount = 0;
      final api = AuthApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('auth.php')) {
            return http.Response(
              jsonEncode({
                'token': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
                'user': {
                  'id': 'student-7',
                  'name': 'Student A',
                  'email': 'student@uum.edu',
                  'role': 'student',
                },
              }),
              200,
            );
          }
          loadCount++;
          return http.Response(
            jsonEncode({
              'users': [
                {
                  'id': 'student-7',
                  'name': 'Student A',
                  'email': 'student@uum.edu',
                  'role': 'student',
                },
                {
                  'id': 'lecturer-4',
                  'name': 'Dr. Lecturer A',
                  'email': '',
                  'role': 'lecturer',
                },
              ],
              'slots': [
                {
                  'id': 'slot-9',
                  'lecturer_id': 'lecturer-4',
                  'date': '2027-01-01',
                  'start_time': '10:00',
                  'end_time': '10:30',
                  'mode': 'online',
                  'meeting_link': 'https://example.com/meeting',
                  'location': null,
                },
              ],
              'requests': [
                {
                  'id': 'request-8',
                  'student_id': 'student-7',
                  'slot_id': 'slot-9',
                  'topic': 'Project discussion',
                  'mode': 'online',
                  'status': 'approved',
                  'lecturer_message': loadCount == 1
                      ? ''
                      : 'Please use the updated meeting link.',
                },
              ],
              'reminders': [],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      final login = await api.login(
        role: 'student',
        identifier: '290007',
        password: 'secure-password',
      );
      final state = AppState(authApi: api);
      await state.authenticateUser(
        AppUser(
          id: login['id'] as String,
          name: login['name'] as String,
          email: login['email'] as String,
          password: '',
          role: UserRole.student,
        ),
      );

      await state.refreshPersistedData();

      expect(
        state.takeNotifications(),
        contains(
          'New lecturer message for Project discussion: '
          'Please use the updated meeting link.',
        ),
      );
      expect(
        state.requests.single.lecturerMessage,
        'Please use the updated meeting link.',
      );
    },
  );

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
    await tester.enterText(find.byType(TextField).at(5), 'weakpass');
    await tester.enterText(find.byType(TextField).at(6), 'weakpass');
    await tester.ensureVisible(find.text('Register').last);
    await tester.tap(find.text('Register').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Password must include an uppercase letter, a lowercase letter, a number, and a symbol.',
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).at(5), 'Secure-password1');
    await tester.enterText(find.byType(TextField).at(6), 'Secure-password1');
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
      if (request.url.path.endsWith('auth.php')) {
        expect(body['action'], 'login');
        expect(body['role'], 'student');
        expect(body['identifier'], '290001');
        return http.Response(
          jsonEncode({
            'token': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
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
      }
      if (body['action'] == 'load') {
        final date = DateTime.now()
            .add(const Duration(days: 1))
            .toIso8601String()
            .substring(0, 10);
        return http.Response(
          jsonEncode({
            'users': [
              {
                'id': 'student-1',
                'name': 'Student A',
                'email': 'student@uum.edu',
                'role': 'student',
                'matric_no': '290001',
              },
              {
                'id': 'lecturer-1',
                'name': 'Dr. Lecturer A',
                'email': 'lecturer@uum.edu',
                'role': 'lecturer',
                'staff_id': 'L001',
              },
              {
                'id': 'lecturer-2',
                'name': 'Dr. Lecturer B',
                'email': 'lecturer2@uum.edu',
                'role': 'lecturer',
                'staff_id': 'L002',
              },
              {
                'id': 'lecturer-3',
                'name': 'Dr. Lecturer C',
                'email': 'lecturer3@uum.edu',
                'role': 'lecturer',
                'staff_id': 'L003',
              },
            ],
            'slots': [
              {
                'id': 'slot-1',
                'lecturer_id': 'lecturer-1',
                'date': date,
                'start_time': '09:00',
                'end_time': '09:30',
                'mode': 'online',
                'location': null,
                'meeting_link': 'https://example.com/meeting-a',
              },
              {
                'id': 'slot-2',
                'lecturer_id': 'lecturer-1',
                'date': date,
                'start_time': '14:00',
                'end_time': '14:30',
                'mode': 'faceToFace',
                'location': 'Room B-12',
                'meeting_link': null,
              },
            ],
            'requests': [
              {
                'id': 'request-1',
                'student_id': 'student-1',
                'slot_id': 'slot-1',
                'topic': 'Project requirements',
                'mode': 'online',
                'status': 'pending',
                'lecturer_message': '',
              },
            ],
            'reminders': [],
          }),
          200,
        );
      }
      expect(request.headers['authorization'], startsWith('Bearer '));
      expect(body['action'], 'request_create');
      return http.Response(
        jsonEncode({
          'request': {
            'id': 'request-2',
            'student_id': 'student-1',
            'slot_id': body['slot_id'],
            'topic': body['topic'],
            'mode': body['mode'],
            'status': 'pending',
            'lecturer_message': '',
          },
        }),
        201,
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
