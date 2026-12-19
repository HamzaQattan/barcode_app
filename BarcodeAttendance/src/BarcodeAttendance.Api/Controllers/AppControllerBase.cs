using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Api.Controllers;

public abstract class AppControllerBase(AppDbContext db) : ControllerBase
{
    protected AppDbContext Db { get; } = db;

    /// <summary>Subject the signed-in teacher was invited to. Every teacher query is scoped to it.</summary>
    protected async Task<int> TeacherSubjectIdAsync(CancellationToken ct)
    {
        var userId = User.GetUserId();
        var subjectId = await Db.Users.AsNoTracking()
            .Where(u => u.Id == userId)
            .Select(u => u.SubjectId)
            .SingleAsync(ct);
        return subjectId ?? throw new ApiException(403, "FORBIDDEN", "This teacher account is not linked to a subject.");
    }

    /// <summary>Loads a session only if it belongs to the signed-in teacher (404 otherwise, so ids cannot be probed).</summary>
    protected async Task<LectureSession> OwnedSessionAsync(int sessionId, CancellationToken ct)
    {
        var userId = User.GetUserId();
        return await Db.LectureSessions.AsNoTracking()
                   .FirstOrDefaultAsync(s => s.Id == sessionId && s.TeacherId == userId, ct)
               ?? throw new ApiException(404, "SESSION_NOT_FOUND");
    }

    protected async Task<QrToken?> LatestTokenAsync(int sessionId, CancellationToken ct) =>
        await Db.QrTokens.AsNoTracking()
            .Where(t => t.LectureSessionId == sessionId)
            .OrderByDescending(t => t.ExpiresAt)
            .FirstOrDefaultAsync(ct);
}
