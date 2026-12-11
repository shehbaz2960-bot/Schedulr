-- Run as a whole SQL script, in the SAME connection, on your development DB.
-- No real account, credentials, or permanent test rows are created.
-- If any statement fails, stop and issue ROLLBACK; in the same connection.
SET time_zone = '+00:00';
START TRANSACTION;
SET @test_email = CONCAT('phase6-', UUID(), '@example.invalid');
INSERT INTO users (display_name, email, password_hash)
VALUES ('Phase 6 fixture', @test_email, 'TEST-ONLY-NOT-A-PASSWORD-HASH');
SET @uid = LAST_INSERT_ID();
INSERT INTO user_preferences (user_id) VALUES (@uid);
INSERT INTO auth_challenges (user_id, purpose, code_digest, expires_at)
VALUES (@uid, 'verify_email', RANDOM_BYTES(32), UTC_TIMESTAMP(6) + INTERVAL 5 MINUTE);
SET @challenge_id = LAST_INSERT_ID();
UPDATE auth_challenges SET consumed_at = UTC_TIMESTAMP(6) WHERE id = @challenge_id;
UPDATE users SET email_verified_at = UTC_TIMESTAMP(6) WHERE id = @uid;
INSERT INTO user_sessions (user_id, refresh_token_digest, expires_at)
VALUES (@uid, RANDOM_BYTES(32), UTC_TIMESTAMP(6) + INTERVAL 7 DAY);
SET @session_id = LAST_INSERT_ID();
INSERT INTO scenarios (user_id, name, kind) VALUES (@uid, 'Current workspace', 'workspace');
SET @scenario_id = LAST_INSERT_ID();
INSERT INTO processes (scenario_id, sort_order, name, arrival_time, burst_time, priority)
VALUES (@scenario_id, 1, 'Job A', 0, 2, 1), (@scenario_id, 2, 'Job B', 4, 3, 2);
SET @original_p2 = (SELECT id FROM processes WHERE scenario_id = @scenario_id AND sort_order = 2);

-- FCFS: P1 0..2, IDLE 2..4, P2 4..7. No context switches across idle time.
INSERT INTO simulation_batches (user_id, kind, scenario_name, quantum, engine_version)
VALUES (@uid, 'simulation', 'Current workspace', 2, 'phase5-v1');
SET @batch_id = LAST_INSERT_ID();
INSERT INTO simulation_inputs (batch_id, position, name, arrival_time, burst_time, priority)
SELECT @batch_id, sort_order, name, arrival_time, burst_time, priority FROM processes
WHERE scenario_id = @scenario_id ORDER BY sort_order;
INSERT INTO simulation_runs (batch_id, algorithm, busy_time, idle_time, total_time,
  average_waiting, average_turnaround, average_response, cpu_utilization, throughput, context_switches)
VALUES (@batch_id, 'fcfs', 5, 2, 7, 0, 2.5, 0, 500.000000000/7, 2.000000000/7, 0);
SET @run_id = LAST_INSERT_ID();
INSERT INTO simulation_metrics (batch_id, run_id, input_position, completion_time, turnaround_time, waiting_time, response_time)
VALUES (@batch_id, @run_id, 1, 2, 2, 0, 0), (@batch_id, @run_id, 2, 7, 3, 0, 0);
INSERT INTO gantt_segments (batch_id, run_id, segment_order, input_position, start_time, end_time)
VALUES (@batch_id, @run_id, 1, 1, 0, 2), (@batch_id, @run_id, 2, NULL, 2, 4), (@batch_id, @run_id, 3, 2, 4, 7);

-- One comparison batch can hold multiple results against a single snapshot.
INSERT INTO simulation_batches (user_id, kind, scenario_name, quantum, engine_version)
VALUES (@uid, 'comparison', 'Current workspace', 2, 'phase5-v1');
SET @comparison_id = LAST_INSERT_ID();
INSERT INTO simulation_inputs (batch_id, position, name, arrival_time, burst_time, priority)
SELECT @comparison_id, position, name, arrival_time, burst_time, priority FROM simulation_inputs WHERE batch_id = @batch_id;
INSERT INTO simulation_runs (batch_id, algorithm, busy_time, idle_time, total_time,
  average_waiting, average_turnaround, average_response, cpu_utilization, throughput, context_switches)
SELECT @comparison_id, a.algorithm, 5, 2, 7, 0, 2.5, 0, 500.000000000/7, 2.000000000/7, 0
FROM (SELECT 'fcfs' AS algorithm UNION ALL SELECT 'sjf' UNION ALL SELECT 'priority'
  UNION ALL SELECT 'roundRobin' UNION ALL SELECT 'srtf' UNION ALL SELECT 'preemptivePriority'
  UNION ALL SELECT 'multilevelQueue' UNION ALL SELECT 'multilevelFeedbackQueue') AS a;
INSERT INTO simulation_metrics (batch_id, run_id, input_position, completion_time, turnaround_time, waiting_time, response_time)
SELECT @comparison_id, r.id, m.input_position, m.completion_time, m.turnaround_time, m.waiting_time, m.response_time
FROM simulation_runs r CROSS JOIN simulation_metrics m
WHERE r.batch_id = @comparison_id AND m.run_id = @run_id;
INSERT INTO gantt_segments (batch_id, run_id, segment_order, input_position, start_time, end_time)
SELECT @comparison_id, r.id, g.segment_order, g.input_position, g.start_time, g.end_time
FROM simulation_runs r CROSS JOIN gantt_segments g
WHERE r.batch_id = @comparison_id AND g.run_id = @run_id;

-- Remove first live process and shift its visible position, not its DB identity.
DELETE FROM processes WHERE scenario_id = @scenario_id AND sort_order = 1;
UPDATE processes SET sort_order = 1 WHERE id = @original_p2;
SELECT '01 account + email verification record' AS test,
  IF((SELECT COUNT(*) FROM users WHERE id=@uid AND email_verified_at IS NOT NULL)=1
  AND (SELECT COUNT(*) FROM auth_challenges WHERE id=@challenge_id AND consumed_at IS NOT NULL)=1,'PASS','FAIL') AS result
UNION ALL SELECT '02 session and preferences', IF((SELECT COUNT(*) FROM user_sessions WHERE id=@session_id)=1
  AND (SELECT COUNT(*) FROM user_preferences WHERE user_id=@uid AND theme='system')=1,'PASS','FAIL')
UNION ALL SELECT '03 permanent ID after renumbering', IF((SELECT COUNT(*) FROM processes WHERE id=@original_p2 AND sort_order=1)=1,'PASS','FAIL')
UNION ALL SELECT '04 unchanged snapshot after edit', IF((SELECT COUNT(*) FROM simulation_inputs WHERE batch_id=@batch_id)=2
  AND (SELECT COUNT(*) FROM simulation_inputs WHERE batch_id=@batch_id AND position=1 AND name='Job A')=1,'PASS','FAIL')
UNION ALL SELECT '05 FCFS metric roundtrip', IF((SELECT COUNT(*) FROM simulation_runs WHERE id=@run_id AND busy_time=5 AND idle_time=2 AND total_time=7
  AND ABS(cpu_utilization-500.000000000/7)<0.000001 AND ABS(throughput-2.000000000/7)<0.000001 AND average_turnaround=2.5)=1,'PASS','FAIL')
UNION ALL SELECT '06 per-process metrics', IF((SELECT COUNT(*) FROM simulation_metrics WHERE run_id=@run_id)=2,'PASS','FAIL')
UNION ALL SELECT '07 idle Gantt interval', IF((SELECT COUNT(*) FROM gantt_segments WHERE run_id=@run_id AND input_position IS NULL AND start_time=2 AND end_time=4)=1,'PASS','FAIL')
UNION ALL SELECT '08 eight comparison results', IF((SELECT COUNT(*) FROM simulation_runs WHERE batch_id=@comparison_id)=8
  AND (SELECT COUNT(*) FROM simulation_metrics WHERE batch_id=@comparison_id)=16
  AND (SELECT COUNT(*) FROM gantt_segments WHERE batch_id=@comparison_id)=24,'PASS','FAIL');

DELETE FROM scenarios WHERE id=@scenario_id;
SELECT '09 history survives scenario deletion' AS test, IF(
 (SELECT COUNT(*) FROM processes WHERE scenario_id=@scenario_id)=0 AND
 (SELECT COUNT(*) FROM simulation_batches WHERE id=@batch_id)=1 AND
 (SELECT COUNT(*) FROM simulation_inputs WHERE batch_id=@batch_id)=2,'PASS','FAIL') AS result;
DELETE FROM users WHERE id=@uid;
SELECT '10 account deletion cascades' AS test, IF(
 (SELECT COUNT(*) FROM auth_challenges WHERE user_id=@uid)=0 AND
 (SELECT COUNT(*) FROM user_sessions WHERE user_id=@uid)=0 AND
 (SELECT COUNT(*) FROM user_preferences WHERE user_id=@uid)=0 AND
 (SELECT COUNT(*) FROM simulation_batches WHERE user_id=@uid)=0 AND
 (SELECT COUNT(*) FROM simulation_inputs WHERE batch_id IN (@batch_id,@comparison_id))=0 AND
 (SELECT COUNT(*) FROM simulation_runs WHERE batch_id IN (@batch_id,@comparison_id))=0 AND
 (SELECT COUNT(*) FROM simulation_metrics WHERE batch_id IN (@batch_id,@comparison_id))=0 AND
 (SELECT COUNT(*) FROM gantt_segments WHERE batch_id IN (@batch_id,@comparison_id))=0,'PASS','FAIL') AS result;
ROLLBACK;
SELECT '11 rollback / no fixture account remains' AS test, IF((SELECT COUNT(*) FROM users WHERE email=CONVERT(@test_email USING utf8mb4) COLLATE utf8mb4_unicode_ci)=0,'PASS','FAIL') AS result;
