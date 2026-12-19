# BarcodeAttendance — shared Data project + Web API + web portal

```
BarcodeAttendance.sln
src/BarcodeAttendance.Data             EF Core entities, DbContext, seeder AND the shared business rules
                                       (LectureService, VisitService, SemesterScheduler, rules in Rules.cs)
src/BarcodeAttendance.Api              ASP.NET Core Web API used by the Flutter app
src/WebApplicationQR-CodeStudent       the MVC web portal (teacher dashboard + department head), now on the same database
tests/BarcodeAttendance.Tests          xUnit tests: rules, services, the real API in memory, the portal services
```

The API and the web portal never talk to each other: both use the same database and the same domain services, so a lecture
started on the web is the lecture the phone sees, and a visit accepted on the web counts in the mobile summary.

## Run it (SQL Server / LocalDB required)

```powershell
dotnet tool install --global dotnet-ef        # once
cd BarcodeAttendance
dotnet ef migrations add InitialCreate -p src/BarcodeAttendance.Data -s src/BarcodeAttendance.Api
dotnet run --project src/BarcodeAttendance.Api          # https://localhost:7100  (mobile API)
dotnet run --project src/WebApplicationQR-CodeStudent   # https://localhost:7240  (web portal)
```

Start either one first: in Development the first to start creates the database and loads the demo data.

In Development the app applies migrations and loads demo data on startup.
Connection string: `ConnectionStrings:DefaultConnection` in `appsettings.json`
(both apps use the key `DefaultConnection`; the old misspelled `DefultConnection` is gone).
Try the endpoints with `BarcodeAttendance.Api.http` (VS / VS Code REST Client).

Demo accounts (Development only): `admin` / `Admin#1234`, `teacher` / `Teacher#1234`.
Students register through the API with roster numbers `20260001`–`20260006`.
Invite codes: `DEMO-COURSE-01`, `DB2-2026-A1`, `DB2-2026-B2`, `SE3-2026-K9` (and `1215225`, already used).

## Connect Flutter

The Flutter client only accepts an **HTTPS** base URL with a certificate the phone trusts:

```powershell
flutter run --dart-define=API_BASE_URL=https://<your-host>
flutter run --dart-define=API_BASE_URL=https://<your-host> --dart-define=STUDENT_REGISTRATION_ENABLED=true
```

For a physical phone use a dev tunnel (Visual Studio "Dev Tunnels", Cloudflare Tunnel, ngrok).

## Status against API_HANDOFF.md

| Done | Endpoints |
|---|---|
| ✅ | `POST /api/auth/teacher/register`, `teacher/login`, `student/login`, `student/register`, `logout` |
| ✅ | `PUT /api/profile`, `PUT /api/profile/teacher-credentials`, `PUT /api/profile/password` |
| ✅ step 4 | `GET teacher/semester`, `POST teacher/semester/lectures/{id}/start` and `/skip`, `GET sessions`, `POST sessions/{id}/renew` and `/end`, `GET sessions/{id}/attendance` |
| ✅ step 5 | `POST attendance/mark`, `GET teacher/attendance-visits`, `PUT sessions/{id}/attendance-visits/{studentId}`, `GET attendance/groups/{year}/{group}`, `GET student/attendance-summary` |
| ✅ | `PUT teacher/notification-device` (stores the Firebase id; nothing is sent yet) |
| ✅ step 6 | offline start: `offlineGrant` inside `GET teacher/semester`, offline proof in `POST .../start`, `202 AWAITING_CONFIRMATION` for scans of a not-yet-synced lecture |
| ✅ step 7 | Firebase notification for new visit requests: notification cycle + outbox table + background worker |

## Build and test

```powershell
./build.ps1            # restore, build, test, publish both apps into ./artifacts   (./build.sh on Linux/macOS)
dotnet test            # tests only; see tests/README.md (integration tests need SQL Server or LocalDB, otherwise they are skipped)
```

Nothing in this solution had been compiled by its author's tooling when it was handed over (no .NET SDK was available), so the first
`dotnet build` may report small errors; fix them first, then run the tests, which are the safety net for everything below.

## The web portal on the database

What changed compared with the demo (`DemoPortalStore` is deleted):

| Area | Before | Now |
|---|---|---|
| Sign-in | one hard-coded teacher/admin, password `1234` in plain text, in-memory session | accounts in the database, hashed passwords, encrypted auth cookie, role checks with `[Authorize(Roles=...)]`, a disabled account is signed out immediately |
| Start a lecture | fake session id and token made in the browser | real lecture + QR token from the server (same `LectureService` as the API). The "start" links redirect to `Dashboard/Lecture?sessionId=…`, so refreshing never starts a second lecture |
| QR studio | countdown, renew and end only simulated by JavaScript | the countdown follows the server's expiry; **Renew** and **End** call the server (`Dashboard/RenewQr`, `Dashboard/EndLecture`); the attendee list refreshes every 5 s |
| Lectures from the phone | not visible | the web history shows every lecture and attendee, including those started from the phone |
| Visit requests | list that only disappeared | same `VisitService` as the API: accept creates the attendance record, and the push-notification cycle closes correctly |
| Group table | made-up statuses | the real table: `حاضر` / `غير مسجّل` / `—` |
| Admin | lists in memory | subjects, invite codes, roster, devices and semester stored in the database; unbinding a device also signs the student out of the app |
| Semester | "active week" typed in | calculated from the first Sunday; saving the settings regenerates the lecture slots of every subject |

Things that behave differently on purpose:

* **Passwords** need 8 characters (same rule as the mobile API, because the accounts are shared). Dev accounts: `admin` / `Admin#1234`, `teacher` / `Teacher#1234`. The demo shortcuts on the login page only appear in Development.
* **Invite codes** are now random (`K7M2Q-9XPDA`, about 50 bits instead of 4 digits). An *unused* code is kept readable so the department head can copy it; it is erased the moment the code is used, after which only `••••225` is shown. "Reissue" on a used code issues a **new** invite instead of reviving the old one (the teacher still needs the original code to change credentials).
* **Teacher seats**: `TeacherSeatQuota` is now enforced when issuing invites (it was only a label before).
* **Theory lectures are planned per group**, exactly like the mobile app does, so "another lecture" always asks for the group.
* **Weekday and date of a slot** are derived (theory on Sunday, practical on Monday–Wednesday by group) because the schedule has no weekday column yet. Add one when the department defines the real timetable.
* The web portal does **not** use the API; it never calls it.

## Firebase push notifications (step 7)

1. In the Firebase console create a **service account** key (Project settings → Service accounts) and save the JSON **outside the repository**.
2. Set `Firebase:ProjectId` and `Firebase:ServiceAccountPath` (use user-secrets or environment variables, never commit the file):
   `dotnet user-secrets set "Firebase:ProjectId" "your-project" --project src/BarcodeAttendance.Api`
3. Without `Firebase:ProjectId` the app works normally; notifications just stay queued in `NotificationOutbox` and the worker logs one warning.

How it works: the first visit request that arrives while a teacher's inbox is empty opens a *cycle* and queues **one** notification
(`TeacherInboxStates` + `NotificationOutbox`, unique per teacher and cycle). More requests join the open cycle silently. When the teacher
decides the last pending request the cycle closes, so the next request notifies again. The worker re-checks the cycle before every
attempt, retries Firebase failures with a growing delay (the same cycle id every time), drops events older than 1 hour, and removes a
device only when Firebase says that installation no longer exists. The message targets the installation id (`message.fid`, checked
against Firebase's REST reference) and contains no student data.

## Offline start (step 6)

* When the teacher downloads the plan, the server reserves a **session id** (database sequence `SessionIds`, shared with real lectures)
  and a random token for the next planned lecture of each group and kind in the current teaching week, valid until the end of the campus day.
  Downloading again returns the same unused grant.
* The phone starts the lecture offline and shows a QR code with that id and token. When it reconnects it sends
  `{offlineSessionId, token, startedAt, expiresAt}`. The server creates the lecture **under that id** with the phone's start time if the grant
  is the teacher's own and unused, the times fit the grant window and `MaxSyncDelayMinutes`, and the slot is still free. Anything else answers
  `400 OFFLINE_ACTIVATION_REJECTED`. The same proof sent twice returns the same lecture.
* A student who scans before the sync gets `202 AWAITING_CONFIRMATION`. **Difference from the handoff:** the server does not store that scan;
  the app keeps it and sends it again later (the scan time it reports is what counts, so nothing is lost).
* Grants are only issued on study days inside the semester. In Development, test this on a Sunday–Thursday.

## Configuration for attendance rules (`Attendance` section)

| Key | Default | Meaning |
|---|---|---|
| `RequireStudyDay` | `true` (off in Development) | lectures can only start Sunday–Thursday inside the semester |
| `QrLifetimeMinutes` | `15` | validity of one QR token |
| `MaxSyncDelayMinutes` | `1440` | **team decision pending**: oldest offline scan the server accepts |
| `MaxLocationAccuracyMeters` | `50` | worse GPS accuracy is rejected |
| `Campus` | not set | `{ "Latitude": .., "Longitude": .., "RadiusMeters": 500 }`. **While unset, all location checks are skipped.** |

## How the rules work (so you can explain them in the project defence)

* **Per-group planning.** Every lecture slot belongs to one group; the lecture number counts per week, group and kind.
* **Starting a lecture** atomically moves the slot from *planned* to *started* (only one request can win), then creates the session and its first QR token. Repeating the call returns the same lecture.
* **Marking attendance** checks, in order: device binding → QR token → replay of an earlier identical scan → already marked / pending visit → lecture ended → token window → study year and subject → location → device reuse → own group (**204**) or other group (**202 `AWAITING_APPROVAL`**, which becomes a visit request). Every outcome is stored, so a re-sent request gets the same answer.
* **Delayed / offline scans** are judged by the scan time the phone reports (within the token's own window, before the lecture ended, within `MaxSyncDelayMinutes`); online scans by the server clock.
* **Accepting a visit** creates the attendance record with the original scan time; the student then counts in the summary and the original group's table.

## Decisions you should agree on with the team

* **Student registration** is off by default (`Features:StudentRegistration`). Until the department decides how a student
  proves they own a university number, anyone who knows a number could claim the account.
* **Password hashing** uses ASP.NET's PBKDF2 hasher. The handoff suggests Argon2id; swap it inside `PasswordService` only.
* **Extra error codes** beyond the handoff: `USERNAME_TAKEN`, `EMAIL_TAKEN`, `REGISTRATION_CLOSED`, `VALIDATION_ERROR`, `FORBIDDEN`
  (Flutter already knows the first three).
* **Who owns a lecture slot.** `ScheduledLecture.TeacherId` is empty in the seed, so the first teacher of the subject to start a slot claims it.
  The handoff does not say whether practical and theoretical seats (the invite code's `Kind`) see different slots; decide with the department.
* **Student ids** in lists and tables are the *roster* id (`StudentRecord.Id`), because students without an account also appear in group tables.
* **Schema changed again for the web migration** (invite codes got `PlainCode` / `CodeHint`): recreate the dev database again.
* **Schema changed again in steps 6–7** (new tables and a sequence for lecture ids): recreate the dev database as described below.
* **Schema changed since the first scaffold.** If you already created `InitialCreate`, run
  `dotnet ef migrations remove -p src/BarcodeAttendance.Data -s src/BarcodeAttendance.Api`, then add it again and recreate the dev database
  (`dotnet ef database drop -f -p src/BarcodeAttendance.Data -s src/BarcodeAttendance.Api`).
* Session lifetime: `Auth:SessionLifetimeHours` (default 7 days).
* Campus UTC offset on `SemesterPlan` defaults to 180 minutes; confirm it for your university.
