USE studentconsultationbookingsystem;

UPDATE students AS legacy
SET legacy.name = 'Student A',
    legacy.email = 'student@uum.edu',
    legacy.password_hash = '$2y$10$xZrBiiolVej2QCyikKKZzO.UqnVvElSkr.8iG02Mh1TvC2j4s0Jwi',
    legacy.matric_no = '290001',
    legacy.department = 'SOC'
WHERE legacy.email = 'student314493@uum.edu'
  AND NOT EXISTS (
    SELECT 1 FROM students current_account
    WHERE current_account.email = 'student@uum.edu'
  );

UPDATE lecturers AS legacy
SET legacy.name = 'Dr. Lecturer A',
    legacy.email = 'lecturer@uum.edu',
    legacy.password_hash = '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu',
    legacy.staff_id = 'L001',
    legacy.department = 'SOC',
    legacy.office = 'B13'
WHERE legacy.email = 'lecturer123@uum.edu'
  AND NOT EXISTS (
    SELECT 1 FROM lecturers current_account
    WHERE current_account.email = 'lecturer@uum.edu'
  );

INSERT INTO students (name, email, password_hash, matric_no, department)
VALUES
  (
    'Student A',
    'student@uum.edu',
    '$2y$10$xZrBiiolVej2QCyikKKZzO.UqnVvElSkr.8iG02Mh1TvC2j4s0Jwi',
    '290001',
    'SOC'
  ),
  (
    'Student B',
    'student2@uum.edu',
    '$2y$10$xZrBiiolVej2QCyikKKZzO.UqnVvElSkr.8iG02Mh1TvC2j4s0Jwi',
    '290002',
    'SOC'
  )
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  email = VALUES(email),
  password_hash = VALUES(password_hash),
  matric_no = VALUES(matric_no),
  department = VALUES(department);

INSERT INTO lecturers (
  name, email, password_hash, staff_id, department, office
)
VALUES
  (
    'Dr. Lecturer A',
    'lecturer@uum.edu',
    '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu',
    'L001',
    'SOC',
    'B13'
  ),
  (
    'Dr. Lecturer B',
    'lecturer2@uum.edu',
    '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu',
    'L002',
    'SOC',
    'B14'
  ),
  (
    'Dr. Lecturer C',
    'lecturer3@uum.edu',
    '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu',
    'L003',
    'SOC',
    'B15'
  )
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  email = VALUES(email),
  password_hash = VALUES(password_hash),
  staff_id = VALUES(staff_id),
  department = VALUES(department),
  office = VALUES(office);

INSERT INTO admins (name, email, password_hash)
VALUES (
  'System Admin',
  'admin@uum.edu',
  '$2y$10$GYRDCWRkJCybyqFDxcbxJ.AY1GcDKsZ.C5jbTkfA5bj9w/sgQnxc2'
)
ON DUPLICATE KEY UPDATE
  name = VALUES(name),
  password_hash = VALUES(password_hash);

INSERT INTO consultation_slots (
  lecturer_id, slot_date, start_time, end_time, mode, location, meeting_link
)
SELECT l.id, CURRENT_DATE + INTERVAL 1 DAY, '09:00', '09:30',
       'online', NULL, 'https://example.com/meeting-a'
FROM lecturers l
WHERE l.staff_id = 'L001'
  AND NOT EXISTS (
    SELECT 1 FROM consultation_slots s
    WHERE s.lecturer_id = l.id
      AND s.slot_date = CURRENT_DATE + INTERVAL 1 DAY
      AND s.start_time = '09:00'
  );

INSERT INTO consultation_slots (
  lecturer_id, slot_date, start_time, end_time, mode, location, meeting_link
)
SELECT l.id, CURRENT_DATE + INTERVAL 2 DAY, '14:00', '14:30',
       'faceToFace', 'Room B-12', NULL
FROM lecturers l
WHERE l.staff_id = 'L001'
  AND NOT EXISTS (
    SELECT 1 FROM consultation_slots s
    WHERE s.lecturer_id = l.id
      AND s.slot_date = CURRENT_DATE + INTERVAL 2 DAY
      AND s.start_time = '14:00'
  );

INSERT INTO consultation_slots (
  lecturer_id, slot_date, start_time, end_time, mode, location, meeting_link
)
SELECT l.id, CURRENT_DATE + INTERVAL 3 DAY, '11:00', '11:30',
       'faceToFace', 'Room C-03', NULL
FROM lecturers l
WHERE l.staff_id = 'L002'
  AND NOT EXISTS (
    SELECT 1 FROM consultation_slots s
    WHERE s.lecturer_id = l.id
      AND s.slot_date = CURRENT_DATE + INTERVAL 3 DAY
      AND s.start_time = '11:00'
  );

INSERT INTO consultation_slots (
  lecturer_id, slot_date, start_time, end_time, mode, location, meeting_link
)
SELECT l.id, CURRENT_DATE + INTERVAL 4 DAY, '10:00', '10:30',
       'online', NULL, 'https://example.com/meeting-c'
FROM lecturers l
WHERE l.staff_id = 'L003'
  AND NOT EXISTS (
    SELECT 1 FROM consultation_slots s
    WHERE s.lecturer_id = l.id
      AND s.slot_date = CURRENT_DATE + INTERVAL 4 DAY
      AND s.start_time = '10:00'
  );

INSERT INTO consultation_requests (student_id, slot_id, topic, mode, status)
SELECT student.id, slot.id, 'Project requirements', 'online', 'pending'
FROM students student
JOIN consultation_slots slot
  ON slot.lecturer_id = (
    SELECT lecturer.id FROM lecturers lecturer WHERE lecturer.staff_id = 'L001'
  )
  AND slot.slot_date = CURRENT_DATE + INTERVAL 1 DAY
  AND slot.start_time = '09:00'
WHERE student.matric_no = '290001'
  AND NOT EXISTS (
    SELECT 1 FROM consultation_requests existing_request
    WHERE existing_request.student_id = student.id
      AND existing_request.slot_id = slot.id
  )
  AND NOT EXISTS (
    SELECT 1 FROM consultation_requests active_request
    WHERE active_request.active_slot_id = slot.id
  );
