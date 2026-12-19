using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Identity;

namespace BarcodeAttendance.Api.Services;

/// <summary>
/// Password hashing via ASP.NET Core's PasswordHasher (PBKDF2 with a per-password salt).
/// To use Argon2id as API_HANDOFF.md suggests, replace the implementation here only.
/// </summary>
public sealed class PasswordService(IPasswordHasher<User> hasher)
{
    private static readonly User DummyUser = new();
    private static readonly string DummyHash = new PasswordHasher<User>().HashPassword(DummyUser, "timing-equaliser");

    public const int MinLength = 8;

    public string Hash(User user, string password) => hasher.HashPassword(user, password);

    /// <summary>
    /// Always does one hash verification, even for unknown users, so response time does not reveal
    /// whether an account exists. Upgrades an outdated hash in place (saved by the caller's next SaveChanges).
    /// </summary>
    public bool Verify(User? user, string password)
    {
        var result = hasher.VerifyHashedPassword(user ?? DummyUser, user?.PasswordHash ?? DummyHash, password);
        if (user is null || result == PasswordVerificationResult.Failed) return false;
        if (result == PasswordVerificationResult.SuccessRehashNeeded)
            user.PasswordHash = hasher.HashPassword(user, password);
        return true;
    }
}
