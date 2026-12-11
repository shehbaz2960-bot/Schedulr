-- Schedulr Phase 6 | Initial schema | MySQL 8.0.16+ (8.4 LTS recommended).
-- Select a NEW empty database before running this file. No USE, DROP, seed
-- accounts, or provider-specific privileges. MySQL DDL commits implicitly.
-- Run once; if a partial import fails, inspect the failure before retrying.

CREATE TABLE users (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  display_name VARCHAR(120) NOT NULL,
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  email_verified_at DATETIME(6) NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email),
  CONSTRAINT chk_users_name CHECK (CHAR_LENGTH(TRIM(display_name)) > 0),
  CONSTRAINT chk_users_email CHECK (CHAR_LENGTH(TRIM(email)) > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE auth_challenges (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  purpose ENUM('verify_email','reset_password') NOT NULL,
  -- HMAC-SHA256 digest with a server-only secret, NEVER the raw six-digit code.
  code_digest BINARY(32) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  expires_at DATETIME(6) NOT NULL,
  consumed_at DATETIME(6) NULL,
  failed_attempts TINYINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (id),
  KEY ix_challenges_user_purpose (user_id, purpose, created_at),
  KEY ix_challenges_expiry (expires_at),
  CONSTRAINT fk_challenges_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT chk_challenge_expiry CHECK (expires_at > created_at),
  CONSTRAINT chk_challenge_attempts CHECK (failed_attempts <= 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_sessions (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  -- SHA-256 digest of a cryptographically random refresh token (>=32 bytes).
  refresh_token_digest BINARY(32) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  expires_at DATETIME(6) NOT NULL,
  revoked_at DATETIME(6) NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_sessions_digest (refresh_token_digest),
  KEY ix_sessions_user (user_id, revoked_at),
  KEY ix_sessions_expiry (expires_at),
  CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT chk_session_expiry CHECK (expires_at > created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE user_preferences (
  user_id BIGINT UNSIGNED NOT NULL,
  theme ENUM('system','light','dark') NOT NULL DEFAULT 'system',
  playback_speed DECIMAL(3,1) NOT NULL DEFAULT 1.0,
  timeline_mode ENUM('live','full') NOT NULL DEFAULT 'live',
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (user_id),
  CONSTRAINT fk_preferences_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT chk_preferences_speed CHECK (playback_speed IN (0.5,1.0,2.0,4.0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE scenarios (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(120) NOT NULL,
  kind ENUM('workspace','saved') NOT NULL DEFAULT 'saved',
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  UNIQUE KEY uq_scenario_name (user_id, name),
  KEY ix_scenario_user_updated (user_id, updated_at),
  CONSTRAINT fk_scenario_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT chk_scenario_name CHECK (CHAR_LENGTH(TRIM(name)) > 0),
  -- Reserved name + per-user unique key enforce at most one workspace.
  CONSTRAINT chk_workspace_name CHECK (
    (kind = 'workspace' AND name = 'Current workspace') OR
    (kind = 'saved' AND name <> 'Current workspace'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE processes (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  scenario_id BIGINT UNSIGNED NOT NULL,
  -- Stable database ID is NOT the visible P1/P2 label. API derives Pn from order.
  sort_order INT UNSIGNED NOT NULL,
  name VARCHAR(255) NOT NULL,
  arrival_time INT UNSIGNED NOT NULL,
  burst_time INT UNSIGNED NOT NULL,
  priority INT UNSIGNED NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_process_order (scenario_id, sort_order),
  CONSTRAINT fk_process_scenario FOREIGN KEY (scenario_id) REFERENCES scenarios(id) ON DELETE CASCADE,
  CONSTRAINT chk_process_order CHECK (sort_order >= 1),
  CONSTRAINT chk_process_name CHECK (CHAR_LENGTH(TRIM(name)) > 0),
  CONSTRAINT chk_process_arrival CHECK (arrival_time <= 10000),
  CONSTRAINT chk_process_burst CHECK (burst_time BETWEEN 1 AND 2000),
  CONSTRAINT chk_process_priority CHECK (priority BETWEEN 1 AND 10000)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- A batch stores one immutable workload snapshot, with one result (simulation)
-- or eight results (comparison). No FK to mutable scenarios: history survives
-- editing/deleting a scenario. The scenario name is descriptive only.
CREATE TABLE simulation_batches (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  kind ENUM('simulation','comparison') NOT NULL,
  scenario_name VARCHAR(120) NULL,
  -- Matches the Phase 5 Flutter slider. MLFQ has fixed quanta 2 and 4.
  quantum INT UNSIGNED NOT NULL DEFAULT 2,
  engine_version VARCHAR(40) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  KEY ix_batch_user_created (user_id, created_at, id),
  CONSTRAINT fk_batch_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT chk_batch_quantum CHECK (quantum BETWEEN 1 AND 6)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE simulation_inputs (
  batch_id BIGINT UNSIGNED NOT NULL,
  position INT UNSIGNED NOT NULL,
  name VARCHAR(255) NOT NULL,
  arrival_time INT UNSIGNED NOT NULL,
  burst_time INT UNSIGNED NOT NULL,
  priority INT UNSIGNED NOT NULL,
  PRIMARY KEY (batch_id, position),
  CONSTRAINT fk_input_batch FOREIGN KEY (batch_id) REFERENCES simulation_batches(id) ON DELETE CASCADE,
  CONSTRAINT chk_input_name CHECK (CHAR_LENGTH(TRIM(name)) > 0),
  CONSTRAINT chk_input_arrival CHECK (arrival_time <= 10000),
  CONSTRAINT chk_input_burst CHECK (burst_time BETWEEN 1 AND 2000),
  CONSTRAINT chk_input_priority CHECK (priority BETWEEN 1 AND 10000)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE simulation_runs (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  batch_id BIGINT UNSIGNED NOT NULL,
  -- Exact stable names of the Flutter SchedulingAlgorithm enum.
  algorithm ENUM('fcfs','sjf','priority','roundRobin','srtf','preemptivePriority',
    'multilevelQueue','multilevelFeedbackQueue') NOT NULL,
  busy_time INT UNSIGNED NOT NULL,
  idle_time INT UNSIGNED NOT NULL,
  total_time INT UNSIGNED NOT NULL,
  average_waiting DECIMAL(14,9) NOT NULL,
  average_turnaround DECIMAL(14,9) NOT NULL,
  average_response DECIMAL(14,9) NOT NULL,
  cpu_utilization DECIMAL(12,9) NOT NULL,
  throughput DECIMAL(12,9) NOT NULL,
  context_switches INT UNSIGNED NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_batch_algorithm (batch_id, algorithm),
  UNIQUE KEY uq_run_batch (batch_id, id),
  CONSTRAINT fk_run_batch FOREIGN KEY (batch_id) REFERENCES simulation_batches(id) ON DELETE CASCADE,
  CONSTRAINT chk_run_time CHECK (total_time = busy_time + idle_time AND total_time > 0 AND busy_time > 0),
  CONSTRAINT chk_run_metrics CHECK (average_waiting >= 0 AND average_turnaround >= 0 AND average_response >= 0
    AND cpu_utilization BETWEEN 0 AND 100 AND throughput >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE simulation_metrics (
  batch_id BIGINT UNSIGNED NOT NULL,
  run_id BIGINT UNSIGNED NOT NULL,
  input_position INT UNSIGNED NOT NULL,
  completion_time INT UNSIGNED NOT NULL,
  turnaround_time INT UNSIGNED NOT NULL,
  waiting_time INT UNSIGNED NOT NULL,
  response_time INT UNSIGNED NOT NULL,
  PRIMARY KEY (run_id, input_position),
  CONSTRAINT fk_metric_run FOREIGN KEY (batch_id, run_id) REFERENCES simulation_runs(batch_id, id) ON DELETE CASCADE,
  CONSTRAINT fk_metric_input FOREIGN KEY (batch_id, input_position) REFERENCES simulation_inputs(batch_id, position) ON DELETE CASCADE,
  CONSTRAINT chk_metric_times CHECK (completion_time >= turnaround_time AND turnaround_time >= waiting_time
    AND waiting_time >= response_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE gantt_segments (
  batch_id BIGINT UNSIGNED NOT NULL,
  run_id BIGINT UNSIGNED NOT NULL,
  segment_order INT UNSIGNED NOT NULL,
  -- NULL denotes an IDLE segment; no fake process record is needed.
  input_position INT UNSIGNED NULL,
  start_time INT UNSIGNED NOT NULL,
  end_time INT UNSIGNED NOT NULL,
  PRIMARY KEY (run_id, segment_order),
  UNIQUE KEY uq_gantt_start (run_id, start_time),
  CONSTRAINT fk_gantt_run FOREIGN KEY (batch_id, run_id) REFERENCES simulation_runs(batch_id, id) ON DELETE CASCADE,
  CONSTRAINT fk_gantt_input FOREIGN KEY (batch_id, input_position) REFERENCES simulation_inputs(batch_id, position) ON DELETE CASCADE,
  CONSTRAINT chk_segment_duration CHECK (end_time > start_time),
  CONSTRAINT chk_segment_order CHECK (segment_order >= 1)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
