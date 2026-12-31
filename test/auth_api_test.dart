import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student_consultation_booking_system/auth_api.dart';

void main() {
  test('Student login sends matric number and account role', () async {
    final api = AuthApi(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['action'], 'login');
        expect(body['role'], 'student');
        expect(body['identifier'], '290001');
        return http.Response(
          jsonEncode({
            'token': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
            'user': {
              'id': 'student-3',
              'name': 'Student A',
              'email': 'student@uum.edu',
            },
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);

    final user = await api.login(
      role: 'student',
      identifier: '290001',
      password: 'secure-password',
    );

    expect(user['id'], 'student-3');
    expect(api.hasSession, isTrue);
  });

  test('Registration sends the selected account type and ID', () async {
    final api = AuthApi(
      client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['action'], 'register');
        expect(body['role'], 'lecturer');
        expect(body['identifier'], 'L12345');
        return http.Response(
          jsonEncode({'message': 'Registration successful.'}),
          201,
        );
      }),
    );
    addTearDown(api.close);

    await expectLater(
      api.register(
        role: 'lecturer',
        name: 'Dr. Example',
        email: 'lecturer@example.edu',
        identifier: 'L12345',
        password: 'secure-password',
      ),
      completes,
    );
  });

  test('Login surfaces API errors', () async {
    final api = AuthApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Invalid account ID or password.'}),
          401,
        ),
      ),
    );
    addTearDown(api.close);

    await expectLater(
      api.login(
        role: 'student',
        identifier: 'not-found',
        password: 'wrong-password',
      ),
      throwsA(
        isA<AuthApiException>().having(
          (error) => error.message,
          'message',
          'Invalid account ID or password.',
        ),
      ),
    );
  });
}
