using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using WebApplicationQR_CodeStudent.Services;

namespace BarcodeAttendance.Tests.Infrastructure;

/// <summary>Where the integration tests find SQL Server. Override with the BARCODE_TEST_SQL environment variable.</summary>
public static class SqlServerSettings
{
    public static readonly string BaseConnectionString =
        Environment.GetEnvironmentVariable("BARCODE_TEST_SQL")
        ?? @"Server=(localdb)\MSSQLLocalDB;Integrated Security=true;TrustServerCertificate=True;";

    private static readonly Lazy<bool> Available = new(Probe);
    public static bool IsAvailable => Available.Value;

    private static bool Probe()
    {
        try
        {
            var builder = new SqlConnectionStringBuilder(BaseConnectionString) { InitialCatalog = "master", ConnectTimeout = 5 };
            using var connection = new SqlConnection(builder.ConnectionString);
            connection.Open();
            return true;
        }
        catch
        {
            return false;
        }
    }
}

/// <summary>A [Fact] that is skipped (not failed) when no SQL Server can be reached.</summary>
public sealed class SqlServerFactAttribute : FactAttribute
{
    public SqlServerFactAttribute()
    {
        if (!SqlServerSettings.IsAvailable)
            Skip = "SQL Server is not reachable. Set BARCODE_TEST_SQL (see tests/README.md).";
    }
}

/// <summary>A throw-away database with the real schema (including the SessionIds sequence), dropped on dispose.</summary>
public sealed class TestDatabase : IAsyncDisposable
{
    private TestDatabase(string connectionString) => ConnectionString = connectionString;

    public string ConnectionString { get; }

    public static async Task<TestDatabase> CreateAsync(bool seed = true)
    {
        var name = "BarcodeTests_" + Guid.NewGuid().ToString("N");
        var builder = new SqlConnectionStringBuilder(SqlServerSettings.BaseConnectionString) { InitialCatalog = name };
        var database = new TestDatabase(builder.ConnectionString);

        await using var context = database.NewContext();
        await context.Database.EnsureCreatedAsync();
        if (seed) await DbSeeder.SeedAsync(context);
        return database;
    }

    public AppDbContext NewContext() =>
        new(new DbContextOptionsBuilder<AppDbContext>().UseSqlServer(ConnectionString).Options);

    public async ValueTask DisposeAsync()
    {
        SqlConnection.ClearAllPools();
        await using var context = NewContext();
        await context.Database.EnsureDeletedAsync();
    }
}

/// <summary>Builds the services under test exactly the way the applications wire them.</summary>
public static class Make
{
    public static LectureService Lectures(AppDbContext db, bool requireStudyDay = false, int qrMinutes = 15) =>
        new(db, Options.Create(new AttendanceOptions { RequireStudyDay = requireStudyDay, QrLifetimeMinutes = qrMinutes }));

    public static VisitInboxService Inbox(AppDbContext db) => new(db);
    public static VisitService Visits(AppDbContext db) => new(db, Inbox(db));
    public static SemesterScheduler Scheduler(AppDbContext db) => new(db);

    public static PortalService Portal(AppDbContext db) =>
        new(db, new PasswordHasher<User>(), Lectures(db), Visits(db), Scheduler(db));

    public static AdminService Admin(AppDbContext db) => new(db, Scheduler(db));
}

/// <summary>Lookups into the demo data created by DbSeeder.</summary>
public static class Seeded
{
    public const string Internet = "تقانات انترنت";
    public const string Databases = "قواعد بيانات 2";
    public const string Software = "هندسة البرمجيات";

    public static Task<User> TeacherAsync(AppDbContext db) => db.Users.AsNoTracking().SingleAsync(u => u.Username == "teacher");
    public static Task<Subject> SubjectAsync(AppDbContext db, string name) => db.Subjects.AsNoTracking().SingleAsync(s => s.Name == name);
    public static Task<StudentRecord> StudentAsync(AppDbContext db, string universityNumber) =>
        db.StudentRecords.AsNoTracking().SingleAsync(s => s.UniversityNumber == universityNumber);

    public static Task<ScheduledLecture> SlotAsync(AppDbContext db, int group, LectureKind kind, int week = 1, string subject = Internet) =>
        db.ScheduledLectures.AsNoTracking()
            .Where(l => l.SemesterPlan!.Subject!.Name == subject && l.GroupNumber == group && l.Kind == kind && l.WeekNumber == week)
            .OrderBy(l => l.LectureNumber)
            .FirstAsync();

    /// <summary>A second teacher of the same subject.</summary>
    public static async Task<User> AddTeacherAsync(AppDbContext db, string username, int subjectId)
    {
        var user = new User { Role = UserRole.Teacher, FullName = username, Email = username + "@example.edu", Username = username, SubjectId = subjectId };
        user.PasswordHash = new PasswordHasher<User>().HashPassword(user, DbSeeder.TeacherPassword);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return user;
    }

    /// <summary>Starts a lecture as the seeded teacher.</summary>
    public static async Task<StartedLecture> StartAsync(AppDbContext db, int group, LectureKind kind = LectureKind.Practical, int week = 1)
    {
        var teacher = await TeacherAsync(db);
        var slot = await SlotAsync(db, group, kind, week);
        return await Make.Lectures(db).StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, default);
    }

    /// <summary>
    /// The seeded plan makes "this week" teaching week 3. Lectures can only be started Sunday–Thursday, so on a Friday
    /// or Saturday the campus clock is shifted back to Thursday. Lets study-day behaviour be tested on any weekday.
    /// </summary>
    public static async Task MakeTodayAStudyDayAsync(AppDbContext db)
    {
        var shiftDays = DateTime.UtcNow.DayOfWeek switch { DayOfWeek.Friday => -1, DayOfWeek.Saturday => -2, _ => 0 };
        await db.SemesterPlans.ExecuteUpdateAsync(s => s.SetProperty(p => p.CampusUtcOffsetMinutes, shiftDays * 1440));
    }

    /// <summary>Creates a visit request the way AttendanceController does: inbox row locked, request + outbox saved together.</summary>
    public static async Task<VisitRequest> AddVisitAsync(AppDbContext db, LectureSession session, StudentRecord student)
    {
        var token = await db.QrTokens.AsNoTracking().Where(t => t.LectureSessionId == session.Id).OrderByDescending(t => t.ExpiresAt).FirstAsync();
        var visit = new VisitRequest
        {
            LectureSessionId = session.Id,
            StudentRecordId = student.Id,
            OriginalGroupNumber = student.GroupNumber,
            AttendedGroupNumber = session.GroupNumber,
            WeekNumber = session.WeekNumber,
            ScannedAt = TimeHelper.NowUtc().AddMinutes(-2),
            QrTokenId = token.Id,
            DeviceId = "device-" + student.Id
        };

        await using var tx = await db.Database.BeginTransactionAsync();
        await Make.Inbox(db).OnVisitCreatedAsync(session.TeacherId, default);
        db.VisitRequests.Add(visit);
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        return visit;
    }
}

public static class Check
{
    public static async Task<DomainException> ThrowsDomainAsync(Func<Task> action, string code)
    {
        var exception = await Assert.ThrowsAsync<DomainException>(action);
        Assert.Equal(code, exception.Code);
        return exception;
    }
}
