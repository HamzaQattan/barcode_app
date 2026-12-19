using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Data;

/// <summary>Accepting or rejecting a student's request to attend another group's lecture. Shared by API and web.</summary>
public sealed class VisitService(AppDbContext db, VisitInboxService inbox)
{
    /// <summary>Decides by visit id (the web portal's buttons). The visit must belong to one of the teacher's lectures.</summary>
    public async Task DecideByIdAsync(int teacherId, int visitId, bool accept, CancellationToken ct)
    {
        var visit = await db.VisitRequests.AsNoTracking()
            .Where(v => v.Id == visitId && v.LectureSession!.TeacherId == teacherId)
            .Select(v => new { v.LectureSessionId, v.StudentRecordId })
            .FirstOrDefaultAsync(ct)
            ?? throw new DomainException(404, "VISIT_UNAVAILABLE");
        await DecideAsync(teacherId, visit.LectureSessionId, visit.StudentRecordId, accept, ct);
    }

    /// <summary>Decides by (lecture, student) (the mobile API). Deciding the same way twice is accepted silently.</summary>
    public async Task DecideAsync(int teacherId, int sessionId, int studentRecordId, bool accept, CancellationToken ct)
    {
        var owns = await db.LectureSessions.AnyAsync(s => s.Id == sessionId && s.TeacherId == teacherId, ct);
        if (!owns) throw new DomainException(404, "SESSION_NOT_FOUND");

        var target = accept ? VisitStatus.Accepted : VisitStatus.Rejected;
        var visit = await db.VisitRequests.AsNoTracking()
            .FirstOrDefaultAsync(v => v.LectureSessionId == sessionId && v.StudentRecordId == studentRecordId, ct)
            ?? throw new DomainException(404, "VISIT_UNAVAILABLE");

        if (visit.Status == target) return;                                          // same decision repeated
        if (visit.Status != VisitStatus.Pending) throw new DomainException(409, "VISIT_UNAVAILABLE");

        await using var tx = await db.Database.BeginTransactionAsync(ct);

        var changed = await db.VisitRequests
            .Where(v => v.Id == visit.Id && v.Status == VisitStatus.Pending)
            .ExecuteUpdateAsync(s => s
                .SetProperty(v => v.Status, target)
                .SetProperty(v => v.DecidedAt, (DateTime?)DateTime.UtcNow), ct);
        if (changed == 0) throw new DomainException(409, "VISIT_UNAVAILABLE");

        // If this was the last pending request, the notification cycle ends (the next request will notify again).
        await inbox.OnVisitDecidedAsync(teacherId, ct);

        if (accept)
        {
            db.AttendanceRecords.Add(new AttendanceRecord
            {
                LectureSessionId = visit.LectureSessionId,
                StudentRecordId = visit.StudentRecordId,
                QrTokenId = visit.QrTokenId,
                ScannedAt = visit.ScannedAt,               // the ORIGINAL scan time is kept
                ReceivedAt = visit.CreatedAt,
                ScannedOffline = visit.ScannedOffline,
                DeviceId = visit.DeviceId,
                Latitude = visit.Latitude,
                Longitude = visit.Longitude,
                AccuracyMeters = visit.AccuracyMeters,
                LocationCapturedAt = visit.LocationCapturedAt,
                AttendedGroupNumber = visit.AttendedGroupNumber
            });
            try
            {
                await db.SaveChangesAsync(ct);
            }
            catch (DbUpdateException)
            {
                // A confirmed record for this student and lecture already exists; nothing more to add.
                db.ChangeTracker.Clear();
            }
        }

        await tx.CommitAsync(ct);
    }
}
