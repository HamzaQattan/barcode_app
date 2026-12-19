using System.Security.Claims;
using System.Text.Encodings.Web;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authentication;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace BarcodeAttendance.Api.Infrastructure;

/// <summary>
/// Authenticates "Authorization: Bearer &lt;sessionToken&gt;" by looking up the token's SHA-256 hash in AuthSessions.
/// The identity, role and session id all come from the database, never from the request body.
/// </summary>
public sealed class SessionAuthenticationHandler(
    IOptionsMonitor<AuthenticationSchemeOptions> options,
    ILoggerFactory logger,
    UrlEncoder encoder,
    AppDbContext db) : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
{
    public const string SchemeName = "Session";
    public const string SessionIdClaim = "sid";

    protected override async Task<AuthenticateResult> HandleAuthenticateAsync()
    {
        var header = Request.Headers.Authorization.ToString();
        if (!header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
            return AuthenticateResult.NoResult();

        var raw = header["Bearer ".Length..].Trim();
        if (raw.Length is 0 or > 512) return AuthenticateResult.Fail("Invalid token");

        var hash = Hashing.Sha256Hex(raw);
        var now = DateTime.UtcNow;

        var session = await db.AuthSessions.AsNoTracking()
            .Where(s => s.TokenHash == hash && s.RevokedAt == null && s.ExpiresAt > now)
            .Select(s => new { s.Id, s.UserId, s.User.Role, s.User.IsActive })
            .FirstOrDefaultAsync(Context.RequestAborted);

        if (session is null || !session.IsActive) return AuthenticateResult.Fail("Session expired");

        var identity = new ClaimsIdentity(
        [
            new Claim(ClaimTypes.NameIdentifier, session.UserId.ToString()),
            new Claim(ClaimTypes.Role, session.Role.ToString()),
            new Claim(SessionIdClaim, session.Id.ToString())
        ], SchemeName);

        return AuthenticateResult.Success(new AuthenticationTicket(new ClaimsPrincipal(identity), SchemeName));
    }

    protected override Task HandleChallengeAsync(AuthenticationProperties properties)
    {
        Response.StatusCode = StatusCodes.Status401Unauthorized;
        return Response.WriteAsJsonAsync(new ApiError("SESSION_EXPIRED", "Sign in again."));
    }

    protected override Task HandleForbiddenAsync(AuthenticationProperties properties)
    {
        Response.StatusCode = StatusCodes.Status403Forbidden;
        return Response.WriteAsJsonAsync(new ApiError("FORBIDDEN", "This account cannot perform this action."));
    }
}

public static class ClaimsExtensions
{
    public static int GetUserId(this ClaimsPrincipal user) =>
        int.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public static int GetSessionId(this ClaimsPrincipal user) =>
        int.Parse(user.FindFirstValue(SessionAuthenticationHandler.SessionIdClaim)!);
}
