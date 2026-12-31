import 'dart:typed_data';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'auth_api.dart';
import 'calendar_download.dart';

const _brandRed = Color(0xFFC1121F);
const _deepRed = Color(0xFF78000B);
const _softRed = Color(0xFFFFE7E8);

String? _passwordValidationError(String password) {
  if (password.length < 8) {
    return 'Password must be at least 8 characters.';
  }
  if (!RegExp(r'[A-Z]').hasMatch(password) ||
      !RegExp(r'[a-z]').hasMatch(password) ||
      !RegExp(r'[0-9]').hasMatch(password) ||
      !RegExp(r'[^A-Za-z0-9\s]').hasMatch(password)) {
    return 'Password must include an uppercase letter, a lowercase letter, a number, and a symbol.';
  }
  return null;
}

void main() {
  runApp(const ConsultationApp());
}

enum UserRole { student, lecturer, admin }

enum BookingStatus { pending, approved, rejected, completed, cancelled }

enum ConsultationMode { faceToFace, online }

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
    required this.role,
    this.matricNo,
    this.staffId,
    this.department,
    this.office,
  });

  final String id;
  final String name;
  final String email;
  final String password;
  final UserRole role;
  final String? matricNo;
  final String? staffId;
  final String? department;
  final String? office;
}

class ConsultationSlot {
  ConsultationSlot({
    required this.id,
    required this.lecturerId,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.mode,
    this.location,
    this.meetingLink,
  });

  final String id;
  final String lecturerId;
  final DateTime date;
  final String startTime;
  final String endTime;
  final ConsultationMode mode;
  final String? location;
  final String? meetingLink;
}

class ConsultationRequest {
  ConsultationRequest({
    required this.id,
    required this.studentId,
    required this.slotId,
    required this.topic,
    required this.mode,
    required this.status,
    this.lecturerMessage = '',
  });

  final String id;
  final String studentId;
  final String slotId;
  final String topic;
  final ConsultationMode mode;
  BookingStatus status;
  String lecturerMessage;
}

class AppState extends ChangeNotifier {
  AppState({AuthApi? authApi}) : authApi = authApi ?? AuthApi() {
    _seedData();
  }

  final AuthApi authApi;
  final List<AppUser> users = [];
  final List<ConsultationSlot> slots = [];
  final List<ConsultationRequest> requests = [];
  final List<String> _notifications = [];
  final Set<String> _shownReminderIds = {};
  final List<ReminderRecord> _reminderRecords = [];
  bool _databaseBacked = false;
  String? _lastSyncError;
  AppUser? currentUser;

  Future<void> authenticateUser(AppUser user) async {
    final snapshot = await authApi.consultationAction({'action': 'load'});
    final loadedUsers = _usersFromDatabase(snapshot['users']);
    final loadedSlots = _slotsFromDatabase(snapshot['slots']);
    final loadedRequests = _requestsFromDatabase(snapshot['requests']);
    final loadedReminders = _remindersFromDatabase(snapshot['reminders']);
    if (!loadedUsers.any((item) => item.id == user.id)) {
      loadedUsers.add(user);
    }
    users
      ..clear()
      ..addAll(loadedUsers);
    slots
      ..clear()
      ..addAll(loadedSlots);
    requests
      ..clear()
      ..addAll(loadedRequests);
    _reminderRecords
      ..clear()
      ..addAll(loadedReminders);
    currentUser = users.firstWhere((item) => item.id == user.id);
    _databaseBacked = true;
    _lastSyncError = null;
    notifyListeners();
  }

  Future<void> refreshPersistedData() async {
    if (!_databaseBacked) return;
    try {
      final snapshot = await authApi.consultationAction({'action': 'load'});
      final loadedUsers = _usersFromDatabase(snapshot['users']);
      final loadedSlots = _slotsFromDatabase(snapshot['slots']);
      final loadedRequests = _requestsFromDatabase(snapshot['requests']);
      final loadedReminders = _remindersFromDatabase(snapshot['reminders']);
      final userId = currentUser?.id;
      if (userId == null) return;
      if (!loadedUsers.any((item) => item.id == userId)) {
        throw const FormatException(
          'The signed-in account was not returned by the server.',
        );
      }
      final previousMessages = {
        for (final request in requests) request.id: request.lecturerMessage,
      };
      final signedInUser = currentUser!;
      if (signedInUser.role == UserRole.student) {
        for (final request in loadedRequests) {
          final previousMessage = previousMessages[request.id] ?? '';
          if (request.studentId == signedInUser.id &&
              request.lecturerMessage.isNotEmpty &&
              request.lecturerMessage != previousMessage) {
            _notifications.add(
              'New lecturer message for ${request.topic}: '
              '${request.lecturerMessage}',
            );
          }
        }
      }
      users
        ..clear()
        ..addAll(loadedUsers);
      slots
        ..clear()
        ..addAll(loadedSlots);
      requests
        ..clear()
        ..addAll(loadedRequests);
      _reminderRecords
        ..clear()
        ..addAll(loadedReminders);
      currentUser = users.firstWhere((item) => item.id == userId);
      _lastSyncError = null;
      notifyListeners();
    } on AuthApiException catch (error) {
      if (_lastSyncError == error.message) return;
      _lastSyncError = error.message;
      _notifications.add('Database refresh failed: ${error.message}');
      notifyListeners();
    } on FormatException catch (error) {
      if (_lastSyncError == error.message) return;
      _lastSyncError = error.message;
      _notifications.add('Database refresh failed: ${error.message}');
      notifyListeners();
    }
  }

  List<AppUser> _usersFromDatabase(Object? data) {
    if (data is! List) {
      throw const FormatException('Invalid user data from the server.');
    }
    return data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid user data from the server.');
      }
      return AppUser(
        id: item['id'] as String,
        name: item['name'] as String,
        email: item['email'] as String,
        password: '',
        role: UserRole.values.byName(item['role'] as String),
        matricNo: item['matric_no'] as String?,
        staffId: item['staff_id'] as String?,
        department: item['department'] as String?,
        office: item['office'] as String?,
      );
    }).toList();
  }

  List<ConsultationSlot> _slotsFromDatabase(Object? data) {
    if (data is! List) {
      throw const FormatException('Invalid slot data from the server.');
    }
    return data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid slot data from the server.');
      }
      return ConsultationSlot(
        id: item['id'] as String,
        lecturerId: item['lecturer_id'] as String,
        date: DateTime.parse(item['date'] as String),
        startTime: item['start_time'] as String,
        endTime: item['end_time'] as String,
        mode: ConsultationMode.values.byName(item['mode'] as String),
        location: item['location'] as String?,
        meetingLink: item['meeting_link'] as String?,
      );
    }).toList();
  }

  List<ConsultationRequest> _requestsFromDatabase(Object? data) {
    if (data is! List) {
      throw const FormatException('Invalid consultation data from the server.');
    }
    return data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException(
          'Invalid consultation data from the server.',
        );
      }
      return ConsultationRequest(
        id: item['id'] as String,
        studentId: item['student_id'] as String,
        slotId: item['slot_id'] as String,
        topic: item['topic'] as String,
        mode: ConsultationMode.values.byName(item['mode'] as String),
        status: BookingStatus.values.byName(item['status'] as String),
        lecturerMessage: item['lecturer_message'] as String? ?? '',
      );
    }).toList();
  }

  List<ReminderRecord> _remindersFromDatabase(Object? data) {
    if (data is! List) {
      throw const FormatException('Invalid reminder data from the server.');
    }
    return data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid reminder data from the server.');
      }
      return ReminderRecord(
        id: item['id'] as String,
        requestId: item['request_id'] as String,
        type: item['type'] as String,
        dueAt: DateTime.parse(item['due_at'] as String),
        deliveredAt: item['delivered_at'] == null
            ? null
            : DateTime.parse(item['delivered_at'] as String),
      );
    }).toList();
  }

  void _seedData() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    users.addAll([
      AppUser(
        id: 'student-1',
        name: 'Student A',
        email: 'student@uum.edu',
        password: 'student123',
        role: UserRole.student,
        matricNo: '290001',
      ),
      AppUser(
        id: 'student-2',
        name: 'Student B',
        email: 'student2@uum.edu',
        password: 'student123',
        role: UserRole.student,
        matricNo: '290002',
      ),
      AppUser(
        id: 'lecturer-1',
        name: 'Dr. Lecturer A',
        email: 'lecturer@uum.edu',
        password: 'lecturer123',
        role: UserRole.lecturer,
        staffId: 'L001',
        department: 'SOC',
        office: 'B13',
      ),
      AppUser(
        id: 'lecturer-2',
        name: 'Dr. Lecturer B',
        email: 'lecturer2@uum.edu',
        password: 'lecturer123',
        role: UserRole.lecturer,
        staffId: 'L002',
        department: 'SOC',
        office: 'B14',
      ),
      AppUser(
        id: 'lecturer-3',
        name: 'Dr. Lecturer C',
        email: 'lecturer3@uum.edu',
        password: 'lecturer123',
        role: UserRole.lecturer,
        staffId: 'L003',
        department: 'SOC',
        office: 'B15',
      ),
      AppUser(
        id: 'admin-1',
        name: 'System Admin',
        email: 'admin@uum.edu',
        password: 'admin123',
        role: UserRole.admin,
      ),
    ]);
    slots.addAll([
      ConsultationSlot(
        id: 'slot-1',
        lecturerId: 'lecturer-1',
        date: tomorrow,
        startTime: '09:00',
        endTime: '09:30',
        mode: ConsultationMode.online,
        meetingLink: 'https://example.com/meeting-a',
      ),
      ConsultationSlot(
        id: 'slot-2',
        lecturerId: 'lecturer-1',
        date: tomorrow.add(const Duration(days: 1)),
        startTime: '14:00',
        endTime: '14:30',
        mode: ConsultationMode.faceToFace,
        location: 'Room B-12',
      ),
      ConsultationSlot(
        id: 'slot-3',
        lecturerId: 'lecturer-2',
        date: tomorrow.add(const Duration(days: 2)),
        startTime: '11:00',
        endTime: '11:30',
        mode: ConsultationMode.faceToFace,
        location: 'Room C-03',
      ),
      ConsultationSlot(
        id: 'slot-4',
        lecturerId: 'lecturer-3',
        date: tomorrow.add(const Duration(days: 3)),
        startTime: '10:00',
        endTime: '10:30',
        mode: ConsultationMode.online,
        meetingLink: 'https://example.com/meeting-c',
      ),
    ]);
    requests.add(
      ConsultationRequest(
        id: 'request-1',
        studentId: 'student-1',
        slotId: 'slot-1',
        topic: 'Project requirements',
        mode: ConsultationMode.online,
        status: BookingStatus.pending,
      ),
    );
  }

  AppUser? login(String email, String password) {
    for (final user in users) {
      if (user.email.toLowerCase() == email.trim().toLowerCase() &&
          user.password == password) {
        currentUser = user;
        notifyListeners();
        return user;
      }
    }
    return null;
  }

  void logout() {
    currentUser = null;
    notifyListeners();
  }

  String? createSlot({
    required DateTime date,
    required String startTime,
    required String endTime,
    required ConsultationMode mode,
    String? location,
    String? meetingLink,
  }) {
    if (currentUser?.role != UserRole.lecturer) {
      return 'Only lecturers can create slots.';
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDate = DateTime(date.year, date.month, date.day);
    if (selectedDate.isBefore(today)) {
      return 'Slot date cannot be in the past.';
    }
    if (startTime.compareTo(endTime) >= 0) {
      return 'End time must be after start time.';
    }
    if (mode == ConsultationMode.faceToFace &&
        (location == null || location.trim().isEmpty)) {
      return 'A physical location is required.';
    }
    if (mode == ConsultationMode.online &&
        (meetingLink == null || meetingLink.trim().isEmpty)) {
      return 'A meeting link is required.';
    }
    if (mode == ConsultationMode.online) {
      final uri = Uri.tryParse(meetingLink!.trim());
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'http' && uri.scheme != 'https')) {
        return 'A valid http or https meeting link is required.';
      }
    }
    slots.add(
      ConsultationSlot(
        id: 'slot-${slots.length + 1}',
        lecturerId: currentUser!.id,
        date: date,
        startTime: startTime,
        endTime: endTime,
        mode: mode,
        location: location?.trim(),
        meetingLink: meetingLink?.trim(),
      ),
    );
    notifyListeners();
    return null;
  }

  Future<String?> createSlotPersisted({
    required DateTime date,
    required String startTime,
    required String endTime,
    required ConsultationMode mode,
    String? location,
    String? meetingLink,
  }) async {
    try {
      final response = await authApi.consultationAction({
        'action': 'slot_create',
        'date': date.toIso8601String().substring(0, 10),
        'start_time': startTime,
        'end_time': endTime,
        'mode': mode.name,
        'location': location,
        'meeting_link': meetingLink,
      });
      final slot = _slotsFromDatabase([response['slot']]).single;
      slots.add(slot);
      notifyListeners();
      return null;
    } on AuthApiException catch (error) {
      return error.message;
    }
  }

  bool slotIsActive(String slotId) => requests.any(
    (request) =>
        request.slotId == slotId &&
        (request.status == BookingStatus.pending ||
            request.status == BookingStatus.approved ||
            request.status == BookingStatus.completed),
  );

  String? requestBooking({
    required String slotId,
    required String topic,
    required ConsultationMode mode,
  }) {
    if (currentUser?.role != UserRole.student) {
      return 'Only students can make bookings.';
    }
    if (topic.trim().isEmpty) {
      return 'Topic is required.';
    }
    if (!slots.any((slot) => slot.id == slotId)) {
      return 'The selected consultation slot does not exist.';
    }
    if (slotIsActive(slotId)) {
      return 'This consultation slot is no longer available.';
    }
    final slot = slots.firstWhere((item) => item.id == slotId);
    if (!consultationStart(slot).isAfter(DateTime.now())) {
      return 'This consultation slot has already passed.';
    }
    if (slot.mode != mode) {
      return 'Please select the consultation type offered for this slot.';
    }
    requests.add(
      ConsultationRequest(
        id: 'request-${requests.length + 1}',
        studentId: currentUser!.id,
        slotId: slotId,
        topic: topic.trim(),
        mode: mode,
        status: BookingStatus.pending,
      ),
    );
    notifyListeners();
    return null;
  }

  Future<String?> requestBookingPersisted({
    required String slotId,
    required String topic,
    required ConsultationMode mode,
  }) async {
    try {
      final response = await authApi.consultationAction({
        'action': 'request_create',
        'slot_id': slotId,
        'topic': topic,
        'mode': mode.name,
      });
      requests.add(_requestsFromDatabase([response['request']]).single);
      notifyListeners();
      return null;
    } on AuthApiException catch (error) {
      return error.message;
    }
  }

  bool canTransition(String requestId, BookingStatus nextStatus) {
    final status = requests.firstWhere((item) => item.id == requestId).status;
    switch (status) {
      case BookingStatus.pending:
        return nextStatus == BookingStatus.approved ||
            nextStatus == BookingStatus.rejected ||
            nextStatus == BookingStatus.cancelled;
      case BookingStatus.approved:
        return nextStatus == BookingStatus.completed ||
            nextStatus == BookingStatus.cancelled;
      case BookingStatus.rejected:
      case BookingStatus.completed:
      case BookingStatus.cancelled:
        return false;
    }
  }

  bool setRequestStatus(String requestId, BookingStatus status) {
    final matches = requests.where((item) => item.id == requestId);
    if (matches.isEmpty) return false;
    final request = matches.first;
    final slotMatches = slots.where((item) => item.id == request.slotId);
    if (slotMatches.isEmpty) return false;
    final slot = slotMatches.first;

    if (status == BookingStatus.cancelled) {
      final isStudentOwner =
          currentUser?.role == UserRole.student &&
          request.studentId == currentUser!.id;
      final isLecturerOwner =
          currentUser?.role == UserRole.lecturer &&
          slot.lecturerId == currentUser!.id;
      if (!isStudentOwner && !isLecturerOwner) {
        return false;
      }
    } else {
      if (currentUser?.role != UserRole.lecturer ||
          slot.lecturerId != currentUser!.id) {
        return false;
      }
    }

    if (!canTransition(requestId, status)) return false;
    request.status = status;
    _notifications.add(
      'Consultation status updated to ${statusLabel(status)}.',
    );
    notifyListeners();
    return true;
  }

  Future<bool> setRequestStatusPersisted(
    String requestId,
    BookingStatus status,
  ) async {
    try {
      final response = await authApi.consultationAction({
        'action': 'request_status',
        'request_id': requestId,
        'status': status.name,
      });
      if (status == BookingStatus.approved) {
        _reminderRecords.addAll(_remindersFromDatabase(response['reminders']));
      }
      final request = requests.firstWhere((item) => item.id == requestId);
      request.status = status;
      _notifications.add(
        'Consultation status updated to ${statusLabel(status)}.',
      );
      notifyListeners();
      return true;
    } on AuthApiException catch (error) {
      _notifications.add(error.message);
      notifyListeners();
      return false;
    }
  }

  bool updateLecturerMessage(String requestId, String message) {
    final matches = requests.where((item) => item.id == requestId);
    if (matches.isEmpty || currentUser?.role != UserRole.lecturer) {
      return false;
    }
    final request = matches.first;
    final slotMatches = slots.where((item) => item.id == request.slotId);
    if (slotMatches.isEmpty ||
        slotMatches.first.lecturerId != currentUser!.id) {
      return false;
    }
    request.lecturerMessage = message.trim();
    _notifications.add(
      request.lecturerMessage.isEmpty
          ? 'Lecturer message cleared.'
          : 'Lecturer message updated for ${userById(request.studentId).name}.',
    );
    notifyListeners();
    return true;
  }

  Future<bool> updateLecturerMessagePersisted(
    String requestId,
    String message,
  ) async {
    try {
      final response = await authApi.consultationAction({
        'action': 'request_message',
        'request_id': requestId,
        'message': message.trim(),
      });
      requests.firstWhere((item) => item.id == requestId).lecturerMessage =
          response['message'] as String;
      notifyListeners();
      return true;
    } on AuthApiException catch (error) {
      _notifications.add(error.message);
      notifyListeners();
      return false;
    }
  }

  List<String> takeNotifications() {
    final notifications = List<String>.of(_notifications);
    _notifications.clear();
    return notifications;
  }

  List<UpcomingReminder> checkUpcomingReminders(DateTime now) {
    final user = currentUser;
    if (user == null) return const [];
    final reminders = <UpcomingReminder>[];
    if (_databaseBacked) {
      for (final record in _reminderRecords) {
        if (record.dueAt.isAfter(now)) continue;
        final matchingRequests = requests.where(
          (request) => request.id == record.requestId,
        );
        if (matchingRequests.isEmpty ||
            matchingRequests.first.status != BookingStatus.approved) {
          continue;
        }
        final matchingSlots = slots.where(
          (slot) => slot.id == matchingRequests.first.slotId,
        );
        if (matchingSlots.isEmpty) continue;
        final slot = matchingSlots.first;
        final remaining = consultationStart(slot).difference(now);
        if (!remaining.isNegative &&
            remaining > Duration.zero &&
            remaining <= const Duration(minutes: 30)) {
          if (record.type != '30m') continue;
        } else if (remaining > const Duration(minutes: 30) &&
            remaining <= const Duration(hours: 24)) {
          if (record.type != '24h') continue;
        } else {
          continue;
        }
        if (user.id != matchingRequests.first.studentId &&
            user.id != slot.lecturerId) {
          continue;
        }
        reminders.add(
          UpcomingReminder(
            id: record.id,
            request: matchingRequests.first,
            slot: slot,
            due: record.type == '24h'
                ? const Duration(hours: 24)
                : const Duration(minutes: 30),
          ),
        );
      }
      return reminders;
    }
    for (final request in requests) {
      if (request.status != BookingStatus.approved) continue;
      final matchingSlots = slots.where((slot) => slot.id == request.slotId);
      if (matchingSlots.isEmpty) continue;
      final slot = matchingSlots.first;
      if (request.studentId != user.id && slot.lecturerId != user.id) continue;
      final start = consultationStart(slot);
      if (!start.isAfter(now)) continue;
      final remaining = start.difference(now);
      final due = remaining <= const Duration(minutes: 30)
          ? const Duration(minutes: 30)
          : remaining <= const Duration(hours: 24)
          ? const Duration(hours: 24)
          : null;
      if (due == null) continue;
      final reminderId = '${user.id}:${request.id}:${due.inMinutes}';
      if (_shownReminderIds.add(reminderId)) {
        reminders.add(
          UpcomingReminder(
            id: reminderId,
            request: request,
            slot: slot,
            due: due,
          ),
        );
      }
    }
    return reminders;
  }

  Future<void> dismissReminder(String reminderId) async {
    if (!_databaseBacked) return;
    await authApi.consultationAction({
      'action': 'reminder_dismiss',
      'reminder_id': reminderId,
    });
    _reminderRecords.removeWhere((record) => record.id == reminderId);
  }

  Future<void> markReminderDelivered(String reminderId) async {
    if (!_databaseBacked) return;
    try {
      final response = await authApi.consultationAction({
        'action': 'reminder_delivered',
        'reminder_id': reminderId,
      });
      final deliveredAt = DateTime.parse(response['delivered_at'] as String);
      final index = _reminderRecords.indexWhere(
        (record) => record.id == reminderId,
      );
      if (index >= 0) {
        final record = _reminderRecords[index];
        _reminderRecords[index] = ReminderRecord(
          id: record.id,
          requestId: record.requestId,
          type: record.type,
          dueAt: record.dueAt,
          deliveredAt: deliveredAt,
        );
      }
    } on AuthApiException catch (error) {
      _notifications.add(
        'Reminder delivery could not be saved: ${error.message}',
      );
      notifyListeners();
    }
  }

  String? addAccount({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    String? matricNo,
    String? staffId,
    String? department,
    String? office,
  }) {
    if (currentUser?.role != UserRole.admin) {
      return 'Admin access is required.';
    }
    if (name.trim().isEmpty || email.trim().isEmpty || password.isEmpty) {
      return 'Name, email and password are required.';
    }
    if (users.any(
      (user) => user.email.toLowerCase() == email.trim().toLowerCase(),
    )) {
      return 'An account with this email already exists.';
    }
    users.add(
      AppUser(
        id: '${role.name}-${users.length + 1}',
        name: name.trim(),
        email: email.trim(),
        password: password,
        role: role,
        matricNo: matricNo?.trim(),
        staffId: staffId?.trim(),
        department: department?.trim(),
        office: office?.trim(),
      ),
    );
    notifyListeners();
    return null;
  }

  Future<String?> addAccountPersisted({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    String? matricNo,
    String? staffId,
    String? department,
    String? office,
  }) async {
    try {
      final response = await authApi.consultationAction({
        'action': 'account_create',
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'role': role.name,
        'identifier': role == UserRole.student ? matricNo : staffId,
        'department': department,
        'office': office,
      });
      final loadedUser = _usersFromDatabase([response['user']]).single;
      users.add(loadedUser);
      notifyListeners();
      return null;
    } on AuthApiException catch (error) {
      return error.message;
    }
  }

  AppUser userById(String id) => users.firstWhere((user) => user.id == id);
  ConsultationSlot slotById(String id) =>
      slots.firstWhere((slot) => slot.id == id);
}

class UpcomingReminder {
  const UpcomingReminder({
    required this.id,
    required this.request,
    required this.slot,
    required this.due,
  });

  final String id;
  final ConsultationRequest request;
  final ConsultationSlot slot;
  final Duration due;
}

class ReminderRecord {
  const ReminderRecord({
    required this.id,
    required this.requestId,
    required this.type,
    required this.dueAt,
    required this.deliveredAt,
  });

  final String id;
  final String requestId;
  final String type;
  final DateTime dueAt;
  final DateTime? deliveredAt;
}

DateTime consultationStart(ConsultationSlot slot) {
  final time = slot.startTime.split(':');
  return DateTime(
    slot.date.year,
    slot.date.month,
    slot.date.day,
    int.parse(time[0]),
    int.parse(time[1]),
  );
}

String _icsEscape(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(',', r'\,')
    .replaceAll(';', r'\;')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n');

String _icsDate(DateTime value) =>
    '${value.toUtc().year.toString().padLeft(4, '0')}'
    '${value.toUtc().month.toString().padLeft(2, '0')}'
    '${value.toUtc().day.toString().padLeft(2, '0')}T'
    '${value.toUtc().hour.toString().padLeft(2, '0')}'
    '${value.toUtc().minute.toString().padLeft(2, '0')}'
    '${value.toUtc().second.toString().padLeft(2, '0')}Z';

String buildConsultationCalendarEvent({
  required ConsultationRequest request,
  required ConsultationSlot slot,
  required AppUser student,
  required AppUser lecturer,
}) {
  final start = consultationStart(slot);
  final end = DateTime(
    slot.date.year,
    slot.date.month,
    slot.date.day,
    int.parse(slot.endTime.split(':')[0]),
    int.parse(slot.endTime.split(':')[1]),
  );
  final location = slot.mode == ConsultationMode.faceToFace
      ? slot.location ?? ''
      : slot.meetingLink ?? '';
  final description = [
    'Student: ${student.name}',
    'Lecturer: ${lecturer.name}',
    'Topic: ${request.topic}',
    if (request.lecturerMessage.isNotEmpty)
      'Lecturer update: ${request.lecturerMessage}',
    if (slot.mode == ConsultationMode.online && slot.meetingLink != null)
      'Meeting link: ${slot.meetingLink}',
  ].join(r'\n');
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Student Consultation Booking System//EN',
    'CALSCALE:GREGORIAN',
    'BEGIN:VEVENT',
    'UID:${_icsEscape(request.id)}@consultations.local',
    'DTSTAMP:${_icsDate(DateTime.now())}',
    'DTSTART:${_icsDate(start)}',
    'DTEND:${_icsDate(end)}',
    'SUMMARY:${_icsEscape('Consultation with ${lecturer.name}')}',
    'DESCRIPTION:${_icsEscape(description)}',
    if (location.isNotEmpty) 'LOCATION:${_icsEscape(location)}',
    'BEGIN:VALARM',
    'ACTION:DISPLAY',
    'DESCRIPTION:Consultation reminder',
    'TRIGGER:-P1D',
    'END:VALARM',
    'BEGIN:VALARM',
    'ACTION:DISPLAY',
    'DESCRIPTION:Consultation reminder',
    'TRIGGER:-PT30M',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
    '',
  ].join('\r\n');
}

class ConsultationApp extends StatefulWidget {
  const ConsultationApp({super.key, this.authApi});

  final AuthApi? authApi;

  @override
  State<ConsultationApp> createState() => _ConsultationAppState();
}

class _ConsultationAppState extends State<ConsultationApp> {
  late final AppState state = AppState(authApi: widget.authApi);

  @override
  void dispose() {
    state.authApi.close();
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Student Consultation Booking System',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _brandRed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFFFF8F7),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Color(0xFF292124),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 1,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFF0E6E6)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE7DADA)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _brandRed, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _brandRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _brandRed,
            side: const BorderSide(color: _brandRed),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
      ),
      home: AnimatedBuilder(
        animation: state,
        builder: (context, _) => AppScope(
          state: state,
          child: state.currentUser == null
              ? const LoginPage()
              : RoleShell(user: state.currentUser!),
        ),
      ),
    );
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final identifierController = TextEditingController();
  final passwordController = TextEditingController();
  UserRole role = UserRole.student;
  bool working = false;
  String? error;

  @override
  void dispose() {
    identifierController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_deepRed, _brandRed, Color(0xFFFFF1F1)],
            stops: [0, 0.38, 1],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Card(
              elevation: 14,
              shadowColor: _deepRed.withValues(alpha: 0.28),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_brandRed, _deepRed],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.4),
                              ),
                            ),
                            child: const Icon(
                              Icons.school_rounded,
                              size: 30,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Student Consultation\nBooking System',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Plan your next conversation with confidence.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Welcome back',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sign in to manage your consultations.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: const Color(0xFF716568)),
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<UserRole>(
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Account type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: UserRole.student,
                          child: Text('Student'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.lecturer,
                          child: Text('Lecturer'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.admin,
                          child: Text('Admin'),
                        ),
                      ],
                      onChanged: working
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  role = value;
                                  identifierController.clear();
                                  error = null;
                                });
                              }
                            },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: identifierController,
                      decoration: InputDecoration(
                        labelText: role == UserRole.student
                            ? 'Student matric number'
                            : role == UserRole.lecturer
                            ? 'Lecturer staff ID'
                            : 'Admin email',
                        border: const OutlineInputBorder(),
                        prefixIcon: Icon(
                          role == UserRole.admin
                              ? Icons.email_outlined
                              : Icons.badge_outlined,
                        ),
                      ),
                      keyboardType: role == UserRole.admin
                          ? TextInputType.emailAddress
                          : TextInputType.text,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      role == UserRole.student
                          ? 'Use your student matric number.'
                          : role == UserRole.lecturer
                          ? 'Use your lecturer staff ID.'
                          : 'Use your admin email address.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      onSubmitted: (_) => _login(state),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: working ? null : () => _login(state),
                      child: working
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Log in'),
                    ),
                    const SizedBox(height: 8),
                    if (role != UserRole.admin)
                      TextButton(
                        onPressed: working
                            ? null
                            : () => _openRegistration(state),
                        child: const Text('Register a new account'),
                      ),
                    if (role == UserRole.admin)
                      Text(
                        'Admin access',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _login(AppState state) async {
    if (identifierController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      setState(() => error = 'Enter your account ID and password.');
      return;
    }

    setState(() {
      working = true;
      error = null;
    });
    try {
      final result = await state.authApi.login(
        role: role.name,
        identifier: identifierController.text.trim(),
        password: passwordController.text,
      );
      await state.authenticateUser(
        AppUser(
          id: result['id'] as String,
          name: result['name'] as String,
          email: result['email'] as String,
          password: '',
          role: role,
          matricNo: result['matric_no'] as String?,
          staffId: result['staff_id'] as String?,
          department: result['department'] as String?,
          office: result['office'] as String?,
        ),
      );
    } on AuthApiException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } on FormatException catch (_) {
      if (mounted) {
        setState(
          () => error = 'The server returned incomplete consultation data.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _openRegistration(AppState state) async {
    await showDialog<void>(
      context: context,
      builder: (context) => RegistrationDialog(authApi: state.authApi),
    );
  }
}

class RegistrationDialog extends StatefulWidget {
  const RegistrationDialog({super.key, required this.authApi});

  final AuthApi authApi;

  @override
  State<RegistrationDialog> createState() => _RegistrationDialogState();
}

class _RegistrationDialogState extends State<RegistrationDialog> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final identifierController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final departmentController = TextEditingController();
  final officeController = TextEditingController();
  UserRole role = UserRole.student;
  bool working = false;
  String? error;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    identifierController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    departmentController.dispose();
    officeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final identifierLabel = role == UserRole.student
        ? 'Student matric number'
        : 'Lecturer staff ID';
    return AlertDialog(
      title: const Text('Register account'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<UserRole>(
                initialValue: role,
                decoration: const InputDecoration(
                  labelText: 'Account type',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: UserRole.student,
                    child: Text('Student'),
                  ),
                  DropdownMenuItem(
                    value: UserRole.lecturer,
                    child: Text('Lecturer'),
                  ),
                ],
                onChanged: working
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            role = value;
                            error = null;
                          });
                        }
                      },
              ),
              const SizedBox(height: 12),
              _registrationField(nameController, 'Full name'),
              const SizedBox(height: 12),
              _registrationField(
                emailController,
                'Email',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              _registrationField(identifierController, identifierLabel),
              const SizedBox(height: 12),
              _registrationField(
                passwordController,
                'Password',
                obscureText: true,
                helperText:
                    'At least 8 characters, with uppercase and lowercase '
                    'letters, a number, and a symbol.',
              ),
              const SizedBox(height: 12),
              _registrationField(
                confirmPasswordController,
                'Confirm password',
                obscureText: true,
              ),
              const SizedBox(height: 12),
              _registrationField(departmentController, 'Department (optional)'),
              if (role == UserRole.lecturer) ...[
                const SizedBox(height: 12),
                _registrationField(officeController, 'Office (optional)'),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: working ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: working ? null : _register,
          child: working
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Register'),
        ),
      ],
    );
  }

  Widget _registrationField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool obscureText = false,
    String? helperText,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Future<void> _register() async {
    if (nameController.text.trim().isEmpty ||
        emailController.text.trim().isEmpty ||
        identifierController.text.trim().isEmpty ||
        passwordController.text.isEmpty) {
      setState(() => error = 'Complete all required fields.');
      return;
    }
    final passwordError = _passwordValidationError(passwordController.text);
    if (passwordError != null) {
      setState(() => error = passwordError);
      return;
    }
    if (passwordController.text != confirmPasswordController.text) {
      setState(() => error = 'Passwords do not match.');
      return;
    }

    setState(() {
      working = true;
      error = null;
    });
    try {
      await widget.authApi.register(
        role: role.name,
        name: nameController.text.trim(),
        email: emailController.text.trim(),
        identifier: identifierController.text.trim(),
        password: passwordController.text,
        department: departmentController.text.trim(),
        office: role == UserRole.lecturer ? officeController.text.trim() : null,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration successful. You can now log in.'),
        ),
      );
    } on AuthApiException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } finally {
      if (mounted) setState(() => working = false);
    }
  }
}

class RoleShell extends StatefulWidget {
  const RoleShell({super.key, required this.user});

  final AppUser user;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int selectedIndex = 0;
  AppState? _listenedState;
  Timer? _reminderTimer;
  bool _showingReminder = false;
  bool _checkingReminders = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (_listenedState == state) return;
    _listenedState?.removeListener(_onStateChanged);
    _listenedState = state..addListener(_onStateChanged);
    _reminderTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkUpcomingReminders(state);
    });
    _reminderTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkUpcomingReminders(state),
    );
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    _listenedState?.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final state = _listenedState;
    if (state == null) return;
    final messages = state.takeNotifications();
    if (messages.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      for (final message in messages) {
        messenger?.showSnackBar(SnackBar(content: Text(message)));
      }
    });
  }

  Future<void> _checkUpcomingReminders(AppState state) async {
    if (!mounted || _showingReminder || _checkingReminders) return;
    _checkingReminders = true;
    try {
      await state.refreshPersistedData();
      if (!mounted) return;
      final reminders = state.checkUpcomingReminders(DateTime.now());
      if (reminders.isEmpty) return;
      _showingReminder = true;
      try {
        for (final reminder in reminders) {
          if (!mounted) break;
          await state.markReminderDelivered(reminder.id);
          if (!mounted) break;
          final lecturer = state.userById(reminder.slot.lecturerId);
          final student = state.userById(reminder.request.studentId);
          final isStudent = state.currentUser?.role == UserRole.student;
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(Icons.notifications_active_outlined),
              title: Text(
                reminder.due == const Duration(hours: 24)
                    ? 'Consultation tomorrow'
                    : 'Consultation starting soon',
              ),
              content: Text(
                '${isStudent ? lecturer.name : student.name}\n'
                '${dateLabel(reminder.slot.date)} at ${reminder.slot.startTime}\n'
                'Topic: ${reminder.request.topic}',
              ),
              actions: [
                TextButton(
                  onPressed: () async {
                    try {
                      await state.dismissReminder(reminder.id);
                      if (context.mounted) Navigator.pop(context);
                    } on AuthApiException catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error.message)));
                      }
                    }
                  },
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          );
        }
      } finally {
        _showingReminder = false;
      }
    } finally {
      _checkingReminders = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final destinations = _destinationsForRole(widget.user.role);
    if (selectedIndex >= destinations.length) selectedIndex = 0;

    final wide = MediaQuery.sizeOf(context).width >= 820;
    final content = Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_brandRed, _deepRed],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.school_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 11),
            Text(
              wide ? 'Consultation Portal' : 'Consultation',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: wide
                ? OutlinedButton.icon(
                    onPressed: state.logout,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: Text(widget.user.name),
                  )
                : IconButton(
                    onPressed: state.logout,
                    tooltip: 'Sign out (${widget.user.name})',
                    icon: const Icon(Icons.logout_rounded),
                  ),
          ),
        ],
      ),
      drawer: wide
          ? null
          : NavigationDrawer(
              selectedIndex: selectedIndex,
              onDestinationSelected: (index) =>
                  setState(() => selectedIndex = index),
              children: destinations
                  .map(
                    (item) => NavigationDrawerDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: selectedIndex,
              labelType: NavigationRailLabelType.all,
              backgroundColor: Colors.white,
              indicatorColor: _softRed,
              onDestinationSelected: (index) =>
                  setState(() => selectedIndex = index),
              destinations: destinations
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
          Expanded(child: destinations[selectedIndex].page),
        ],
      ),
    );
    return content;
  }

  List<_Destination> _destinationsForRole(UserRole role) {
    switch (role) {
      case UserRole.student:
        return const [
          _Destination(
            icon: Icons.calendar_month_outlined,
            selectedIcon: Icons.calendar_month,
            label: 'Available Slots',
            page: AvailableSlotsPage(),
          ),
          _Destination(
            icon: Icons.description_outlined,
            selectedIcon: Icons.description,
            label: 'My Requests',
            page: StudentRequestsPage(),
          ),
        ];
      case UserRole.lecturer:
        return const [
          _Destination(
            icon: Icons.add_circle_outline,
            selectedIcon: Icons.add_circle,
            label: 'Create Slot',
            page: CreateSlotPage(),
          ),
          _Destination(
            icon: Icons.inbox_outlined,
            selectedIcon: Icons.inbox,
            label: 'Manage Requests',
            page: LecturerRequestsPage(),
          ),
          _Destination(
            icon: Icons.event_available_outlined,
            selectedIcon: Icons.event_available,
            label: 'Upcoming',
            page: LecturerUpcomingPage(),
          ),
        ];
      case UserRole.admin:
        return const [
          _Destination(
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard,
            label: 'Dashboard',
            page: AdminDashboardPage(),
          ),
          _Destination(
            icon: Icons.people_outline,
            selectedIcon: Icons.people,
            label: 'Accounts',
            page: AdminAccountsPage(),
          ),
          _Destination(
            icon: Icons.article_outlined,
            selectedIcon: Icons.article,
            label: 'Records',
            page: AdminRecordsPage(),
          ),
          _Destination(
            icon: Icons.assessment_outlined,
            selectedIcon: Icons.assessment,
            label: 'Reports',
            page: AdminReportsPage(),
          ),
        ];
    }
  }
}

class _Destination {
  const _Destination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.page,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final Widget page;
}

String modeLabel(ConsultationMode mode) =>
    mode == ConsultationMode.online ? 'Online' : 'Face-to-Face';

String statusLabel(BookingStatus status) {
  switch (status) {
    case BookingStatus.pending:
      return 'Pending';
    case BookingStatus.approved:
      return 'Approved';
    case BookingStatus.rejected:
      return 'Rejected';
    case BookingStatus.completed:
      return 'Completed';
    case BookingStatus.cancelled:
      return 'Cancelled';
  }
}

String dateLabel(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

class PageScaffold extends StatelessWidget {
  const PageScaffold({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_brandRed, _deepRed],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -12,
                      top: -25,
                      child: Icon(
                        Icons.calendar_month_rounded,
                        size: 132,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: const Text(
                            'CONSULTATION PORTAL',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Plan your sessions and stay in the loop.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class AvailableSlotsPage extends StatefulWidget {
  const AvailableSlotsPage({super.key});

  @override
  State<AvailableSlotsPage> createState() => _AvailableSlotsPageState();
}

class _AvailableSlotsPageState extends State<AvailableSlotsPage> {
  String lecturerFilter = 'All';
  DateTime? dateFilter;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lecturers = state.users
        .where((user) => user.role == UserRole.lecturer)
        .toList();
    var slots = state.slots
        .where((slot) => !state.slotIsActive(slot.id))
        .toList();
    if (lecturerFilter != 'All') {
      slots = slots.where((slot) => slot.lecturerId == lecturerFilter).toList();
    }
    if (dateFilter != null) {
      slots = slots
          .where(
            (slot) =>
                slot.date.year == dateFilter!.year &&
                slot.date.month == dateFilter!.month &&
                slot.date.day == dateFilter!.day,
          )
          .toList();
    }

    return PageScaffold(
      title: 'Available Slots',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  initialValue: lecturerFilter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Lecturer',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'All',
                      child: Text('All lecturers'),
                    ),
                    ...lecturers.map(
                      (lecturer) => DropdownMenuItem(
                        value: lecturer.id,
                        child: Text(lecturer.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => lecturerFilter = value!),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: dateFilter ?? DateTime.now(),
                    firstDate: DateTime(2025),
                    lastDate: DateTime(2030),
                  );
                  if (date != null) setState(() => dateFilter = date);
                },
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  dateFilter == null ? 'Select date' : dateLabel(dateFilter!),
                ),
              ),
              if (dateFilter != null)
                TextButton(
                  onPressed: () => setState(() => dateFilter = null),
                  child: const Text('Clear date'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (slots.isEmpty)
            const Card(
              child: ListTile(
                title: Text('No available slots match your filters.'),
              ),
            )
          else
            ...slots.map((slot) {
              final lecturer = state.userById(slot.lecturerId);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(lecturer.name.characters.first),
                  ),
                  title: Text(lecturer.name),
                  subtitle: Text(
                    '${dateLabel(slot.date)}  |  ${slot.startTime}-${slot.endTime}\n${modeLabel(slot.mode)}  |  ${slot.mode == ConsultationMode.online ? slot.meetingLink : slot.location}',
                  ),
                  isThreeLine: true,
                  trailing: FilledButton(
                    onPressed: () => _openRequest(context, slot),
                    child: const Text('Request'),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  void _openRequest(BuildContext context, ConsultationSlot slot) {
    final state = AppScope.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => RequestDialog(slot: slot, state: state),
    );
  }
}

class RequestDialog extends StatefulWidget {
  const RequestDialog({super.key, required this.slot, required this.state});

  final ConsultationSlot slot;
  final AppState state;

  @override
  State<RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<RequestDialog> {
  final topicController = TextEditingController();
  String? error;
  bool working = false;

  @override
  void dispose() {
    topicController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final lecturer = state.userById(widget.slot.lecturerId);
    return AlertDialog(
      title: const Text('Request Consultation'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${lecturer.name}  |  ${dateLabel(widget.slot.date)}'),
            Text(
              '${widget.slot.startTime}-${widget.slot.endTime}  |  ${modeLabel(widget.slot.mode)}',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: topicController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Topic',
                border: OutlineInputBorder(),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: working
              ? null
              : () async {
                  setState(() => working = true);
                  final result = await state.requestBookingPersisted(
                    slotId: widget.slot.id,
                    topic: topicController.text,
                    mode: widget.slot.mode,
                  );
                  if (!context.mounted) return;
                  setState(() => working = false);
                  if (result != null) {
                    setState(() => error = result);
                  } else {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Consultation request submitted with Pending status.',
                        ),
                      ),
                    );
                  }
                },
          child: const Text('Submit request'),
        ),
      ],
    );
  }
}

class StudentRequestsPage extends StatelessWidget {
  const StudentRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final requests = state.requests
        .where((request) => request.studentId == state.currentUser!.id)
        .toList();

    return PageScaffold(
      title: 'My Requests',
      child: requests.isEmpty
          ? const Card(
              child: ListTile(title: Text('No consultation requests yet.')),
            )
          : Column(
              children: requests.map((request) {
                final slot = state.slotById(request.slotId);
                final lecturer = state.userById(slot.lecturerId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lecturer.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${dateLabel(slot.date)}  |  ${slot.startTime}-${slot.endTime}',
                              ),
                              Text('Topic: ${request.topic}'),
                              Text('Type: ${modeLabel(request.mode)}'),
                              Text(
                                request.mode == ConsultationMode.online
                                    ? 'Meeting link: ${slot.meetingLink ?? '-'}'
                                    : 'Location: ${slot.location ?? '-'}',
                              ),
                              if (request.lecturerMessage.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _softRed,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.info_outline,
                                        size: 18,
                                        color: _brandRed,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Lecturer update: ${request.lecturerMessage}',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          children: [
                            Chip(label: Text(statusLabel(request.status))),
                            if (request.status == BookingStatus.approved)
                              OutlinedButton.icon(
                                onPressed: () => _downloadCalendarEvent(
                                  context,
                                  request,
                                  slot,
                                  state.currentUser!,
                                  lecturer,
                                ),
                                icon: const Icon(Icons.event_available),
                                label: const Text('Calendar'),
                              ),
                            if (request.status == BookingStatus.pending ||
                                request.status == BookingStatus.approved)
                              TextButton(
                                onPressed: () =>
                                    state.setRequestStatusPersisted(
                                      request.id,
                                      BookingStatus.cancelled,
                                    ),
                                child: const Text('Cancel'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class CreateSlotPage extends StatefulWidget {
  const CreateSlotPage({super.key});

  @override
  State<CreateSlotPage> createState() => _CreateSlotPageState();
}

class _CreateSlotPageState extends State<CreateSlotPage> {
  DateTime date = DateTime.now().add(const Duration(days: 1));
  String startTime = '09:00';
  String endTime = '09:30';
  ConsultationMode mode = ConsultationMode.online;
  final locationController = TextEditingController();
  final linkController = TextEditingController();
  String? message;

  @override
  void dispose() {
    locationController.dispose();
    linkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageScaffold(
      title: 'Create Consultation Slot',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final value = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2030),
                        );
                        if (value != null) setState(() => date = value);
                      },
                      icon: const Icon(Icons.calendar_today),
                      label: Text(dateLabel(date)),
                    ),
                    _TimeField(
                      label: 'Start time',
                      value: startTime,
                      onChanged: (value) => setState(() => startTime = value),
                    ),
                    _TimeField(
                      label: 'End time',
                      value: endTime,
                      onChanged: (value) => setState(() => endTime = value),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<ConsultationMode>(
                  initialValue: mode,
                  decoration: const InputDecoration(
                    labelText: 'Consultation type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: ConsultationMode.online,
                      child: Text('Online'),
                    ),
                    DropdownMenuItem(
                      value: ConsultationMode.faceToFace,
                      child: Text('Face-to-Face'),
                    ),
                  ],
                  onChanged: (value) => setState(() => mode = value!),
                ),
                const SizedBox(height: 16),
                if (mode == ConsultationMode.online)
                  TextField(
                    controller: linkController,
                    decoration: const InputDecoration(
                      labelText: 'Meeting link',
                      border: OutlineInputBorder(),
                    ),
                  )
                else
                  TextField(
                    controller: locationController,
                    decoration: const InputDecoration(
                      labelText: 'Physical location',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    message!,
                    style: TextStyle(
                      color: message!.startsWith('Slot')
                          ? Colors.green
                          : Colors.red,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final result = await state.createSlotPersisted(
                      date: date,
                      startTime: startTime,
                      endTime: endTime,
                      mode: mode,
                      location: locationController.text,
                      meetingLink: linkController.text,
                    );
                    if (!mounted) return;
                    setState(
                      () => message = result ?? 'Slot created successfully.',
                    );
                  },
                  child: const Text('Publish slot'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final values = List.generate(25, (index) {
      final hour = index ~/ 2 + 8;
      final minute = index.isEven ? '00' : '30';
      if (hour > 18) return null;
      return '${hour.toString().padLeft(2, '0')}:$minute';
    }).whereType<String>().toList();
    return SizedBox(
      width: 160,
      child: DropdownButtonFormField<String>(
        initialValue: values.contains(value) ? value : values.first,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: values
            .map((time) => DropdownMenuItem(value: time, child: Text(time)))
            .toList(),
        onChanged: (value) => onChanged(value!),
      ),
    );
  }
}

class LecturerRequestsPage extends StatelessWidget {
  const LecturerRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ownSlotIds = state.slots
        .where((slot) => slot.lecturerId == state.currentUser!.id)
        .map((slot) => slot.id)
        .toSet();
    final requests = state.requests
        .where((request) => ownSlotIds.contains(request.slotId))
        .toList();

    return PageScaffold(
      title: 'Manage Requests',
      child: requests.isEmpty
          ? const Card(
              child: ListTile(
                title: Text('No booking requests for your slots.'),
              ),
            )
          : Column(
              children: requests.map((request) {
                final student = state.userById(request.studentId);
                final slot = state.slotById(request.slotId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                student.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${dateLabel(slot.date)}  |  ${slot.startTime}-${slot.endTime}',
                              ),
                              Text('Topic: ${request.topic}'),
                              Text('Status: ${statusLabel(request.status)}'),
                              if (request.lecturerMessage.isNotEmpty)
                                Text(
                                  'Message: ${request.lecturerMessage}',
                                  style: const TextStyle(color: _brandRed),
                                ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _editLecturerMessage(context, state, request),
                          icon: const Icon(Icons.edit_note),
                          label: Text(
                            request.lecturerMessage.isEmpty
                                ? 'Message'
                                : 'Edit message',
                          ),
                        ),
                        if (request.status == BookingStatus.pending ||
                            request.status == BookingStatus.approved) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => state.setRequestStatusPersisted(
                              request.id,
                              BookingStatus.cancelled,
                            ),
                            child: const Text('Cancel consultation'),
                          ),
                        ],
                        if (request.status == BookingStatus.pending) ...[
                          OutlinedButton(
                            onPressed: () => state.setRequestStatusPersisted(
                              request.id,
                              BookingStatus.rejected,
                            ),
                            child: const Text('Reject'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => state.setRequestStatusPersisted(
                              request.id,
                              BookingStatus.approved,
                            ),
                            child: const Text('Approve'),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

Future<void> _editLecturerMessage(
  BuildContext context,
  AppState state,
  ConsultationRequest request,
) async {
  final controller = TextEditingController(text: request.lecturerMessage);
  try {
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lecturer message'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText:
                  'For example: postponed to 2:00 PM; please use Room B-12.',
              labelText: 'Update for the student',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save message'),
          ),
        ],
      ),
    );
    if (!context.mounted || message == null) return;
    final updated = await state.updateLecturerMessagePersisted(
      request.id,
      message,
    );
    if (!context.mounted) return;
    if (!updated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update the lecturer message.')),
      );
    }
  } finally {
    controller.dispose();
  }
}

class LecturerUpcomingPage extends StatelessWidget {
  const LecturerUpcomingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ownSlotIds = state.slots
        .where((slot) => slot.lecturerId == state.currentUser!.id)
        .map((slot) => slot.id)
        .toSet();
    final requests = state.requests
        .where(
          (request) =>
              ownSlotIds.contains(request.slotId) &&
              (request.status == BookingStatus.approved ||
                  request.status == BookingStatus.completed),
        )
        .toList();

    return PageScaffold(
      title: 'Upcoming Consultations',
      child: requests.isEmpty
          ? const Card(
              child: ListTile(title: Text('No approved consultations.')),
            )
          : Column(
              children: requests.map((request) {
                final student = state.userById(request.studentId);
                final slot = state.slotById(request.slotId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                student.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${dateLabel(slot.date)}  |  ${slot.startTime}-${slot.endTime}',
                              ),
                              Text(
                                '${modeLabel(request.mode)}  |  ${request.mode == ConsultationMode.online ? slot.meetingLink : slot.location}',
                              ),
                              if (request.lecturerMessage.isNotEmpty)
                                Text(
                                  'Message: ${request.lecturerMessage}',
                                  style: const TextStyle(color: _brandRed),
                                ),
                            ],
                          ),
                        ),
                        if (request.status == BookingStatus.approved)
                          OutlinedButton.icon(
                            onPressed: () => _downloadCalendarEvent(
                              context,
                              request,
                              slot,
                              student,
                              state.currentUser!,
                            ),
                            icon: const Icon(Icons.event_available),
                            label: const Text('Calendar'),
                          ),
                        const SizedBox(width: 8),
                        request.status == BookingStatus.approved
                            ? FilledButton(
                                onPressed: () =>
                                    state.setRequestStatusPersisted(
                                      request.id,
                                      BookingStatus.completed,
                                    ),
                                child: const Text('Mark completed'),
                              )
                            : const Chip(label: Text('Completed')),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

void _downloadCalendarEvent(
  BuildContext context,
  ConsultationRequest request,
  ConsultationSlot slot,
  AppUser student,
  AppUser lecturer,
) {
  try {
    downloadCalendarFile(
      fileName: 'consultation_${request.id}.ics',
      contents: buildConsultationCalendarEvent(
        request: request,
        slot: slot,
        student: student,
        lecturer: lecturer,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Calendar event downloaded with 24-hour and 30-minute reminders.',
        ),
      ),
    );
  } on UnsupportedError catch (error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.message ?? 'Calendar export unavailable.')),
    );
  }
}

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final students = state.users
        .where((user) => user.role == UserRole.student)
        .length;
    final lecturers = state.users
        .where((user) => user.role == UserRole.lecturer)
        .length;
    final cards = [
      ('Student Accounts', students.toString(), Icons.school),
      ('Lecturer Accounts', lecturers.toString(), Icons.person),
      (
        'Consultation Records',
        state.requests.length.toString(),
        Icons.event_note,
      ),
      ('Slots', state.slots.length.toString(), Icons.calendar_month),
    ];

    return PageScaffold(
      title: 'Admin Dashboard',
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: cards
            .map(
              (card) => SizedBox(
                width: 230,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(card.$3, size: 32, color: _brandRed),
                        const SizedBox(height: 10),
                        Text(
                          card.$2,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(card.$1),
                      ],
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({super.key});

  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final detailController = TextEditingController();
  UserRole role = UserRole.student;
  String? message;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    detailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final managedUsers = state.users
        .where(
          (user) =>
              user.role == UserRole.student || user.role == UserRole.lecturer,
        )
        .toList();

    return PageScaffold(
      title: 'Manage Accounts',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add Account',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: nameController,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: emailController,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: passwordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Initial password',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UserRole>(
                      initialValue: role,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: UserRole.student,
                          child: Text('Student'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.lecturer,
                          child: Text('Lecturer'),
                        ),
                      ],
                      onChanged: (value) => setState(() => role = value!),
                    ),
                    if (role == UserRole.student) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: 220,
                        child: TextField(
                          controller: detailController,
                          decoration: const InputDecoration(
                            labelText: 'Matric number',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: 220,
                        child: TextField(
                          controller: detailController,
                          decoration: const InputDecoration(
                            labelText: 'Staff ID',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                    if (message != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        message!,
                        style: TextStyle(
                          color: message!.startsWith('Account')
                              ? Colors.green
                              : Colors.red,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () async {
                        final passwordError = _passwordValidationError(
                          passwordController.text,
                        );
                        if (passwordError != null) {
                          setState(() => message = passwordError);
                          return;
                        }
                        final result = await state.addAccountPersisted(
                          name: nameController.text,
                          email: emailController.text,
                          password: passwordController.text,
                          role: role,
                          matricNo: role == UserRole.student
                              ? detailController.text
                              : null,
                          staffId: role == UserRole.lecturer
                              ? detailController.text
                              : null,
                        );
                        if (!mounted) return;
                        setState(
                          () => message =
                              result ?? 'Account created successfully.',
                        );
                        if (result == null) {
                          nameController.clear();
                          emailController.clear();
                          passwordController.clear();
                          detailController.clear();
                        }
                      },
                      child: const Text('Create Account'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Accounts', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...managedUsers.map(
            (user) => Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    user.role == UserRole.student ? Icons.school : Icons.person,
                  ),
                ),
                title: Text(user.name),
                subtitle: Text(
                  '${user.email}  |  ${user.role.name.toUpperCase()}',
                ),
                trailing: Text(
                  user.role == UserRole.student
                      ? user.matricNo ?? '-'
                      : user.staffId ?? '-',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminRecordsPage extends StatelessWidget {
  const AdminRecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PageScaffold(
      title: 'Consultation Records',
      child: state.requests.isEmpty
          ? const Card(child: ListTile(title: Text('No consultation records.')))
          : Column(
              children: state.requests.map((request) {
                final student = state.userById(request.studentId);
                final slot = state.slotById(request.slotId);
                final lecturer = state.userById(slot.lecturerId);
                return Card(
                  child: ListTile(
                    title: Text('${student.name} with ${lecturer.name}'),
                    subtitle: Text(
                      '${dateLabel(slot.date)}  |  ${slot.startTime}-${slot.endTime}\n'
                      '${request.topic}  |  ${modeLabel(request.mode)}'
                      '${request.lecturerMessage.isEmpty ? '' : '\nLecturer message: ${request.lecturerMessage}'}',
                    ),
                    isThreeLine: request.lecturerMessage.isNotEmpty,
                    trailing: Chip(label: Text(statusLabel(request.status))),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

Future<Uint8List> generateConsultationReportPdf(AppState state) async {
  int count(BookingStatus status) =>
      state.requests.where((request) => request.status == status).length;

  final pdf = pw.Document();
  final generatedAt = DateTime.now().toLocal().toString().substring(0, 16);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => [
        pw.Text(
          'Student Consultation Booking System',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text('Consultation Report  |  Generated: $generatedAt'),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: const [
            'Total',
            'Pending',
            'Approved',
            'Completed',
            'Rejected',
            'Cancelled',
          ],
          data: [
            [
              '${state.requests.length}',
              '${count(BookingStatus.pending)}',
              '${count(BookingStatus.approved)}',
              '${count(BookingStatus.completed)}',
              '${count(BookingStatus.rejected)}',
              '${count(BookingStatus.cancelled)}',
            ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellAlignment: pw.Alignment.center,
        ),
        pw.SizedBox(height: 20),
        pw.Text(
          'Consultation Records',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: const [
            'Student',
            'Lecturer',
            'Date',
            'Time',
            'Topic',
            'Type',
            'Status',
            'Lecturer message',
          ],
          data: state.requests.map((request) {
            final slot = state.slotById(request.slotId);
            return [
              state.userById(request.studentId).name,
              state.userById(slot.lecturerId).name,
              dateLabel(slot.date),
              '${slot.startTime}-${slot.endTime}',
              request.topic,
              modeLabel(request.mode),
              statusLabel(request.status),
              request.lecturerMessage,
            ];
          }).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerLeft,
          columnWidths: {
            0: const pw.FlexColumnWidth(1.2),
            1: const pw.FlexColumnWidth(1.2),
            2: const pw.FlexColumnWidth(0.9),
            3: const pw.FlexColumnWidth(1),
            4: const pw.FlexColumnWidth(2),
            5: const pw.FlexColumnWidth(1),
            6: const pw.FlexColumnWidth(0.9),
            7: const pw.FlexColumnWidth(1.7),
          },
        ),
      ],
    ),
  );
  return pdf.save();
}

class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  bool generating = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    int count(BookingStatus status) =>
        state.requests.where((request) => request.status == status).length;

    return PageScaffold(
      title: 'Consultation Reports',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _ReportCard('Total', state.requests.length),
              _ReportCard('Pending', count(BookingStatus.pending)),
              _ReportCard('Approved', count(BookingStatus.approved)),
              _ReportCard('Completed', count(BookingStatus.completed)),
              _ReportCard('Rejected', count(BookingStatus.rejected)),
              _ReportCard('Cancelled', count(BookingStatus.cancelled)),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: generating ? null : () => _generateReport(state),
            icon: generating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf),
            label: Text(generating ? 'Generating PDF...' : 'Generate PDF'),
          ),
        ],
      ),
    );
  }

  Future<void> _generateReport(AppState state) async {
    setState(() => generating = true);
    try {
      final bytes = await generateConsultationReportPdf(state);
      final timestamp = DateTime.now()
          .toLocal()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final downloaded = await Printing.sharePdf(
        bytes: bytes,
        filename: 'consultation_report_$timestamp.pdf',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            downloaded
                ? 'PDF downloaded. Open it to print.'
                : 'The PDF could not be downloaded.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate the report PDF: $error')),
      );
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
