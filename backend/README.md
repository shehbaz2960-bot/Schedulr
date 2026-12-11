# Schedulr Phase 7 — local REST API

## 1. Requirements
- Existing local `schedulr` database (all 11 Phase 6 tables). Do not recreate it.
- Node.js 22 or later, npm, Postman desktop. Use PowerShell in VS Code.
- This phase binds the API to localhost. Real registration/login, JWT/refresh separation, OTP, cloud TLS, Flutter integration, and history writes are later phases. The CLI creates an isolated development-only account and a short-lived opaque bearer session. It does not send real email or allow password login. Do not deploy this phase publicly.

## 2. Set up a database account
In DBeaver using the existing root connection, select a private strong password and replace `REPLACE_WITH_YOUR_OWN_PASSWORD` in the following SQL before running it. Do not publish the SQL containing your password. If the account already exists, use its existing password or change it deliberately.

```sql
CREATE USER 'schedulr_api'@'127.0.0.1' IDENTIFIED BY 'REPLACE_WITH_YOUR_OWN_PASSWORD';
GRANT SELECT, INSERT, UPDATE, DELETE ON schedulr.* TO 'schedulr_api'@'127.0.0.1';
```

## 3. Install dependencies and configure
From the extracted project directory:
```powershell
cd backend
node --version
npm.cmd --version
npm.cmd install
Copy-Item .env.example .env
```
Open `backend/.env` in VS Code and fill `DB_PASSWORD` with your own database-account password (quote if it contains `#` or spaces). Never commit `.env`. No root password is needed by this backend. Run:
```powershell
npm.cmd test
npm.cmd run dev
```
Keep this terminal running. Open `http://127.0.0.1:3000/api/health` and `http://127.0.0.1:3000/api/health/db` in your browser. Expect `status: ok` and `tables: 11` for the database endpoint. If connection fails, verify host, credentials and MySQL service; no schema reimport is necessary.

## 4. Postman
In a second VS Code terminal, navigate to `backend` and run:
```powershell
npm.cmd run fixture
```
This creates a disposable verified test account with a workspace and prints an opaque bearer token valid for 24 hours. Do not share the token or sync it to a shared Postman workspace. Import `postman/Schedulr_Phase_7.postman_collection.json` into Postman. Set the collection's local `token` variable to the printed token, keep `baseUrl` at `http://127.0.0.1:3000`, and run all 18 requests in order. The runner carries forward scenario/process IDs automatically. All HTTP/status and data assertions should pass. If running manually, click each request in order and Send. Do not execute requests with a shared token.

Additional ownership check: create a second fixture with `npm.cmd run fixture`, create a saved scenario using the first token and note its returned ID, then request GET `/api/scenarios/<first account's scenario id>` using the second token. Expected HTTP 404. Switch back to the first token and delete that scenario.

When finished, delete each disposable account using its exact printed email:
```powershell
npm.cmd run fixture -- --cleanup "phase7-EXACT-UUID@example.invalid"
```
This cascades only the selected fixture account's records. Remove the token from Postman.

## 5. API design
| Method | Path | Description |
|---|---|---|
| GET | /api/health | Server health (public locally) |
| GET | /api/health/db | Check required schema tables (public locally) |
| GET | /api/me | Current account |
| GET/POST | /api/scenarios | List/create own scenarios |
| GET/PUT/DELETE | /api/scenarios/:sid | Read/rename/delete own saved scenario |
| GET/POST | /api/scenarios/:sid/processes | List/add own processes |
| PUT/DELETE | /api/scenarios/:sid/processes/:pid | Edit/delete own processes |
| GET/PUT | /api/preferences | Read/update preferences |

Process JSON: `{"name":"Worker","arrivalTime":0,"burstTime":5,"priority":1}`. IDs are strings; display labels P1, P2 etc. are derived from insertion order. Deletes compact order inside a transaction. Workspaces cannot be renamed or deleted. Maximum 200 processes and 2000ms total burst per scenario. Ownership is checked server-side using the session, not a client-provided user ID. All query inputs are parameterized. No CORS is enabled yet; browser frontend integration is not part of this phase.

## 6. Verification and limitations
14 pure validation tests passed in the authoring environment using TypeScript's no-check transpilation and Node test runner. npm registry access was unavailable, so the full typed build, live MySQL queries and Postman run must be verified locally. No changes were made to Flutter code/tests or the database schema. The Phase 6 smoke test's last comparison now explicitly matches the email collation; you do not need to rerun it if you already passed it.
