<?php
declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');

$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if ($origin !== '') {
    $originHost = parse_url($origin, PHP_URL_HOST);
    if (in_array($originHost, ['localhost', '127.0.0.1'], true)) {
        header('Access-Control-Allow-Origin: ' . $origin);
        header('Vary: Origin');
    }
}
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

function respond(int $status, array $body): never
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_SLASHES);
    exit;
}

set_exception_handler(static function (Throwable $error): never {
    error_log('Consultation API error: ' . $error->getMessage());
    respond(500, ['message' => 'Consultation request failed. Check the PHP error log.']);
});

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}
if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    respond(405, ['message' => 'Only POST requests are supported.']);
}

$body = json_decode(file_get_contents('php://input') ?: '', true);
if (!is_array($body)) {
    respond(400, ['message' => 'A valid JSON request body is required.']);
}

$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
if ($authorization === '' && function_exists('getallheaders')) {
    $headers = getallheaders();
    $authorization = $headers['Authorization'] ?? $headers['authorization'] ?? '';
}
if (!preg_match('/^Bearer ([a-f0-9]{64})$/i', $authorization, $matches)) {
    respond(401, ['message' => 'Sign in again to continue.']);
}

$host = getenv('DB_HOST') ?: '127.0.0.1';
$database = getenv('DB_NAME') ?: 'studentconsultationbookingsystem';
$username = getenv('DB_USER') ?: 'root';
$password = getenv('DB_PASSWORD');
$pdo = new PDO(
    "mysql:host={$host};dbname={$database};charset=utf8mb4",
    $username,
    $password === false ? '' : $password,
    [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ],
);
$pdo->exec('DELETE FROM auth_tokens WHERE expires_at <= UTC_TIMESTAMP()');

$sessionQuery = $pdo->prepare(
    'SELECT role, user_id FROM auth_tokens
     WHERE token_hash = :token_hash AND expires_at > UTC_TIMESTAMP() LIMIT 1'
);
$sessionQuery->execute(['token_hash' => hash('sha256', $matches[1])]);
$session = $sessionQuery->fetch();
if (!$session) {
    respond(401, ['message' => 'Your session expired. Sign in again.']);
}
$role = $session['role'];
$userId = (int) $session['user_id'];
$action = $body['action'] ?? '';

function databaseId(string $value, string $prefix): int
{
    if (!preg_match('/^' . preg_quote($prefix, '/') . '-([1-9][0-9]*)$/', $value, $matches)) {
        respond(422, ['message' => 'The selected record ID is invalid.']);
    }
    return (int) $matches[1];
}

function mapSlot(array $row): array
{
    return [
        'id' => 'slot-' . $row['id'],
        'lecturer_id' => 'lecturer-' . $row['lecturer_id'],
        'date' => $row['slot_date'],
        'start_time' => substr((string) $row['start_time'], 0, 5),
        'end_time' => substr((string) $row['end_time'], 0, 5),
        'mode' => $row['mode'],
        'location' => $row['location'],
        'meeting_link' => $row['meeting_link'],
    ];
}

function mapRequest(array $row): array
{
    return [
        'id' => 'request-' . $row['id'],
        'student_id' => 'student-' . $row['student_id'],
        'slot_id' => 'slot-' . $row['slot_id'],
        'topic' => $row['topic'],
        'mode' => $row['mode'],
        'status' => $row['status'],
        'lecturer_message' => $row['lecturer_message'],
    ];
}

function addReminderRows(PDO $pdo, int $requestId, int $studentId, int $lecturerId): void
{
    foreach ([
        ['student', $studentId, '24h', '24 HOUR'],
        ['student', $studentId, '30m', '30 MINUTE'],
        ['lecturer', $lecturerId, '24h', '24 HOUR'],
        ['lecturer', $lecturerId, '30m', '30 MINUTE'],
    ] as [$recipientRole, $recipientId, $type, $interval]) {
        $insert = $pdo->prepare(
            "INSERT IGNORE INTO consultation_reminders
              (request_id, recipient_role, recipient_id, reminder_type, due_at)
             SELECT r.id, :recipient_role, :recipient_id, :reminder_type,
                    TIMESTAMP(s.slot_date, s.start_time) - INTERVAL {$interval}
             FROM consultation_requests r
             JOIN consultation_slots s ON s.id = r.slot_id
             WHERE r.id = :request_id"
        );
        $insert->execute([
            'recipient_role' => $recipientRole,
            'recipient_id' => $recipientId,
            'reminder_type' => $type,
            'request_id' => $requestId,
        ]);
    }
}

if ($action === 'load') {
    $users = [];
    foreach (['student' => 'students', 'lecturer' => 'lecturers', 'admin' => 'admins'] as $userRole => $table) {
        $columns = match ($userRole) {
            'student' => 'id, name, email, matric_no, NULL AS staff_id, department, NULL AS office',
            'lecturer' => 'id, name, email, NULL AS matric_no, staff_id, department, office',
            default => 'id, name, email, NULL AS matric_no, NULL AS staff_id, NULL AS department, NULL AS office',
        };
        if ($role === 'admin') {
            $query = $pdo->query("SELECT {$columns} FROM {$table}");
        } elseif ($userRole === 'lecturer') {
            $query = $pdo->query(
                "SELECT {$columns} FROM lecturers"
            );
        } elseif ($userRole === $role) {
            $query = $pdo->prepare(
                "SELECT {$columns} FROM {$table} WHERE id = :id"
            );
            $query->execute(['id' => $userId]);
        } elseif ($userRole === 'student' && $role === 'lecturer') {
            $query = $pdo->prepare(
                'SELECT DISTINCT s.id, s.name, s.email, s.matric_no, NULL AS staff_id,
                        s.department, NULL AS office
                 FROM students s
                 JOIN consultation_requests r ON r.student_id = s.id
                 JOIN consultation_slots cs ON cs.id = r.slot_id
                 WHERE cs.lecturer_id = :lecturer_id'
            );
            $query->execute(['lecturer_id' => $userId]);
        } else {
            continue;
        }
        foreach ($query->fetchAll() as $row) {
            $users[] = [
                'id' => $userRole . '-' . $row['id'],
                'name' => $row['name'],
                'email' => $row['email'],
                'role' => $userRole,
                'matric_no' => $row['matric_no'],
                'staff_id' => $row['staff_id'],
                'department' => $row['department'],
                'office' => $row['office'],
            ];
        }
    }

    $slots = array_map(
        'mapSlot',
        $pdo->query('SELECT * FROM consultation_slots ORDER BY slot_date, start_time')->fetchAll(),
    );
    if ($role === 'admin') {
        $requestQuery = $pdo->query('SELECT * FROM consultation_requests ORDER BY id');
    } elseif ($role === 'student') {
        $requestQuery = $pdo->prepare(
            'SELECT * FROM consultation_requests WHERE student_id = :id ORDER BY id'
        );
        $requestQuery->execute(['id' => $userId]);
    } else {
        $requestQuery = $pdo->prepare(
            'SELECT r.* FROM consultation_requests r
             JOIN consultation_slots s ON s.id = r.slot_id
             WHERE s.lecturer_id = :id ORDER BY r.id'
        );
        $requestQuery->execute(['id' => $userId]);
    }
    $requests = array_map('mapRequest', $requestQuery->fetchAll());

    $reminderQuery = $pdo->prepare(
        'SELECT cr.id, cr.request_id, cr.reminder_type, cr.due_at, cr.delivered_at
         FROM consultation_reminders cr
         JOIN consultation_requests r ON r.id = cr.request_id
         WHERE cr.recipient_role = :role AND cr.recipient_id = :user_id
           AND cr.dismissed_at IS NULL AND r.status = \'approved\'
         ORDER BY cr.due_at'
    );
    $reminderQuery->execute(['role' => $role, 'user_id' => $userId]);
    $reminders = array_map(static fn(array $row): array => [
        'id' => (string) $row['id'],
        'request_id' => 'request-' . $row['request_id'],
        'type' => $row['reminder_type'],
        'due_at' => $row['due_at'],
        'delivered_at' => $row['delivered_at'],
    ], $reminderQuery->fetchAll());
    respond(200, ['users' => $users, 'slots' => $slots, 'requests' => $requests, 'reminders' => $reminders]);
}

if ($action === 'slot_create') {
    if ($role !== 'lecturer') respond(403, ['message' => 'Only lecturers can create slots.']);
    $date = (string) ($body['date'] ?? '');
    $start = (string) ($body['start_time'] ?? '');
    $end = (string) ($body['end_time'] ?? '');
    $mode = (string) ($body['mode'] ?? '');
    $location = trim((string) ($body['location'] ?? ''));
    $link = trim((string) ($body['meeting_link'] ?? ''));
    $startAt = DateTimeImmutable::createFromFormat('!Y-m-d H:i', $date . ' ' . $start);
    $endAt = DateTimeImmutable::createFromFormat('!Y-m-d H:i', $date . ' ' . $end);
    $timeErrors = DateTimeImmutable::getLastErrors();
    $linkScheme = parse_url($link, PHP_URL_SCHEME);
    if (!$startAt || !$endAt ||
        ($timeErrors !== false && ($timeErrors['warning_count'] || $timeErrors['error_count'])) ||
        $startAt < new DateTimeImmutable('today') ||
        $startAt >= $endAt ||
        !in_array($mode, ['faceToFace', 'online'], true) ||
        ($mode === 'faceToFace' && ($location === '' || strlen($location) > 255)) ||
        ($mode === 'online' &&
          (strlen($link) > 2048 ||
           !filter_var($link, FILTER_VALIDATE_URL) ||
           !in_array($linkScheme, ['http', 'https'], true)))) {
        respond(422, ['message' => 'Enter a valid date, time, consultation mode and location or meeting link.']);
    }
    $insert = $pdo->prepare(
        'INSERT INTO consultation_slots
          (lecturer_id, slot_date, start_time, end_time, mode, location, meeting_link)
         VALUES (:lecturer_id, :slot_date, :start_time, :end_time, :mode, :location, :meeting_link)'
    );
    try {
        $insert->execute([
            'lecturer_id' => $userId,
            'slot_date' => $date,
            'start_time' => $start,
            'end_time' => $end,
            'mode' => $mode,
            'location' => $mode === 'faceToFace' ? $location : null,
            'meeting_link' => $mode === 'online' ? $link : null,
        ]);
    } catch (PDOException $error) {
        if ($error->getCode() === '23000') {
            respond(422, ['message' => 'The consultation slot details are invalid.']);
        }
        throw $error;
    }
    $id = (int) $pdo->lastInsertId();
    $select = $pdo->prepare('SELECT * FROM consultation_slots WHERE id = :id');
    $select->execute(['id' => $id]);
    respond(201, ['slot' => mapSlot($select->fetch())]);
}

if ($action === 'request_create') {
    if ($role !== 'student') respond(403, ['message' => 'Only students can make bookings.']);
    $slotId = databaseId((string) ($body['slot_id'] ?? ''), 'slot');
    $topic = trim((string) ($body['topic'] ?? ''));
    $mode = (string) ($body['mode'] ?? '');
    if ($topic === '' || strlen($topic) > 2000) respond(422, ['message' => 'Topic is required.']);
    $pdo->beginTransaction();
    $slotQuery = $pdo->prepare('SELECT * FROM consultation_slots WHERE id = :id FOR UPDATE');
    $slotQuery->execute(['id' => $slotId]);
    $slot = $slotQuery->fetch();
    if (!$slot) {
        $pdo->rollBack();
        respond(404, ['message' => 'The selected consultation slot does not exist.']);
    }
    if ($slot['mode'] !== $mode) {
        $pdo->rollBack();
        respond(422, ['message' => 'Please select the consultation type offered for this slot.']);
    }
    if (new DateTimeImmutable($slot['slot_date'] . ' ' . $slot['start_time']) <= new DateTimeImmutable()) {
        $pdo->rollBack();
        respond(422, ['message' => 'This consultation slot has already passed.']);
    }
    $insert = $pdo->prepare(
        'INSERT INTO consultation_requests (student_id, slot_id, topic, mode)
         VALUES (:student_id, :slot_id, :topic, :mode)'
    );
    try {
        $insert->execute(['student_id' => $userId, 'slot_id' => $slotId, 'topic' => $topic, 'mode' => $mode]);
    } catch (PDOException $error) {
        $pdo->rollBack();
        if ($error->getCode() === '23000') {
            respond(409, ['message' => 'This consultation slot is no longer available.']);
        }
        throw $error;
    }
    $requestId = (int) $pdo->lastInsertId();
    $pdo->commit();
    respond(201, ['request' => [
        'id' => 'request-' . $requestId,
        'student_id' => 'student-' . $userId,
        'slot_id' => 'slot-' . $slotId,
        'topic' => $topic,
        'mode' => $mode,
        'status' => 'pending',
        'lecturer_message' => '',
    ]]);
}

if ($action === 'request_status') {
    $requestId = databaseId((string) ($body['request_id'] ?? ''), 'request');
    $status = (string) ($body['status'] ?? '');
    if (!in_array($status, ['approved', 'rejected', 'completed', 'cancelled'], true)) {
        respond(422, ['message' => 'The requested status is invalid.']);
    }
    $pdo->beginTransaction();
    $query = $pdo->prepare(
        'SELECT r.*, s.lecturer_id, s.slot_date, s.start_time
         FROM consultation_requests r JOIN consultation_slots s ON s.id = r.slot_id
         WHERE r.id = :id FOR UPDATE'
    );
    $query->execute(['id' => $requestId]);
    $request = $query->fetch();
    if (!$request) {
        $pdo->rollBack();
        respond(404, ['message' => 'The consultation request was not found.']);
    }
    $cancelledByOwner = $status === 'cancelled' &&
        (($role === 'student' && (int) $request['student_id'] === $userId) ||
         ($role === 'lecturer' && (int) $request['lecturer_id'] === $userId));
    $lecturerAction = $role === 'lecturer' && (int) $request['lecturer_id'] === $userId;
    if (!$cancelledByOwner && !$lecturerAction) {
        $pdo->rollBack();
        respond(403, ['message' => 'You are not allowed to change this request.']);
    }
    $allowed = match ($request['status']) {
        'pending' => in_array($status, ['approved', 'rejected', 'cancelled'], true),
        'approved' => in_array($status, ['completed', 'cancelled'], true),
        default => false,
    };
    if (!$allowed) {
        $pdo->rollBack();
        respond(409, ['message' => 'That status change is not allowed.']);
    }
    $update = $pdo->prepare('UPDATE consultation_requests SET status = :status WHERE id = :id');
    $update->execute(['status' => $status, 'id' => $requestId]);
    $newReminders = [];
    if ($status === 'approved') {
        addReminderRows(
            $pdo,
            $requestId,
            (int) $request['student_id'],
            (int) $request['lecturer_id'],
        );
        $reminderRows = $pdo->prepare(
            'SELECT id, request_id, reminder_type, due_at, delivered_at
             FROM consultation_reminders
             WHERE request_id = :request_id
               AND recipient_role = :role AND recipient_id = :user_id'
        );
        $reminderRows->execute([
            'request_id' => $requestId,
            'role' => $role,
            'user_id' => $userId,
        ]);
        $newReminders = array_map(static fn(array $row): array => [
            'id' => (string) $row['id'],
            'request_id' => 'request-' . $row['request_id'],
            'type' => $row['reminder_type'],
            'due_at' => $row['due_at'],
            'delivered_at' => $row['delivered_at'],
        ], $reminderRows->fetchAll());
    }
    $pdo->commit();
    respond(200, ['status' => $status, 'reminders' => $newReminders]);
}

if ($action === 'request_message') {
    if ($role !== 'lecturer') respond(403, ['message' => 'Only lecturers can update consultation messages.']);
    $requestId = databaseId((string) ($body['request_id'] ?? ''), 'request');
    $message = trim((string) ($body['message'] ?? ''));
    if (strlen($message) > 500) respond(422, ['message' => 'Messages must be 500 characters or fewer.']);
    $update = $pdo->prepare(
        'UPDATE consultation_requests r
         JOIN consultation_slots s ON s.id = r.slot_id
         SET r.lecturer_message = :message
         WHERE r.id = :request_id AND s.lecturer_id = :lecturer_id'
    );
    $update->execute(['message' => $message, 'request_id' => $requestId, 'lecturer_id' => $userId]);
    if ($update->rowCount() === 0) {
        $check = $pdo->prepare(
            'SELECT lecturer_message FROM consultation_requests r
             JOIN consultation_slots s ON s.id = r.slot_id
             WHERE r.id = :request_id AND s.lecturer_id = :lecturer_id'
        );
        $check->execute(['request_id' => $requestId, 'lecturer_id' => $userId]);
        if (!$check->fetch()) respond(404, ['message' => 'The consultation request was not found.']);
    }
    respond(200, ['message' => $message]);
}

if ($action === 'reminder_delivered') {
    $reminderId = filter_var($body['reminder_id'] ?? null, FILTER_VALIDATE_INT);
    if (!$reminderId || $reminderId < 1) respond(422, ['message' => 'The reminder ID is invalid.']);
    $update = $pdo->prepare(
        'UPDATE consultation_reminders
         SET delivered_at = COALESCE(delivered_at, CURRENT_TIMESTAMP)
         WHERE id = :id AND recipient_role = :role AND recipient_id = :user_id
           AND dismissed_at IS NULL'
    );
    $update->execute(['id' => $reminderId, 'role' => $role, 'user_id' => $userId]);
    $query = $pdo->prepare(
        'SELECT delivered_at FROM consultation_reminders
         WHERE id = :id AND recipient_role = :role AND recipient_id = :user_id
           AND dismissed_at IS NULL'
    );
    $query->execute(['id' => $reminderId, 'role' => $role, 'user_id' => $userId]);
    $record = $query->fetch();
    if (!$record) respond(404, ['message' => 'The reminder could not be marked as delivered.']);
    respond(200, ['delivered_at' => $record['delivered_at']]);
}

if ($action === 'reminder_dismiss') {
    $reminderId = filter_var($body['reminder_id'] ?? null, FILTER_VALIDATE_INT);
    if (!$reminderId || $reminderId < 1) respond(422, ['message' => 'The reminder ID is invalid.']);
    $update = $pdo->prepare(
        'UPDATE consultation_reminders
         SET delivered_at = COALESCE(delivered_at, CURRENT_TIMESTAMP),
             dismissed_at = CURRENT_TIMESTAMP
         WHERE id = :id AND recipient_role = :role AND recipient_id = :user_id
           AND dismissed_at IS NULL'
    );
    $update->execute(['id' => $reminderId, 'role' => $role, 'user_id' => $userId]);
    if ($update->rowCount() !== 1) respond(404, ['message' => 'The reminder could not be dismissed.']);
    respond(200, ['message' => 'Reminder dismissed.']);
}

if ($action === 'account_create') {
    if ($role !== 'admin') respond(403, ['message' => 'Admin access is required.']);
    $targetRole = (string) ($body['role'] ?? '');
    if (!in_array($targetRole, ['student', 'lecturer'], true)) {
        respond(422, ['message' => 'Choose student or lecturer as the account type.']);
    }
    $name = trim((string) ($body['name'] ?? ''));
    $email = strtolower(trim((string) ($body['email'] ?? '')));
    $identifier = trim((string) ($body['identifier'] ?? ''));
    $plainPassword = (string) ($body['password'] ?? '');
    if ($name === '' || strlen($name) > 150 || !filter_var($email, FILTER_VALIDATE_EMAIL) ||
        $identifier === '' || strlen($identifier) > 50 || strlen($plainPassword) < 8 ||
        !preg_match('/[A-Z]/', $plainPassword) ||
        !preg_match('/[a-z]/', $plainPassword) ||
        !preg_match('/[0-9]/', $plainPassword) ||
        !preg_match('/[^A-Za-z0-9\s]/', $plainPassword)) {
        respond(422, ['message' => 'Enter valid account details and a password of at least 8 characters with uppercase and lowercase letters, a number, and a symbol.']);
    }
    $emailCheck = $pdo->prepare(
        'SELECT email FROM students WHERE email = :s
         UNION ALL SELECT email FROM lecturers WHERE email = :l
         UNION ALL SELECT email FROM admins WHERE email = :a LIMIT 1'
    );
    $emailCheck->execute(['s' => $email, 'l' => $email, 'a' => $email]);
    if ($emailCheck->fetch()) respond(409, ['message' => 'An account with this email already exists.']);
    if ($targetRole === 'student') {
        $insert = $pdo->prepare(
            'INSERT INTO students (name, email, password_hash, matric_no, department)
             VALUES (:name, :email, :password_hash, :identifier, :department)'
        );
        try {
            $insert->execute([
                'name' => $name, 'email' => $email, 'password_hash' => password_hash($plainPassword, PASSWORD_DEFAULT),
                'identifier' => $identifier, 'department' => trim((string) ($body['department'] ?? '')) ?: null,
            ]);
        } catch (PDOException $error) {
            if ($error->getCode() === '23000') {
                respond(409, ['message' => 'That student ID is already registered.']);
            }
            throw $error;
        }
        $id = (int) $pdo->lastInsertId();
    } else {
        $insert = $pdo->prepare(
            'INSERT INTO lecturers (name, email, password_hash, staff_id, department, office)
             VALUES (:name, :email, :password_hash, :identifier, :department, :office)'
        );
        try {
            $insert->execute([
                'name' => $name, 'email' => $email, 'password_hash' => password_hash($plainPassword, PASSWORD_DEFAULT),
                'identifier' => $identifier, 'department' => trim((string) ($body['department'] ?? '')) ?: null,
                'office' => trim((string) ($body['office'] ?? '')) ?: null,
            ]);
        } catch (PDOException $error) {
            if ($error->getCode() === '23000') {
                respond(409, ['message' => 'That staff ID is already registered.']);
            }
            throw $error;
        }
        $id = (int) $pdo->lastInsertId();
    }
    respond(201, ['user' => ['id' => $targetRole . '-' . $id, 'name' => $name, 'email' => $email, 'role' => $targetRole]]);
}

respond(400, ['message' => 'Unknown consultation action.']);
