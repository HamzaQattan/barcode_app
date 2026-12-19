using BarcodeAttendance.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Services;

public sealed class AuthOptions
{
    public int SessionLifetimeHours { get; set; } = 168;
}

public sealed class FeatureOptions
{
    /// <summary>
    /// Student self-registration. Keep OFF in production until the department decides how a student
    /// proves they own a university number (see API_HANDOFF.md, "تسجيل الطالب وربط جهازه").
    /// </summary>
    public bool StudentRegistration { get; set; }
}

public sealed class SessionService(AppDbContext db, IOptions<AuthOptions> options)
{
    /// <summary>Creates a session and returns the plain token. Only its hash is stored.</summary>
    public async Task<string> CreateAsync(User user, string? deviceId, CancellationToken ct)
    {
        var token = Hashing.NewToken();
        var now = DateTime.UtcNow;
        db.AuthSessions.Add(new AuthSession
        {
            User = user,
            TokenHash = Hashing.Sha256Hex(token),
            CreatedAt = now,
            ExpiresAt = now.AddHours(options.Value.SessionLifetimeHours),
            DeviceId = deviceId
        });
        await db.SaveChangesAsync(ct);
        return token;
    }

    public async Task RevokeAsync(int sessionId, CancellationToken ct)
    {
        await db.AuthSessions
            .Where(s => s.Id == sessionId && s.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, (DateTime?)DateTime.UtcNow), ct);
        // A revoked session must stop receiving push notifications.
        await db.NotificationDevices.Where(d => d.AuthSessionId == sessionId).ExecuteDeleteAsync(ct);
    }

    /// <summary>Revokes every active session of the user, optionally keeping the current one.</summary>
    public async Task RevokeAllForUserAsync(int userId, int? exceptSessionId, CancellationToken ct)
    {
        await db.NotificationDevices
            .Where(d => d.TeacherId == userId && (exceptSessionId == null || d.AuthSessionId != exceptSessionId))
            .ExecuteDeleteAsync(ct);
        await db.AuthSessions
            .Where(s => s.UserId == userId && s.RevokedAt == null && (exceptSessionId == null || s.Id != exceptSessionId))
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, (DateTime?)DateTime.UtcNow), ct);
    }
}
