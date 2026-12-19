using System.Security.Cryptography;

namespace BarcodeAttendance.Data;

public static class InviteCodes
{
    // No 0/O/1/I: codes are read out loud and typed by hand.
    private const string Alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    /// <summary>10 random characters in two groups (about 50 bits), e.g. "K7M2Q-9XPDA".</summary>
    public static string NewCode()
    {
        Span<char> chars = stackalloc char[11];
        for (var i = 0; i < chars.Length; i++)
            chars[i] = i == 5 ? '-' : Alphabet[RandomNumberGenerator.GetInt32(Alphabet.Length)];
        return new string(chars);
    }

    public static string HintOf(string code) => code.Length <= 3 ? code : code[^3..];
}
