-- phpMyAdmin SQL Dump
-- version 5.2.3
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Dec 30, 2026 at 08:09 PM
-- Server version: 10.11.19-MariaDB
-- PHP Version: 8.3.37

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `studentconsultationbookingsystem`
--

-- --------------------------------------------------------

--
-- Table structure for table `admins`
--

CREATE TABLE `admins` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `name` varchar(150) NOT NULL,
  `email` varchar(254) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `admins`
--

INSERT INTO `admins` (`id`, `name`, `email`, `password_hash`, `created_at`, `updated_at`) VALUES
(1, 'System Admin', 'admin@uum.edu', '$2y$10$GYRDCWRkJCybyqFDxcbxJ.AY1GcDKsZ.C5jbTkfA5bj9w/sgQnxc2', '2026-12-23 13:49:02', '2026-12-30 12:34:53');

-- --------------------------------------------------------

--
-- Table structure for table `auth_tokens`
--

CREATE TABLE `auth_tokens` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `token_hash` char(64) NOT NULL,
  `role` enum('student','lecturer','admin') NOT NULL,
  `user_id` bigint(20) UNSIGNED NOT NULL,
  `expires_at` datetime NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `auth_tokens`
--

INSERT INTO `auth_tokens` (`id`, `token_hash`, `role`, `user_id`, `expires_at`, `created_at`) VALUES
(4, '4668375b6f5189ee7e4fe91e713c921045727715578b1f26a9dceb26f2336369', 'student', 2, '2027-01-29 14:05:58', '2026-12-30 14:05:58'),
(5, '03a84e05094bdf66150a73b52037fd0c1c1920d19923abc7e29a79244fb43633', 'lecturer', 2, '2027-01-29 14:06:54', '2026-12-30 14:06:54'),
(6, '3ce9bfcbf1f6c03d0e8a2c244502cc1dffc89bfcd2f65c86a5ba2f73f6e7b296', 'student', 2, '2027-01-29 14:07:20', '2026-12-30 14:07:20');

-- --------------------------------------------------------

--
-- Table structure for table `consultation_reminders`
--

CREATE TABLE `consultation_reminders` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `request_id` bigint(20) UNSIGNED NOT NULL,
  `recipient_role` enum('student','lecturer') NOT NULL,
  `recipient_id` bigint(20) UNSIGNED NOT NULL,
  `reminder_type` enum('24h','30m') NOT NULL,
  `due_at` datetime NOT NULL,
  `delivered_at` datetime DEFAULT NULL,
  `dismissed_at` datetime DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `consultation_reminders`
--

INSERT INTO `consultation_reminders` (`id`, `request_id`, `recipient_role`, `recipient_id`, `reminder_type`, `due_at`, `delivered_at`, `dismissed_at`, `created_at`) VALUES
(5, 1, 'student', 2, '24h', '2026-12-30 09:00:00', '2026-12-30 22:07:20', '2026-12-30 22:07:32', '2026-12-30 14:07:04'),
(6, 1, 'student', 2, '30m', '2026-12-31 08:30:00', NULL, NULL, '2026-12-30 14:07:04'),
(7, 1, 'lecturer', 2, '24h', '2026-12-30 09:00:00', NULL, NULL, '2026-12-30 14:07:04'),
(8, 1, 'lecturer', 2, '30m', '2026-12-31 08:30:00', NULL, NULL, '2026-12-30 14:07:04');

-- --------------------------------------------------------

--
-- Table structure for table `consultation_requests`
--

CREATE TABLE `consultation_requests` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `student_id` bigint(20) UNSIGNED NOT NULL,
  `slot_id` bigint(20) UNSIGNED NOT NULL,
  `topic` text NOT NULL,
  `mode` enum('faceToFace','online') NOT NULL,
  `status` enum('pending','approved','rejected','completed','cancelled') NOT NULL DEFAULT 'pending',
  `lecturer_message` varchar(500) NOT NULL DEFAULT '',
  `active_slot_id` bigint(20) UNSIGNED GENERATED ALWAYS AS (case when `status` in ('pending','approved','completed') then `slot_id` else NULL end) STORED,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `consultation_requests`
--

INSERT INTO `consultation_requests` (`id`, `student_id`, `slot_id`, `topic`, `mode`, `status`, `lecturer_message`, `created_at`, `updated_at`) VALUES
(1, 2, 1, 'Project requirements', 'online', 'approved', '', '2026-12-30 12:34:53', '2026-12-30 14:07:04');

-- --------------------------------------------------------

--
-- Table structure for table `consultation_slots`
--

CREATE TABLE `consultation_slots` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `lecturer_id` bigint(20) UNSIGNED NOT NULL,
  `slot_date` date NOT NULL,
  `start_time` time NOT NULL,
  `end_time` time NOT NULL,
  `mode` enum('faceToFace','online') NOT NULL,
  `location` varchar(255) DEFAULT NULL,
  `meeting_link` varchar(2048) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ;

--
-- Dumping data for table `consultation_slots`
--

INSERT INTO `consultation_slots` (`id`, `lecturer_id`, `slot_date`, `start_time`, `end_time`, `mode`, `location`, `meeting_link`, `created_at`) VALUES
(1, 2, '2026-12-31', '09:00:00', '09:30:00', 'online', NULL, 'https://example.com/meeting-a', '2026-12-30 12:34:53'),
(2, 2, '2027-01-01', '14:00:00', '14:30:00', 'faceToFace', 'Room B-12', NULL, '2026-12-30 12:34:53'),
(3, 4, '2027-01-02', '11:00:00', '11:30:00', 'faceToFace', 'Room C-03', NULL, '2026-12-30 12:34:53'),
(4, 5, '2027-01-03', '10:00:00', '10:30:00', 'online', NULL, 'https://example.com/meeting-c', '2026-12-30 12:34:53');

-- --------------------------------------------------------

--
-- Table structure for table `lecturers`
--

CREATE TABLE `lecturers` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `name` varchar(150) NOT NULL,
  `email` varchar(254) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `staff_id` varchar(50) DEFAULT NULL,
  `department` varchar(120) DEFAULT NULL,
  `office` varchar(120) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `lecturers`
--

INSERT INTO `lecturers` (`id`, `name`, `email`, `password_hash`, `staff_id`, `department`, `office`, `created_at`, `updated_at`) VALUES
(2, 'Dr. Lecturer A', 'lecturer@uum.edu', '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu', 'L001', 'SOC', 'B13', '2026-12-24 09:42:02', '2026-12-30 12:34:53'),
(4, 'Dr. Lecturer B', 'lecturer2@uum.edu', '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu', 'L002', 'SOC', 'B14', '2026-12-30 12:34:53', '2026-12-30 12:34:53'),
(5, 'Dr. Lecturer C', 'lecturer3@uum.edu', '$2y$10$fmdEAx1J2JidSAauhnTxQ.DEgASEoUOo1pUFfmwRnKps7if2clsbu', 'L003', 'SOC', 'B15', '2026-12-30 12:34:53', '2026-12-30 12:34:53');

-- --------------------------------------------------------

--
-- Table structure for table `students`
--

CREATE TABLE `students` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `name` varchar(150) NOT NULL,
  `email` varchar(254) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `matric_no` varchar(50) DEFAULT NULL,
  `department` varchar(120) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `students`
--

INSERT INTO `students` (`id`, `name`, `email`, `password_hash`, `matric_no`, `department`, `created_at`, `updated_at`) VALUES
(2, 'Student A', 'student@uum.edu', '$2y$10$xZrBiiolVej2QCyikKKZzO.UqnVvElSkr.8iG02Mh1TvC2j4s0Jwi', '290001', 'SOC', '2026-12-24 09:42:02', '2026-12-30 12:34:53'),
(4, 'Student B', 'student2@uum.edu', '$2y$10$xZrBiiolVej2QCyikKKZzO.UqnVvElSkr.8iG02Mh1TvC2j4s0Jwi', '290002', 'SOC', '2026-12-30 12:34:53', '2026-12-30 12:34:53');

--
-- Indexes for dumped tables
--

--
-- Indexes for table `admins`
--
ALTER TABLE `admins`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_admins_email` (`email`);

--
-- Indexes for table `auth_tokens`
--
ALTER TABLE `auth_tokens`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_auth_tokens_hash` (`token_hash`),
  ADD KEY `idx_auth_tokens_user` (`role`,`user_id`),
  ADD KEY `idx_auth_tokens_expiry` (`expires_at`);

--
-- Indexes for table `consultation_reminders`
--
ALTER TABLE `consultation_reminders`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_reminder_recipient_type` (`request_id`,`recipient_role`,`recipient_id`,`reminder_type`),
  ADD KEY `idx_reminders_due` (`recipient_role`,`recipient_id`,`due_at`,`dismissed_at`);

--
-- Indexes for table `consultation_requests`
--
ALTER TABLE `consultation_requests`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_requests_active_slot` (`active_slot_id`),
  ADD KEY `idx_requests_student` (`student_id`),
  ADD KEY `idx_requests_slot_status` (`slot_id`,`status`);

--
-- Indexes for table `consultation_slots`
--
ALTER TABLE `consultation_slots`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_slots_lecturer_date` (`lecturer_id`,`slot_date`);

--
-- Indexes for table `lecturers`
--
ALTER TABLE `lecturers`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_lecturers_email` (`email`),
  ADD UNIQUE KEY `uq_lecturers_staff_id` (`staff_id`);

--
-- Indexes for table `students`
--
ALTER TABLE `students`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_students_email` (`email`),
  ADD UNIQUE KEY `uq_students_matric_no` (`matric_no`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `admins`
--
ALTER TABLE `admins`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT for table `auth_tokens`
--
ALTER TABLE `auth_tokens`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=7;

--
-- AUTO_INCREMENT for table `consultation_reminders`
--
ALTER TABLE `consultation_reminders`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT for table `consultation_requests`
--
ALTER TABLE `consultation_requests`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=3;

--
-- AUTO_INCREMENT for table `consultation_slots`
--
ALTER TABLE `consultation_slots`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `lecturers`
--
ALTER TABLE `lecturers`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=8;

--
-- AUTO_INCREMENT for table `students`
--
ALTER TABLE `students`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=7;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `consultation_reminders`
--
ALTER TABLE `consultation_reminders`
  ADD CONSTRAINT `fk_reminders_request` FOREIGN KEY (`request_id`) REFERENCES `consultation_requests` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `consultation_requests`
--
ALTER TABLE `consultation_requests`
  ADD CONSTRAINT `fk_requests_slot` FOREIGN KEY (`slot_id`) REFERENCES `consultation_slots` (`id`),
  ADD CONSTRAINT `fk_requests_student` FOREIGN KEY (`student_id`) REFERENCES `students` (`id`);

--
-- Constraints for table `consultation_slots`
--
ALTER TABLE `consultation_slots`
  ADD CONSTRAINT `fk_slots_lecturer` FOREIGN KEY (`lecturer_id`) REFERENCES `lecturers` (`id`);
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
