using System.Globalization;
using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using BarcodeAttendance.Api.Infrastructure;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/sessions")]
[Authorize(Roles = nameof(UserRole.Teacher))]
public sealed class SessionsController(AppDbContext db, LectureService lectures, VisitService visits) : AppControllerBase(db)
{
    /// <summary>The teacher's lecture history (running and finished), newest first.</summary>
    [HttpGet]
    public async Task<List<LectureDto>> GetSessions(CancellationToken ct)
    {
        var me = User.GetUserId();
        var sessions = await Db.LectureSessions.AsNoTracking()
            .Where(s => s.TeacherId == me)
            .OrderByDescending(s => s.StartedAt)
            .Take(200)
            .ToListAsync(ct);

        var ids = sessions.Select(s => s.Id).ToList();
        var tokens = await Db.QrTokens.AsNoTracking().Where(t => ids.Contains(t.LectureSessionId)).ToListAsync(ct);
        var latest = tokens.GroupBy(t => t.LectureSessionId)
            .ToDictionary(g => g.Key, g => g.OrderByDescending(t => t.ExpiresAt).First());

        return sessions.Where(s => latest.ContainsKey(s.Id)).Select(s => LectureDto.From(s, latest[s.Id])).ToList();
    }

    /// <summary>The teacher's newest running (unended) lecture so the client can resume its QR barcode after pressing Back.</summary>
    [HttpGet("active")]
    public async Task<ActionResult<LectureDto>> GetActive(CancellationToken ct)
    {
        var active = await lectures.GetActiveAsync(User.GetUserId(), ct);
        if (active is null) return NoContent();
        return Ok(LectureDto.From(active.Session, active.Token));
    }

    /// <summary>Returns a single lecture owned by the teacher with its latest QR token and end state.</summary>
    [HttpGet("{id:int}")]
    public async Task<LectureDto> GetSession(int id, CancellationToken ct)
    {
        var found = await lectures.GetSessionAsync(User.GetUserId(), id, ct);
        return LectureDto.From(found.Session, found.Token);
    }

    /// <summary>Issues a fresh QR token once the current one has expired.</summary>
    [HttpPost("{id:int}/renew")]
    public async Task<LectureDto> Renew(int id, CancellationToken ct)
    {
        var renewed = await lectures.RenewAsync(User.GetUserId(), id, ct);
        return LectureDto.From(renewed.Session, renewed.Token);
    }

    /// <summary>Ends the lecture. The server keeps the first accepted end time, so repeating the call is safe.</summary>
    [HttpPost("{id:int}/end")]
    public async Task<EndSessionResponse> End(int id, EndSessionRequest req, CancellationToken ct)
    {
        var ended = await lectures.EndAsync(User.GetUserId(), id, req.EndedAt!.Value, ct);
        return new EndSessionResponse { Id = ended.Id, EndedAt = ended.EndedAt!.Value };
    }

    /// <summary>Students with confirmed attendance in this lecture.</summary>
    [HttpGet("{id:int}/attendance")]
    public async Task<List<AttendeeDto>> GetAttendance(int id, CancellationToken ct)
    {
        await OwnedSessionAsync(id, ct);

        var rows = await Db.AttendanceRecords.AsNoTracking()
            .Where(r => r.LectureSessionId == id)
            .OrderBy(r => r.ScannedAt)
            .Select(r => new
            {
                StudentId = r.StudentRecordId,
                FullName = r.StudentRecord!.FullName,
                StudyYear = r.StudentRecord.StudyYear,
                GroupNumber = r.StudentRecord.GroupNumber,
                ScannedAt = r.ScannedAt
            })
            .ToListAsync(ct);

        return rows.Select(r => new AttendeeDto
        {
            StudentId = r.StudentId.ToString(CultureInfo.InvariantCulture),
            FullName = r.FullName,
            StudyYear = r.StudyYear.ToString(CultureInfo.InvariantCulture),
            GroupNumber = r.GroupNumber.ToString(CultureInfo.InvariantCulture),
            ScannedAt = r.ScannedAt
        }).ToList();
    }

    /// <summary>Accept or reject a student from another group. Accepting creates the attendance record.</summary>
    [HttpPut("{id:int}/attendance-visits/{studentId:int}")]
    public async Task<IActionResult> DecideVisit(int id, int studentId, VisitDecisionRequest req, CancellationToken ct)
    {
        await visits.DecideAsync(User.GetUserId(), id, studentId, req.Accept!.Value, ct);
        return NoContent();
    }
}
