CREATE DATABASE IF NOT EXISTS studentconsultationbookingsystem
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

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

CREATE TABLE IF NOT EXISTS auth_tokens (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  token_hash CHAR(64) NOT NULL,
  role ENUM('student', 'lecturer', 'admin') NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  expires_at DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_auth_tokens_hash (token_hash),
  KEY idx_auth_tokens_user (role, user_id),
  KEY idx_auth_tokens_expiry (expires_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS consultation_slots (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  lecturer_id BIGINT UNSIGNED NOT NULL,
  slot_date DATE NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  mode ENUM('faceToFace', 'online') NOT NULL,
  location VARCHAR(255) NULL,
  meeting_link VARCHAR(2048) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_slots_lecturer_date (lecturer_id, slot_date),
  CONSTRAINT fk_slots_lecturer
    FOREIGN KEY (lecturer_id) REFERENCES lecturers (id)
    ON DELETE RESTRICT,
  CONSTRAINT chk_slot_time_order CHECK (end_time > start_time),
  CONSTRAINT chk_slot_mode_details CHECK (
    (mode = 'faceToFace' AND location IS NOT NULL AND meeting_link IS NULL)
    OR
    (mode = 'online' AND meeting_link IS NOT NULL AND location IS NULL)
  )
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS consultation_requests (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  student_id BIGINT UNSIGNED NOT NULL,
  slot_id BIGINT UNSIGNED NOT NULL,
  topic TEXT NOT NULL,
  mode ENUM('faceToFace', 'online') NOT NULL,
  status ENUM('pending', 'approved', 'rejected', 'completed', 'cancelled')
    NOT NULL DEFAULT 'pending',
  lecturer_message VARCHAR(500) NOT NULL DEFAULT '',
  active_slot_id BIGINT UNSIGNED
    GENERATED ALWAYS AS (
      CASE
        WHEN status IN ('pending', 'approved', 'completed') THEN slot_id
        ELSE NULL
      END
    ) STORED,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_requests_active_slot (active_slot_id),
  KEY idx_requests_student (student_id),
  KEY idx_requests_slot_status (slot_id, status),
  CONSTRAINT fk_requests_student
    FOREIGN KEY (student_id) REFERENCES students (id)
    ON DELETE RESTRICT,
  CONSTRAINT fk_requests_slot
    FOREIGN KEY (slot_id) REFERENCES consultation_slots (id)
    ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS consultation_reminders (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  request_id BIGINT UNSIGNED NOT NULL,
  recipient_role ENUM('student', 'lecturer') NOT NULL,
  recipient_id BIGINT UNSIGNED NOT NULL,
  reminder_type ENUM('24h', '30m') NOT NULL,
  due_at DATETIME NOT NULL,
  delivered_at DATETIME NULL,
  dismissed_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_reminder_recipient_type (
    request_id, recipient_role, recipient_id, reminder_type
  ),
  KEY idx_reminders_due (recipient_role, recipient_id, due_at, dismissed_at),
  CONSTRAINT fk_reminders_request
    FOREIGN KEY (request_id) REFERENCES consultation_requests (id)
    ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT IGNORE INTO admins (name, email, password_hash)
VALUES (
  'System Admin',
  'admin@uum.edu',
  '$2y$10$GYRDCWRkJCybyqFDxcbxJ.AY1GcDKsZ.C5jbTkfA5bj9w/sgQnxc2'
);
