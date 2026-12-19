using System.Globalization;
using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Api.Services;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/teacher")]
[Authorize(Roles = nameof(UserRole.Teacher))]
public sealed class TeacherController(AppDbContext db, IOptions<AttendanceOptions> options, OfflineGrantService grants, LectureService lectures) : AppControllerBase(db)
{
    // ───────────── Semester plan ─────────────

    [HttpGet("semester")]
    public async Task<SemesterDto> GetSemester(CancellationToken ct)
    {
        var me = User.GetUserId();
        var subjectId = await TeacherSubjectIdAsync(ct);

        var plan = await Db.SemesterPlans.AsNoTracking().Include(p => p.Subject)
            .FirstOrDefaultAsync(p => p.SubjectId == subjectId, ct)
            ?? throw new ApiException(404, "SEMESTER_NOT_CONFIGURED", "The department has not set up this subject's semester yet.");

        // Slots nobody claimed yet, plus the ones this teacher started or skipped.
        var rows = await Db.ScheduledLectures.AsNoTracking()
            .Where(l => l.SemesterPlanId == plan.Id && (l.TeacherId == null || l.TeacherId == me))
            .OrderBy(l => l.WeekNumber).ThenBy(l => l.GroupNumber).ThenBy(l => l.Kind).ThenBy(l => l.LectureNumber)
            .ToListAsync(ct);

        // Offline start grants for the slots that can be started without a connection today.
        var issued = await grants.GetOrIssueAsync(me, plan, rows, TimeHelper.NowUtc(), ct);

        return new SemesterDto
        {
            SubjectName = plan.Subject!.Name,
            StudyYear = plan.Subject.StudyYear.ToString(CultureInfo.InvariantCulture),
            FirstSunday = PlanCalendar.FirstSundayUtc(plan),
            CampusUtcOffsetMinutes = plan.CampusUtcOffsetMinutes,
            Lectures = rows.Select(l => new PlannedLectureDto
            {
                Id = l.Id.ToString(CultureInfo.InvariantCulture),
                GroupNumber = l.GroupNumber.ToString(CultureInfo.InvariantCulture),
                WeekNumber = l.WeekNumber,
                Kind = l.Kind,
                LectureNumber = l.LectureNumber,
                Status = l.Status,
                OfflineGrant = issued.TryGetValue(l.Id, out var grant)
                    ? new OfflineGrantDto
                    {
                        SessionId = grant.ReservedSessionId,
                        Token = grant.Token,
                        ValidFrom = grant.ValidFrom,
                        ValidUntil = grant.ValidUntil
                    }
                    : null
            }).ToList()
        };
    }

    [HttpPost("semester/lectures/{lectureId:int}/start")]
    public async Task<LectureDto> StartLecture(
        int lectureId,
        [FromBody(EmptyBodyBehavior = EmptyBodyBehavior.Allow)] StartLectureRequest? body,
        CancellationToken ct)
    {
        // The phone started this lecture offline and is now sending the proof (step 6).
        if (body?.OfflineSessionId != null) return await ActivateOfflineAsync(lectureId, body, ct);

        var started = await lectures.StartPlannedAsync(User.GetUserId(), await TeacherSubjectIdAsync(ct), lectureId, ct);
        return LectureDto.From(started.Session, started.Token);
    }

    [HttpPost("semester/lectures/{lectureId:int}/skip")]
    public async Task<IActionResult> SkipLecture(int lectureId, CancellationToken ct)
    {
        await lectures.SkipAsync(User.GetUserId(), await TeacherSubjectIdAsync(ct), lectureId, ct);
        return NoContent();
    }

    // ───────────── Visits from other groups ─────────────

    [HttpGet("attendance-visits")]
    public async Task<List<VisitDto>> GetVisits(CancellationToken ct)
    {
        var me = User.GetUserId();
        var rows = await Db.VisitRequests.AsNoTracking()
            .Where(v => v.Status == VisitStatus.Pending && v.LectureSession!.TeacherId == me)
            .OrderBy(v => v.CreatedAt)
            .Select(v => new
            {
                SessionId = v.LectureSessionId,
                Kind = v.LectureSession!.Kind,
                WeekNumber = v.LectureSession.WeekNumber,
                LectureNumber = v.LectureSession.LectureNumber,
                LectureDate = v.LectureSession.StartedAt,
                StudentId = v.StudentRecordId,
                FullName = v.StudentRecord!.FullName,
                StudyYear = v.StudentRecord.StudyYear,
                OriginalGroup = v.OriginalGroupNumber,
                AttendedGroup = v.AttendedGroupNumber,
                ScannedAt = v.ScannedAt
            })
            .ToListAsync(ct);

        static string S(int n) => n.ToString(CultureInfo.InvariantCulture);
        return rows.Select(r => new VisitDto
        {
            SessionId = r.SessionId,
            LectureTitle = $"الأسبوع {r.WeekNumber} · {(r.Kind == LectureKind.Practical ? "عملي" : "نظري")} · المحاضرة {r.LectureNumber}",
            StudentId = S(r.StudentId),
            FullName = r.FullName,
            StudyYear = S(r.StudyYear),
            GroupNumber = S(r.OriginalGroup),
            OriginalGroupNumber = S(r.OriginalGroup),
            AttendedGroupNumber = r.AttendedGroup is { } g ? S(g) : null,
            WeekNumber = r.WeekNumber,
            LectureDate = r.LectureDate,
            ScannedAt = r.ScannedAt
        }).ToList();
    }

    // ───────────── Push notifications (sending comes in step 7) ─────────────

    /// <summary>Registers the phone's Firebase installation id for the current session; a new id replaces the old one.</summary>
    [HttpPut("notification-device")]
    public async Task<IActionResult> RegisterNotificationDevice(NotificationDeviceRequest req, CancellationToken ct)
    {
        var sessionId = User.GetSessionId();
        var me = User.GetUserId();
        var fid = req.Fid.Trim();

        await using var tx = await Db.Database.BeginTransactionAsync(ct);
        // The FID may have belonged to another account on this phone; it is re-bound to this session only.
        await Db.NotificationDevices.Where(d => d.Fid == fid || d.AuthSessionId == sessionId).ExecuteDeleteAsync(ct);
        Db.NotificationDevices.Add(new NotificationDevice
        {
            AuthSessionId = sessionId,
            TeacherId = me,
            Fid = fid,
            Platform = req.Platform,
            UpdatedAt = DateTime.UtcNow
        });
        await Db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return NoContent();
    }

    // ───────────── Offline start (step 6) ─────────────

    /// <summary>
    /// Confirms a lecture the teacher's phone started without a connection. Every rule below is final:
    /// a failure answers OFFLINE_ACTIVATION_REJECTED and the app marks that start as rejected.
    /// Sending the same proof again returns the same lecture.
    /// </summary>
    private async Task<LectureDto> ActivateOfflineAsync(int lectureId, StartLectureRequest body, CancellationToken ct)
    {
        static ApiException Reject() => new(400, "OFFLINE_ACTIVATION_REJECTED");

        if (body.OfflineSessionId is not { } reservedId || string.IsNullOrEmpty(body.Token) ||
            body.StartedAt is not { } startedRaw || body.ExpiresAt is not { } expiresRaw)
            throw Reject();

        var me = User.GetUserId();
        var subjectId = await TeacherSubjectIdAsync(ct);
        var rules = options.Value;

        // 1. The grant: issued to THIS teacher for THIS slot, with exactly this token.
        var grant = await Db.OfflineGrants.AsNoTracking()
            .FirstOrDefaultAsync(g => g.ReservedSessionId == reservedId && g.ScheduledLectureId == lectureId && g.TeacherId == me, ct);
        if (grant is null || !string.Equals(grant.Token, body.Token, StringComparison.Ordinal)) throw Reject();

        // 2. Repeated proof → the lecture that was already created.
        if (grant.ActivatedAt != null)
        {
            var created = await Db.LectureSessions.AsNoTracking()
                .FirstOrDefaultAsync(s => s.Id == reservedId && s.TeacherId == me, ct) ?? throw Reject();
            var first = await Db.QrTokens.AsNoTracking()
                .FirstOrDefaultAsync(t => t.LectureSessionId == reservedId && t.IssuedAt == created.StartedAt, ct) ?? throw Reject();
            return LectureDto.From(created, first);
        }

        // 3. Times reported by the phone must fit the grant window and the sync-delay policy.
        var now = TimeHelper.NowUtc();
        var startedAt = TimeHelper.Truncate(TimeHelper.AsUtc(startedRaw));
        var expiresAt = TimeHelper.Truncate(TimeHelper.AsUtc(expiresRaw));
        var latestExpiry = startedAt.AddMinutes(rules.QrLifetimeMinutes);
        if (latestExpiry > grant.ValidUntil) latestExpiry = grant.ValidUntil;

        if (startedAt < grant.ValidFrom || startedAt >= grant.ValidUntil) throw Reject();
        if (startedAt > now.AddMinutes(2)) throw Reject();
        if (now - startedAt > TimeSpan.FromMinutes(rules.MaxSyncDelayMinutes)) throw Reject();
        if (expiresAt <= startedAt || expiresAt > latestExpiry) throw Reject();

        // 4. The slot must still be free and belong to this teacher's subject.
        var lecture = await Db.ScheduledLectures.AsNoTracking()
            .Include(l => l.SemesterPlan).ThenInclude(p => p!.Subject)
            .FirstOrDefaultAsync(l => l.Id == lectureId && l.SemesterPlan!.SubjectId == subjectId, ct);
        if (lecture is null || lecture.Status != ScheduledLectureStatus.Planned ||
            (lecture.TeacherId != null && lecture.TeacherId != me))
            throw Reject();

        await using var tx = await Db.Database.BeginTransactionAsync(ct);

        // 5. Claim the slot and burn the grant atomically; if either was just taken by someone else, reject.
        var claimed = await Db.ScheduledLectures
            .Where(l => l.Id == lecture.Id && l.Status == ScheduledLectureStatus.Planned && (l.TeacherId == null || l.TeacherId == me))
            .ExecuteUpdateAsync(s => s
                .SetProperty(l => l.Status, ScheduledLectureStatus.Started)
                .SetProperty(l => l.TeacherId, (int?)me), ct);
        if (claimed == 0) throw Reject();

        var burned = await Db.OfflineGrants
            .Where(g => g.Id == grant.Id && g.ActivatedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(g => g.ActivatedAt, (DateTime?)now), ct);
        if (burned == 0) throw Reject();

        // 6. Create the lecture under the reserved id, with the phone's start time and the grant's token as its first QR.
        var session = new LectureSession
        {
            Id = reservedId,
            ScheduledLectureId = lecture.Id,
            TeacherId = me,
            SubjectId = subjectId,
            StudyYear = lecture.SemesterPlan!.Subject!.StudyYear,
            GroupNumber = lecture.GroupNumber,
            Kind = lecture.Kind,
            WeekNumber = lecture.WeekNumber,
            LectureNumber = lecture.LectureNumber,
            StartedAt = startedAt
        };
        var token = new QrToken
        {
            LectureSession = session,
            Token = grant.Token,
            IssuedAt = startedAt,
            ExpiresAt = expiresAt
        };
        // The session already has its (reserved) id, so add it explicitly as a NEW row.
        Db.LectureSessions.Add(session);
        Db.QrTokens.Add(token);
        await Db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);

        return LectureDto.From(session, token);
    }
}
