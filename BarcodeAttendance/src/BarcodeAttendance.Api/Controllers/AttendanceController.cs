using System.Globalization;
using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Api.Services;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/attendance")]
public sealed class AttendanceController(AppDbContext db, IOptions<AttendanceOptions> options, VisitInboxService inbox) : AppControllerBase(db)
{
    private const string Confirmed = "CONFIRMED";
    private const string AwaitingApproval = "AWAITING_APPROVAL";

    /// <summary>
    /// Student scans a lecture QR code. The student's identity comes from the session, never from the body.
    /// Outcomes: 204 confirmed · 202 AWAITING_APPROVAL (other group) · 409 ALREADY_MARKED (counts as confirmed) · 4xx rejection.
    /// Every outcome after the QR token is recognised is stored, so a re-sent request gets the same answer.
    /// </summary>
    [HttpPost("mark")]
    [Authorize(Roles = nameof(UserRole.Student))]
    public async Task<IActionResult> Mark(MarkAttendanceRequest req, CancellationToken ct)
    {
        var rules = options.Value;
        var userId = User.GetUserId();

        var student = await Db.StudentRecords.AsNoTracking().Include(s => s.Subjects)
            .FirstOrDefaultAsync(s => s.UserId == userId, ct)
            ?? throw new ApiException(403, "STUDENT_NOT_FOUND");

        // The phone must be the installation this account is bound to.
        var binding = await Db.DeviceBindings.AsNoTracking().FirstOrDefaultAsync(b => b.StudentRecordId == student.Id, ct);
        if (binding is null || !string.Equals(binding.DeviceId, req.DeviceId, StringComparison.Ordinal))
            throw new ApiException(409, "STUDENT_DEVICE_MISMATCH");

        var session = await Db.LectureSessions.AsNoTracking().FirstOrDefaultAsync(s => s.Id == req.SessionId, ct);
        if (session is null)
        {
            // The teacher may have started this lecture offline and not synced yet: the id and token then belong to
            // an unused offline grant. The phone keeps the scan and sends it again, so answer "not confirmed yet".
            if (await IsAwaitingOfflineStartAsync(req, rules, ct))
                return StatusCode(202, new ApiError("AWAITING_CONFIRMATION"));
            throw new ApiException(404, "SESSION_NOT_FOUND");
        }

        var qr = await Db.QrTokens.AsNoTracking()
            .FirstOrDefaultAsync(t => t.LectureSessionId == session.Id && t.Token == req.Token, ct);
        // SQL Server compares text case-insensitively; tokens are case-sensitive.
        if (qr is null || !string.Equals(qr.Token, req.Token, StringComparison.Ordinal))
            throw new ApiException(400, "INVALID_TOKEN");

        var received = TimeHelper.NowUtc();
        var scannedAt = TimeHelper.Truncate(TimeHelper.AsUtc(req.ScannedAt!.Value));
        var delayed = req.ScannedOffline || req.DeliveryDelayed;
        var deviceId = req.DeviceId;

        // 1. Same scan sent again → same answer.
        var previous = await FindAttemptAsync(student.Id, session.Id, qr.Id, deviceId, scannedAt, ct);
        if (previous != null) return await ReplayAsync(previous, ct);

        var attempt = new AttendanceAttempt
        {
            StudentRecordId = student.Id,
            LectureSessionId = session.Id,
            QrTokenId = qr.Id,
            DeviceId = deviceId,
            ScannedAt = scannedAt,
            ReceivedAt = received
        };

        async Task<IActionResult> Finish(string code, int status, params object[] extraEntities)
        {
            attempt.ResultCode = code;
            attempt.HttpStatus = status;
            Db.AttendanceAttempts.Add(attempt);
            foreach (var entity in extraEntities) Db.Add(entity);
            try
            {
                await Db.SaveChangesAsync(ct);
            }
            catch (DbUpdateException)
            {
                // Concurrent duplicate: the unique indexes let exactly one request win.
                Db.ChangeTracker.Clear();
                var winner = await FindAttemptAsync(student.Id, session.Id, qr.Id, deviceId, scannedAt, ct);
                if (winner != null) return await ReplayAsync(winner, ct);
                if (await Db.AttendanceRecords.AnyAsync(r => r.LectureSessionId == session.Id && r.StudentRecordId == student.Id, ct))
                    return StatusCode(409, new ApiError("ALREADY_MARKED"));
                throw;
            }
            return ToResult(code, status);
        }

        // 2. Timing. Online scans are judged by the server clock; delayed/offline scans by the scan time the phone reports.
        if (scannedAt > received.AddMinutes(2)) return await Finish("INVALID_TOKEN", 400);
        if (delayed && received - scannedAt > TimeSpan.FromMinutes(rules.MaxSyncDelayMinutes))
            return await Finish("SESSION_EXPIRED", 400);
        var effective = delayed ? scannedAt : received;

        // 3. Already counted, or already waiting for / refused by the teacher.
        if (await Db.AttendanceRecords.AnyAsync(r => r.LectureSessionId == session.Id && r.StudentRecordId == student.Id, ct))
            return await Finish("ALREADY_MARKED", 409);

        var visit = await Db.VisitRequests.AsNoTracking()
            .FirstOrDefaultAsync(v => v.LectureSessionId == session.Id && v.StudentRecordId == student.Id, ct);
        if (visit != null)
        {
            return visit.Status switch
            {
                VisitStatus.Pending => await Finish(AwaitingApproval, 202),
                VisitStatus.Rejected => await Finish("VISIT_REJECTED", 403),
                _ => await Finish("ALREADY_MARKED", 409)
            };
        }

        // 4. Lecture and QR validity.
        if (session.EndedAt is { } endedAt && effective >= endedAt) return await Finish("SESSION_ENDED", 409);
        if (effective < qr.IssuedAt || effective >= qr.ExpiresAt) return await Finish("SESSION_EXPIRED", 400);

        // 5. Eligibility.
        if (student.StudyYear != session.StudyYear) return await Finish("WRONG_YEAR", 400);
        if (student.Subjects.All(x => x.SubjectId != session.SubjectId)) return await Finish("STUDENT_NOT_FOUND", 403);

        // 6. Location. Offline scans may lack a location; any location that IS sent must be good.
        var loc = req.Location;
        if (rules.Campus is { } campus)
        {
            if (loc is null)
            {
                if (!req.ScannedOffline) return await Finish("LOCATION_REQUIRED", 400);
            }
            else
            {
                if (loc.AccuracyMeters is not { } accuracy || accuracy < 0 || accuracy > rules.MaxLocationAccuracyMeters)
                    return await Finish("INACCURATE_LOCATION", 400);
                if (GeoMath.DistanceMeters(loc.Latitude, loc.Longitude, campus.Latitude, campus.Longitude) > campus.RadiusMeters)
                    return await Finish("OUTSIDE_CAMPUS", 400);
            }
        }

        // 7. One phone cannot check in two different students to the same lecture.
        var deviceUsed =
            await Db.AttendanceRecords.AnyAsync(r => r.LectureSessionId == session.Id && r.DeviceId == deviceId && r.StudentRecordId != student.Id, ct) ||
            await Db.VisitRequests.AnyAsync(v => v.LectureSessionId == session.Id && v.DeviceId == deviceId && v.StudentRecordId != student.Id && v.Status != VisitStatus.Rejected, ct);
        if (deviceUsed) return await Finish("DEVICE_ALREADY_USED", 400);

        // 8. Own group → confirmed. Another group → needs the teacher's approval.
        DateTime? capturedAt = loc?.LocationCapturedAt is { } c ? TimeHelper.Truncate(TimeHelper.AsUtc(c)) : null;

        if (student.GroupNumber == session.GroupNumber)
        {
            var record = new AttendanceRecord
            {
                LectureSessionId = session.Id,
                StudentRecordId = student.Id,
                QrTokenId = qr.Id,
                ScannedAt = scannedAt,
                ReceivedAt = received,
                ScannedOffline = req.ScannedOffline,
                DeviceId = deviceId,
                Latitude = loc?.Latitude,
                Longitude = loc?.Longitude,
                AccuracyMeters = loc?.AccuracyMeters,
                LocationCapturedAt = capturedAt,
                AttendedGroupNumber = session.GroupNumber
            };
            return await Finish(Confirmed, 204, record);
        }

        var request = new VisitRequest
        {
            LectureSessionId = session.Id,
            StudentRecordId = student.Id,
            OriginalGroupNumber = student.GroupNumber,
            AttendedGroupNumber = session.GroupNumber,
            WeekNumber = session.WeekNumber,
            ScannedAt = scannedAt,
            CreatedAt = received,
            QrTokenId = qr.Id,
            DeviceId = deviceId,
            ScannedOffline = req.ScannedOffline,
            Latitude = loc?.Latitude,
            Longitude = loc?.Longitude,
            AccuracyMeters = loc?.AccuracyMeters,
            LocationCapturedAt = capturedAt
        };
        // The teacher's inbox row stays locked until the commit, so "notify only when the inbox was empty"
        // holds even when several students scan at the same moment.
        await using var tx = await Db.Database.BeginTransactionAsync(ct);
        await inbox.OnVisitCreatedAsync(session.TeacherId, ct);
        var outcome = await Finish(AwaitingApproval, 202, request);
        await tx.CommitAsync(ct);
        return outcome;
    }

    /// <summary>
    /// Attendance table for one study year and group: roster rows from the group's own list, one column per
    /// (week, kind, lecture number). A column that exists only because a group member visited another group's
    /// lecture has scheduledForGroup = false.
    /// </summary>
    [HttpGet("groups/{studyYear:int}/{groupNumber:int}")]
    [Authorize(Roles = nameof(UserRole.Teacher))]
    public async Task<GroupTableDto> GetGroupTable(int studyYear, int groupNumber, CancellationToken ct)
    {
        var subjectId = await TeacherSubjectIdAsync(ct);

        var roster = await Db.StudentRecords.AsNoTracking()
            .Where(r => r.StudyYear == studyYear && r.GroupNumber == groupNumber && r.Subjects.Any(x => x.SubjectId == subjectId))
            .OrderBy(r => r.FullName)
            .Select(r => new { r.Id, r.FullName, r.GroupNumber })
            .ToListAsync(ct);
        var rosterIds = roster.Select(r => r.Id).ToList();

        var sessions = await Db.LectureSessions.AsNoTracking()
            .Where(s => s.SubjectId == subjectId && s.StudyYear == studyYear)
            .Select(s => new { s.Id, s.GroupNumber, s.WeekNumber, s.Kind, s.LectureNumber })
            .ToListAsync(ct);

        var present = await Db.AttendanceRecords.AsNoTracking()
            .Where(r => rosterIds.Contains(r.StudentRecordId) && r.LectureSession!.SubjectId == subjectId)
            .Select(r => new
            {
                r.StudentRecordId,
                r.LectureSession!.WeekNumber,
                r.LectureSession.Kind,
                r.LectureSession.LectureNumber
            })
            .ToListAsync(ct);

        var scheduled = sessions.Where(s => s.GroupNumber == groupNumber)
            .Select(s => new Slot(s.WeekNumber, s.Kind, s.LectureNumber)).ToHashSet();
        var presentBySlot = present
            .GroupBy(p => new Slot(p.WeekNumber, p.Kind, p.LectureNumber))
            .ToDictionary(g => g.Key, g => g.Select(p => p.StudentRecordId).Distinct().ToList());

        static string S(int n) => n.ToString(CultureInfo.InvariantCulture);

        return new GroupTableDto
        {
            StudyYear = S(studyYear),
            GroupNumber = S(groupNumber),
            Students = roster.Select(r => new RosterStudentDto { Id = S(r.Id), FullName = r.FullName, GroupNumber = S(r.GroupNumber) }).ToList(),
            Columns = scheduled.Union(presentBySlot.Keys)
                .OrderBy(k => k.WeekNumber).ThenBy(k => k.Kind).ThenBy(k => k.LectureNumber)
                .Select(k => new GroupColumnDto
                {
                    WeekNumber = k.WeekNumber,
                    Kind = k.Kind,
                    LectureNumber = k.LectureNumber,
                    ScheduledForGroup = scheduled.Contains(k),
                    PresentStudentIds = presentBySlot.TryGetValue(k, out var ids) ? ids.Select(S).ToList() : new List<string>()
                })
                .ToList()
        };
    }

    // ───────────── helpers ─────────────

    /// <summary>True when (sessionId, token) match an offline grant that has not been synced yet and the scan time fits it.</summary>
    private async Task<bool> IsAwaitingOfflineStartAsync(MarkAttendanceRequest req, AttendanceOptions rules, CancellationToken ct)
    {
        var grant = await Db.OfflineGrants.AsNoTracking()
            .FirstOrDefaultAsync(g => g.ReservedSessionId == req.SessionId && g.ActivatedAt == null, ct);
        if (grant is null || !string.Equals(grant.Token, req.Token, StringComparison.Ordinal)) return false;

        var scannedAt = TimeHelper.Truncate(TimeHelper.AsUtc(req.ScannedAt!.Value));
        var now = TimeHelper.NowUtc();
        return scannedAt >= grant.ValidFrom && scannedAt < grant.ValidUntil &&
               now - grant.ValidUntil <= TimeSpan.FromMinutes(rules.MaxSyncDelayMinutes);
    }

    private readonly record struct Slot(int WeekNumber, LectureKind Kind, int LectureNumber);

    private Task<AttendanceAttempt?> FindAttemptAsync(int studentId, int sessionId, int qrTokenId, string deviceId, DateTime scannedAt, CancellationToken ct) =>
        Db.AttendanceAttempts.AsNoTracking().FirstOrDefaultAsync(a =>
            a.StudentRecordId == studentId && a.LectureSessionId == sessionId && a.QrTokenId == qrTokenId &&
            a.DeviceId == deviceId && a.ScannedAt == scannedAt, ct);

    private IActionResult ToResult(string code, int status)
    {
        IActionResult result = code switch
        {
            Confirmed => NoContent(),
            AwaitingApproval => StatusCode(202, new ApiError(AwaitingApproval)),
            _ => StatusCode(status, new ApiError(code))
        };
        return result;
    }

    /// <summary>Repeats a stored answer. A visit that was waiting is answered with the teacher's decision since then.</summary>
    private async Task<IActionResult> ReplayAsync(AttendanceAttempt attempt, CancellationToken ct)
    {
        if (attempt.ResultCode != AwaitingApproval) return ToResult(attempt.ResultCode, attempt.HttpStatus);

        var status = await Db.VisitRequests.AsNoTracking()
            .Where(v => v.LectureSessionId == attempt.LectureSessionId && v.StudentRecordId == attempt.StudentRecordId)
            .Select(v => (VisitStatus?)v.Status)
            .FirstOrDefaultAsync(ct);

        return status switch
        {
            VisitStatus.Accepted => NoContent(),
            VisitStatus.Rejected => StatusCode(403, new ApiError("VISIT_REJECTED")),
            _ => StatusCode(202, new ApiError(AwaitingApproval))
        };
    }
}
