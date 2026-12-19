using BarcodeAttendance.Data;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Tests.Integration;

public class VisitServiceTests
{
    private static readonly CancellationToken Ct = CancellationToken.None;

    [SqlServerFact]
    public async Task Accepting_creates_the_attendance_record_with_the_original_scan_time()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var visitor = await Seeded.StudentAsync(db, "20260003");                // group 1
        var visit = await Seeded.AddVisitAsync(db, started.Session, visitor);

        await Make.Visits(db).DecideAsync(teacher.Id, started.Session.Id, visitor.Id, accept: true, Ct);

        var decided = await db.VisitRequests.AsNoTracking().SingleAsync(v => v.Id == visit.Id);
        Assert.Equal(VisitStatus.Accepted, decided.Status);
        Assert.NotNull(decided.DecidedAt);

        var record = await db.AttendanceRecords.AsNoTracking().SingleAsync();
        Assert.Equal(visitor.Id, record.StudentRecordId);
        Assert.Equal(visit.ScannedAt, record.ScannedAt);                        // not the moment the teacher clicked
        Assert.Equal(2, record.AttendedGroupNumber);                            // the group of the lecture that was visited
    }

    [SqlServerFact]
    public async Task Rejecting_creates_no_attendance()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var visitor = await Seeded.StudentAsync(db, "20260003");
        await Seeded.AddVisitAsync(db, started.Session, visitor);

        await Make.Visits(db).DecideAsync(teacher.Id, started.Session.Id, visitor.Id, accept: false, Ct);

        Assert.Equal(0, await db.AttendanceRecords.CountAsync());
        Assert.Equal(VisitStatus.Rejected, (await db.VisitRequests.AsNoTracking().SingleAsync()).Status);
    }

    [SqlServerFact]
    public async Task Repeating_a_decision_is_fine_but_reversing_it_is_not()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var visitor = await Seeded.StudentAsync(db, "20260003");
        await Seeded.AddVisitAsync(db, started.Session, visitor);
        var service = Make.Visits(db);

        await service.DecideAsync(teacher.Id, started.Session.Id, visitor.Id, true, Ct);
        await service.DecideAsync(teacher.Id, started.Session.Id, visitor.Id, true, Ct);   // accepted silently
        await Check.ThrowsDomainAsync(() => service.DecideAsync(teacher.Id, started.Session.Id, visitor.Id, false, Ct), "VISIT_UNAVAILABLE");

        Assert.Equal(1, await db.AttendanceRecords.CountAsync());
    }

    [SqlServerFact]
    public async Task Only_the_owner_of_the_lecture_can_decide_and_unknown_requests_are_reported()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var other = await Seeded.AddTeacherAsync(db, "teacher2", teacher.SubjectId!.Value);
        var started = await Seeded.StartAsync(db, group: 2);
        var visitor = await Seeded.StudentAsync(db, "20260003");
        var stranger = await Seeded.StudentAsync(db, "20260005");
        var visit = await Seeded.AddVisitAsync(db, started.Session, visitor);
        var service = Make.Visits(db);

        await Check.ThrowsDomainAsync(() => service.DecideAsync(other.Id, started.Session.Id, visitor.Id, true, Ct), "SESSION_NOT_FOUND");
        await Check.ThrowsDomainAsync(() => service.DecideAsync(teacher.Id, started.Session.Id, stranger.Id, true, Ct), "VISIT_UNAVAILABLE");
        await Check.ThrowsDomainAsync(() => service.DecideByIdAsync(other.Id, visit.Id, true, Ct), "VISIT_UNAVAILABLE");

        await service.DecideByIdAsync(teacher.Id, visit.Id, true, Ct);
        Assert.Equal(1, await db.AttendanceRecords.CountAsync());
    }

    // ───────────── notification cycle ─────────────

    [SqlServerFact]
    public async Task A_cycle_notifies_once_stays_open_until_the_inbox_is_empty_and_then_notifies_again()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var first = await Seeded.StudentAsync(db, "20260003");
        var second = await Seeded.StudentAsync(db, "20260005");
        var third = await Seeded.StudentAsync(db, "20260001");
        var service = Make.Visits(db);

        // The first request while the inbox is empty queues exactly one notification.
        await Seeded.AddVisitAsync(db, started.Session, first);
        var state = await db.TeacherInboxStates.AsNoTracking().SingleAsync(s => s.TeacherId == teacher.Id);
        var firstCycle = state.CycleId;
        Assert.NotNull(firstCycle);
        Assert.Equal(1, await db.NotificationOutbox.CountAsync());

        // More requests join the open cycle silently.
        await Seeded.AddVisitAsync(db, started.Session, second);
        Assert.Equal(1, await db.NotificationOutbox.CountAsync());

        // Deciding one of two keeps the cycle open; deciding the last closes it.
        await service.DecideAsync(teacher.Id, started.Session.Id, first.Id, true, Ct);
        Assert.Equal(firstCycle, (await db.TeacherInboxStates.AsNoTracking().SingleAsync()).CycleId);
        await service.DecideAsync(teacher.Id, started.Session.Id, second.Id, false, Ct);
        Assert.Null((await db.TeacherInboxStates.AsNoTracking().SingleAsync()).CycleId);

        // The next request starts a new cycle and a new notification.
        await Seeded.AddVisitAsync(db, started.Session, third);
        var newCycle = (await db.TeacherInboxStates.AsNoTracking().SingleAsync()).CycleId;
        Assert.NotNull(newCycle);
        Assert.NotEqual(firstCycle, newCycle);
        Assert.Equal(2, await db.NotificationOutbox.CountAsync());
    }

    [SqlServerFact]
    public async Task Simultaneous_first_requests_still_open_only_one_cycle()
    {
        await using var database = await TestDatabase.CreateAsync();
        int sessionId, teacherId;
        int[] studentIds;
        await using (var setup = database.NewContext())
        {
            var started = await Seeded.StartAsync(setup, group: 2);
            sessionId = started.Session.Id;
            teacherId = started.Session.TeacherId;
            studentIds = await setup.StudentRecords.AsNoTracking().Where(s => s.GroupNumber != 2 && s.StudyYear == 2)
                .Select(s => s.Id).ToArrayAsync();
        }
        Assert.True(studentIds.Length >= 2);

        await Task.WhenAll(studentIds.Select(async id =>
        {
            await using var db = database.NewContext();
            var session = await db.LectureSessions.AsNoTracking().SingleAsync(s => s.Id == sessionId);
            var student = await db.StudentRecords.AsNoTracking().SingleAsync(s => s.Id == id);
            await Seeded.AddVisitAsync(db, session, student);
        }));

        await using var check = database.NewContext();
        Assert.Equal(1, await check.NotificationOutbox.CountAsync(o => o.TeacherId == teacherId));
        Assert.Equal(studentIds.Length, await check.VisitRequests.CountAsync());
    }
}
