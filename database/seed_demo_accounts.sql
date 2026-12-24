USE studentconsultationbookingsystem;

INSERT INTO students (name, email, password_hash, matric_no, department)
VALUES (
  'Demo Student',
  'student314493@uum.edu',
  '$2y$10$H0hvdxEfvEOLRcPK5RDVs.YZwhWcG7urUr.P1uVq1KQNlvaAcR.J6',
  '314493',
  'Demo'
)
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  email = VALUES(email),
  password_hash = VALUES(password_hash),
  matric_no = VALUES(matric_no),
  department = VALUES(department);

UPDATE lecturers
SET staff_id = '123'
WHERE staff_id = 'L003'
  AND name = 'Demo Lecturer';

INSERT INTO lecturers (
  name, email, password_hash, staff_id, department, office
)
VALUES (
  'Demo Lecturer',
  'lecturer123@uum.edu',
  '$2y$10$0YD0./u7LfNY5lRnpOzHD.suk0tl7fngYEdvwubUsyGJc5wlkKrQq',
  '123',
  'Demo',
  NULL
)
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  email = VALUES(email),
  password_hash = VALUES(password_hash),
  department = VALUES(department),
  office = VALUES(office);

INSERT INTO admins (name, email, password_hash)
VALUES (
  'System Admin',
  'admin@uum.edu',
  '$2y$10$Gde8qC1deC96juw5trOMTeDeK/bj311VhK7S21DeEg2K/giq3RYBC'
)
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  password_hash = VALUES(password_hash);
