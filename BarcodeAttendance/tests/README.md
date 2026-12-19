# Tests

```
dotnet test                      # from the solution folder
dotnet test --filter "FullyQualifiedName~Unit"          # only the tests that need no database
dotnet test --filter "FullyQualifiedName~Integration"   # only the database/API tests
```

## What is covered

| Folder | Needs SQL Server | What it proves |
|---|---|---|
| `Unit/` | no | semester calendar and week numbering, campus time zone, distance maths, time helpers, hashing, invite-code format, password hashing, Arabic messages |
| `Integration/SeederAndSchedulerTests` | yes | demo data, slot generation per group and kind, shortening/lengthening a semester, started lectures survive |
| `Integration/LectureServiceTests` | yes | start (atomic claim, repeat, six simultaneous starts → one lecture), skip, study-day rule, renew only after expiry, end rules, extra lectures |
| `Integration/VisitServiceTests` | yes | accept/reject, original scan time kept, repeat vs reverse decision, ownership, the notification cycle (once per cycle, closes when the inbox is empty, concurrent first requests) |
| `Integration/Api*Tests` | yes | the real API in memory: login/registration/device binding, wire format the Flutter app parses, a full lecture from start to end, visit approval, delayed scans, location rules, one phone for two students, offline start (grant → proof → same lecture, every rejection) |
| `Integration/PortalServiceTests`, `AdminServiceTests` | yes | web portal sign-in and registration, credentials change, dashboard, group table, history, visits; admin invites (seats, reissue), roster, devices, semester settings |

## SQL Server for the integration tests

The integration tests create a throw-away database per test (real schema, including the `SessionIds` sequence) and drop it afterwards.
They use **LocalDB** by default (`Server=(localdb)\MSSQLLocalDB`). To use another server set `BARCODE_TEST_SQL` to a connection string
**without** `Initial Catalog`, for example with Docker:

```powershell
docker run -e ACCEPT_EULA=Y -e "MSSQL_SA_PASSWORD=Your_strong_Passw0rd!" -p 1433:1433 -d mcr.microsoft.com/mssql/server:2022-latest
$env:BARCODE_TEST_SQL = "Server=localhost,1433;User Id=sa;Password=Your_strong_Passw0rd!;TrustServerCertificate=True;"
dotnet test
```

If no SQL Server can be reached, the integration tests are **skipped** (shown as skipped, not failed) and only `Unit/` runs.

## Notes

* The API is started with `ASPNETCORE_ENVIRONMENT=Testing`: no automatic migration or seeding; the tests create the schema with `EnsureCreated` and seed it themselves.
* A few tests shift the campus clock back (`MakeTodayAStudyDayAsync`) so that "today is a study day" holds on a Friday or Saturday too.
* The web portal's services are compiled directly into the test assembly (see the `.csproj`), so no Razor build is needed to run them.
