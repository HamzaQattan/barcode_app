using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;
using BarcodeAttendance.Api.Infrastructure;
using BarcodeAttendance.Api.Services;
using BarcodeAttendance.Api.Services.Notifications;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// ── Database (shared with the MVC web app through BarcodeAttendance.Data) ──
// The connection string is read when a context is created (not while the app is being configured),
// so integration tests can point each test at its own database.
builder.Services.AddDbContext<AppDbContext>((sp, o) =>
    o.UseSqlServer(sp.GetRequiredService<IConfiguration>().GetConnectionString("DefaultConnection")));

// ── Services ──
builder.Services.AddSingleton<IPasswordHasher<User>, PasswordHasher<User>>();
builder.Services.AddScoped<PasswordService>();
builder.Services.AddScoped<SessionService>();
builder.Services.AddScoped<OfflineGrantService>();
builder.Services.AddScoped<VisitInboxService>();   // shared domain services live in BarcodeAttendance.Data
builder.Services.AddScoped<VisitService>();
builder.Services.AddScoped<LectureService>();
builder.Services.Configure<AuthOptions>(builder.Configuration.GetSection("Auth"));
builder.Services.Configure<FeatureOptions>(builder.Configuration.GetSection("Features"));
builder.Services.Configure<AttendanceOptions>(builder.Configuration.GetSection("Attendance"));
builder.Services.Configure<FirebaseOptions>(builder.Configuration.GetSection("Firebase"));

// ── Push notifications (Firebase Cloud Messaging). Without Firebase:ProjectId nothing is sent. ──
builder.Services.AddHttpClient();
builder.Services.AddSingleton<IPushSender>(sp =>
{
    var firebase = sp.GetRequiredService<Microsoft.Extensions.Options.IOptions<FirebaseOptions>>().Value;
    return string.IsNullOrWhiteSpace(firebase.ProjectId)
        ? new NullPushSender()
        : new FcmPushSender(firebase, sp.GetRequiredService<IHttpClientFactory>(), sp.GetRequiredService<ILogger<FcmPushSender>>());
});

// ── Authentication: opaque Bearer session tokens stored (hashed) in the database ──
builder.Services
    .AddAuthentication(SessionAuthenticationHandler.SchemeName)
    .AddScheme<Microsoft.AspNetCore.Authentication.AuthenticationSchemeOptions, SessionAuthenticationHandler>(
        SessionAuthenticationHandler.SchemeName, null);
builder.Services.AddAuthorization();

// ── Throttle login/register attempts. Many students may share one campus IP, so the limit is generous. ──
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy("auth", http => RateLimitPartition.GetFixedWindowLimiter(
        http.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 30, Window = TimeSpan.FromMinutes(1) }));
});

// ── JSON: camelCase, enums as camelCase strings ("practical"), errors as { code, message } ──
builder.Services.AddControllers()
    .AddJsonOptions(o => o.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase)))
    .ConfigureApiBehaviorOptions(o =>
        o.InvalidModelStateResponseFactory = ctx =>
        {
            var first = ctx.ModelState.Values.SelectMany(v => v.Errors).FirstOrDefault()?.ErrorMessage;
            return new BadRequestObjectResult(new ApiError("VALIDATION_ERROR", first));
        });

builder.Services.AddOpenApi();

if (builder.Environment.IsDevelopment())
    builder.Services.AddHostedService<DevDatabaseInitializer>();

// Registered after the initializer so the database exists before the first poll.
builder.Services.AddHostedService<PushNotificationWorker>();

var app = builder.Build();

app.UseMiddleware<ErrorHandlingMiddleware>();
app.UseHttpsRedirection();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

if (app.Environment.IsDevelopment())
    app.MapOpenApi(); // JSON description at /openapi/v1.json

app.MapControllers();
app.Run();

/// <summary>
/// Development only: applies migrations and loads demo data when the app starts.
/// It is a hosted service (not code in Program.cs) so `dotnet ef` can load the app without touching the database.
/// </summary>
sealed class DevDatabaseInitializer(IServiceProvider services) : IHostedService
{
    public async Task StartAsync(CancellationToken ct)
    {
        using var scope = services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.Database.MigrateAsync(ct);
        await DbSeeder.SeedAsync(db, ct);
    }

    public Task StopAsync(CancellationToken ct) => Task.CompletedTask;
}

public partial class Program;
