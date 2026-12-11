# Phase 6 — Database foundation

## Scope and status

Phase 5 was verified by the user. Phase 6 introduces a MySQL schema and a repeatable transaction-based smoke test, while preserving the verified Flutter application byte for byte. Target: MySQL 8.0.16+ / 8.4 LTS, InnoDB, utf8mb4. There is no live database connection or API in this phase. A MySQL server and Flutter SDK were not available in the editing environment; the SQL and app must be verified locally.

## Entity relationship diagram

```mermaid
erDiagram
    users ||--o{ auth_challenges : requests
    users ||--o{ user_sessions : owns
    users ||--o| user_preferences : configures
    users ||--o{ scenarios : owns
    scenarios ||--o{ processes : contains
    users ||--o{ simulation_batches : saves
    simulation_batches ||--o{ simulation_inputs : snapshots
    simulation_batches ||--o{ simulation_runs : contains
    simulation_runs ||--o{ simulation_metrics : reports
    simulation_inputs ||--o{ simulation_metrics : measures
    simulation_runs ||--o{ gantt_segments : schedules
    simulation_inputs o|--o{ gantt_segments : executes
```

`gantt_segments.input_position` is NULL for idle intervals. Composite foreign keys constrain metrics and segments to the same batch as their run. A simulation batch stores one run; a comparison batch stores all eight, using the same immutable workload. The API must insert the batch and all child rows in one transaction; incomplete saves must roll back. No live scenario foreign key is required for history, so deleting a scenario does not remove its historical runs. Deleting a user removes their dependent data.

| Table | Purpose |
|---|---|
| users | Account identity, password hash, verification timestamp |
| auth_challenges | Expiring email verification and password recovery challenges |
| user_sessions | Refresh-token digests, expiry, revocation |
| user_preferences | Theme, playback speed and timeline mode |
| scenarios | Working process list and named saved lists |
| processes | Stable IDs, insertion order, workload values |
| simulation_batches | Owner, run/comparison type, quantum, engine policy version |
| simulation_inputs | Immutable input snapshot shared by a batch |
| simulation_runs | Algorithm-level result and six performance metrics |
| simulation_metrics | Completion, turnaround, waiting and response per process |
| gantt_segments | Ordered execution intervals (including idle) |

## Mapping to Phase 5

- `ProcessModel.id` is a displayed label, P1/P2/etc., not a durable database key. Read live processes ordered by `sort_order`, and derive P1...Pn from their positions. Keep database IDs stable. Appending and compacting positions must be transactional and protected against concurrent edits; lock the parent scenario first. The `Current workspace` name is reserved and unique per user. Registering a user should create their workspace and preferences transactionally. Named scenarios are separate copies.
- `arrivalTime`, `burstTime`, `priority` map to `arrival_time`, `burst_time`, `priority`. Stored times are simulated integer milliseconds. Runtime status, remaining time and current simulation clock are derived; they are not persisted in the mutable process table.
- `SchedulingAlgorithm.name` maps directly to the `simulation_runs.algorithm` enum. `quantum` is 1–6 ms (Round Robin / MLQ); MLFQ uses fixed 2/4 ms quanta and a final FCFS queue under the current engine. `engine_version` should be a stable server-recognized version of the policy; `phase5-v1` is the proposed first version. Context-switch overhead is zero and transitions across idle do not count as switches.
- `SchedulingResult` and `AlgorithmPerformance` map to `simulation_runs`, `simulation_metrics` and `gantt_segments`. Save complete results rather than the current partial playback position. Historical labels are reconstructed from snapshot positions, not current scenario rows. Throughput is jobs per simulated millisecond; CPU utilization is a percentage in [0,100].
- The schema introduces 120-character display/scenario names, 255-character process names, and 254-character emails. Later UI/API validation must enforce these lengths. API should normalize emails (trim, lowercase); use a consistent internationalized-email policy. The case-insensitive database collation enforces uniqueness under its comparison rules. Use UTC for account timestamps. For JavaScript/JSON, expose BIGINT identifiers as decimal strings to avoid unsafe integer coercion. The API should serialize DECIMAL values explicitly.
- MySQL row checks enforce individual arrival/burst/priority bounds, sensible time/metric values and allowed preferences. The API must enforce 1–200 input processes for saved results, at most 200 processes and 2000 ms total burst per scenario, valid unique consecutive positions for snapshots, no overlapping/gapped Gantt intervals, all computed metrics and algorithm-specific consistency. Empty workspaces/scenarios are allowed. Do not trust client-supplied computed metrics; validate/recompute before accepting saved results. Single/comparison batch run cardinality is also an API invariant.

## Security contract for subsequent phases

- No plaintext passwords, raw OTPs, refresh tokens, DB passwords, or API secrets in application tables, repository, or Flutter bundle. Hash passwords server-side using a vetted password-hashing library; the SQL column accommodates encoded hashes. Do not use SQL SHA2 for passwords.
- OTPs: generate six digits with cryptographic randomness; store HMAC-SHA256 of the challenge context and code under a server-only secret. Enforce a five-minute TTL, max five failed attempts, resend cooldown, rate limits by account and IP, invalidate earlier codes, compare in constant time and atomically consume a valid code. Verification updates `email_verified_at`; password reset changes the password hash and revokes existing sessions. Expiry/rate limits need backend logic, not just the schema.
- Sessions: store SHA-256 digests of high-entropy refresh tokens, rotate/revoke on refresh/logout and verify expiry. Short-lived access JWTs and server-side authorization will be designed in Phase 7–9. Verified email required for normal authenticated endpoints. On Android use secure storage; on web use an appropriate secure HTTP-only cookie/session design and CSRF controls where needed.
- Every query must enforce ownership via authenticated user ID. Foreign keys alone are not authorization. Use parameterized SQL, restricted API DB privileges, TLS with verified CA on hosted DB, secrets in backend environment only, and avoid logging passwords/OTP/token values. This is a semester-project design, not an audited production security system.

## Smoke test fixture

Workload: P1 arrives at 0, burst 2; P2 arrives at 4, burst 3. All algorithms complete these nonoverlapping jobs in 7 ms. Expected: busy 5, idle 2, average waiting 0, average turnaround 2.5, response 0, utilization 71.428571%, throughput 0.285714 jobs/ms, context switches 0. Run the 11 checks in `database/tests/01_smoke_test.sql`; this checks persistence/relationships, not scheduling computation (already covered in Flutter tests).

Before final acceptance, verify these negative cases in a development database using a transaction and rollback (or the optional Python runner): duplicate email, duplicate scenario order, duplicate workspace, zero burst, arrival >10000, zero priority, expired-before-created challenge, invalid Gantt duration, orphan FK, and cross-batch reference. Expected: each INSERT fails; never disable foreign key checks.

## Phase completion criteria

1. Schema imports with no SQL errors, all 11 tables appear.
2. All 11 smoke checks PASS, and no fixture accounts remain.
3. Flutter regression checks continue to pass (111 tests expected from Phase 5).
4. Phase 7 implements actual API connectivity and validation; Phase 8–9 adds login/signup/verification; Phase 10 deploys the API/database and connects Flutter. No cloud credentials are needed in Phase 6 if you test locally.
