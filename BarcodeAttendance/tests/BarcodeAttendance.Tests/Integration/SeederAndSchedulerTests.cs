using BarcodeAttendance.Data;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Tests.Integration;

public class SeederTests
{
    [SqlServerFact]
    public async Task Seed_creates_the_demo_data()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        Assert.Equal(3, await db.Subjects.CountAsync());
        Assert.Equal(2, await db.Users.CountAsync());            // department head + one teacher
        Assert.Equal(6, await db.StudentRecords.CountAsync());   // students register themselves
        Assert.Equal(5, await db.InviteCodes.CountAsync());
        Assert.Equal(3, await db.SemesterPlans.CountAsync());
        Assert.Equal(0, await db.AuthSessions.CountAsync());
    }

    [SqlServerFact]
    public async Task Seed_builds_slots_per_subject_from_the_groups_of_its_students()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        async Task<int> SlotsOf(string subject) =>
            await db.ScheduledLectures.CountAsync(l => l.SemesterPlan!.Subject!.Name == subject);

        Assert.Equal(14 * 3 * 2, await SlotsOf(Seeded.Internet));    // groups 1,2,3 × (1 practical + 1 theory)
        Assert.Equal(14 * 2 * 2, await SlotsOf(Seeded.Databases));   // groups 1,2
        Assert.Equal(14 * 1 * 3, await SlotsOf(Seeded.Software));    // group 1 × (1 practical + 2 theory)
    }

    [SqlServerFact]
    public async Task Unused_invites_stay_readable_and_used_ones_do_not()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();

        var used = await db.InviteCodes.SingleAsync(i => i.UsedByUserId != null);
        Assert.Null(used.PlainCode);
        Assert.Equal("225", used.CodeHint);

        var unused = await db.InviteCodes.Where(i => i.UsedByUserId == null).ToListAsync();
        Assert.Equal(4, unused.Count);
        Assert.All(unused, i =>
        {
            Assert.False(string.IsNullOrEmpty(i.PlainCode));
            Assert.Equal(Hashing.HashInviteCode(i.PlainCode!), i.CodeHash);   // registration looks the hash up
        });
    }

    [SqlServerFact]
    public async Task Seeded_passwords_are_hashed_and_verify()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);

        Assert.NotEqual(DbSeeder.TeacherPassword, teacher.PasswordHash);
        Assert.Equal(PasswordVerificationResult.Success,
            new PasswordHasher<User>().VerifyHashedPassword(teacher, teacher.PasswordHash, DbSeeder.TeacherPassword));
    }

    [SqlServerFact]
    public async Task Seeding_twice_changes_nothing()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var slots = await db.ScheduledLectures.CountAsync();

        await DbSeeder.SeedAsync(db);

        Assert.Equal(slots, await db.ScheduledLectures.CountAsync());
        Assert.Equal(2, await db.Users.CountAsync());
    }
}

public class SemesterSchedulerTests
{
    [SqlServerFact]
    public async Task Shortening_the_semester_removes_untouched_slots_beyond_it()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var firstSunday = (await db.SemesterPlans.AsNoTracking().FirstAsync()).FirstSunday;

        await Make.Scheduler(db).ApplySettingsAsync(firstSunday, 8, CancellationToken.None);

        Assert.Equal(0, await db.ScheduledLectures.CountAsync(l => l.WeekNumber > 8));
        Assert.Equal(8 * 3 * 2, await db.ScheduledLectures.CountAsync(l => l.SemesterPlan!.Subject!.Name == Seeded.Internet));
        Assert.True(await db.SemesterPlans.AllAsync(p => p.WeeksCount == 8));
    }

    [SqlServerFact]
    public async Task A_lecture_that_was_already_started_survives_a_shorter_semester()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var started = await Seeded.StartAsync(db, group: 1, week: 12);
        var firstSunday = (await db.SemesterPlans.AsNoTracking().FirstAsync()).FirstSunday;

        await Make.Scheduler(db).ApplySettingsAsync(firstSunday, 10, CancellationToken.None);

        var survivor = await db.ScheduledLectures.AsNoTracking().SingleAsync(l => l.Id == started.Slot!.Id);
        Assert.Equal(ScheduledLectureStatus.Started, survivor.Status);
        Assert.Equal(0, await db.ScheduledLectures.CountAsync(l => l.WeekNumber > 10 && l.Status == ScheduledLectureStatus.Planned));
    }

    [SqlServerFact]
    public async Task Lengthening_the_semester_adds_the_new_weeks()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var firstSunday = (await db.SemesterPlans.AsNoTracking().FirstAsync()).FirstSunday;

        await Make.Scheduler(db).ApplySettingsAsync(firstSunday, 20, CancellationToken.None);

        Assert.Equal(20 * 3 * 2, await db.ScheduledLectures.CountAsync(l => l.SemesterPlan!.Subject!.Name == Seeded.Internet));
    }

    [SqlServerFact]
    public async Task Applying_the_same_settings_twice_creates_no_duplicates()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var before = await db.ScheduledLectures.CountAsync();
        var firstSunday = (await db.SemesterPlans.AsNoTracking().FirstAsync()).FirstSunday;

        await Make.Scheduler(db).ApplySettingsAsync(firstSunday, 14, CancellationToken.None);
        await Make.Scheduler(db).ApplySettingsAsync(firstSunday, 14, CancellationToken.None);

        Assert.Equal(before, await db.ScheduledLectures.CountAsync());
    }

    [SqlServerFact]
    public async Task A_new_group_gets_its_own_slots_when_its_students_are_added()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var subject = await Seeded.SubjectAsync(db, Seeded.Internet);
        Assert.Equal(0, await db.ScheduledLectures.CountAsync(l => l.GroupNumber == 5));

        var student = new StudentRecord { UniversityNumber = "20269999", FullName = "طالب جديد", StudyYear = 2, GroupNumber = 5 };
        student.Subjects.Add(new StudentSubject { SubjectId = subject.Id });
        db.StudentRecords.Add(student);
        await db.SaveChangesAsync();

        await Make.Scheduler(db).EnsureSlotsAsync(subject.Id, CancellationToken.None);

        Assert.Equal(14 * 2, await db.ScheduledLectures.CountAsync(l => l.GroupNumber == 5));
    }

    [SqlServerFact]
    public async Task Changing_the_start_date_changes_every_subject()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var newStart = new DateOnly(2027, 2, 7);
        Assert.Equal(DayOfWeek.Sunday, newStart.DayOfWeek);

        await Make.Scheduler(db).ApplySettingsAsync(newStart, 14, CancellationToken.None);

        Assert.True(await db.SemesterPlans.AllAsync(p => p.FirstSunday == newStart));
    }
}
