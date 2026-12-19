using BarcodeAttendance.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Services;

/// <summary>Issues (and re-issues the same) offline start grants when the teacher downloads the semester plan.</summary>
public sealed class OfflineGrantService(AppDbContext db, IOptions<AttendanceOptions> options)
{
    /// <summary>
    /// Returns one grant per slot the teacher may start offline today: for each (group, kind) only the next planned
    /// lecture of the current teaching week, because that is the only one the app lets a teacher start offline.
    /// A still-valid, unused grant is returned again unchanged, so QR codes scanned by students while the teacher
    /// is offline stay valid after the teacher refreshes the plan.
    /// </summary>
    public async Task<Dictionary<int, OfflineGrant>> GetOrIssueAsync(
        int teacherId, SemesterPlan plan, IReadOnlyList<ScheduledLecture> slots, DateTime now, CancellationToken ct)
    {
        var rules = options.Value;

        // Only forget grants whose sync window is long over; a teacher may still be about to sync an older one.
        var forgetBefore = now.AddMinutes(-rules.MaxSyncDelayMinutes);
        await db.OfflineGrants
            .Where(g => g.TeacherId == teacherId && g.ActivatedAt == null && g.ValidUntil <= forgetBefore)
            .ExecuteDeleteAsync(ct);

        var week = PlanCalendar.TeachingWeekAt(plan, now);
        if (week is null) return new Dictionary<int, OfflineGrant>();

        var candidates = slots
            .Where(s => s.Status == ScheduledLectureStatus.Planned && s.WeekNumber == week)
            .GroupBy(s => (s.GroupNumber, s.Kind))
            .Select(g => g.OrderBy(s => s.LectureNumber).First())
            .ToList();
        if (candidates.Count == 0) return new Dictionary<int, OfflineGrant>();

        var ids = candidates.Select(c => c.Id).ToList();
        var existing = await db.OfflineGrants
            .Where(g => g.TeacherId == teacherId && g.ActivatedAt == null && g.ValidUntil > now && ids.Contains(g.ScheduledLectureId))
            .ToListAsync(ct);
        var result = existing
            .GroupBy(g => g.ScheduledLectureId)
            .ToDictionary(g => g.Key, g => g.OrderBy(x => x.Id).First());

        // A grant lasts until the end of the campus day.
        var localNow = now.AddMinutes(plan.CampusUtcOffsetMinutes);
        var validUntil = DateTime.SpecifyKind(
            localNow.Date.AddDays(1).AddMinutes(-plan.CampusUtcOffsetMinutes), DateTimeKind.Utc);

        foreach (var slot in candidates.Where(c => !result.ContainsKey(c.Id)))
        {
            var reservedIds = await db.Database
                .SqlQuery<int>($"SELECT NEXT VALUE FOR SessionIds AS [Value]")
                .ToListAsync(ct);
            var reservedId = reservedIds.Single();

            var grant = new OfflineGrant
            {
                ScheduledLectureId = slot.Id,
                TeacherId = teacherId,
                ReservedSessionId = reservedId,
                Token = Hashing.NewToken(18),
                IssuedAt = now,
                ValidFrom = now.AddMinutes(-5), // tolerance for a phone clock that runs slightly behind
                ValidUntil = validUntil
            };
            db.OfflineGrants.Add(grant);
            result[slot.Id] = grant;
        }

        if (db.ChangeTracker.HasChanges()) await db.SaveChangesAsync(ct);
        return result;
    }
}
