using BarcodeAttendance.Data;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Api.Services.Notifications;

/// <summary>
/// Sends queued "new visit requests" notifications. The queue is the NotificationOutbox table, so a restart or a
/// Firebase outage loses nothing: unsent rows are simply picked up again with an increasing delay.
/// Before every attempt it re-checks that the cycle is still open, so nobody is alerted about requests that were
/// already handled.
/// </summary>
public sealed class PushNotificationWorker(
    IServiceScopeFactory scopes, IPushSender sender, ILogger<PushNotificationWorker> logger) : BackgroundService
{
    private static readonly TimeSpan PollEvery = TimeSpan.FromSeconds(5);
    private static readonly TimeSpan MaxAge = TimeSpan.FromHours(1);
    private const int MaxAttempts = 8;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!sender.IsConfigured)
        {
            logger.LogWarning("Firebase:ProjectId is not set. Visit notifications stay queued in NotificationOutbox and are not sent.");
            return;
        }

        // Let the development database initializer finish first.
        await Task.Delay(TimeSpan.FromSeconds(10), stoppingToken).ConfigureAwait(false);

        using var timer = new PeriodicTimer(PollEvery);
        do
        {
            try
            {
                await ProcessBatchAsync(stoppingToken);
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Notification batch failed");
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    private async Task ProcessBatchAsync(CancellationToken ct)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var now = DateTime.UtcNow;

        var batch = await db.NotificationOutbox
            .Where(o => o.SentAt == null && o.CancelledAt == null && o.NextAttemptAt <= now)
            .OrderBy(o => o.Id)
            .Take(20)
            .ToListAsync(ct);

        foreach (var item in batch)
        {
            await ProcessAsync(db, item, ct);
            await db.SaveChangesAsync(ct);
        }
    }

    private async Task ProcessAsync(AppDbContext db, NotificationOutbox item, CancellationToken ct)
    {
        var now = DateTime.UtcNow;

        if (now - item.CreatedAt > MaxAge) { Cancel(item, now, "Too old"); return; }

        // Still the open cycle? (It closes when the teacher has decided every request.)
        var state = await db.TeacherInboxStates.AsNoTracking().FirstOrDefaultAsync(s => s.TeacherId == item.TeacherId, ct);
        if (state?.CycleId != item.CycleId) { Cancel(item, now, "Cycle closed"); return; }

        var devices = await db.NotificationDevices.Where(d => d.TeacherId == item.TeacherId).ToListAsync(ct);
        if (devices.Count == 0) { Cancel(item, now, "No registered device"); return; }

        var message = new PushMessage(item.TeacherId, item.CycleId);
        var retry = false;
        string? lastDetail = null;

        foreach (var device in devices)
        {
            var (outcome, detail) = await sender.SendAsync(device.Fid, message, ct);
            lastDetail = detail ?? lastDetail;
            switch (outcome)
            {
                case PushOutcome.InvalidDevice:
                    db.NotificationDevices.Remove(device); // permanent error: forget this installation
                    break;
                case PushOutcome.Retry:
                    retry = true;
                    break;
                case PushOutcome.Rejected:
                    logger.LogError("Firebase rejected notification {Id}: {Detail}", item.Id, detail);
                    break;
            }
        }

        item.Attempts++;
        item.LastError = lastDetail is null ? null : lastDetail[..Math.Min(lastDetail.Length, 500)];

        if (!retry) { item.SentAt = now; return; }
        if (item.Attempts >= MaxAttempts) { Cancel(item, now, "Gave up after retries"); return; }

        // 10 s, 20 s, 40 s ... capped at 5 minutes. The same cycle id is reused on every retry.
        item.NextAttemptAt = now.AddSeconds(Math.Min(300, 10 * Math.Pow(2, item.Attempts - 1)));
    }

    private static void Cancel(NotificationOutbox item, DateTime now, string reason)
    {
        item.CancelledAt = now;
        item.LastError = reason;
    }
}
