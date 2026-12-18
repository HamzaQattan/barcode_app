using System.Net;
using BarcodeAttendance.Tests.Infrastructure;

namespace BarcodeAttendance.Tests.Integration;

public class ApiAuthTests
{
    [SqlServerFact]
    public async Task Teacher_login_returns_a_token_and_the_user_shape_the_app_expects()
    {
        await using var api = await ApiHost.StartAsync();

        var login = await api.PostAsync("/api/auth/teacher/login", body: new { username = "teacher", password = ApiHost.TeacherPassword });

        Assert.Equal(HttpStatusCode.OK, login.Status);
        Assert.False(string.IsNullOrEmpty(login["token"].GetString()));
        var user = login["user"];
        Assert.Equal("Teacher", user.GetProperty("role").GetString());
        Assert.Equal(System.Text.Json.JsonValueKind.String, user.GetProperty("id").ValueKind);   // the Flutter model reads id as text
        Assert.Equal("تقانات انترنت", user.GetProperty("subjectName").GetString());
    }

    [SqlServerFact]
    public async Task A_teacher_can_also_sign_in_with_the_email()
    {
        await using var api = await ApiHost.StartAsync();
        var login = await api.PostAsync("/api/auth/teacher/login", body: new { email = "teacher@example.edu", password = ApiHost.TeacherPassword });
        Assert.Equal(HttpStatusCode.OK, login.Status);
    }

    [SqlServerFact]
    public async Task Wrong_credentials_are_401_with_a_stable_code_and_the_admin_cannot_use_the_mobile_api()
    {
        await using var api = await ApiHost.StartAsync();

        var wrong = await api.PostAsync("/api/auth/teacher/login", body: new { username = "teacher", password = "nope-nope-1" });
        Assert.Equal(HttpStatusCode.Unauthorized, wrong.Status);
        Assert.Equal("INVALID_CREDENTIALS", wrong.Code);

        var unknown = await api.PostAsync("/api/auth/teacher/login", body: new { username = "ghost", password = "nope-nope-1" });
        Assert.Equal("INVALID_CREDENTIALS", unknown.Code);                      // same answer: no account enumeration

        var admin = await api.PostAsync("/api/auth/teacher/login", body: new { username = "admin", password = "Admin#1234" });
        Assert.Equal(HttpStatusCode.Unauthorized, admin.Status);
    }

    [SqlServerFact]
    public async Task Protected_endpoints_reject_missing_and_garbage_tokens()
    {
        await using var api = await ApiHost.StartAsync();

        var none = await api.GetAsync("/api/teacher/semester");
        Assert.Equal(HttpStatusCode.Unauthorized, none.Status);
        Assert.Equal("SESSION_EXPIRED", none.Code);

        var garbage = await api.GetAsync("/api/teacher/semester", "not-a-real-token");
        Assert.Equal(HttpStatusCode.Unauthorized, garbage.Status);
    }

    [SqlServerFact]
    public async Task A_student_token_cannot_call_teacher_endpoints_and_vice_versa()
    {
        await using var api = await ApiHost.StartAsync();
        var student = await api.StudentTokenAsync("20260001", "device-a");
        var teacher = await api.TeacherTokenAsync();

        var asStudent = await api.GetAsync("/api/teacher/semester", student);
        Assert.Equal(HttpStatusCode.Forbidden, asStudent.Status);
        Assert.Equal("FORBIDDEN", asStudent.Code);

        var asTeacher = await api.GetAsync("/api/student/attendance-summary", teacher);
        Assert.Equal(HttpStatusCode.Forbidden, asTeacher.Status);
    }

    [SqlServerFact]
    public async Task Student_registration_uses_the_official_roster_once_and_answers_uniformly()
    {
        await using var api = await ApiHost.StartAsync();

        var register = await api.PostAsync("/api/auth/student/register",
            body: new { universityNumber = "20260001", password = "Student#12345", deviceId = "device-a" });
        Assert.Equal(HttpStatusCode.Created, register.Status);
        var user = register["user"];
        Assert.Equal("Student", user.GetProperty("role").GetString());
        Assert.Equal("20260001", user.GetProperty("universityNumber").GetString());
        Assert.Equal("2", user.GetProperty("groupNumber").GetString());          // text, as the app expects
        Assert.Equal("2", user.GetProperty("studyYear").GetString());
        Assert.Equal("New", user.GetProperty("studentStatus").GetString());

        var again = await api.PostAsync("/api/auth/student/register",
            body: new { universityNumber = "20260001", password = "Student#12345", deviceId = "device-b" });
        var unknown = await api.PostAsync("/api/auth/student/register",
            body: new { universityNumber = "99999999", password = "Student#12345", deviceId = "device-b" });
        Assert.Equal(HttpStatusCode.Forbidden, again.Status);
        Assert.Equal("STUDENT_REGISTRATION_REJECTED", again.Code);
        Assert.Equal("STUDENT_REGISTRATION_REJECTED", unknown.Code);             // same answer for "taken" and "does not exist"
    }

    [SqlServerFact]
    public async Task Student_registration_can_be_closed_by_configuration()
    {
        await using var api = await ApiHost.StartAsync(settings: new Dictionary<string, string?> { ["Features:StudentRegistration"] = "false" });

        var register = await api.PostAsync("/api/auth/student/register",
            body: new { universityNumber = "20260001", password = "Student#12345", deviceId = "device-a" });

        Assert.Equal(HttpStatusCode.Forbidden, register.Status);
        Assert.Equal("REGISTRATION_CLOSED", register.Code);
    }

    [SqlServerFact]
    public async Task A_student_account_is_bound_to_the_first_device()
    {
        await using var api = await ApiHost.StartAsync();
        await api.StudentTokenAsync("20260001", "device-a");

        var same = await api.PostAsync("/api/auth/student/login", body: new { username = "20260001", password = "Student#12345", deviceId = "device-a" });
        Assert.Equal(HttpStatusCode.OK, same.Status);

        var other = await api.PostAsync("/api/auth/student/login", body: new { username = "20260001", password = "Student#12345", deviceId = "device-b" });
        Assert.Equal(HttpStatusCode.Conflict, other.Status);
        Assert.Equal("STUDENT_DEVICE_MISMATCH", other.Code);

        // Someone who does not know the password learns nothing about the device.
        var attacker = await api.PostAsync("/api/auth/student/login", body: new { username = "20260001", password = "wrong-pass-1", deviceId = "device-b" });
        Assert.Equal(HttpStatusCode.Unauthorized, attacker.Status);
        Assert.Equal("INVALID_CREDENTIALS", attacker.Code);
    }

    [SqlServerFact]
    public async Task Teacher_registration_consumes_the_invite_once()
    {
        await using var api = await ApiHost.StartAsync();
        var body = new { fullName = "مدرس جديد", email = "new@example.edu", username = "new_teacher", password = "Passw0rd!x", enrollmentCode = "demo-course-01" };

        var first = await api.PostAsync("/api/auth/teacher/register", body: body);
        Assert.Equal(HttpStatusCode.OK, first.Status);
        Assert.Equal("تقانات انترنت", first["user"].GetProperty("subjectName").GetString());

        var reuse = await api.PostAsync("/api/auth/teacher/register",
            body: new { fullName = "آخر", email = "other@example.edu", username = "other_teacher", password = "Passw0rd!x", enrollmentCode = "DEMO-COURSE-01" });
        Assert.Equal(HttpStatusCode.BadRequest, reuse.Status);
        Assert.Equal("INVALID_ENROLLMENT_CODE", reuse.Code);

        var taken = await api.PostAsync("/api/auth/teacher/register",
            body: new { fullName = "x", email = "x@example.edu", username = "teacher", password = "Passw0rd!x", enrollmentCode = "DB2-2026-A1" });
        Assert.Equal(HttpStatusCode.Conflict, taken.Status);
        Assert.Equal("USERNAME_TAKEN", taken.Code);
    }

    [SqlServerFact]
    public async Task Invalid_input_is_a_validation_error_in_the_standard_shape()
    {
        await using var api = await ApiHost.StartAsync();

        var result = await api.PostAsync("/api/auth/teacher/register",
            body: new { fullName = "x", email = "x@example.edu", username = "1bad", password = "short", enrollmentCode = "DEMO-COURSE-01" });

        Assert.Equal(HttpStatusCode.BadRequest, result.Status);
        Assert.Equal("VALIDATION_ERROR", result.Code);
    }

    [SqlServerFact]
    public async Task Logout_ends_the_session()
    {
        await using var api = await ApiHost.StartAsync();
        var token = await api.TeacherTokenAsync();

        Assert.Equal(HttpStatusCode.OK, (await api.GetAsync("/api/teacher/semester", token)).Status);
        Assert.Equal(HttpStatusCode.NoContent, (await api.PostAsync("/api/auth/logout", token)).Status);
        Assert.Equal(HttpStatusCode.Unauthorized, (await api.GetAsync("/api/teacher/semester", token)).Status);
    }

    [SqlServerFact]
    public async Task Changing_the_password_signs_out_the_other_devices()
    {
        await using var api = await ApiHost.StartAsync();
        var phone = await api.StudentTokenAsync("20260001", "device-a");
        var second = (await api.PostAsync("/api/auth/student/login", body: new { username = "20260001", password = "Student#12345", deviceId = "device-a" }))["token"].GetString()!;

        var wrong = await api.PutAsync("/api/profile/password", phone, new { currentPassword = "wrong-pass-1", newPassword = "Another#12345" });
        Assert.Equal(HttpStatusCode.BadRequest, wrong.Status);                    // 400, because 401 would mean "session expired"
        Assert.Equal("INCORRECT_CURRENT_PASSWORD", wrong.Code);

        var weak = await api.PutAsync("/api/profile/password", phone, new { currentPassword = "Student#12345", newPassword = "short" });
        Assert.Equal("INVALID_NEW_PASSWORD", weak.Code);

        var same = await api.PutAsync("/api/profile/password", phone, new { currentPassword = "Student#12345", newPassword = "Student#12345" });
        Assert.Equal("UNCHANGED_PASSWORD", same.Code);

        var changed = await api.PutAsync("/api/profile/password", phone, new { currentPassword = "Student#12345", newPassword = "Another#12345" });
        Assert.Equal(HttpStatusCode.NoContent, changed.Status);

        Assert.Equal(HttpStatusCode.Unauthorized, (await api.GetAsync("/api/student/attendance-summary", second)).Status);   // other device is out
        Assert.Equal(HttpStatusCode.OK, (await api.GetAsync("/api/student/attendance-summary", phone)).Status);                // this one stays
        Assert.Equal(HttpStatusCode.Unauthorized, (await api.PostAsync("/api/auth/student/login", body: new { username = "20260001", password = "Student#12345", deviceId = "device-a" })).Status);
    }
}
