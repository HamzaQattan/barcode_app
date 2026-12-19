using System.ComponentModel.DataAnnotations;
using System.Globalization;
using BarcodeAttendance.Data;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Api.Contracts;

// ---- Requests (rules mirror the Flutter validators) ----

public class TeacherRegisterRequest
{
    [Required, StringLength(200)] public string FullName { get; set; } = "";
    [Required, EmailAddress, StringLength(254)] public string Email { get; set; } = "";
    [Required, RegularExpression("^[a-zA-Z][a-zA-Z0-9_]{3,19}$")] public string Username { get; set; } = "";
    [Required, StringLength(128, MinimumLength = 8)] public string Password { get; set; } = "";
    [Required, StringLength(64)] public string EnrollmentCode { get; set; } = "";
}

public class TeacherLoginRequest
{
    public string? Email { get; set; }
    public string? Username { get; set; }
    [Required, StringLength(128)] public string Password { get; set; } = "";
}

public class StudentLoginRequest
{
    [Required, StringLength(50)] public string Username { get; set; } = "";
    [Required, StringLength(128)] public string Password { get; set; } = "";
    [Required, StringLength(200)] public string DeviceId { get; set; } = "";
}

public class StudentRegisterRequest
{
    [Required, RegularExpression("^[0-9]{1,20}$")] public string UniversityNumber { get; set; } = "";
    [Required, StringLength(128, MinimumLength = 8)] public string Password { get; set; } = "";
    [Required, StringLength(200)] public string DeviceId { get; set; } = "";
}

public class UpdateNameRequest
{
    [Required, StringLength(200)] public string FullName { get; set; } = "";
}

public class TeacherCredentialsRequest
{
    [Required, StringLength(128)] public string CurrentPassword { get; set; } = "";
    [Required, StringLength(64)] public string EnrollmentCode { get; set; } = "";
    [RegularExpression("^[a-zA-Z][a-zA-Z0-9_]{3,19}$")] public string? Username { get; set; }
    [StringLength(128)] public string? NewPassword { get; set; }
}

public class ChangePasswordRequest
{
    [Required, StringLength(128)] public string CurrentPassword { get; set; } = "";
    [Required, StringLength(128)] public string NewPassword { get; set; } = "";
}

// ---- Responses ----

public sealed class UserDto
{
    public string Id { get; set; } = "";
    public string Role { get; set; } = "";
    public string? FullName { get; set; }
    public string? Email { get; set; }
    public string? Username { get; set; }
    public string? UniversityNumber { get; set; }
    public string? SubjectName { get; set; }
    public string? StudyYear { get; set; }
    public string? GroupNumber { get; set; }
    public string? StudentStatus { get; set; }
}

public sealed record AuthResponse(string Token, UserDto User);

public static class UserDtoFactory
{
    public static async Task<UserDto> LoadAsync(AppDbContext db, int userId, CancellationToken ct)
    {
        var user = await db.Users.AsNoTracking()
            .Include(u => u.Subject)
            .Include(u => u.StudentRecord)
            .SingleAsync(u => u.Id == userId, ct);
        return From(user);
    }

    /// <summary>Expects Subject (teachers) and StudentRecord (students) to be loaded.</summary>
    public static UserDto From(User user)
    {
        var record = user.StudentRecord;
        return new UserDto
        {
            Id = user.Id.ToString(CultureInfo.InvariantCulture),   // the Flutter model reads id as a string
            Role = user.Role.ToString(),                            // "Teacher" / "Student"
            FullName = record?.FullName ?? user.FullName,           // students: official name from the roster
            Email = user.Email,
            Username = user.Username,
            UniversityNumber = record?.UniversityNumber,
            SubjectName = user.Subject?.Name,
            StudyYear = record?.StudyYear.ToString(CultureInfo.InvariantCulture),
            GroupNumber = record?.GroupNumber.ToString(CultureInfo.InvariantCulture),
            StudentStatus = record is null ? null : (record.IsCarryover ? "Carryover" : "New")
        };
    }
}
