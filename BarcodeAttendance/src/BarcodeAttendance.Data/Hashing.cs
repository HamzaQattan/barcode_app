using System.Security.Cryptography;
using System.Text;

namespace BarcodeAttendance.Data;

/// <summary>Helpers for secrets that must never be stored in plain text (session tokens, invite codes, QR tokens).</summary>
public static class Hashing
{
    public static string Sha256Hex(string value) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(value)));

    /// <summary>Invite codes are compared case-insensitively and without surrounding spaces.</summary>
    public static string NormalizeInviteCode(string code) => code.Trim().ToUpperInvariant();

    public static string HashInviteCode(string code) => Sha256Hex(NormalizeInviteCode(code));

    /// <summary>Random URL-safe token (only characters 33..126, which the Flutter client requires).</summary>
    public static string NewToken(int byteCount = 32) =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(byteCount))
            .Replace('+', '-').Replace('/', '_').TrimEnd('=');
}
