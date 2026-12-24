USE studentconsultationbookingsystem;

CREATE TABLE IF NOT EXISTS students (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name VARCHAR(150) NOT NULL,
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  matric_no VARCHAR(50) NULL,
  department VARCHAR(120) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_students_email (email),
  UNIQUE KEY uq_students_matric_no (matric_no)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS lecturers (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name VARCHAR(150) NOT NULL,
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  staff_id VARCHAR(50) NULL,
  department VARCHAR(120) NULL,
  office VARCHAR(120) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_lecturers_email (email),
  UNIQUE KEY uq_lecturers_staff_id (staff_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS admins (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name VARCHAR(150) NOT NULL,
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_admins_email (email)
) ENGINE=InnoDB;

INSERT INTO students (
  id, name, email, password_hash, matric_no, department, created_at, updated_at
)
SELECT id, name, email, password_hash, matric_no, department, created_at, updated_at
FROM users
WHERE role = 'student';

INSERT INTO lecturers (
  id, name, email, password_hash, staff_id, department, office, created_at,
  updated_at
)
SELECT id, name, email, password_hash, staff_id, department, office, created_at,
  updated_at
FROM users
WHERE role = 'lecturer';

INSERT INTO admins (id, name, email, password_hash, created_at, updated_at)
SELECT id, name, email, password_hash, created_at, updated_at
FROM users
WHERE role = 'admin';

ALTER TABLE consultation_slots
  DROP FOREIGN KEY fk_slots_lecturer;

ALTER TABLE consultation_requests
  DROP FOREIGN KEY fk_requests_student;

ALTER TABLE consultation_requests
  DROP FOREIGN KEY fk_requests_slot;

ALTER TABLE consultation_slots
  ADD CONSTRAINT fk_slots_lecturer
    FOREIGN KEY (lecturer_id) REFERENCES lecturers (id)
    ON DELETE RESTRICT;

ALTER TABLE consultation_requests
  ADD CONSTRAINT fk_requests_student
    FOREIGN KEY (student_id) REFERENCES students (id)
    ON DELETE RESTRICT;

ALTER TABLE consultation_requests
  ADD CONSTRAINT fk_requests_slot
    FOREIGN KEY (slot_id) REFERENCES consultation_slots (id)
    ON DELETE RESTRICT;

DROP TABLE users;

INSERT IGNORE INTO admins (name, email, password_hash)
VALUES (
  'System Admin',
  'admin@uum.edu',
  '$2y$10$Gde8qC1deC96juw5trOMTeDeK/bj311VhK7S21DeEg2K/giq3RYBC'
);
