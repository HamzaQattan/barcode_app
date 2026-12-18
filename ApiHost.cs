extern alias ApiApp;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;

namespace BarcodeAttendance.Tests.Infrastructure;

/// <summary>The real API (Program.cs as written) running in memory against a throw-away SQL Server database.</summary>
public sealed class ApiFactory(string connectionString, IDictionary<string, string?>? extraSettings = null)
    : WebApplicationFactory<ApiApp::Program>
{
    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Testing"); // not "Development": no automatic migration/seeding, no OpenAPI page

        var settings = new Dictionary<string, string?>
        {
            ["ConnectionStrings:DefaultConnection"] = connectionString,
            ["Features:StudentRegistration"] = "true",
            ["Attendance:RequireStudyDay"] = "false",
            ["Firebase:ProjectId"] = ""
        };
        if (extraSettings != null)
            foreach (var pair in extraSettings) settings[pair.Key] = pair.Value;

        builder.ConfigureAppConfiguration((_, configuration) => configuration.AddInMemoryCollection(settings));
    }
}

/// <summary>A status code plus the parsed JSON body (empty for 204).</summary>
public sealed record ApiResult(HttpStatusCode Status, JsonElement Json)
{
    public string? Code =>
        Json.ValueKind == JsonValueKind.Object && Json.TryGetProperty("code", out var code) ? code.GetString() : null;

    public JsonElement this[string name] => Json.GetProperty(name);
}

public sealed class ApiHost : IAsyncDisposable
{
    public const string TeacherPassword = "Teacher#1234";

    private readonly ApiFactory _factory;

    private ApiHost(TestDatabase database, ApiFactory factory, HttpClient client)
    {
        Database = database;
        _factory = factory;
        Client = client;
    }

    public TestDatabase Database { get; }
    public HttpClient Client { get; }

    public static async Task<ApiHost> StartAsync(bool todayIsStudyDay = true, IDictionary<string, string?>? settings = null)
    {
        var database = await TestDatabase.CreateAsync();
        if (todayIsStudyDay)
        {
            await using var db = database.NewContext();
            await Seeded.MakeTodayAStudyDayAsync(db);
        }

        var factory = new ApiFactory(database.ConnectionString, settings);
        var client = factory.CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new Uri("https://localhost") });
        return new ApiHost(database, factory, client);
    }

    public async Task<ApiResult> SendAsync(HttpMethod method, string url, string? token = null, object? body = null)
    {
        using var request = new HttpRequestMessage(method, url);
        if (token != null) request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (body != null) request.Content = JsonContent.Create(body);

        using var response = await Client.SendAsync(request);
        var text = await response.Content.ReadAsStringAsync();
        JsonElement json = default;
        if (!string.IsNullOrWhiteSpace(text))
        {
            using var document = JsonDocument.Parse(text);
            json = document.RootElement.Clone();
        }
        return new ApiResult(response.StatusCode, json);
    }

    public Task<ApiResult> GetAsync(string url, string? token = null) => SendAsync(HttpMethod.Get, url, token);
    public Task<ApiResult> PostAsync(string url, string? token = null, object? body = null) => SendAsync(HttpMethod.Post, url, token, body);
    public Task<ApiResult> PutAsync(string url, string? token = null, object? body = null) => SendAsync(HttpMethod.Put, url, token, body);

    public async Task<string> TeacherTokenAsync()
    {
        var login = await PostAsync("/api/auth/teacher/login", body: new { username = "teacher", password = TeacherPassword });
        Assert.Equal(HttpStatusCode.OK, login.Status);
        return login["token"].GetString()!;
    }

    public async Task<string> StudentTokenAsync(string universityNumber, string deviceId, string password = "Student#12345")
    {
        var register = await PostAsync("/api/auth/student/register",
            body: new { universityNumber, password, deviceId });
        Assert.Equal(HttpStatusCode.Created, register.Status);
        return register["token"].GetString()!;
    }

    /// <summary>Starts a planned lecture as the seeded teacher and returns its JSON.</summary>
    public async Task<JsonElement> StartLectureAsync(string teacherToken, string group, string kind = "practical")
    {
        var semester = await GetAsync("/api/teacher/semester", teacherToken);
        Assert.Equal(HttpStatusCode.OK, semester.Status);
        var slot = semester["lectures"].EnumerateArray()
            .First(l => l.GetProperty("groupNumber").GetString() == group &&
                        l.GetProperty("kind").GetString() == kind &&
                        l.GetProperty("status").GetString() == "planned");

        var started = await PostAsync($"/api/teacher/semester/lectures/{slot.GetProperty("id").GetString()}/start", teacherToken);
        Assert.Equal(HttpStatusCode.OK, started.Status);
        return started.Json;
    }

    public static object MarkBody(JsonElement lecture, string deviceId, DateTime? scannedAt = null, object? location = null,
        bool offline = false, bool delayed = false, string? tokenOverride = null) => new
    {
        sessionId = lecture.GetProperty("id").GetInt32(),
        token = tokenOverride ?? lecture.GetProperty("token").GetString(),
        scannedAt = scannedAt ?? DateTime.UtcNow,
        deviceId,
        scannedOffline = offline,
        deliveryDelayed = delayed,
        location
    };

    public async ValueTask DisposeAsync()
    {
        Client.Dispose();
        await _factory.DisposeAsync();
        await Database.DisposeAsync();
    }
}
