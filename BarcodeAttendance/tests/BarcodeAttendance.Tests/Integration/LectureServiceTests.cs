using BarcodeAttendance.Data;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Tests.Integration;

public class LectureServiceTests
{
    private static readonly CancellationToken Ct = CancellationToken.None;

    // ───────────── start ─────────────

    [SqlServerFact]
    public async Task Starting_a_slot_creates_the_lecture_a_qr_token_and_claims_the_slot()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);

        var started = await Seeded.StartAsync(db, group: 2);

        Assert.True(started.Session.Id >= 1000);                       // ids come from the SessionIds sequence
        Assert.Equal(2, started.Session.GroupNumber);
        Assert.Equal(LectureKind.Practical, started.Session.Kind);
        Assert.Equal(teacher.Id, started.Session.TeacherId);
        Assert.Null(started.Session.EndedAt);
        Assert.Equal(started.Session.StartedAt, started.Token.IssuedAt);
        Assert.Equal(started.Session.StartedAt.AddMinutes(15), started.Token.ExpiresAt);

        var slot = await db.ScheduledLectures.AsNoTracking().SingleAsync(l => l.Id == started.Slot!.Id);
        Assert.Equal(ScheduledLectureStatus.Started, slot.Status);
        Assert.Equal(teacher.Id, slot.TeacherId);
    }

    [SqlServerFact]
    public async Task Starting_the_same_slot_again_returns_the_same_lecture()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var slot = await Seeded.SlotAsync(db, 2, LectureKind.Practical);
        var service = Make.Lectures(db);

        var first = await service.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct);
        var second = await service.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct);

        Assert.Equal(first.Session.Id, second.Session.Id);
        Assert.Equal(first.Token.Token, second.Token.Token);
        Assert.Equal(1, await db.LectureSessions.CountAsync());
    }

    [SqlServerFact]
    public async Task Simultaneous_starts_create_exactly_one_lecture()
    {
        await using var database = await TestDatabase.CreateAsync();
        int teacherId, subjectId, slotId;
        await using (var setup = database.NewContext())
        {
            var teacher = await Seeded.TeacherAsync(setup);
            teacherId = teacher.Id;
            subjectId = teacher.SubjectId!.Value;
            slotId = (await Seeded.SlotAsync(setup, 3, LectureKind.Theoretical)).Id;
        }

        var ids = await Task.WhenAll(Enumerable.Range(0, 6).Select(async _ =>
        {
            await using var db = database.NewContext();
            return (await Make.Lectures(db).StartPlannedAsync(teacherId, subjectId, slotId, Ct)).Session.Id;
        }));

        Assert.Single(ids.Distinct());
        await using var check = database.NewContext();
        Assert.Equal(1, await check.LectureSessions.CountAsync());
    }

    [SqlServerFact]
    public async Task A_slot_started_by_one_teacher_is_not_available_to_another()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var first = await Seeded.TeacherAsync(db);
        var second = await Seeded.AddTeacherAsync(db, "teacher2", first.SubjectId!.Value);
        var started = await Seeded.StartAsync(db, group: 1);

        await Check.ThrowsDomainAsync(
            () => Make.Lectures(db).StartPlannedAsync(second.Id, second.SubjectId!.Value, started.Slot!.Id, Ct),
            "LECTURE_UNAVAILABLE");
    }

    [SqlServerFact]
    public async Task A_teacher_cannot_start_a_slot_of_another_subject()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var foreign = await Seeded.SlotAsync(db, 1, LectureKind.Practical, subject: Seeded.Databases);

        await Check.ThrowsDomainAsync(
            () => Make.Lectures(db).StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, foreign.Id, Ct),
            "LECTURE_UNAVAILABLE");
    }

    [SqlServerFact]
    public async Task A_skipped_slot_cannot_be_started()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var slot = await Seeded.SlotAsync(db, 1, LectureKind.Practical);
        var service = Make.Lectures(db);

        await service.SkipAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct);

        await Check.ThrowsDomainAsync(
            () => service.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct), "LECTURE_UNAVAILABLE");
    }

    [SqlServerFact]
    public async Task Study_day_rule_blocks_a_start_outside_the_semester_and_allows_it_on_a_study_day()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var slot = await Seeded.SlotAsync(db, 1, LectureKind.Practical);

        // Semester starting in 2099: today is not a teaching day.
        await db.SemesterPlans.ExecuteUpdateAsync(s => s.SetProperty(p => p.FirstSunday, new DateOnly(2099, 1, 4)));
        var strict = Make.Lectures(db, requireStudyDay: true);
        await Check.ThrowsDomainAsync(() => strict.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct), "LECTURE_UNAVAILABLE");

        // Same plan, rule switched off: allowed.
        var relaxed = Make.Lectures(db, requireStudyDay: false);
        var started = await relaxed.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct);
        Assert.NotNull(started);
    }

    [SqlServerFact]
    public async Task On_a_real_study_day_the_strict_rule_allows_the_start()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        await Seeded.MakeTodayAStudyDayAsync(db);
        var teacher = await Seeded.TeacherAsync(db);
        var slot = await Seeded.SlotAsync(db, 1, LectureKind.Practical, week: 3);

        var started = await Make.Lectures(db, requireStudyDay: true)
            .StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, slot.Id, Ct);

        Assert.Equal(3, started.Session.WeekNumber);
    }

    // ───────────── skip ─────────────

    [SqlServerFact]
    public async Task Skipping_is_repeatable_but_not_possible_after_a_start()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var service = Make.Lectures(db);
        var toSkip = await Seeded.SlotAsync(db, 1, LectureKind.Practical, week: 2);

        await service.SkipAsync(teacher.Id, teacher.SubjectId!.Value, toSkip.Id, Ct);
        await service.SkipAsync(teacher.Id, teacher.SubjectId!.Value, toSkip.Id, Ct);   // repeating is accepted
        var slot = await db.ScheduledLectures.AsNoTracking().SingleAsync(l => l.Id == toSkip.Id);
        Assert.Equal(ScheduledLectureStatus.Skipped, slot.Status);

        var started = await Seeded.StartAsync(db, group: 2);
        await Check.ThrowsDomainAsync(
            () => service.SkipAsync(teacher.Id, teacher.SubjectId!.Value, started.Slot!.Id, Ct), "LECTURE_UNAVAILABLE");
    }

    // ───────────── renew ─────────────

    [SqlServerFact]
    public async Task A_token_can_only_be_renewed_after_it_expired()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var service = Make.Lectures(db);

        await Check.ThrowsDomainAsync(() => service.RenewAsync(teacher.Id, started.Session.Id, Ct), "QR_STILL_ACTIVE");

        var past = TimeHelper.NowUtc().AddMinutes(-1);
        await db.QrTokens.ExecuteUpdateAsync(s => s.SetProperty(t => t.ExpiresAt, past));

        var renewed = await service.RenewAsync(teacher.Id, started.Session.Id, Ct);
        Assert.NotEqual(started.Token.Token, renewed.Token.Token);
        Assert.True(renewed.Token.ExpiresAt > TimeHelper.NowUtc());
        Assert.Equal(2, await db.QrTokens.CountAsync());                       // the old token is kept for late scans
        Assert.Equal(renewed.Token.Token, (await service.LatestTokenAsync(started.Session.Id, Ct))!.Token);
    }

    // ───────────── end ─────────────

    [SqlServerFact]
    public async Task Ending_keeps_the_first_end_time_and_never_lies_about_the_future()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);
        var service = Make.Lectures(db);

        var ended = await service.EndAsync(teacher.Id, started.Session.Id, DateTime.UtcNow.AddHours(3), Ct);
        Assert.True(ended.EndedAt <= TimeHelper.NowUtc());
        Assert.True(ended.EndedAt >= started.Session.StartedAt);

        var again = await service.EndAsync(teacher.Id, started.Session.Id, DateTime.UtcNow.AddMinutes(-30), Ct);
        Assert.Equal(ended.EndedAt, again.EndedAt);                            // the first accepted time wins
    }

    [SqlServerFact]
    public async Task An_end_time_before_the_start_is_moved_to_the_start()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var started = await Seeded.StartAsync(db, group: 2);

        var ended = await Make.Lectures(db).EndAsync(teacher.Id, started.Session.Id, started.Session.StartedAt.AddHours(-5), Ct);

        Assert.Equal(started.Session.StartedAt, ended.EndedAt);
    }

    [SqlServerFact]
    public async Task An_ended_lecture_cannot_be_renewed_or_restarted_and_only_its_owner_can_end_it()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var other = await Seeded.AddTeacherAsync(db, "teacher2", teacher.SubjectId!.Value);
        var started = await Seeded.StartAsync(db, group: 2);
        var service = Make.Lectures(db);

        await Check.ThrowsDomainAsync(() => service.EndAsync(other.Id, started.Session.Id, DateTime.UtcNow, Ct), "SESSION_NOT_FOUND");

        await service.EndAsync(teacher.Id, started.Session.Id, DateTime.UtcNow, Ct);
        await Check.ThrowsDomainAsync(() => service.RenewAsync(teacher.Id, started.Session.Id, Ct), "SESSION_ENDED");
        await Check.ThrowsDomainAsync(
            () => service.StartPlannedAsync(teacher.Id, teacher.SubjectId!.Value, started.Slot!.Id, Ct), "SESSION_ENDED");
    }

    // ───────────── extra lectures (web portal) ─────────────

    [SqlServerFact]
    public async Task An_extra_lecture_uses_a_matching_planned_slot_when_there_is_one()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);

        var started = await Make.Lectures(db).StartExtraAsync(teacher.Id, teacher.SubjectId!.Value, LectureKind.Practical, 2, Ct);

        Assert.NotNull(started.Slot);
        Assert.Equal(started.Slot!.Id, started.Session.ScheduledLectureId);
        Assert.Equal(1, started.Session.WeekNumber);                           // the earliest planned slot of that kind and group
    }

    [SqlServerFact]
    public async Task An_extra_lecture_without_a_slot_is_recorded_outside_the_plan_and_numbered()
    {
        await using var database = await TestDatabase.CreateAsync();
        await using var db = database.NewContext();
        var teacher = await Seeded.TeacherAsync(db);
        var service = Make.Lectures(db);

        var first = await service.StartExtraAsync(teacher.Id, teacher.SubjectId!.Value, LectureKind.Practical, 9, Ct);
        var second = await service.StartExtraAsync(teacher.Id, teacher.SubjectId!.Value, LectureKind.Practical, 9, Ct);

        Assert.Null(first.Slot);
        Assert.Null(first.Session.ScheduledLectureId);
        Assert.Equal(1, first.Session.LectureNumber);
        Assert.Equal(2, second.Session.LectureNumber);
        Assert.Equal(9, second.Session.GroupNumber);
    }
}
