USE studentconsultationbookingsystem;

ALTER TABLE consultation_requests
  ADD COLUMN lecturer_message VARCHAR(500) NOT NULL DEFAULT '' AFTER status;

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
