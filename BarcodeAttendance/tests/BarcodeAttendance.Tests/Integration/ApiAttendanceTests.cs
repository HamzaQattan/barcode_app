using System.Net;
using System.Text.Json;
using BarcodeAttendance.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Tests.Integration;

public class ApiAttendanceTests
{
    [SqlServerFact]
    public async Task The_semester_plan_has_the_wire_format_the_app_parses()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();

        var semester = await api.GetAsync("/api/teacher/semester", teacher);

        Assert.Equal(HttpStatusCode.OK, semester.Status);
        Assert.Equal("تقانات انترنت", semester["subjectName"].GetString());
        Assert.Equal("2", semester["studyYear"].GetString());
        Assert.EndsWith("Z", semester["firstSunday"].GetString());                // dates carry the UTC marker
        var first = semester["lectures"][0];
        Assert.Equal(JsonValueKind.String, first.GetProperty("id").ValueKind);
        Assert.Equal(JsonValueKind.String, first.GetProperty("groupNumber").ValueKind);
        Assert.Contains(first.GetProperty("kind").GetString(), new[] { "practical", "theoretical" });
        Assert.Equal("planned", first.GetProperty("status").GetString());
        Assert.True(first.TryGetProperty("offlineGrant", out _));
    }

    [SqlServerFact]
    public async Task A_full_lecture_from_start_to_end()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();

        // 1. The teacher starts a practical lecture for group 2.
        var lecture = await api.StartLectureAsync(teacher, group: "2");
        Assert.Equal(JsonValueKind.Null, lecture.GetProperty("endedAt").ValueKind);   // always present, null while running
        Assert.Equal("2", lecture.GetProperty("groups")[0].GetString());
        Assert.EndsWith("Z", lecture.GetProperty("createdAt").GetString());
        var sessionId = lecture.GetProperty("id").GetInt32();

        // 2. A student of group 2 scans: confirmed (204). Scanning again: already marked (409).
        var group2 = await api.StudentTokenAsync("20260001", "device-1");
        var firstScan = DateTime.UtcNow;
        var confirmed = await api.PostAsync("/api/attendance/mark", group2, ApiHost.MarkBody(lecture, "device-1", firstScan));
        Assert.Equal(HttpStatusCode.NoContent, confirmed.Status);

        // (An identical request would be answered from the stored first answer, so the second scan has its own time.)
        var again = await api.PostAsync("/api/attendance/mark", group2, ApiHost.MarkBody(lecture, "device-1", firstScan.AddSeconds(-20)));
        Assert.Equal(HttpStatusCode.Conflict, again.Status);
        Assert.Equal("ALREADY_MARKED", again.Code);

        // 3. A wrong token is refused.
        var wrong = await api.PostAsync("/api/attendance/mark", group2, ApiHost.MarkBody(lecture, "device-1", tokenOverride: "wrong-token"));
        Assert.Equal(HttpStatusCode.BadRequest, wrong.Status);
        Assert.Equal("INVALID_TOKEN", wrong.Code);

        // 4. A student of group 1 scans: waits for the teacher (202). Sending the same scan again gives the same answer.
        var group1 = await api.StudentTokenAsync("20260003", "device-3");
        var scannedAt = DateTime.UtcNow;
        var waiting = await api.PostAsync("/api/attendance/mark", group1, ApiHost.MarkBody(lecture, "device-3", scannedAt));
        Assert.Equal(HttpStatusCode.Accepted, waiting.Status);
        Assert.Equal("AWAITING_APPROVAL", waiting.Code);
        var replay = await api.PostAsync("/api/attendance/mark", group1, ApiHost.MarkBody(lecture, "device-3", scannedAt));
        Assert.Equal(HttpStatusCode.Accepted, replay.Status);

        // 5. The teacher sees the request and accepts it.
        var visits = await api.GetAsync("/api/teacher/attendance-visits", teacher);
        Assert.Equal(1, visits.Json.GetArrayLength());
        var visit = visits.Json[0];
        Assert.Equal(sessionId, visit.GetProperty("sessionId").GetInt32());
        Assert.Equal("1", visit.GetProperty("originalGroupNumber").GetString());
        Assert.Equal("2", visit.GetProperty("attendedGroupNumber").GetString());
        var studentId = visit.GetProperty("studentId").GetString();

        var accepted = await api.PutAsync($"/api/sessions/{sessionId}/attendance-visits/{studentId}", teacher, new { accept = true });
        Assert.Equal(HttpStatusCode.NoContent, accepted.Status);
        Assert.Equal(0, (await api.GetAsync("/api/teacher/attendance-visits", teacher)).Json.GetArrayLength());

        // The student's retry now reports the decision instead of "waiting".
        var afterDecision = await api.PostAsync("/api/attendance/mark", group1, ApiHost.MarkBody(lecture, "device-3", scannedAt));
        Assert.Equal(HttpStatusCode.NoContent, afterDecision.Status);

        // 6. Both students are in the lecture's attendee list, the group table and the student summary.
        var attendees = await api.GetAsync($"/api/sessions/{sessionId}/attendance", teacher);
        Assert.Equal(2, attendees.Json.GetArrayLength());

        var table = await api.GetAsync("/api/attendance/groups/2/2", teacher);
        Assert.Equal(1, table["columns"].GetArrayLength());
        Assert.True(table["columns"][0].GetProperty("scheduledForGroup").GetBoolean());
        Assert.Equal(1, table["columns"][0].GetProperty("presentStudentIds").GetArrayLength());

        var visitorTable = await api.GetAsync("/api/attendance/groups/2/1", teacher);   // the visitor's own group
        Assert.False(visitorTable["columns"][0].GetProperty("scheduledForGroup").GetBoolean());
        Assert.Equal(1, visitorTable["columns"][0].GetProperty("presentStudentIds").GetArrayLength());

        var summary = await api.GetAsync("/api/student/attendance-summary", group1);
        Assert.Equal(1, summary.Json.GetArrayLength());
        Assert.Equal("تقانات انترنت", summary.Json[0].GetProperty("subjectName").GetString());
        Assert.Equal(1, summary.Json[0].GetProperty("confirmedCount").GetInt32());

        // 7. The teacher ends the lecture; afterwards nobody can scan or renew.
        var ended = await api.PostAsync($"/api/sessions/{sessionId}/end", teacher, new { endedAt = DateTime.UtcNow });
        Assert.Equal(HttpStatusCode.OK, ended.Status);
        Assert.EndsWith("Z", ended["endedAt"].GetString());

        var late = await api.StudentTokenAsync("20260002", "device-2");
        var tooLate = await api.PostAsync("/api/attendance/mark", late, ApiHost.MarkBody(lecture, "device-2"));
        Assert.Equal(HttpStatusCode.Conflict, tooLate.Status);
        Assert.Equal("SESSION_ENDED", tooLate.Code);
        Assert.Equal("SESSION_ENDED", (await api.PostAsync($"/api/sessions/{sessionId}/renew", teacher)).Code);

        // History shows the finished lecture with its end time.
        var history = await api.GetAsync("/api/sessions", teacher);
        Assert.Equal(JsonValueKind.String, history.Json[0].GetProperty("endedAt").ValueKind);
    }

    [SqlServerFact]
    public async Task A_rejected_visit_stays_rejected_for_the_student()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var lecture = await api.StartLectureAsync(teacher, "2");
        var visitor = await api.StudentTokenAsync("20260003", "device-3");
        var scannedAt = DateTime.UtcNow;
        await api.PostAsync("/api/attendance/mark", visitor, ApiHost.MarkBody(lecture, "device-3", scannedAt));

        var studentId = (await api.GetAsync("/api/teacher/attendance-visits", teacher)).Json[0].GetProperty("studentId").GetString();
        await api.PutAsync($"/api/sessions/{lecture.GetProperty("id").GetInt32()}/attendance-visits/{studentId}", teacher, new { accept = false });

        var retry = await api.PostAsync("/api/attendance/mark", visitor, ApiHost.MarkBody(lecture, "device-3", scannedAt));
        Assert.Equal(HttpStatusCode.Forbidden, retry.Status);
        Assert.Equal("VISIT_REJECTED", retry.Code);
        Assert.Empty((await api.GetAsync("/api/sessions/" + lecture.GetProperty("id").GetInt32() + "/attendance", teacher)).Json.EnumerateArray());
    }

    [SqlServerFact]
    public async Task Eligibility_rules()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var lecture = await api.StartLectureAsync(teacher, "2");

        // A third-year student is not in this year.
        var thirdYear = await api.StudentTokenAsync("20260006", "device-6");
        var wrongYear = await api.PostAsync("/api/attendance/mark", thirdYear, ApiHost.MarkBody(lecture, "device-6"));
        Assert.Equal("WRONG_YEAR", wrongYear.Code);

        // The scan must come from the phone the account is bound to.
        var student = await api.StudentTokenAsync("20260001", "device-1");
        var otherPhone = await api.PostAsync("/api/attendance/mark", student, ApiHost.MarkBody(lecture, "device-OTHER"));
        Assert.Equal(HttpStatusCode.Conflict, otherPhone.Status);
        Assert.Equal("STUDENT_DEVICE_MISMATCH", otherPhone.Code);

        // An unknown lecture id.
        var missing = await api.PostAsync("/api/attendance/mark", student,
            new { sessionId = 424242, token = "x", scannedAt = DateTime.UtcNow, deviceId = "device-1", scannedOffline = false, location = (object?)null });
        Assert.Equal(HttpStatusCode.NotFound, missing.Status);
        Assert.Equal("SESSION_NOT_FOUND", missing.Code);
    }

    [SqlServerFact]
    public async Task One_phone_cannot_check_in_two_students()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var lecture = await api.StartLectureAsync(teacher, "2");

        var first = await api.StudentTokenAsync("20260001", "shared-phone");
        var second = await api.StudentTokenAsync("20260002", "shared-phone");     // two accounts may sign in on one phone...

        Assert.Equal(HttpStatusCode.NoContent, (await api.PostAsync("/api/attendance/mark", first, ApiHost.MarkBody(lecture, "shared-phone"))).Status);
        var cheat = await api.PostAsync("/api/attendance/mark", second, ApiHost.MarkBody(lecture, "shared-phone"));   // ...but not both check in
        Assert.Equal("DEVICE_ALREADY_USED", cheat.Code);
    }

    [SqlServerFact]
    public async Task Delayed_scans_are_judged_by_the_time_they_were_scanned()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();
        var lecture = await api.StartLectureAsync(teacher, "2");

        // Pretend the QR code was valid from 30 to 10 minutes ago (it was shown on a phone that was offline).
        var now = DateTime.UtcNow;
        await using (var db = api.Database.NewContext())
        {
            var issued = now.AddMinutes(-30);
            var expires = now.AddMinutes(-10);
            await db.QrTokens.ExecuteUpdateAsync(s => s.SetProperty(t => t.IssuedAt, issued).SetProperty(t => t.ExpiresAt, expires));
        }

        async Task<ApiResult> Scan(string number, string device, DateTime scannedAt)
        {
            var token = await api.StudentTokenAsync(number, device);
            return await api.PostAsync("/api/attendance/mark", token, ApiHost.MarkBody(lecture, device, scannedAt, offline: true));
        }

        // Scanned while the code was valid, delivered later: accepted.
        Assert.Equal(HttpStatusCode.NoContent, (await Scan("20260001", "d1", now.AddMinutes(-15))).Status);
        // Scanned after the code had expired: refused, even though it arrives right now.
        Assert.Equal("SESSION_EXPIRED", (await Scan("20260002", "d2", now.AddMinutes(-5))).Code);
        // Scanned further back than the sync policy allows.
        Assert.Equal("SESSION_EXPIRED", (await Scan("20260004", "d4", now.AddDays(-3))).Code);
        // A scan time in the future cannot be real.
        Assert.Equal("INVALID_TOKEN", (await Scan("20260003", "d3", now.AddMinutes(30))).Code);
    }

    [SqlServerFact]
    public async Task Location_rules_apply_when_a_campus_is_configured()
    {
        var campus = new Dictionary<string, string?>
        {
            ["Attendance:Campus:Latitude"] = "33.5000",
            ["Attendance:Campus:Longitude"] = "36.3000",
            ["Attendance:Campus:RadiusMeters"] = "500"
        };
        await using var api = await ApiHost.StartAsync(settings: campus);
        var teacher = await api.TeacherTokenAsync();
        var lecture = await api.StartLectureAsync(teacher, "2");
        var student = await api.StudentTokenAsync("20260001", "d1");
        var start = DateTime.UtcNow;

        // Each attempt has its own scan time: an identical request would simply replay the stored answer.
        async Task<ApiResult> Scan(int attempt, object? location) =>
            await api.PostAsync("/api/attendance/mark", student, ApiHost.MarkBody(lecture, "d1", start.AddSeconds(-10 * attempt), location));
        static object Where(double lat, double lon, double accuracy) =>
            new { latitude = lat, longitude = lon, accuracyMeters = accuracy, locationCapturedAt = DateTime.UtcNow };

        Assert.Equal("LOCATION_REQUIRED", (await Scan(0, null)).Code);
        Assert.Equal("INACCURATE_LOCATION", (await Scan(1, Where(33.5, 36.3, 400))).Code);
        Assert.Equal("OUTSIDE_CAMPUS", (await Scan(2, Where(34.5, 36.3, 10))).Code);                 // about 111 km away
        Assert.Equal(HttpStatusCode.NoContent, (await Scan(3, Where(33.5001, 36.3001, 10))).Status); // about 14 m from the centre

        // A scan made offline may arrive without any location.
        var offlineStudent = await api.StudentTokenAsync("20260002", "d2");
        var offline = await api.PostAsync("/api/attendance/mark", offlineStudent, ApiHost.MarkBody(lecture, "d2", DateTime.UtcNow, offline: true));
        Assert.Equal(HttpStatusCode.NoContent, offline.Status);
    }

    [SqlServerFact]
    public async Task Active_session_can_be_resumed_until_ended()
    {
        await using var api = await ApiHost.StartAsync();
        var teacher = await api.TeacherTokenAsync();

        // Before starting a lecture, there is no active session.
        var before = await api.GetAsync("/api/sessions/active", teacher);
        Assert.Equal(HttpStatusCode.NoContent, before.Status);

        // Starting a lecture exposes it as the teacher's active session with its current QR token.
        var started = await api.StartLectureAsync(teacher, group: "2");
        var sessionId = started.GetProperty("id").GetInt32();
        var token = started.GetProperty("token").GetString();

        var active = await api.GetAsync("/api/sessions/active", teacher);
        Assert.Equal(HttpStatusCode.OK, active.Status);
        Assert.Equal(sessionId, active["id"].GetInt32());
        Assert.Equal(token, active["token"].GetString());
        Assert.Equal(JsonValueKind.Null, active["endedAt"].ValueKind);

        // Looking up the specific session returns the exact same lecture & QR.
        var byId = await api.GetAsync($"/api/sessions/{sessionId}", teacher);
        Assert.Equal(HttpStatusCode.OK, byId.Status);
        Assert.Equal(sessionId, byId["id"].GetInt32());
        Assert.Equal(token, byId["token"].GetString());

        // Ending the lecture clears the active session while keeping the session lookup readable.
        var ended = await api.PostAsync($"/api/sessions/{sessionId}/end", teacher, new { endedAt = DateTime.UtcNow });
        Assert.Equal(HttpStatusCode.OK, ended.Status);

        var afterEnd = await api.GetAsync("/api/sessions/active", teacher);
        Assert.Equal(HttpStatusCode.NoContent, afterEnd.Status);

        var closedById = await api.GetAsync($"/api/sessions/{sessionId}", teacher);
        Assert.Equal(HttpStatusCode.OK, closedById.Status);
        Assert.Equal(JsonValueKind.String, closedById["endedAt"].ValueKind);
    }
}
