extern alias ApiApp;
using ApiApp::BarcodeAttendance.Api.Services;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Identity;
using WebApplicationQR_CodeStudent.Services;

namespace BarcodeAttendance.Tests.Unit;

public class PasswordServiceTests
{
    private static PasswordService Service() => new(new PasswordHasher<User>());

    [Fact]
    public void A_password_is_stored_hashed_and_verifies_only_with_the_right_text()
    {
        var service = Service();
        var user = new User();
        user.PasswordHash = service.Hash(user, "Correct#Horse1");

        Assert.NotEqual("Correct#Horse1", user.PasswordHash);
        Assert.True(service.Verify(user, "Correct#Horse1"));
        Assert.False(service.Verify(user, "correct#horse1"));
        Assert.False(service.Verify(user, ""));
    }

    [Fact]
    public void The_same_password_gets_a_different_hash_each_time()
    {
        var service = Service();
        var user = new User();
        Assert.NotEqual(service.Hash(user, "Same#Pass123"), service.Hash(user, "Same#Pass123"));
    }

    [Fact]
    public void An_unknown_account_never_verifies() => Assert.False(Service().Verify(null, "anything"));

    [Fact]
    public void Minimum_length_matches_the_mobile_app_rule() => Assert.Equal(8, PasswordService.MinLength);
}

public class DomainMessagesTests
{
    [Theory]
    [InlineData("LECTURE_UNAVAILABLE")]
    [InlineData("NO_PLANNED_LECTURE")]
    [InlineData("SESSION_NOT_FOUND")]
    [InlineData("SESSION_ENDED")]
    [InlineData("QR_STILL_ACTIVE")]
    [InlineData("VISIT_UNAVAILABLE")]
    [InlineData("SEMESTER_NOT_CONFIGURED")]
    [InlineData("FORBIDDEN")]
    public void Every_known_code_has_its_own_arabic_text(string code) =>
        Assert.NotEqual(DomainMessages.Arabic("SOMETHING_ELSE"), DomainMessages.Arabic(code));

    [Fact]
    public void Unknown_codes_get_a_generic_text() => Assert.False(string.IsNullOrWhiteSpace(DomainMessages.Arabic("SOMETHING_ELSE")));
}
