using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Data;

/// <summary>
/// Keeps every subject's planned lecture slots in line with the semester settings and the student roster:
/// one slot per (week, group, kind, lecture number). Safe to call repeatedly.
/// </summary>
public sealed class SemesterScheduler(AppDbContext db)
{
    private static readonly int[] DefaultGroups = [1, 2, 3];

    /// <summary>The department head's semester settings, applied to every subject.</summary>
    public async Task ApplySettingsAsync(DateOnly firstSunday, int weeksCount, CancellationToken ct)
    {
        var subjects = await db.Subjects.ToListAsync(ct);
        var plans = await db.SemesterPlans.ToDictionaryAsync(p => p.SubjectId, ct);

        foreach (var subject in subjects)
        {
            if (!plans.TryGetValue(subject.Id, out var plan))
            {
                plan = new SemesterPlan { SubjectId = subject.Id };
                db.SemesterPlans.Add(plan);
            }
            plan.FirstSunday = firstSunday;
            plan.WeeksCount = weeksCount;
        }
        await db.SaveChangesAsync(ct);

        foreach (var subject in subjects) await EnsureSlotsAsync(subject.Id, ct);
    }

    /// <summary>Creates missing slots and removes untouched slots beyond the semester length.</summary>
    public async Task EnsureSlotsAsync(int subjectId, CancellationToken ct)
    {
        var plan = await db.SemesterPlans.FirstOrDefaultAsync(p => p.SubjectId == subjectId, ct);
        var subject = await db.Subjects.AsNoTracking().FirstOrDefaultAsync(s => s.Id == subjectId, ct);
        if (plan is null || subject is null) return;

        var groups = await db.StudentSubjects.AsNoTracking()
            .Where(x => x.SubjectId == subjectId)
            .Select(x => x.StudentRecord!.GroupNumber)
            .Distinct()
            .ToListAsync(ct);
        var existing = await db.ScheduledLectures.Where(l => l.SemesterPlanId == plan.Id).ToListAsync(ct);
        groups = groups.Union(existing.Select(l => l.GroupNumber)).Distinct().OrderBy(g => g).ToList();
        if (groups.Count == 0) groups = DefaultGroups.ToList();

        var have = existing.Select(l => (l.WeekNumber, l.GroupNumber, l.Kind, l.LectureNumber)).ToHashSet();
        for (var week = 1; week <= plan.WeeksCount; week++)
            foreach (var group in groups)
            {
                AddMissing(plan, have, week, group, LectureKind.Practical, subject.PracticalPerWeek);
                AddMissing(plan, have, week, group, LectureKind.Theoretical, subject.TheoreticalPerWeek);
            }

        // Shortened semester: drop slots nobody started (and their unused offline grants).
        var beyond = existing.Where(l => l.WeekNumber > plan.WeeksCount && l.Status == ScheduledLectureStatus.Planned).ToList();
        if (beyond.Count > 0)
        {
            var ids = beyond.Select(l => l.Id).ToList();
            var used = (await db.LectureSessions.Where(s => s.ScheduledLectureId != null && ids.Contains(s.ScheduledLectureId.Value))
                .Select(s => s.ScheduledLectureId!.Value).ToListAsync(ct)).ToHashSet();
            var removable = beyond.Where(l => !used.Contains(l.Id)).Select(l => l.Id).ToList();
            await db.OfflineGrants.Where(g => removable.Contains(g.ScheduledLectureId)).ExecuteDeleteAsync(ct);
            db.ScheduledLectures.RemoveRange(beyond.Where(l => removable.Contains(l.Id)));
        }

        await db.SaveChangesAsync(ct);
    }

    private void AddMissing(SemesterPlan plan, HashSet<(int, int, LectureKind, int)> have, int week, int group, LectureKind kind, int perWeek)
    {
        for (var n = 1; n <= perWeek; n++)
            if (have.Add((week, group, kind, n)))
                db.ScheduledLectures.Add(new ScheduledLecture
                {
                    SemesterPlan = plan, WeekNumber = week, GroupNumber = group, Kind = kind, LectureNumber = n
                });
    }
}
