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
  AuthApi({http.Client? client, Uri? endpoint, Uri? consultationEndpoint})
    : _client = client ?? http.Client(),
      _endpoint =
          endpoint ??
          Uri.parse(
            const String.fromEnvironment(
              'AUTH_API_URL',
              defaultValue: 'http://localhost/Student%20Consultation%20Booking%20System/api/auth.php',
            ),
          ),
      _consultationEndpoint =
          consultationEndpoint ??
          (endpoint ??
                  Uri.parse(
                    const String.fromEnvironment(
                      'AUTH_API_URL',
                      defaultValue: 'http://localhost/Student%20Consultation%20Booking%20System/api/auth.php',
                    ),
                  ))
              .resolve('consultations.php');

  final http.Client _client;
  final Uri _endpoint;
  final Uri _consultationEndpoint;
  String? _token;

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
    final token = response['token'];
    if (token is! String || token.isEmpty) {
      throw const AuthApiException(
        'The server did not create an authenticated session.',
      );
    }
    _token = token;
    final user = response['user'];
    if (user is! Map<String, dynamic>) {
      throw const AuthApiException('The server returned an invalid user.');
    }
    return user;
  }

  bool get hasSession => _token != null;

  Future<Map<String, dynamic>> consultationAction(
    Map<String, Object?> body,
  ) async {
    if (_token == null) {
      throw const AuthApiException('Sign in again to continue.');
    }
    return _post(body, authenticated: true);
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

  Future<Map<String, dynamic>> _post(
    Map<String, Object?> body, {
    bool authenticated = false,
  }) async {
    late final http.Response response;
    try {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (authenticated) {
        headers['Authorization'] = 'Bearer $_token';
      }
      response = await _client
          .post(
            authenticated ? _consultationEndpoint : _endpoint,
            headers: headers,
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

  void close() {
    _token = null;
    _client.close();
  }
}
