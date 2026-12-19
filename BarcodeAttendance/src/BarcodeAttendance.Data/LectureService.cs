using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Data;

/// <summary>A lecture that was just started or renewed. Slot is the planned slot it fulfils (null for an extra lecture).</summary>
public sealed record StartedLecture(LectureSession Session, QrToken Token, ScheduledLecture? Slot);

/// <summary>
/// The lecture lifecycle rules, shared by the mobile API and the web portal:
/// start (atomic claim of a planned slot), skip, renew the QR, end.
/// Failures throw <see cref="DomainException"/>.
/// </summary>
public sealed class LectureService(AppDbContext db, IOptions<AttendanceOptions> options)
{
    private AttendanceOptions Rules => options.Value;

    // ───────────── start ─────────────

    /// <summary>Starts a planned slot. Repeating the call for the same teacher returns the lecture already created.</summary>
    public async Task<StartedLecture> StartPlannedAsync(int teacherId, int subjectId, int lectureId, CancellationToken ct)
    {
        var lecture = await db.ScheduledLectures.AsNoTracking()
            .Include(l => l.SemesterPlan).ThenInclude(p => p!.Subject)
            .FirstOrDefaultAsync(l => l.Id == lectureId && l.SemesterPlan!.SubjectId == subjectId, ct);
        if (lecture is null || (lecture.TeacherId != null && lecture.TeacherId != teacherId))
            throw new DomainException(404, "LECTURE_UNAVAILABLE");

        if (lecture.Status == ScheduledLectureStatus.Started) return await ExistingAsync(lecture, teacherId, ct);
        if (lecture.Status == ScheduledLectureStatus.Skipped) throw new DomainException(409, "LECTURE_UNAVAILABLE");

        var plan = lecture.SemesterPlan!;
        var now = TimeHelper.NowUtc();
        if (Rules.RequireStudyDay && PlanCalendar.TeachingWeekAt(plan, now) is null)
            throw new DomainException(409, "LECTURE_UNAVAILABLE", "Lectures can only be started on study days of the semester.");

        await using var tx = await db.Database.BeginTransactionAsync(ct);

        // Atomic claim: only one request can move the slot from Planned to Started.
        var claimed = await db.ScheduledLectures
            .Where(l => l.Id == lecture.Id && l.Status == ScheduledLectureStatus.Planned && (l.TeacherId == null || l.TeacherId == teacherId))
            .ExecuteUpdateAsync(s => s
                .SetProperty(l => l.Status, ScheduledLectureStatus.Started)
                .SetProperty(l => l.TeacherId, (int?)teacherId), ct);
        if (claimed == 0)
        {
            await tx.RollbackAsync(ct);
            var current = await db.ScheduledLectures.AsNoTracking().FirstAsync(l => l.Id == lecture.Id, ct);
            if (current.Status == ScheduledLectureStatus.Started && current.TeacherId == teacherId)
                return await ExistingAsync(current, teacherId, ct);
            throw new DomainException(409, "LECTURE_UNAVAILABLE");
        }

        var session = new LectureSession
        {
            ScheduledLectureId = lecture.Id,
            TeacherId = teacherId,
            SubjectId = subjectId,
            StudyYear = plan.Subject!.StudyYear,
            GroupNumber = lecture.GroupNumber,
            Kind = lecture.Kind,
            WeekNumber = lecture.WeekNumber,
            LectureNumber = lecture.LectureNumber,
            StartedAt = now
        };
        var token = NewToken(session, now);
        db.QrTokens.Add(token); // also adds the session through the navigation
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);

        return new StartedLecture(session, token, lecture);
    }

    /// <summary>
    /// "Another lecture" in the web portal: use the earliest planned slot of this kind and group if there is one,
    /// otherwise record an extra lecture outside the plan.
    /// </summary>
    public async Task<StartedLecture> StartExtraAsync(int teacherId, int subjectId, LectureKind kind, int group, CancellationToken ct)
    {
        var plan = await db.SemesterPlans.AsNoTracking().Include(p => p.Subject)
            .FirstOrDefaultAsync(p => p.SubjectId == subjectId, ct)
            ?? throw new DomainException(404, "SEMESTER_NOT_CONFIGURED");

        var slot = await db.ScheduledLectures.AsNoTracking()
            .Where(l => l.SemesterPlanId == plan.Id && l.Status == ScheduledLectureStatus.Planned &&
                        l.Kind == kind && l.GroupNumber == group && (l.TeacherId == null || l.TeacherId == teacherId))
            .OrderBy(l => l.WeekNumber).ThenBy(l => l.LectureNumber)
            .FirstOrDefaultAsync(ct);
        if (slot != null) return await StartPlannedAsync(teacherId, subjectId, slot.Id, ct);

        var now = TimeHelper.NowUtc();
        if (Rules.RequireStudyDay && PlanCalendar.TeachingWeekAt(plan, now) is null)
            throw new DomainException(409, "LECTURE_UNAVAILABLE", "Lectures can only be started on study days of the semester.");

        var week = PlanCalendar.CurrentWeek(plan, now);
        var number = 1 + await db.LectureSessions.CountAsync(s =>
            s.SubjectId == subjectId && s.GroupNumber == group && s.Kind == kind && s.WeekNumber == week, ct);

        var session = new LectureSession
        {
            ScheduledLectureId = null,
            TeacherId = teacherId,
            SubjectId = subjectId,
            StudyYear = plan.Subject!.StudyYear,
            GroupNumber = group,
            Kind = kind,
            WeekNumber = week,
            LectureNumber = number,
            StartedAt = now
        };
        var token = NewToken(session, now);
        db.QrTokens.Add(token);
        await db.SaveChangesAsync(ct);
        return new StartedLecture(session, token, null);
    }

    // ───────────── skip ─────────────

    public async Task SkipAsync(int teacherId, int subjectId, int lectureId, CancellationToken ct)
    {
        var lecture = await db.ScheduledLectures.AsNoTracking()
            .FirstOrDefaultAsync(l => l.Id == lectureId && l.SemesterPlan!.SubjectId == subjectId, ct);
        if (lecture is null || (lecture.TeacherId != null && lecture.TeacherId != teacherId))
            throw new DomainException(404, "LECTURE_UNAVAILABLE");

        if (lecture.Status == ScheduledLectureStatus.Skipped) return; // already done

        var changed = await db.ScheduledLectures
            .Where(l => l.Id == lecture.Id && l.Status == ScheduledLectureStatus.Planned && (l.TeacherId == null || l.TeacherId == teacherId))
            .ExecuteUpdateAsync(s => s
                .SetProperty(l => l.Status, ScheduledLectureStatus.Skipped)
                .SetProperty(l => l.TeacherId, (int?)teacherId), ct);
        if (changed == 0) throw new DomainException(409, "LECTURE_UNAVAILABLE"); // already started
    }

    // ───────────── renew / end ─────────────

    /// <summary>Issues a fresh QR token once the current one has expired.</summary>
    public async Task<StartedLecture> RenewAsync(int teacherId, int sessionId, CancellationToken ct)
    {
        var session = await OwnedSessionAsync(teacherId, sessionId, ct);
        if (session.EndedAt != null) throw new DomainException(409, "SESSION_ENDED");

        var now = TimeHelper.NowUtc();
        var latest = await LatestTokenAsync(sessionId, ct);
        if (latest != null && now < latest.ExpiresAt) throw new DomainException(409, "QR_STILL_ACTIVE");

        var token = new QrToken
        {
            LectureSessionId = sessionId,
            Token = Hashing.NewToken(18),
            IssuedAt = now,
            ExpiresAt = now.AddMinutes(Rules.QrLifetimeMinutes)
        };
        db.QrTokens.Add(token);
        await db.SaveChangesAsync(ct);
        return new StartedLecture(session, token, null);
    }

    /// <summary>Ends the lecture. The first accepted end time is kept, so repeating the call is safe.</summary>
    public async Task<LectureSession> EndAsync(int teacherId, int sessionId, DateTime requestedEndedAtUtc, CancellationToken ct)
    {
        var session = await OwnedSessionAsync(teacherId, sessionId, ct);

        if (session.EndedAt is null)
        {
            var now = TimeHelper.NowUtc();
            var requested = TimeHelper.Truncate(TimeHelper.AsUtc(requestedEndedAtUtc));
            var endedAt = requested > now ? now : requested;               // never in the future
            if (endedAt < session.StartedAt) endedAt = session.StartedAt;  // never before the start

            await db.LectureSessions
                .Where(s => s.Id == sessionId && s.EndedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.EndedAt, (DateTime?)endedAt), ct);
        }

        return await db.LectureSessions.AsNoTracking().SingleAsync(s => s.Id == sessionId, ct);
    }

    // ───────────── active / lookup ─────────────

    /// <summary>Returns the teacher's newest running (unended) lecture with its latest QR token, or null if none is active.</summary>
    public async Task<StartedLecture?> GetActiveAsync(int teacherId, CancellationToken ct)
    {
        var session = await db.LectureSessions.AsNoTracking()
            .Where(s => s.TeacherId == teacherId && s.EndedAt == null)
            .OrderByDescending(s => s.StartedAt)
            .FirstOrDefaultAsync(ct);
        if (session is null) return null;

        var token = await LatestTokenAsync(session.Id, ct);
        if (token is null) return null;

        return new StartedLecture(session, token, null);
    }

    /// <summary>Returns a specific lecture owned by the teacher together with its latest QR token.</summary>
    public async Task<StartedLecture> GetSessionAsync(int teacherId, int sessionId, CancellationToken ct)
    {
        var session = await OwnedSessionAsync(teacherId, sessionId, ct);
        var token = await LatestTokenAsync(session.Id, ct) ?? throw new DomainException(404, "SESSION_NOT_FOUND");
        return new StartedLecture(session, token, null);
    }

    // ───────────── helpers ─────────────

    public async Task<LectureSession> OwnedSessionAsync(int teacherId, int sessionId, CancellationToken ct) =>
        await db.LectureSessions.AsNoTracking().FirstOrDefaultAsync(s => s.Id == sessionId && s.TeacherId == teacherId, ct)
        ?? throw new DomainException(404, "SESSION_NOT_FOUND");

    public Task<QrToken?> LatestTokenAsync(int sessionId, CancellationToken ct) =>
        db.QrTokens.AsNoTracking()
            .Where(t => t.LectureSessionId == sessionId)
            .OrderByDescending(t => t.ExpiresAt)
            .FirstOrDefaultAsync(ct);

    private QrToken NewToken(LectureSession session, DateTime now) => new()
    {
        LectureSession = session,
        Token = Hashing.NewToken(18),
        IssuedAt = now,
        ExpiresAt = now.AddMinutes(Rules.QrLifetimeMinutes)
    };

    private async Task<StartedLecture> ExistingAsync(ScheduledLecture slot, int teacherId, CancellationToken ct)
    {
        var session = await db.LectureSessions.AsNoTracking()
            .FirstOrDefaultAsync(s => s.ScheduledLectureId == slot.Id && s.TeacherId == teacherId, ct)
            ?? throw new DomainException(404, "LECTURE_UNAVAILABLE");
        if (session.EndedAt != null) throw new DomainException(409, "SESSION_ENDED");
        var token = await LatestTokenAsync(session.Id, ct) ?? throw new DomainException(500, "SERVER_ERROR");
        return new StartedLecture(session, token, slot);
    }
}
