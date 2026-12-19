using System.Text.RegularExpressions;
using BarcodeAttendance.Data;

namespace BarcodeAttendance.Tests.Unit;

public class HashingTests
{
    [Fact]
    public void Sha256_matches_the_published_test_vector() =>
        Assert.Equal("BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD", Hashing.Sha256Hex("abc"));

    [Fact]
    public void Invite_codes_are_compared_without_case_or_surrounding_spaces()
    {
        Assert.Equal("ABC-123", Hashing.NormalizeInviteCode("  abc-123 "));
        Assert.Equal(Hashing.HashInviteCode("ABC-123"), Hashing.HashInviteCode(" abc-123"));
        Assert.NotEqual(Hashing.HashInviteCode("ABC-123"), Hashing.HashInviteCode("ABC-124"));
    }

    [Fact]
    public void Tokens_are_url_safe_unique_and_of_the_expected_length()
    {
        var tokens = Enumerable.Range(0, 200).Select(_ => Hashing.NewToken()).ToList();
        Assert.Equal(200, tokens.Distinct().Count());
        Assert.All(tokens, t =>
        {
            Assert.Equal(43, t.Length);                               // 32 bytes, base64url, no padding
            Assert.Matches("^[A-Za-z0-9_-]+$", t);                    // only characters the Flutter client accepts
        });
        Assert.Equal(24, Hashing.NewToken(18).Length);                // QR tokens
    }
}

public class InviteCodesTests
{
    [Fact]
    public void New_codes_have_the_documented_shape_and_avoid_confusing_characters()
    {
        for (var i = 0; i < 300; i++)
            Assert.Matches("^[A-HJ-NP-Z2-9]{5}-[A-HJ-NP-Z2-9]{5}$", InviteCodes.NewCode());
    }

    [Fact]
    public void New_codes_do_not_repeat()
    {
        var codes = Enumerable.Range(0, 1000).Select(_ => InviteCodes.NewCode()).ToList();
        Assert.Equal(codes.Count, codes.Distinct().Count());
    }

    [Theory]
    [InlineData("K7M2Q-9XPDA", "PDA")]
    [InlineData("1215225", "225")]
    [InlineData("AB", "AB")]
    public void Hint_is_the_last_three_characters(string code, string hint) => Assert.Equal(hint, InviteCodes.HintOf(code));
}
