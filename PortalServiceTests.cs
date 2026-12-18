using BarcodeAttendance.Data;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;
using WebApplicationQR_CodeStudent.Services;

namespace BarcodeAttendance.Tests.Integration;

public class PortalServiceTests
{
    private static readonly CancellationToken Ct = CancellationToken.None;

    [SqlServerFact]
    public async Task Sign_in_accepts_the_right_password_by_username_or_email_and_nothing_else()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var portal = Make.Portal(db);

        Assert.NotNull(await portal.AuthenticateAsync("teacher", DbSeeder.TeacherPassword, Ct));
        Assert.NotNull(await portal.AuthenticateAsync("teacher@example.edu", DbSeeder.TeacherPassword, Ct));
        Assert.NotNull(await portal.AuthenticateAsync("admin", DbSeeder.AdminPassword, Ct));
        Assert.Null(await portal.AuthenticateAsync("teacher", "wrong-password", Ct));
        Assert.Null(await portal.AuthenticateAsync("nobody", DbSeeder.TeacherPassword, Ct));
    }

    [SqlServerFact]
    public async Task A_disabled_account_cannot_sign_in()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        await db.Users.Where(u => u.Username == "teacher").ExecuteUpdateAsync(s => s.SetProperty(u => u.IsActive, false));

        Assert.Null(await Make.Portal(db).AuthenticateAsync("teacher", DbSeeder.TeacherPassword, Ct));
    }

    [SqlServerFact]
    public async Task Teacher_registration_uses_up_the_invite_and_hides_the_code_afterwards()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var portal = Make.Portal(db);

        var (user, error, subject) = await portal.RegisterTeacherAsync("مدرس جديد", "new@example.edu", "new_teacher", "Passw0rd!x", " demo-course-01 ", Ct);

        Assert.Null(error);
        Assert.Equal(UserRole.Teacher, user!.Role);
        Assert.Equal(Seeded.Internet, subject);
        var invite = await db.InviteCodes.AsNoTracking().SingleAsync(i => i.CodeHash == Hashing.HashInviteCode("DEMO-COURSE-01"));
        Assert.Equal(user.Id, invite.UsedByUserId);
        Assert.Null(invite.PlainCode);                                              // no longer readable once used

        var reuse = await portal.RegisterTeacherAsync("آخر", "x@example.edu", "another_one", "Passw0rd!x", "DEMO-COURSE-01", Ct);
        Assert.Null(reuse.User);
        Assert.NotNull(reuse.Error);
    }

    [SqlServerFact]
    public async Task Teacher_registration_validates_the_input()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var portal = Make.Portal(db);

        Assert.NotNull((await portal.RegisterTeacherAsync("x", "a@example.edu", "ab", "Passw0rd!x", "DEMO-COURSE-01", Ct)).Error);        // username too short
        Assert.NotNull((await portal.RegisterTeacherAsync("x", "a@example.edu", "valid_name", "short", "DEMO-COURSE-01", Ct)).Error);      // password < 8
        Assert.NotNull((await portal.RegisterTeacherAsync("x", "a@example.edu", "valid_name", "Passw0rd!x", "NO-SUCH-CODE", Ct)).Error);   // unknown invite
        Assert.NotNull((await portal.RegisterTeacherAsync("x", "a@example.edu", "teacher", "Passw0rd!x", "DEMO-COURSE-01", Ct)).Error);    // username taken
        Assert.NotNull((await portal.RegisterTeacherAsync("x", "teacher@example.edu", "valid_name", "Passw0rd!x", "DEMO-COURSE-01", Ct)).Error); // email taken
        Assert.Equal(1, await db.InviteCodes.CountAsync(i => i.UsedByUserId != null));                                                      // nothing was consumed
    }

    [SqlServerFact]
    public async Task The_profile_shows_only_the_end_of_the_invite_code()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);

        var profile = await Make.Portal(db).GetProfileAsync(teacher.Id, Ct);

        Assert.Equal("Teacher", profile.Role);
        Assert.Equal(Seeded.Internet, profile.SubjectName);
        Assert.Equal("••••225", profile.EnrollmentCodeHint);
    }

    [SqlServerFact]
    public async Task Changing_credentials_needs_the_password_and_the_original_code_and_signs_the_phone_out()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        db.AuthSessions.Add(new AuthSession { UserId = teacher.Id, TokenHash = Hashing.Sha256Hex("phone"), ExpiresAt = DateTime.UtcNow.AddDays(1) });
        await db.SaveChangesAsync();
        var portal = Make.Portal(db);

        Assert.NotNull(await portal.UpdateCredentialsAsync(teacher.Id, "wrong-password", "1215225", "teacher@example.edu", null, Ct));
        Assert.NotNull(await portal.UpdateCredentialsAsync(teacher.Id, DbSeeder.TeacherPassword, "WRONG-CODE", "teacher@example.edu", null, Ct));
        Assert.NotNull(await portal.UpdateCredentialsAsync(teacher.Id, DbSeeder.TeacherPassword, "1215225", "teacher@example.edu", "short", Ct));
        Assert.NotNull(await portal.UpdateCredentialsAsync(teacher.Id, DbSeeder.TeacherPassword, "1215225", "teacher@example.edu", DbSeeder.TeacherPassword, Ct));

        Assert.Null(await portal.UpdateCredentialsAsync(teacher.Id, DbSeeder.TeacherPassword, "1215225", "renamed@example.edu", "NewPassw0rd!", Ct));

        Assert.NotNull(await portal.AuthenticateAsync("renamed@example.edu", "NewPassw0rd!", Ct));
        Assert.Null(await portal.AuthenticateAsync("teacher", DbSeeder.TeacherPassword, Ct));
        Assert.NotNull((await db.AuthSessions.AsNoTracking().SingleAsync()).RevokedAt);          // the mobile session was ended
    }

    [SqlServerFact]
    public async Task The_next_planned_lecture_is_the_earliest_one_and_starting_it_returns_the_new_lecture()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var portal = Make.Portal(db);

        var dashboard = await portal.BuildDashboardAsync(teacher.Id, Ct);
        Assert.Equal(Seeded.Internet, dashboard.SubjectName);
        Assert.Equal(1, dashboard.NextPlannedLecture!.WeekNumber);
        Assert.Equal(0, dashboard.PendingVisitsCount);
        Assert.Equal(14, dashboard.TotalWeeks);

        var sessionId = await portal.StartDefaultAsync(teacher.Id, lectureId: null, Ct);

        var session = await db.LectureSessions.AsNoTracking().SingleAsync(s => s.Id == sessionId);
        Assert.Equal(1, session.WeekNumber);
        Assert.Equal(1, (await portal.BuildDashboardAsync(teacher.Id, Ct)).CompletedLecturesCount);
        Assert.NotEqual(dashboard.NextPlannedLecture.Id, (await portal.BuildDashboardAsync(teacher.Id, Ct)).NextPlannedLecture!.Id);
    }

    [SqlServerFact]
    public async Task The_group_table_shows_present_absent_and_not_scheduled()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var present = await Seeded.StudentAsync(db, "20260001");
        db.AttendanceRecords.Add(new AttendanceRecord
        {
            LectureSessionId = started.Session.Id, StudentRecordId = present.Id, ScannedAt = TimeHelper.NowUtc(), AttendedGroupNumber = 2
        });
        await db.SaveChangesAsync();

        var matrix = await Make.Portal(db).BuildGroupMatrixAsync(teacher.Id, "2", "2", Ct);

        Assert.Single(matrix.LectureColumns);
        Assert.Equal(3, matrix.Rows.Count);                                        // 20260001, 20260002, 20260004
        Assert.Equal("حاضر", matrix.Rows.Single(r => r.UniversityNumber == "20260001").SlotStatuses[0]);
        Assert.Equal("غير مسجّل", matrix.Rows.Single(r => r.UniversityNumber == "20260002").SlotStatuses[0]);

        var otherGroup = await Make.Portal(db).BuildGroupMatrixAsync(teacher.Id, "2", "1", Ct);
        Assert.Empty(otherGroup.LectureColumns);                                   // no lecture happened for group 1
    }

    [SqlServerFact]
    public async Task The_history_lists_attendees_and_marks_visitors()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        foreach (var number in new[] { "20260001", "20260003" })                    // group 2 and a visitor from group 1
        {
            var student = await Seeded.StudentAsync(db, number);
            db.AttendanceRecords.Add(new AttendanceRecord { LectureSessionId = started.Session.Id, StudentRecordId = student.Id, ScannedAt = TimeHelper.NowUtc() });
        }
        await db.SaveChangesAsync();

        var history = await Make.Portal(db).GetHistoryAsync(teacher.Id, Ct);

        var lecture = Assert.Single(history);
        Assert.Equal(2, lecture.Attendees.Count);
        Assert.False(lecture.Attendees.Single(a => a.UniversityNumber == "20260001").IsVisitor);
        Assert.True(lecture.Attendees.Single(a => a.UniversityNumber == "20260003").IsVisitor);
    }

    [SqlServerFact]
    public async Task Visit_requests_are_listed_and_decided_through_the_portal()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var visitor = await Seeded.StudentAsync(db, "20260003");
        var visit = await Seeded.AddVisitAsync(db, started.Session, visitor);
        var portal = Make.Portal(db);

        var pending = await portal.GetVisitsAsync(teacher.Id, Ct);
        var item = Assert.Single(pending);
        Assert.Equal("1", item.StudentGroup);
        Assert.Equal("2", item.AttendedGroup);

        await portal.DecideVisitAsync(teacher.Id, visit.Id, accept: true, Ct);

        Assert.Empty(await portal.GetVisitsAsync(teacher.Id, Ct));
        Assert.Equal(1, await db.AttendanceRecords.CountAsync());
    }
}
