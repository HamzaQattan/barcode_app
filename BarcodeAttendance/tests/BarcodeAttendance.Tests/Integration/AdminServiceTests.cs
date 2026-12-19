using BarcodeAttendance.Data;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Tests.Integration;

public class AdminServiceTests
{
    private static readonly CancellationToken Ct = CancellationToken.None;
    private const string CodeShape = "^[A-HJ-NP-Z2-9]{5}-[A-HJ-NP-Z2-9]{5}$";

    [SqlServerFact]
    public async Task The_summary_counts_the_demo_data()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        var summary = await Make.Admin(db).GetSummaryAsync(Ct);

        Assert.Equal(3, summary.Subjects);
        Assert.Equal(4, summary.AvailableInvites);
        Assert.Equal(6, summary.Students);
        Assert.Equal(0, summary.BoundDevices);
        Assert.Equal(14, summary.TotalWeeks);
        Assert.InRange(summary.ActiveWeek, 3, 4);        // 4 only if the campus clock is already on the next day
    }

    [SqlServerFact]
    public async Task Unused_invites_show_their_code_and_used_ones_only_the_end()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        var invites = await Make.Admin(db).GetInvitesAsync(Ct);

        Assert.Equal(5, invites.Count);
        var used = invites.Single(i => i.IsUsed);
        Assert.Equal("••••225", used.Code);
        Assert.Equal("أ. سامر العلي", used.UsedByTeacher);
        Assert.Contains(invites, i => !i.IsUsed && i.Code == "DEMO-COURSE-01");
    }

    [SqlServerFact]
    public async Task A_subject_cannot_get_more_invites_than_its_teacher_seats()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var admin = Make.Admin(db);
        var internet = await Seeded.SubjectAsync(db, Seeded.Internet);   // 2 invites, 2 seats
        var software = await Seeded.SubjectAsync(db, Seeded.Software);   // 1 invite, 2 seats

        var full = await admin.IssueInviteAsync(internet.Id, "عملي", Ct);
        Assert.Null(full.Code);
        Assert.NotNull(full.Error);

        var issued = await admin.IssueInviteAsync(software.Id, "نظري", Ct);
        Assert.Null(issued.Error);
        Assert.Matches(CodeShape, issued.Code!);
        var invite = await db.InviteCodes.AsNoTracking().SingleAsync(i => i.PlainCode == issued.Code);
        Assert.Equal(LectureKind.Theoretical, invite.Kind);
        Assert.Equal(Hashing.HashInviteCode(issued.Code!), invite.CodeHash);

        Assert.NotNull((await admin.IssueInviteAsync(software.Id, "عملي", Ct)).Error);   // seats used up now
        Assert.NotNull((await admin.IssueInviteAsync(424242, "عملي", Ct)).Error);        // unknown subject
    }

    [SqlServerFact]
    public async Task Reissuing_an_unused_invite_replaces_its_code_in_place()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var admin = Make.Admin(db);
        var invite = await db.InviteCodes.AsNoTracking().SingleAsync(i => i.PlainCode == "DB2-2026-A1");

        var result = await admin.ReissueInviteAsync(invite.Id, Ct);

        Assert.Null(result.Error);
        Assert.Matches(CodeShape, result.Code!);
        Assert.Equal(5, await db.InviteCodes.CountAsync());                                      // replaced, not added
        Assert.False(await db.InviteCodes.AnyAsync(i => i.CodeHash == Hashing.HashInviteCode("DB2-2026-A1")));
        Assert.True(await db.InviteCodes.AnyAsync(i => i.Id == invite.Id && i.CodeHash == Hashing.HashInviteCode(result.Code!)));
    }

    [SqlServerFact]
    public async Task Reissuing_a_used_invite_issues_a_new_one_and_keeps_the_original()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var admin = Make.Admin(db);
        var portal = Make.Portal(db);

        var (teacher, error, _) = await portal.RegisterTeacherAsync("مدرس", "se@example.edu", "se_teacher", "Passw0rd!x", "SE3-2026-K9", Ct);
        Assert.Null(error);
        var used = await db.InviteCodes.AsNoTracking().SingleAsync(i => i.UsedByUserId == teacher!.Id);

        var result = await admin.ReissueInviteAsync(used.Id, Ct);

        Assert.Null(result.Error);
        Assert.Equal(teacher!.Id, (await db.InviteCodes.AsNoTracking().SingleAsync(i => i.Id == used.Id)).UsedByUserId);   // untouched
        Assert.Equal(2, await db.InviteCodes.CountAsync(i => i.SubjectId == used.SubjectId));
        Assert.NotNull((await admin.ReissueInviteAsync(used.Id, Ct)).Error);                      // the subject's two seats are used
        Assert.NotNull((await admin.ReissueInviteAsync(424242, Ct)).Error);
    }

    [SqlServerFact]
    public async Task A_new_subject_follows_the_existing_semester_and_gets_a_readable_first_invite()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var existing = await db.SemesterPlans.AsNoTracking().OrderBy(p => p.Id).FirstAsync();

        var (subject, code) = await Make.Admin(db).AddSubjectAsync("مادة جديدة", 4, 3, 1, 2, Ct);

        Assert.Matches(CodeShape, code);
        Assert.Equal(1, await db.InviteCodes.CountAsync(i => i.SubjectId == subject.Id && i.PlainCode == code));
        var plan = await db.SemesterPlans.AsNoTracking().SingleAsync(p => p.SubjectId == subject.Id);
        Assert.Equal(existing.FirstSunday, plan.FirstSunday);
        Assert.Equal(14 * 3 * (1 + 2), await db.ScheduledLectures.CountAsync(l => l.SemesterPlanId == plan.Id));   // no students yet: default groups 1–3
    }

    [SqlServerFact]
    public async Task Adding_students_enrols_them_and_refuses_duplicates()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var admin = Make.Admin(db);
        var internet = await Seeded.SubjectAsync(db, Seeded.Internet);

        Assert.True(await admin.AddStudentAsync("20270001", "طالب أول", 2, "1", false, "all", null, Ct));
        Assert.False(await admin.AddStudentAsync("20270001", "نسخة", 2, "1", false, "all", null, Ct));     // same number
        Assert.False(await admin.AddStudentAsync("20270002", "   ", 2, "1", false, "all", null, Ct));       // no name
        Assert.False(await admin.AddStudentAsync("", "بلا رقم", 2, "1", false, "all", null, Ct));

        Assert.True(await admin.AddStudentAsync("20270003", "حمل", 2, "abc", true, "selected", [internet.Id], Ct));

        var all = await db.StudentRecords.Include(s => s.Subjects).AsNoTracking().SingleAsync(s => s.UniversityNumber == "20270001");
        Assert.Equal(2, all.Subjects.Count);                                       // every year-2 subject

        var carry = await db.StudentRecords.Include(s => s.Subjects).AsNoTracking().SingleAsync(s => s.UniversityNumber == "20270003");
        Assert.Equal(1, carry.GroupNumber);                                        // a non-numeric group falls back to group 1
        Assert.Equal(new[] { internet.Id }, carry.Subjects.Select(s => s.SubjectId).ToArray());
    }

    [SqlServerFact]
    public async Task A_student_in_a_new_group_creates_that_groups_lecture_slots()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        Assert.True(await Make.Admin(db).AddStudentAsync("20270009", "فئة جديدة", 2, "6", false, "all", null, Ct));

        Assert.Equal(14 * 2, await db.ScheduledLectures.CountAsync(l => l.SemesterPlan!.Subject!.Name == Seeded.Internet && l.GroupNumber == 6));
    }

    [SqlServerFact]
    public async Task The_student_list_shows_scope_and_device_and_can_be_filtered()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var student = await Seeded.StudentAsync(db, "20260001");
        db.DeviceBindings.Add(new DeviceBinding { StudentRecordId = student.Id, DeviceId = "phone-1", Label = "Pixel", BoundAt = DateTime.UtcNow });
        await db.SaveChangesAsync();
        var admin = Make.Admin(db);

        var everyone = await admin.GetStudentsAsync(null, null, null, Ct);
        Assert.Equal(6, everyone.Count);
        var bound = everyone.Single(s => s.UniversityNumber == "20260001");
        Assert.Equal("phone-1", bound.BoundDeviceId);
        Assert.Equal("تعميم على كامل مواد السنة", bound.AssignmentScope);
        Assert.Equal("مواد محددة (حمل)", everyone.Single(s => s.UniversityNumber == "20260005").AssignmentScope);
        Assert.Null(everyone.Single(s => s.UniversityNumber == "20260002").BoundDeviceId);

        Assert.Equal(3, (await admin.GetStudentsAsync(2, "2", null, Ct)).Count);
        Assert.Single(await admin.GetStudentsAsync(3, null, null, Ct));
        Assert.Single(await admin.GetStudentsAsync(null, null, "20260004", Ct));
        Assert.Single(await admin.GetStudentsAsync(null, null, "ضوء", Ct));
    }

    [SqlServerFact]
    public async Task Unbinding_a_device_frees_it_and_signs_the_student_out()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var student = await Seeded.StudentAsync(db, "20260001");
        var account = new User { Role = UserRole.Student, FullName = student.FullName, Username = student.UniversityNumber, PasswordHash = "x" };
        db.Users.Add(account);
        await db.SaveChangesAsync();
        await db.StudentRecords.Where(s => s.Id == student.Id).ExecuteUpdateAsync(s => s.SetProperty(r => r.UserId, account.Id));
        db.DeviceBindings.Add(new DeviceBinding { StudentRecordId = student.Id, DeviceId = "phone-1", BoundAt = DateTime.UtcNow });
        db.AuthSessions.Add(new AuthSession { UserId = account.Id, TokenHash = Hashing.Sha256Hex("t"), ExpiresAt = DateTime.UtcNow.AddDays(1) });
        await db.SaveChangesAsync();
        var admin = Make.Admin(db);

        Assert.True(await admin.UnbindDeviceAsync("20260001", Ct));

        Assert.Equal(0, await db.DeviceBindings.CountAsync());
        Assert.NotNull((await db.AuthSessions.AsNoTracking().SingleAsync()).RevokedAt);
        Assert.False(await admin.UnbindDeviceAsync("00000000", Ct));
    }

    [SqlServerFact]
    public async Task Semester_settings_are_applied_to_every_subject_within_limits()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var admin = Make.Admin(db);
        // A Sunday well in the future, so the semester "has not started yet" whenever the test runs.
        var start = DateOnly.FromDateTime(DateTime.UtcNow).AddDays(120);
        start = start.AddDays((7 - (int)start.DayOfWeek) % 7);
        Assert.Equal(DayOfWeek.Sunday, start.DayOfWeek);

        await admin.UpdateSemesterAsync(start, 10, Ct);
        var settings = await admin.GetSemesterAsync(Ct);
        Assert.Equal(start, settings.FirstSunday);
        Assert.Equal(10, settings.WeeksCount);
        Assert.Equal(1, settings.ActiveWeek);                                       // the semester has not started yet

        await admin.UpdateSemesterAsync(start, 2, Ct);                              // too short: raised to the minimum
        Assert.Equal(4, (await admin.GetSemesterAsync(Ct)).WeeksCount);
        await admin.UpdateSemesterAsync(start, 99, Ct);                             // too long: capped
        Assert.Equal(20, (await admin.GetSemesterAsync(Ct)).WeeksCount);
    }
}
