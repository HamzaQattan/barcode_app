using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Google.Apis.Auth.OAuth2;

namespace BarcodeAttendance.Api.Services.Notifications;

public sealed class FirebaseOptions
{
    /// <summary>Firebase project id. While empty, no notification is sent (they stay in the outbox).</summary>
    public string? ProjectId { get; set; }

    /// <summary>Path of the service-account JSON file. Keep it OUTSIDE the repository. Empty = Google application default credentials.</summary>
    public string? ServiceAccountPath { get; set; }
}

public enum PushOutcome
{
    Sent,
    /// <summary>Firebase says this installation no longer exists; remove it.</summary>
    InvalidDevice,
    /// <summary>Firebase refused the request itself; retrying will not help.</summary>
    Rejected,
    /// <summary>Network problem, quota or server error; try again later.</summary>
    Retry
}

/// <summary>The generic notification from API_HANDOFF.md. The text carries no student data.</summary>
public sealed record PushMessage(int TeacherId, Guid CycleId)
{
    public const string Title = "طلبات حضور من فئات أخرى";
    public const string Body = "افتح التطبيق لمراجعة الطلبات";
    public const string Tag = "teacher-attendance-visits";
}

public interface IPushSender
{
    bool IsConfigured { get; }
    Task<(PushOutcome Outcome, string? Detail)> SendAsync(string fid, PushMessage message, CancellationToken ct);
}

public sealed class NullPushSender : IPushSender
{
    public bool IsConfigured => false;
    public Task<(PushOutcome Outcome, string? Detail)> SendAsync(string fid, PushMessage message, CancellationToken ct) =>
        Task.FromResult<(PushOutcome Outcome, string? Detail)>((PushOutcome.Retry, "Firebase is not configured"));
}

/// <summary>Firebase Cloud Messaging HTTP v1, addressed to the installation id with <c>message.fid</c>.</summary>
public sealed class FcmPushSender(FirebaseOptions options, IHttpClientFactory httpFactory, ILogger<FcmPushSender> logger) : IPushSender
{
    private const string Scope = "https://www.googleapis.com/auth/firebase.messaging";
    private GoogleCredential? _credential;

    public bool IsConfigured => !string.IsNullOrWhiteSpace(options.ProjectId);

    public async Task<(PushOutcome Outcome, string? Detail)> SendAsync(string fid, PushMessage message, CancellationToken ct)
    {
        try
        {
            var token = await GetAccessTokenAsync(ct);

            var payload = new
            {
                message = new
                {
                    fid,
                    notification = new { title = PushMessage.Title, body = PushMessage.Body },
                    // Only routing data; the app re-queries the inbox when it opens.
                    data = new Dictionary<string, string>
                    {
                        ["type"] = "teacher_attendance_visits",
                        ["teacherId"] = message.TeacherId.ToString(),
                        ["cycleId"] = message.CycleId.ToString()
                    },
                    android = new
                    {
                        priority = "HIGH",
                        ttl = "120s", // a short lifetime avoids stale alerts
                        notification = new { tag = PushMessage.Tag } // a newer alert replaces an older one in the tray
                    }
                }
            };

            using var request = new HttpRequestMessage(HttpMethod.Post,
                $"https://fcm.googleapis.com/v1/projects/{options.ProjectId}/messages:send")
            {
                Content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json")
            };
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

            using var response = await httpFactory.CreateClient().SendAsync(request, ct);
            if (response.IsSuccessStatusCode) return (PushOutcome.Sent, null);

            var body = await response.Content.ReadAsStringAsync(ct);
            var (status, errorCode) = ParseError(body);
            logger.LogWarning("FCM returned {Status} {Fcm} {Code}", (int)response.StatusCode, status, errorCode);

            // Only these two mean "this installation is gone". A malformed request must not delete devices.
            if (response.StatusCode == HttpStatusCode.NotFound || errorCode is "UNREGISTERED" or "SENDER_ID_MISMATCH")
                return (PushOutcome.InvalidDevice, errorCode ?? status);

            if (response.StatusCode == HttpStatusCode.TooManyRequests || (int)response.StatusCode >= 500 ||
                response.StatusCode == HttpStatusCode.Unauthorized)
                return (PushOutcome.Retry, $"HTTP {(int)response.StatusCode} {status}");

            return (PushOutcome.Rejected, $"HTTP {(int)response.StatusCode} {status} {errorCode}");
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or IOException)
        {
            return (PushOutcome.Retry, ex.GetType().Name);
        }
    }

    private async Task<string> GetAccessTokenAsync(CancellationToken ct)
    {
        if (_credential is null)
        {
            if (string.IsNullOrWhiteSpace(options.ServiceAccountPath))
            {
                _credential = (await GoogleCredential.GetApplicationDefaultAsync(ct)).CreateScoped(Scope);
            }
            else
            {
#pragma warning disable CS0618 // acceptable: the file is our own service-account key, configured by the operator
                _credential = GoogleCredential.FromFile(options.ServiceAccountPath).CreateScoped(Scope);
#pragma warning restore CS0618
            }
        }
        // The library caches the token and refreshes it before it expires.
        return await _credential.UnderlyingCredential.GetAccessTokenForRequestAsync(cancellationToken: ct);
    }

    private static (string? Status, string? ErrorCode) ParseError(string body)
    {
        try
        {
            using var doc = JsonDocument.Parse(body);
            if (!doc.RootElement.TryGetProperty("error", out var error)) return (null, null);
            var status = error.TryGetProperty("status", out var s) ? s.GetString() : null;
            string? code = null;
            if (error.TryGetProperty("details", out var details) && details.ValueKind == JsonValueKind.Array)
                foreach (var d in details.EnumerateArray())
                    if (d.TryGetProperty("errorCode", out var c)) code = c.GetString();
            return (status, code);
        }
        catch (JsonException)
        {
            return (null, null);
        }
    }
}
