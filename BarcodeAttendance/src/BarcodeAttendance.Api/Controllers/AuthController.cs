using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Api.Services;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/auth")]
[EnableRateLimiting("auth")]
public sealed class AuthController(
    AppDbContext db,
    PasswordService passwords,
    SessionService sessions,
    IOptions<FeatureOptions> features) : ControllerBase
{
    // ───────────── Teacher ─────────────

    [HttpPost("teacher/register")]
    public async Task<ActionResult<AuthResponse>> RegisterTeacher(TeacherRegisterRequest req, CancellationToken ct)
    {
        var codeHash = Hashing.HashInviteCode(req.EnrollmentCode);
        var invite = await db.InviteCodes.AsNoTracking()
            .FirstOrDefaultAsync(i => i.CodeHash == codeHash && i.UsedByUserId == null, ct);
        if (invite is null) throw new ApiException(400, "INVALID_ENROLLMENT_CODE");

        var username = req.Username.Trim();
        var email = req.Email.Trim();
        await EnsureTeacherIdentityFreeAsync(username, email, ct);

        // Account creation and invite consumption succeed or fail together.
        await using var tx = await db.Database.BeginTransactionAsync(ct);

        var user = new User
        {
            Role = UserRole.Teacher,
            FullName = req.FullName.Trim(),
            Email = email,
            Username = username,
            SubjectId = invite.SubjectId
        };
        user.PasswordHash = passwords.Hash(user, req.Password);
        db.Users.Add(user);

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            db.ChangeTracker.Clear();
            await EnsureTeacherIdentityFreeAsync(username, email, ct); // throws the precise conflict
            throw;
        }

        // Atomic "use once": only one request can flip UsedByUserId from NULL.
        var consumed = await db.InviteCodes
            .Where(i => i.Id == invite.Id && i.UsedByUserId == null)
            .ExecuteUpdateAsync(s => s
                .SetProperty(i => i.UsedByUserId, (int?)user.Id)
                .SetProperty(i => i.UsedAt, (DateTime?)DateTime.UtcNow)
                .SetProperty(i => i.PlainCode, (string?)null), ct); // a used code is no longer kept readable
        if (consumed == 0) throw new ApiException(400, "INVALID_ENROLLMENT_CODE"); // transaction rolls back on dispose

        await tx.CommitAsync(ct);

        var token = await sessions.CreateAsync(user, deviceId: null, ct);
        return new AuthResponse(token, await UserDtoFactory.LoadAsync(db, user.Id, ct));
    }

    [HttpPost("teacher/login")]
    public async Task<ActionResult<AuthResponse>> LoginTeacher(TeacherLoginRequest req, CancellationToken ct)
    {
        var identifier = (req.Email ?? req.Username ?? "").Trim();
        if (identifier.Length == 0) throw new ApiException(400, "VALIDATION_ERROR", "email or username is required");

        var user = await db.Users.FirstOrDefaultAsync(u =>
            u.Role == UserRole.Teacher && (u.Username == identifier || u.Email == identifier), ct);

        if (!passwords.Verify(user, req.Password) || !user!.IsActive)
            throw new ApiException(401, "INVALID_CREDENTIALS");

        var token = await sessions.CreateAsync(user, deviceId: null, ct);
        return new AuthResponse(token, await UserDtoFactory.LoadAsync(db, user.Id, ct));
    }

    // ───────────── Student ─────────────

    [HttpPost("student/login")]
    public async Task<ActionResult<AuthResponse>> LoginStudent(StudentLoginRequest req, CancellationToken ct)
    {
        var identifier = req.Username.Trim();
        var user = await db.Users.Include(u => u.StudentRecord).FirstOrDefaultAsync(u =>
            u.Role == UserRole.Student &&
            (u.Username == identifier ||
             (u.StudentRecord != null && u.StudentRecord.UniversityNumber == identifier)), ct);

        // Password first: the device check must not reveal anything to someone who does not know it.
        if (!passwords.Verify(user, req.Password) || !user!.IsActive)
            throw new ApiException(401, "INVALID_CREDENTIALS");

        var record = user.StudentRecord ?? throw new ApiException(401, "INVALID_CREDENTIALS");
        var now = DateTime.UtcNow;

        var binding = await db.DeviceBindings.FirstOrDefaultAsync(b => b.StudentRecordId == record.Id, ct);
        if (binding is null)
        {
            // First verified login of an older account binds this installation.
            db.DeviceBindings.Add(new DeviceBinding
            {
                StudentRecordId = record.Id,
                DeviceId = req.DeviceId,
                BoundAt = now,
                LastActiveAt = now
            });
            try
            {
                await db.SaveChangesAsync(ct);
            }
            catch (DbUpdateException)
            {
                // Lost a race with another first login; the unique index kept exactly one binding.
                throw new ApiException(409, "STUDENT_DEVICE_MISMATCH");
            }
            // Sessions issued before the binding existed must sign in again.
            await sessions.RevokeAllForUserAsync(user.Id, null, ct);
        }
        else if (!string.Equals(binding.DeviceId, req.DeviceId, StringComparison.Ordinal))
        {
            throw new ApiException(409, "STUDENT_DEVICE_MISMATCH");
        }
        else
        {
            binding.LastActiveAt = now;
        }

        var token = await sessions.CreateAsync(user, req.DeviceId, ct);
        return new AuthResponse(token, UserDtoFactory.From(user));
    }

    [HttpPost("student/register")]
    public async Task<ActionResult<AuthResponse>> RegisterStudent(StudentRegisterRequest req, CancellationToken ct)
    {
        if (!features.Value.StudentRegistration) throw new ApiException(403, "REGISTRATION_CLOSED");

        // One uniform answer for "no such number" and "already registered" (no account enumeration).
        var rejected = new ApiException(403, "STUDENT_REGISTRATION_REJECTED");

        var number = req.UniversityNumber.Trim();
        var record = await db.StudentRecords.FirstOrDefaultAsync(r => r.UniversityNumber == number, ct);
        if (record is null || record.UserId != null) throw rejected;

        await using var tx = await db.Database.BeginTransactionAsync(ct);

        var user = new User
        {
            Role = UserRole.Student,
            FullName = record.FullName,
            Username = number,
            StudentRecord = record
        };
        user.PasswordHash = passwords.Hash(user, req.Password);
        db.Users.Add(user);
        db.DeviceBindings.Add(new DeviceBinding
        {
            StudentRecord = record,
            DeviceId = req.DeviceId,
            BoundAt = DateTime.UtcNow,
            LastActiveAt = DateTime.UtcNow
        });

        try
        {
            await db.SaveChangesAsync(ct); // unique Username / StudentRecord.UserId decide concurrent attempts
        }
        catch (DbUpdateException)
        {
            throw rejected;
        }
        await tx.CommitAsync(ct);

        var token = await sessions.CreateAsync(user, req.DeviceId, ct);
        return StatusCode(StatusCodes.Status201Created, new AuthResponse(token, UserDtoFactory.From(user)));
    }

    // ───────────── Both ─────────────

    [HttpPost("logout")]
    [Authorize]
    public async Task<IActionResult> Logout(CancellationToken ct)
    {
        await sessions.RevokeAsync(User.GetSessionId(), ct);
        return NoContent();
    }

    private async Task EnsureTeacherIdentityFreeAsync(string username, string email, CancellationToken ct)
    {
        if (await db.Users.AnyAsync(u => u.Username == username, ct)) throw new ApiException(409, "USERNAME_TAKEN");
        if (await db.Users.AnyAsync(u => u.Email == email, ct)) throw new ApiException(409, "EMAIL_TAKEN");
    }
}
