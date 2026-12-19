using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Data;

/// <summary>
/// The "notification cycle" rule from API_HANDOFF.md.
/// While a teacher's inbox of visit requests is empty, the first new request opens a cycle and queues ONE push
/// notification. Further requests join the open cycle silently. The cycle closes when the last pending request is
/// decided, so the next request notifies again. The teacher's inbox row is locked for the duration of the caller's
/// transaction, so concurrent scans cannot create two cycles.
/// Call both methods inside an explicit transaction.
/// </summary>
public sealed class VisitInboxService(AppDbContext db)
{
    /// <summary>Does not save: the caller saves it together with the new visit request.</summary>
    public async Task OnVisitCreatedAsync(int teacherId, CancellationToken ct)
    {
        var state = await LockAsync(teacherId, ct);
        var now = DateTime.UtcNow;

        var pending = await PendingCountAsync(teacherId, ct);
        if (pending == 0 || state.CycleId is null)
        {
            state.CycleId = Guid.NewGuid();
            db.NotificationOutbox.Add(new NotificationOutbox
            {
                TeacherId = teacherId,
                CycleId = state.CycleId.Value,
                CreatedAt = now,
                NextAttemptAt = now
            });
        }
        state.UpdatedAt = now;
    }

    /// <summary>Call after the decision was written (in the same transaction). Saves immediately.</summary>
    public async Task OnVisitDecidedAsync(int teacherId, CancellationToken ct)
    {
        var state = await LockAsync(teacherId, ct);
        if (await PendingCountAsync(teacherId, ct) == 0 && state.CycleId != null)
        {
            state.CycleId = null;
            state.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync(ct);
        }
    }

    private Task<int> PendingCountAsync(int teacherId, CancellationToken ct) =>
        db.VisitRequests.CountAsync(v => v.Status == VisitStatus.Pending && v.LectureSession!.TeacherId == teacherId, ct);

    private async Task<TeacherInboxState> LockAsync(int teacherId, CancellationToken ct)
    {
        // Make sure the row exists, then take an update lock on it that lasts until the transaction ends.
        await db.Database.ExecuteSqlInterpolatedAsync($@"
            IF NOT EXISTS (SELECT 1 FROM TeacherInboxStates WITH (UPDLOCK, HOLDLOCK) WHERE TeacherId = {teacherId})
                INSERT INTO TeacherInboxStates (TeacherId, CycleId, UpdatedAt) VALUES ({teacherId}, NULL, SYSUTCDATETIME())", ct);

        var rows = await db.TeacherInboxStates
            .FromSqlInterpolated($"SELECT * FROM TeacherInboxStates WITH (UPDLOCK, ROWLOCK) WHERE TeacherId = {teacherId}")
            .ToListAsync(ct);
        return rows.Single();
    }
}
