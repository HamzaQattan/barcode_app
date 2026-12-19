using System.Net;
using System.Text.Json;
using BarcodeAttendance.Tests.Infrastructure;

namespace BarcodeAttendance.Tests.Integration;

public class ApiOfflineStartTests
{
    private sealed record Grant(string LectureId, string Group, int SessionId, string Token, DateTime ValidUntil);

    /// <summary>The semester answer carries a grant on the next planned lecture of each group and kind this week.</summary>
    private static async Task<Grant> FirstGrantAsync(ApiHost api, string teacherToken)
    {
        var semester = await api.GetAsync("/api/teacher/semester", teacherToken);
        var lecture = semester["lectures"].EnumerateArray()
            .First(l => l.GetProperty("offlineGrant").ValueKind == JsonValueKind.Object);
        var grant = lecture.GetProperty("offlineGrant");
        return new Grant(
            lecture.GetProperty("id").GetString()!,
            lecture.GetProperty("groupNumber").GetString()!,
            grant.GetProperty("sessionId").GetInt32(),
            grant.GetProperty("token").GetString()!,
            grant.GetProperty("validUntil").GetDateTime());
    }

    private static string StudentOfGroup(string group) => group switch { "1" => "20260003", "2" => "20260001", _ => "20260005" };

    private static object Proof(Grant grant, DateTime startedAt, DateTime? expiresAt = null, string? token = null) => new
    {
        offlineSessionId = grant.SessionId,
        token = token ?? grant.Token,
        startedAt,
        expiresAt = expiresAt ?? Earliest(startedAt.AddMinutes(15), grant.ValidUntil)
    };

    private static DateTime Earliest(DateTime a, DateTime b) => a < b ? a : b;
    private static DateTime Seconds(DateTime value) => new(value.Ticks - value.Ticks % TimeSpan.TicksPerSecond, DateTimeKind.Utc);

    [SqlServerFact]
    public async Task The_plan_offers_the_same_grant_again_until_it_is_used()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();

        var first = await FirstGrantAsync(api, teacher);
        var second = await FirstGrantAsync(api, teacher);

        Assert.True(first.SessionId >= 1000);
        Assert.Equal(first.SessionId, second.SessionId);
        Assert.Equal(first.Token, second.Token);
    }

    [SqlServerFact]
    public async Task An_offline_start_becomes_a_normal_lecture_when_the_phone_reconnects()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var grant = await FirstGrantAsync(api, teacher);
        var student = await api.StudentTokenAsync(StudentOfGroup(grant.Group), "device-1");
        var startedAt = Seconds(DateTime.UtcNow.AddMinutes(-1));

        // A student scans the offline QR before the lecture is known to the server: "not confirmed yet".
        var early = await api.PostAsync("/api/attendance/mark", student,
            new { sessionId = grant.SessionId, token = grant.Token, scannedAt = DateTime.UtcNow, deviceId = "device-1", scannedOffline = false, location = (object?)null });
        Assert.Equal(HttpStatusCode.Accepted, early.Status);
        Assert.Equal("AWAITING_CONFIRMATION", early.Code);

        // The teacher's phone sends its start proof.
        var activated = await api.PostAsync($"/api/teacher/semester/lectures/{grant.LectureId}/start", teacher, Proof(grant, startedAt));
        Assert.Equal(HttpStatusCode.OK, activated.Status);
        Assert.Equal(grant.SessionId, activated["id"].GetInt32());                    // created under the reserved id
        Assert.Equal(startedAt, activated["createdAt"].GetDateTime().ToUniversalTime()); // with the time the phone reported
        Assert.Equal(grant.Token, activated["token"].GetString());                    // the QR students already scanned stays valid

        // Sending the same proof again returns the same lecture.
        var repeated = await api.PostAsync($"/api/teacher/semester/lectures/{grant.LectureId}/start", teacher, Proof(grant, startedAt));
        Assert.Equal(HttpStatusCode.OK, repeated.Status);
        Assert.Equal(grant.SessionId, repeated["id"].GetInt32());

        // The student's saved scan, sent again, is now confirmed.
        var retry = await api.PostAsync("/api/attendance/mark", student,
            new { sessionId = grant.SessionId, token = grant.Token, scannedAt = DateTime.UtcNow, deviceId = "device-1", scannedOffline = false, location = (object?)null });
        Assert.Equal(HttpStatusCode.NoContent, retry.Status);

        // The slot is taken for good: the grant cannot be used for a second lecture.
        var history = await api.GetAsync("/api/sessions", teacher);
        Assert.Equal(1, history.Json.GetArrayLength());
    }

    [SqlServerFact]
    public async Task Scanning_a_token_that_matches_no_grant_stays_a_plain_not_found()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var grant = await FirstGrantAsync(api, teacher);
        var student = await api.StudentTokenAsync("20260001", "device-1");

        var forged = await api.PostAsync("/api/attendance/mark", student,
            new { sessionId = grant.SessionId, token = "forged-token", scannedAt = DateTime.UtcNow, deviceId = "device-1", scannedOffline = false, location = (object?)null });

        Assert.Equal(HttpStatusCode.NotFound, forged.Status);
        Assert.Equal("SESSION_NOT_FOUND", forged.Code);
    }

    [SqlServerFact]
    public async Task Offline_proofs_that_break_the_rules_are_rejected()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var grant = await FirstGrantAsync(api, teacher);
        var url = $"/api/teacher/semester/lectures/{grant.LectureId}/start";
        var startedAt = Seconds(DateTime.UtcNow.AddMinutes(-1));

        // Wrong token.
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED", (await api.PostAsync(url, teacher, Proof(grant, startedAt, token: "not-the-token"))).Code);
        // Started in the future.
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED", (await api.PostAsync(url, teacher, Proof(grant, Seconds(DateTime.UtcNow.AddMinutes(10))))).Code);
        // Started before the grant existed.
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED", (await api.PostAsync(url, teacher, Proof(grant, Seconds(DateTime.UtcNow.AddHours(-2))))).Code);
        // A code that would live longer than the allowed 15 minutes.
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED",
            (await api.PostAsync(url, teacher, Proof(grant, startedAt, expiresAt: startedAt.AddMinutes(16)))).Code);
        // The grant belongs to another slot.
        var otherSlot = (await api.GetAsync("/api/teacher/semester", teacher))["lectures"].EnumerateArray()
            .First(l => l.GetProperty("id").GetString() != grant.LectureId).GetProperty("id").GetString();
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED",
            (await api.PostAsync($"/api/teacher/semester/lectures/{otherSlot}/start", teacher, Proof(grant, startedAt))).Code);

        // None of the failures used up the grant: the correct proof still works.
        Assert.Equal(HttpStatusCode.OK, (await api.PostAsync(url, teacher, Proof(grant, startedAt))).Status);
    }

    [SqlServerFact]
    public async Task A_second_teacher_cannot_use_someone_elses_grant()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var grant = await FirstGrantAsync(api, teacher);

        var register = await api.PostAsync("/api/auth/teacher/register",
            body: new { fullName = "مدرس ثان", email = "t2@example.edu", username = "teacher_two", password = "Passw0rd!x", enrollmentCode = "DEMO-COURSE-01" });
        var second = register["token"].GetString();

        var stolen = await api.PostAsync($"/api/teacher/semester/lectures/{grant.LectureId}/start", second,
            Proof(grant, Seconds(DateTime.UtcNow.AddMinutes(-1))));

        Assert.Equal(HttpStatusCode.BadRequest, stolen.Status);
        Assert.Equal("OFFLINE_ACTIVATION_REJECTED", stolen.Code);
    }
}
