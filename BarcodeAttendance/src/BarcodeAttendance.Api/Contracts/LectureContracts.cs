using System.ComponentModel.DataAnnotations;
using System.Globalization;
using BarcodeAttendance.Data;

namespace BarcodeAttendance.Api.Contracts;

// ───────────── Responses ─────────────

/// <summary>A running or finished lecture ("session"). endedAt is always present (null while running).</summary>
public sealed class LectureDto
{
    public int Id { get; set; }
    public string Token { get; set; } = "";
    public DateTime CreatedAt { get; set; }
    public DateTime ExpiresAt { get; set; }
    public string StudyYear { get; set; } = "";
    public List<string> Groups { get; set; } = new();
    public int WeekNumber { get; set; }
    public LectureKind Kind { get; set; }
    public int LectureNumber { get; set; }
    public DateTime? EndedAt { get; set; }

    public static LectureDto From(LectureSession s, QrToken t) => new()
    {
        Id = s.Id,
        Token = t.Token,
        CreatedAt = s.StartedAt,
        ExpiresAt = t.ExpiresAt,
        StudyYear = s.StudyYear.ToString(CultureInfo.InvariantCulture),
        Groups = [s.GroupNumber.ToString(CultureInfo.InvariantCulture)],
        WeekNumber = s.WeekNumber,
        Kind = s.Kind,
        LectureNumber = s.LectureNumber,
        EndedAt = s.EndedAt
    };
}

/// <summary>Lets the phone start this lecture without a connection. See OfflineGrantService.</summary>
public sealed class OfflineGrantDto
{
    public int SessionId { get; set; }
    public string Token { get; set; } = "";
    public DateTime ValidFrom { get; set; }
    public DateTime ValidUntil { get; set; }
}

public sealed class PlannedLectureDto
{
    public string Id { get; set; } = "";
    public string GroupNumber { get; set; } = "";
    public int WeekNumber { get; set; }
    public LectureKind Kind { get; set; }
    public int LectureNumber { get; set; }
    public ScheduledLectureStatus Status { get; set; }
    public OfflineGrantDto? OfflineGrant { get; set; }
}

public sealed class SemesterDto
{
    public string SubjectName { get; set; } = "";
    public string StudyYear { get; set; } = "";
    public DateTime FirstSunday { get; set; }
    public int CampusUtcOffsetMinutes { get; set; }
    public List<PlannedLectureDto> Lectures { get; set; } = new();
}

public sealed class EndSessionResponse
{
    public int Id { get; set; }
    public DateTime EndedAt { get; set; }
}

public sealed class AttendeeDto
{
    public string StudentId { get; set; } = "";
    public string FullName { get; set; } = "";
    public string StudyYear { get; set; } = "";
    public string GroupNumber { get; set; } = "";
    public DateTime? ScannedAt { get; set; }
}

public sealed class VisitDto
{
    public int SessionId { get; set; }
    public string LectureTitle { get; set; } = "";
    public string StudentId { get; set; } = "";
    public string FullName { get; set; } = "";
    public string StudyYear { get; set; } = "";
    /// <summary>Legacy field; same value as OriginalGroupNumber.</summary>
    public string GroupNumber { get; set; } = "";
    public string OriginalGroupNumber { get; set; } = "";
    public string? AttendedGroupNumber { get; set; }
    public int WeekNumber { get; set; }
    public DateTime LectureDate { get; set; }
    public DateTime ScannedAt { get; set; }
}

public sealed class RosterStudentDto
{
    public string Id { get; set; } = "";
    public string FullName { get; set; } = "";
    public string GroupNumber { get; set; } = "";
}

public sealed class GroupColumnDto
{
    public int WeekNumber { get; set; }
    public LectureKind Kind { get; set; }
    public int LectureNumber { get; set; }
    public bool ScheduledForGroup { get; set; }
    public List<string> PresentStudentIds { get; set; } = new();
}

public sealed class GroupTableDto
{
    public string StudyYear { get; set; } = "";
    public string GroupNumber { get; set; } = "";
    public List<RosterStudentDto> Students { get; set; } = new();
    public List<GroupColumnDto> Columns { get; set; } = new();
}

public sealed class SubjectSummaryDto
{
    public string SubjectId { get; set; } = "";
    public string SubjectName { get; set; } = "";
    public int ConfirmedCount { get; set; }
}

// ───────────── Requests ─────────────

/// <summary>Optional body of "start lecture"; only sent when syncing an offline start (not supported yet).</summary>
public class StartLectureRequest
{
    public int? OfflineSessionId { get; set; }
    public string? Token { get; set; }
    public DateTime? StartedAt { get; set; }
    public DateTime? ExpiresAt { get; set; }
}

public class EndSessionRequest
{
    [Required] public DateTime? EndedAt { get; set; }
}

public class VisitDecisionRequest
{
    [Required] public bool? Accept { get; set; }
}

public class NotificationDeviceRequest
{
    [Required, StringLength(200, MinimumLength = 1)] public string Fid { get; set; } = "";
    [Required, RegularExpression("^android$")] public string Platform { get; set; } = "android";
}

public class LocationDto
{
    [Range(-90, 90)] public double Latitude { get; set; }
    [Range(-180, 180)] public double Longitude { get; set; }
    public double? AccuracyMeters { get; set; }
    public DateTime? LocationCapturedAt { get; set; }
}

public class MarkAttendanceRequest
{
    [Required, Range(1, int.MaxValue)] public int? SessionId { get; set; }
    [Required, StringLength(2048)] public string Token { get; set; } = "";
    [Required] public DateTime? ScannedAt { get; set; }
    [Required, StringLength(200)] public string DeviceId { get; set; } = "";
    public bool ScannedOffline { get; set; }
    public bool DeliveryDelayed { get; set; }
    public LocationDto? Location { get; set; }
}
