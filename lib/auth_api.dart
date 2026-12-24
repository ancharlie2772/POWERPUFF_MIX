import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class AuthApiException implements Exception {
  const AuthApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthApi {
  AuthApi({http.Client? client, Uri? endpoint})
    : _client = client ?? http.Client(),
      _endpoint =
          endpoint ??
          Uri.parse(
            const String.fromEnvironment(
              'AUTH_API_URL',
              defaultValue: 'http://localhost/Student%20Consultation%20Booking%20System/api/auth.php',
            ),
          );

  final http.Client _client;
  final Uri _endpoint;

  Future<Map<String, dynamic>> login({
    required String role,
    required String identifier,
    required String password,
  }) async {
    final response = await _post({
      'action': 'login',
      'role': role,
      'identifier': identifier,
      'password': password,
    });
    final user = response['user'];
    if (user is! Map<String, dynamic>) {
      throw const AuthApiException('The server returned an invalid user.');
    }
    return user;
  }

  Future<void> register({
    required String role,
    required String name,
    required String email,
    required String identifier,
    required String password,
    String? department,
    String? office,
  }) async {
    await _post({
      'action': 'register',
      'role': role,
      'name': name,
      'email': email,
      'identifier': identifier,
      'password': password,
      'department': department,
      'office': office,
    });
  }

  Future<Map<String, dynamic>> _post(Map<String, Object?> body) async {
    late final http.Response response;
    try {
      response = await _client
          .post(
            _endpoint,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
    } on http.ClientException {
      throw const AuthApiException(
        'Could not connect to the XAMPP API. Check that Apache and MySQL are running.',
      );
    } on TimeoutException {
      throw const AuthApiException('The XAMPP API request timed out.');
    }

    late final Map<String, dynamic> responseBody;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected a JSON object.');
      }
      responseBody = decoded;
    } on FormatException {
      throw const AuthApiException(
        'The XAMPP API returned an invalid response. Check the PHP API setup.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = responseBody['message'];
      throw AuthApiException(
        message is String ? message : 'Authentication request failed.',
      );
    }
    return responseBody;
  }

  void close() => _client.close();
}
