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
    error_log('Authentication API error: ' . $error->getMessage());
    respond(500, ['message' => 'Authentication request failed. Check the PHP error log.']);
});

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    respond(405, ['message' => 'Only POST requests are supported.']);
}

$request = json_decode(file_get_contents('php://input') ?: '', true);
if (!is_array($request)) {
    respond(400, ['message' => 'A valid JSON request body is required.']);
}

$action = $request['action'] ?? '';
$role = $request['role'] ?? '';
$roleIdentifiers = [
    'student' => 'matric_no',
    'lecturer' => 'staff_id',
    'admin' => 'email',
];

try {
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
} catch (PDOException $error) {
    error_log('Database connection failed: ' . $error->getMessage());
    respond(503, ['message' => 'Database unavailable. Check XAMPP and database settings.']);
}
$pdo->exec('DELETE FROM auth_tokens WHERE expires_at <= UTC_TIMESTAMP()');

if ($action === 'login') {
    if (!isset($roleIdentifiers[$role])) {
        respond(400, ['message' => 'Choose a valid account type.']);
    }

    $identifier = trim((string) ($request['identifier'] ?? ''));
    $plainPassword = (string) ($request['password'] ?? '');
    if ($identifier === '' || $plainPassword === '') {
        respond(422, ['message' => 'Enter your account ID and password.']);
    }

    if ($role === 'student') {
        $select = 'SELECT id, name, email, password_hash, matric_no,
                          NULL AS staff_id, department, NULL AS office
                   FROM students WHERE matric_no = :identifier LIMIT 1';
    } elseif ($role === 'lecturer') {
        $select = 'SELECT id, name, email, password_hash, NULL AS matric_no,
                          staff_id, department, office
                   FROM lecturers WHERE staff_id = :identifier LIMIT 1';
    } else {
        $select = 'SELECT id, name, email, password_hash, NULL AS matric_no,
                          NULL AS staff_id, NULL AS department, NULL AS office
                   FROM admins WHERE email = :identifier LIMIT 1';
    }
    $statement = $pdo->prepare($select);
    $statement->execute(['identifier' => $identifier]);
    $user = $statement->fetch();
    if (!$user || !password_verify($plainPassword, $user['password_hash'])) {
        respond(401, ['message' => 'Invalid account ID or password.']);
    }

    unset($user['password_hash']);
    $userId = (int) $user['id'];
    $token = bin2hex(random_bytes(32));
    $tokenInsert = $pdo->prepare(
        'INSERT INTO auth_tokens (token_hash, role, user_id, expires_at)
         VALUES (:token_hash, :role, :user_id, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 30 DAY))'
    );
    $tokenInsert->execute([
        'token_hash' => hash('sha256', $token),
        'role' => $role,
        'user_id' => $userId,
    ]);
    $user['id'] = $role . '-' . $userId;
    $user['role'] = $role;
    respond(200, ['user' => $user, 'token' => $token]);
}

if ($action === 'register') {
    if (!in_array($role, ['student', 'lecturer'], true)) {
        respond(400, ['message' => 'Only student and lecturer accounts can register.']);
    }

    $name = trim((string) ($request['name'] ?? ''));
    $email = strtolower(trim((string) ($request['email'] ?? '')));
    $plainPassword = (string) ($request['password'] ?? '');
    $identifier = trim((string) ($request['identifier'] ?? ''));
    $department = trim((string) ($request['department'] ?? ''));
    $office = trim((string) ($request['office'] ?? ''));

    if ($name === '' || strlen($name) > 150) {
        respond(422, ['message' => 'Enter a name of 1 to 150 characters.']);
    }
    if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 254) {
        respond(422, ['message' => 'Enter a valid email address.']);
    }
    if (strlen($plainPassword) < 8 ||
        !preg_match('/[A-Z]/', $plainPassword) ||
        !preg_match('/[a-z]/', $plainPassword) ||
        !preg_match('/[0-9]/', $plainPassword) ||
        !preg_match('/[^A-Za-z0-9\s]/', $plainPassword)) {
        respond(422, ['message' => 'Password must be at least 8 characters and include an uppercase letter, a lowercase letter, a number, and a symbol.']);
    }
    if ($identifier === '' || strlen($identifier) > 50) {
        respond(422, ['message' => 'Enter a valid student or lecturer ID.']);
    }

    $emailCheck = $pdo->prepare(
        'SELECT email FROM students WHERE email = :student_email
         UNION ALL
         SELECT email FROM lecturers WHERE email = :lecturer_email
         UNION ALL
         SELECT email FROM admins WHERE email = :admin_email
         LIMIT 1'
    );
    $emailCheck->execute([
        'student_email' => $email,
        'lecturer_email' => $email,
        'admin_email' => $email,
    ]);
    if ($emailCheck->fetch()) {
        respond(409, ['message' => 'An account with this email already exists.']);
    }

    $identifierColumn = $roleIdentifiers[$role];
    $passwordHash = password_hash($plainPassword, PASSWORD_DEFAULT);

    try {
        if ($role === 'student') {
            $insert = $pdo->prepare(
                'INSERT INTO students (name, email, password_hash, matric_no, department)
                 VALUES (:name, :email, :password_hash, :identifier, :department)'
            );
            $insert->execute([
                'name' => $name,
                'email' => $email,
                'password_hash' => $passwordHash,
                'identifier' => $identifier,
                'department' => $department !== '' ? $department : null,
            ]);
        } else {
            $insert = $pdo->prepare(
                'INSERT INTO lecturers (name, email, password_hash, staff_id, department, office)
                 VALUES (:name, :email, :password_hash, :identifier, :department, :office)'
            );
            $insert->execute([
                'name' => $name,
                'email' => $email,
                'password_hash' => $passwordHash,
                'identifier' => $identifier,
                'department' => $department !== '' ? $department : null,
                'office' => $office !== '' ? $office : null,
            ]);
        }
    } catch (PDOException $error) {
        if ($error->getCode() === '23000') {
            respond(409, ['message' => "That email or {$identifierColumn} is already registered."]);
        }
        throw $error;
    }

    respond(201, ['message' => 'Registration successful. You can now log in.']);
}

respond(400, ['message' => 'Unknown authentication action.']);
