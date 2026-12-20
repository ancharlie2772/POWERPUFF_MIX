import 'package:flutter_test/flutter_test.dart';
import 'package:student_consultation_booking_system/main.dart';

void main() {
  testWidgets('Login screen is displayed', (WidgetTester tester) async {
    await tester.pumpWidget(const ConsultationApp());
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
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
  });
}
