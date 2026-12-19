using System.Security.Claims;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using WebApplicationQR_CodeStudent.Services;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews();

// The QR studio's buttons call the server with fetch(); the anti-forgery token travels in this header.
builder.Services.AddAntiforgery(o => o.HeaderName = "RequestVerificationToken");

// ── Database: the same one the mobile API uses (BarcodeAttendance.Data) ──
builder.Services.AddDbContext<AppDbContext>(o =>
    o.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));
builder.Services.AddSingleton<IPasswordHasher<User>, PasswordHasher<User>>();
builder.Services.Configure<AttendanceOptions>(builder.Configuration.GetSection("Attendance"));

// ── Shared domain rules (identical to the API) and the portal's own query services ──
builder.Services.AddScoped<VisitInboxService>();
builder.Services.AddScoped<VisitService>();
builder.Services.AddScoped<LectureService>();
builder.Services.AddScoped<SemesterScheduler>();
builder.Services.AddScoped<PortalService>();
builder.Services.AddScoped<AdminService>();

// ── Sign-in: an encrypted cookie holding the user id, name and role ──
builder.Services
    .AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.LoginPath = "/Account/Login";
        o.AccessDeniedPath = "/Account/Login";
        o.Cookie.Name = "barcode.portal.auth";
        o.Cookie.HttpOnly = true;
        o.Cookie.SecurePolicy = CookieSecurePolicy.Always;
        o.Cookie.SameSite = SameSiteMode.Lax;
        o.ExpireTimeSpan = TimeSpan.FromHours(8);
        o.SlidingExpiration = true;
        o.Events.OnValidatePrincipal = async context =>
        {
            // A disabled account loses access immediately, not when the cookie expires.
            var id = context.Principal?.FindFirstValue(ClaimTypes.NameIdentifier);
            var db = context.HttpContext.RequestServices.GetRequiredService<AppDbContext>();
            if (!int.TryParse(id, out var userId) ||
                !await db.Users.AnyAsync(u => u.Id == userId && u.IsActive, context.HttpContext.RequestAborted))
            {
                context.RejectPrincipal();
                await context.HttpContext.SignOutAsync();
            }
        };
    });
builder.Services.AddAuthorization();

if (builder.Environment.IsDevelopment())
    builder.Services.AddHostedService<DevDatabaseInitializer>();

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseRouting();
app.UseAuthentication();
app.UseAuthorization();

app.MapStaticAssets();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}")
    .WithStaticAssets();

app.Run();

/// <summary>Development only: creates/updates the database and loads demo data (the API does the same; run either first).</summary>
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
