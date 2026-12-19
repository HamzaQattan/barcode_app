using BarcodeAttendance.Api.Contracts;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Api.Services;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Api.Controllers;

[ApiController]
[Route("api/profile")]
[Authorize]
public sealed class ProfileController(AppDbContext db, PasswordService passwords, SessionService sessions) : ControllerBase
{
    /// <summary>Teacher changes the display name. Student roster fields are read-only (department maintains them).</summary>
    [HttpPut]
    [Authorize(Roles = nameof(UserRole.Teacher))]
    public async Task<ActionResult<UserDto>> UpdateName(UpdateNameRequest req, CancellationToken ct)
    {
        var user = await db.Users.SingleAsync(u => u.Id == User.GetUserId(), ct);
        user.FullName = req.FullName.Trim();
        await db.SaveChangesAsync(ct);
        return await UserDtoFactory.LoadAsync(db, user.Id, ct);
    }

    /// <summary>Change username and/or password. Needs the current password AND the original invite code.</summary>
    [HttpPut("teacher-credentials")]
    [Authorize(Roles = nameof(UserRole.Teacher))]
    public async Task<ActionResult<UserDto>> UpdateTeacherCredentials(TeacherCredentialsRequest req, CancellationToken ct)
    {
        var user = await db.Users.SingleAsync(u => u.Id == User.GetUserId(), ct);

        if (!passwords.Verify(user, req.CurrentPassword))
            throw new ApiException(400, "INCORRECT_CURRENT_PASSWORD");

        var codeHash = Hashing.HashInviteCode(req.EnrollmentCode);
        var ownsCode = await db.InviteCodes.AnyAsync(i => i.UsedByUserId == user.Id && i.CodeHash == codeHash, ct);
        if (!ownsCode) throw new ApiException(400, "INVALID_ENROLLMENT_CODE");

        var newUsername = req.Username?.Trim();
        var changeUsername = !string.IsNullOrEmpty(newUsername) && newUsername != user.Username;
        var changePassword = !string.IsNullOrEmpty(req.NewPassword);
        if (string.IsNullOrEmpty(newUsername) && !changePassword)
            throw new ApiException(400, "VALIDATION_ERROR", "username or newPassword is required");

        if (changeUsername)
        {
            if (await db.Users.AnyAsync(u => u.Username == newUsername && u.Id != user.Id, ct))
                throw new ApiException(409, "USERNAME_TAKEN");
            user.Username = newUsername!;
        }

        if (changePassword)
        {
            EnsureValidNewPassword(user, req.NewPassword!);
            user.PasswordHash = passwords.Hash(user, req.NewPassword!);
        }

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            throw new ApiException(409, "USERNAME_TAKEN");
        }

        if (changePassword) await sessions.RevokeAllForUserAsync(user.Id, User.GetSessionId(), ct);
        return await UserDtoFactory.LoadAsync(db, user.Id, ct);
    }

    [HttpPut("password")]
    [Authorize(Roles = nameof(UserRole.Student))]
    public async Task<IActionResult> ChangeStudentPassword(ChangePasswordRequest req, CancellationToken ct)
    {
        var user = await db.Users.SingleAsync(u => u.Id == User.GetUserId(), ct);

        if (!passwords.Verify(user, req.CurrentPassword))
            throw new ApiException(400, "INCORRECT_CURRENT_PASSWORD"); // 400, not 401: 401 means "session expired"

        EnsureValidNewPassword(user, req.NewPassword);
        user.PasswordHash = passwords.Hash(user, req.NewPassword);
        await db.SaveChangesAsync(ct);

        await sessions.RevokeAllForUserAsync(user.Id, User.GetSessionId(), ct); // other devices must sign in again
        return NoContent();
    }

    private void EnsureValidNewPassword(User user, string newPassword)
    {
        if (newPassword.Length < PasswordService.MinLength || string.IsNullOrWhiteSpace(newPassword))
            throw new ApiException(400, "INVALID_NEW_PASSWORD");
        if (passwords.Verify(user, newPassword))
            throw new ApiException(400, "UNCHANGED_PASSWORD");
    }
}
