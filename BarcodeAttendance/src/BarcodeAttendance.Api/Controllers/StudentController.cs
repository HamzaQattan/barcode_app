using System.Globalization;
using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/student")]
[Authorize(Roles = nameof(UserRole.Student))]
public sealed class StudentController(AppDbContext db) : AppControllerBase(db)
{
    /// <summary>
    /// Confirmed lectures per subject. Lectures count once per (week, kind, lecture number), so a lecture given
    /// to several groups is not counted twice. Accepted visits are included because accepting creates a record.
    /// </summary>
    [HttpGet("attendance-summary")]
    public async Task<List<SubjectSummaryDto>> GetAttendanceSummary(CancellationToken ct)
    {
        var userId = User.GetUserId();
        var recordId = await Db.StudentRecords.AsNoTracking()
            .Where(s => s.UserId == userId)
            .Select(s => (int?)s.Id)
            .SingleOrDefaultAsync(ct);
        if (recordId is null) return new List<SubjectSummaryDto>();

        var rows = await Db.AttendanceRecords.AsNoTracking()
            .Where(r => r.StudentRecordId == recordId)
            .Select(r => new
            {
                SubjectId = r.LectureSession!.SubjectId,
                SubjectName = r.LectureSession.Subject!.Name,
                WeekNumber = r.LectureSession.WeekNumber,
                Kind = r.LectureSession.Kind,
                LectureNumber = r.LectureSession.LectureNumber
            })
            .ToListAsync(ct);

        return rows
            .GroupBy(r => new { r.SubjectId, r.SubjectName })
            .Select(g => new SubjectSummaryDto
            {
                SubjectId = g.Key.SubjectId.ToString(CultureInfo.InvariantCulture),
                SubjectName = g.Key.SubjectName,
                ConfirmedCount = g.Select(r => (r.WeekNumber, r.Kind, r.LectureNumber)).Distinct().Count()
            })
            .OrderBy(x => x.SubjectName)
            .ToList();
    }
}
