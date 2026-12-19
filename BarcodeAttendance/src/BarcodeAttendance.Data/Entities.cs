using System.ComponentModel.DataAnnotations;

namespace BarcodeAttendance.Data;

public enum UserRole { Admin, Teacher, Student }
public enum LectureKind { Practical, Theoretical }
public enum ScheduledLectureStatus { Planned, Started, Skipped }
public enum VisitStatus { Pending, Accepted, Rejected }

/// <summary>A course taught in a given study year (web: AdminSubjectItem).</summary>
public class Subject
{
    public int Id { get; set; }
    [MaxLength(200)] public string Name { get; set; } = "";
    public int StudyYear { get; set; }
    public int TeacherSeatQuota { get; set; } = 2;
    public int PracticalPerWeek { get; set; } = 1;
    public int TheoreticalPerWeek { get; set; } = 1;
}

/// <summary>
/// A login account. Admin and Teacher accounts are created through the web portal / invite codes.
/// Student accounts are created from an official roster entry (<see cref="StudentRecord"/>).
/// For students, <see cref="Username"/> is the university number.
/// </summary>
public class User
{
    public int Id { get; set; }
    public UserRole Role { get; set; }
    [MaxLength(200)] public string FullName { get; set; } = "";
    [MaxLength(254)] public string? Email { get; set; }
    [MaxLength(50)] public string Username { get; set; } = "";
    [MaxLength(512)] public string PasswordHash { get; set; } = "";
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>Teachers only: the subject their invite code linked them to.</summary>
    public int? SubjectId { get; set; }
    public Subject? Subject { get; set; }

    /// <summary>Students only.</summary>
    public StudentRecord? StudentRecord { get; set; }
}

/// <summary>Single-use invitation that lets one teacher create an account for one subject seat.</summary>
public class InviteCode
{
    public int Id { get; set; }
    /// <summary>SHA-256 of the normalized code. This is what registration checks.</summary>
    [MaxLength(64)] public string CodeHash { get; set; } = "";
    /// <summary>
    /// The code itself, kept ONLY while the invite is unused so the department head can copy it and hand it over.
    /// It is cleared the moment the invite is used. A single-use code that is still unused is the only secret stored.
    /// </summary>
    [MaxLength(32)] public string? PlainCode { get; set; }
    /// <summary>Last characters of the code, shown for used invites ("••••225").</summary>
    [MaxLength(8)] public string CodeHint { get; set; } = "";
    public int SubjectId { get; set; }
    public Subject? Subject { get; set; }
    public LectureKind Kind { get; set; } = LectureKind.Practical;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public int? UsedByUserId { get; set; }
    public User? UsedByUser { get; set; }
    public DateTime? UsedAt { get; set; }
}

/// <summary>Official student roster entry (القيد الرسمي), maintained by the department through the web portal.</summary>
public class StudentRecord
{
    public int Id { get; set; }
    [MaxLength(32)] public string UniversityNumber { get; set; } = "";
    [MaxLength(200)] public string FullName { get; set; } = "";
    public int StudyYear { get; set; }
    public int GroupNumber { get; set; }
    public bool IsCarryover { get; set; }

    /// <summary>Set once the student has created an account.</summary>
    public int? UserId { get; set; }
    public User? User { get; set; }

    public List<StudentSubject> Subjects { get; set; } = new();
}

public class StudentSubject
{
    public int StudentRecordId { get; set; }
    public StudentRecord? StudentRecord { get; set; }
    public int SubjectId { get; set; }
    public Subject? Subject { get; set; }
}

/// <summary>Ties a student account to exactly one app installation. Admin "unbind" deletes the row.</summary>
public class DeviceBinding
{
    public int Id { get; set; }
    public int StudentRecordId { get; set; }
    public StudentRecord? StudentRecord { get; set; }
    [MaxLength(200)] public string DeviceId { get; set; } = "";
    [MaxLength(100)] public string? Label { get; set; }
    public DateTime BoundAt { get; set; } = DateTime.UtcNow;
    public DateTime? LastActiveAt { get; set; }
}

/// <summary>Server-side session behind a Bearer token. Only the token's hash is stored.</summary>
public class AuthSession
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public User User { get; set; } = null!;
    [MaxLength(64)] public string TokenHash { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime ExpiresAt { get; set; }
    public DateTime? RevokedAt { get; set; }
    [MaxLength(200)] public string? DeviceId { get; set; }
}

/// <summary>Semester settings per subject (web: SemesterPlanSettings).</summary>
public class SemesterPlan
{
    public int Id { get; set; }
    public int SubjectId { get; set; }
    public Subject? Subject { get; set; }
    /// <summary>Sunday of week 1 in the university calendar.</summary>
    public DateOnly FirstSunday { get; set; }
    public int WeeksCount { get; set; } = 14;
    /// <summary>University time zone offset from UTC in minutes (confirm the value for your campus).</summary>
    public int CampusUtcOffsetMinutes { get; set; } = 180;
}

/// <summary>
/// A planned lecture slot. The Flutter client plans every lecture (practical or theoretical) per group,
/// so GroupNumber is always set and LectureNumber counts per (week, group, kind).
/// </summary>
public class ScheduledLecture
{
    public int Id { get; set; }
    public int SemesterPlanId { get; set; }
    public SemesterPlan? SemesterPlan { get; set; }
    public int? TeacherId { get; set; }
    public User? Teacher { get; set; }
    public int GroupNumber { get; set; }
    public int WeekNumber { get; set; }
    public LectureKind Kind { get; set; }
    public int LectureNumber { get; set; } = 1;
    public ScheduledLectureStatus Status { get; set; } = ScheduledLectureStatus.Planned;
}

/// <summary>A lecture that was actually started (the "session" in the API).</summary>
public class LectureSession
{
    public int Id { get; set; }
    public int? ScheduledLectureId { get; set; }
    public ScheduledLecture? ScheduledLecture { get; set; }
    public int TeacherId { get; set; }
    public User? Teacher { get; set; }
    public int SubjectId { get; set; }
    public Subject? Subject { get; set; }
    public int StudyYear { get; set; }
    public int GroupNumber { get; set; }
    public LectureKind Kind { get; set; }
    public int WeekNumber { get; set; }
    public int LectureNumber { get; set; } = 1;
    public DateTime StartedAt { get; set; } = DateTime.UtcNow;
    public DateTime? EndedAt { get; set; }
}

/// <summary>
/// One issued QR token for a session. Renewing creates a new row; old rows are kept to judge late scans.
/// The token is a short-lived (15 min) random value that is displayed on the teacher's screen anyway,
/// so it is stored as-is: the teacher's app must be able to fetch it again after a restart.
/// </summary>
public class QrToken
{
    public int Id { get; set; }
    public int LectureSessionId { get; set; }
    public LectureSession? LectureSession { get; set; }
    [MaxLength(64)] public string Token { get; set; } = "";
    public DateTime IssuedAt { get; set; }
    public DateTime ExpiresAt { get; set; }
}

/// <summary>Confirmed attendance. Unique per (session, student).</summary>
public class AttendanceRecord
{
    public int Id { get; set; }
    public int LectureSessionId { get; set; }
    public LectureSession? LectureSession { get; set; }
    public int StudentRecordId { get; set; }
    public StudentRecord? StudentRecord { get; set; }
    public int? QrTokenId { get; set; }
    /// <summary>Original scan time reported by the phone.</summary>
    public DateTime ScannedAt { get; set; }
    /// <summary>Time the server received the request.</summary>
    public DateTime ReceivedAt { get; set; } = DateTime.UtcNow;
    public bool ScannedOffline { get; set; }
    [MaxLength(200)] public string? DeviceId { get; set; }
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public double? AccuracyMeters { get; set; }
    public DateTime? LocationCapturedAt { get; set; }
    /// <summary>Group of the lecture the student actually attended (differs from the student's own group for visits).</summary>
    public int? AttendedGroupNumber { get; set; }
}

/// <summary>Idempotency log: the same scan resent must get the same stored answer.</summary>
public class AttendanceAttempt
{
    public int Id { get; set; }
    public int StudentRecordId { get; set; }
    public int LectureSessionId { get; set; }
    public int? QrTokenId { get; set; }
    [MaxLength(200)] public string DeviceId { get; set; } = "";
    public DateTime ScannedAt { get; set; }
    public DateTime ReceivedAt { get; set; } = DateTime.UtcNow;
    [MaxLength(60)] public string ResultCode { get; set; } = "";
    public int HttpStatus { get; set; }
}

/// <summary>A student from another group scanned a lecture; the teacher accepts or rejects it.</summary>
public class VisitRequest
{
    public int Id { get; set; }
    public int LectureSessionId { get; set; }
    public LectureSession? LectureSession { get; set; }
    public int StudentRecordId { get; set; }
    public StudentRecord? StudentRecord { get; set; }
    public int OriginalGroupNumber { get; set; }
    public int? AttendedGroupNumber { get; set; }
    public int WeekNumber { get; set; }
    public DateTime ScannedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    // Scan details kept so that accepting the request can create the attendance record.
    public int? QrTokenId { get; set; }
    [MaxLength(200)] public string? DeviceId { get; set; }
    public bool ScannedOffline { get; set; }
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public double? AccuracyMeters { get; set; }
    public DateTime? LocationCapturedAt { get; set; }

    public VisitStatus Status { get; set; } = VisitStatus.Pending;
    public DateTime? DecidedAt { get; set; }
}

/// <summary>Firebase installation id (FID) of a teacher's phone, tied to the teacher's current session.</summary>
public class NotificationDevice
{
    public int Id { get; set; }
    public int AuthSessionId { get; set; }
    public AuthSession? AuthSession { get; set; }
    public int TeacherId { get; set; }
    public User? Teacher { get; set; }
    [MaxLength(200)] public string Fid { get; set; } = "";
    [MaxLength(20)] public string Platform { get; set; } = "android";
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>
/// Step 6: a time-limited, random reservation that lets one teacher start one planned lecture WITHOUT a connection.
/// The reserved session id is drawn from the same database sequence as real sessions, so it never collides.
/// The phone shows a QR code with (ReservedSessionId, Token); when it reconnects it sends the start proof and the
/// server creates the lecture under exactly that id.
/// </summary>
public class OfflineGrant
{
    public int Id { get; set; }
    public int ScheduledLectureId { get; set; }
    public ScheduledLecture? ScheduledLecture { get; set; }
    public int TeacherId { get; set; }
    public User? Teacher { get; set; }
    public int ReservedSessionId { get; set; }
    [MaxLength(64)] public string Token { get; set; } = "";
    public DateTime IssuedAt { get; set; }
    public DateTime ValidFrom { get; set; }
    public DateTime ValidUntil { get; set; }
    /// <summary>Set once the lecture was created from this grant (it can only be used once).</summary>
    public DateTime? ActivatedAt { get; set; }
}

/// <summary>
/// Step 7: one row per teacher. Locked while visit requests are added or decided, which makes
/// "notify only when the inbox was empty" safe when several students scan at the same moment.
/// CycleId is set while the inbox has at least one pending request and cleared when the last one is decided.
/// </summary>
public class TeacherInboxState
{
    public int TeacherId { get; set; }
    public Guid? CycleId { get; set; }
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Step 7: a push notification waiting to be sent. Unique per (teacher, cycle).</summary>
public class NotificationOutbox
{
    public int Id { get; set; }
    public int TeacherId { get; set; }
    public Guid CycleId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime NextAttemptAt { get; set; } = DateTime.UtcNow;
    public int Attempts { get; set; }
    public DateTime? SentAt { get; set; }
    /// <summary>Not sent on purpose: the cycle closed, nothing was registered, it became stale, or Firebase refused it.</summary>
    public DateTime? CancelledAt { get; set; }
    [MaxLength(500)] public string? LastError { get; set; }
}
