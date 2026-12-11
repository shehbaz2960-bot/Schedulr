# Phase 6 · MySQL setup

This is the database-only phase. The Flutter app still runs independently and uses its existing in-memory data. No login, OTP delivery, HTTP backend, or synchronization is connected yet. Phase 7 will create the TypeScript/Express API; cloud deployment comes later.

## 1. Create a development database

Use MySQL Server 8.0.16 or later (8.4 LTS recommended), with a local client such as DBeaver or MySQL Workbench. DBeaver/Workbench are clients, not the database server. If you already have a dedicated Aiven MySQL development database, you can use it instead; do not use a database containing unrelated or production data. XAMPP commonly uses MariaDB, which is not the target of this migration.

Connect using your own credentials. Run `SELECT VERSION();` to check the server. For a local MySQL server, execute `00_create_local_database.sql`, then select the `schedulr` database (in DBeaver, set it as active; alternatively run `USE schedulr;`). For Aiven, select the assigned or separately created development schema, using TLS with server certificate verification. The migration itself does not create or switch databases.

## 2. Import schema

Open `migrations/001_initial_schema.sql` and execute the **entire script** against the new empty database. In DBeaver, use Execute SQL Script (usually Alt+X), not just Execute SQL Statement. Check that the active database is correct first:

```sql
SELECT DATABASE() AS active_database, VERSION() AS mysql_version;
```

Refresh the database navigator. Run:

```sql
SHOW TABLES;
```

Expected: 11 tables. The migration creates no users or demo rows. It intentionally fails if these tables already exist, so do not blindly rerun it after a partial failure. MySQL DDL is not transactional as a whole. If an import fails, send the exact error and the `SHOW TABLES` output; do not drop an existing database.

## 3. Smoke test

Execute all of `tests/01_smoke_test.sql` as a script in the same connection. It should emit 11 checks marked PASS, across four result sets (8 + 1 + 1 + 1). The fixture exercises account records, OTP metadata, sessions, preferences, process numbering, snapshot persistence, single-run metrics, comparison results, idle Gantt segments and deletion cascades. It uses a random test email and dummy hash/digests only, not a real password or OTP. All fixture data is removed or rolled back. If the script errors, issue `ROLLBACK;` on the same connection and share the error. Auto-increment numbers can advance during tests; gaps in permanent IDs are normal.

These checks do not send email or establish authentication. See `../docs/PHASE_6.md` for integrity rules, expected results, and the API security contract.

## 4. Optional CLI (local MySQL, PowerShell)

If the `mysql` client is in PATH, start it from the root of the extracted project:

```powershell
mysql -u root -p
```

At the MySQL prompt (not PowerShell), use forward slashes; `SOURCE` is a MySQL client command:

```sql
SOURCE database/00_create_local_database.sql;
USE schedulr;
SOURCE database/migrations/001_initial_schema.sql;
SHOW TABLES;
SOURCE database/tests/01_smoke_test.sql;
```

Use the actual local administrative username if it is not `root`. Never put passwords on the command line or share connection credentials in chat. The future API must use a dedicated limited-privilege account, not root or the provider's administrator.

## 5. Verify Flutter regression baseline

Run the usual `flutter pub get`, `flutter analyze`, `flutter test`, `flutter run -d chrome`. Phase 6 makes no changes to `lib/`, `test/`, or dependencies. Expect the same 111 tests as Phase 5.

References: MySQL 8.0 manual, CHECK Constraints (https://dev.mysql.com/doc/refman/8.0/en/create-table-check-constraints.html) and Foreign Key Constraints (https://dev.mysql.com/doc/refman/8.0/en/create-table-foreign-keys.html).

## Optional: negative constraint tests

With Python installed, run the following from the project root (PowerShell):

```powershell
py -m pip install mysql-connector-python
py database/tests/check_constraints.py --user root --database schedulr
```

The runner prompts for the password and expects **11/11 negative checks passed**. For a remote server, also pass `--host <hostname> --port <port> --ssl-ca <ca-file>` and the correct username/database. It rolls back the fixture even if a check fails. This is optional if you test the same constraints manually; it is separate from the 11 positive SQL smoke checks. The Python runner was syntax-checked, but its database execution has not been verified here.
