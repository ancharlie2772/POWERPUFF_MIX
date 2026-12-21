import 'dart:ui' show Size;

import 'package:flutter/material.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:student_consultation_booking_system/main.dart';

void main() {
  testWidgets('Login screen is displayed', (WidgetTester tester) async {
    await tester.pumpWidget(const ConsultationApp());
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
  });

  testWidgets('Student can open a consultation request dialog', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const ConsultationApp());

    await tester.enterText(find.byType(TextField).at(0), 'student@uum.edu');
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

  test('Admin report generates a PDF containing consultation data', () async {
    final bytes = await generateConsultationReportPdf(AppState());

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
