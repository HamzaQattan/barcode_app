using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;

namespace BarcodeAttendance.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<Subject> Subjects => Set<Subject>();
    public DbSet<User> Users => Set<User>();
    public DbSet<InviteCode> InviteCodes => Set<InviteCode>();
    public DbSet<StudentRecord> StudentRecords => Set<StudentRecord>();
    public DbSet<StudentSubject> StudentSubjects => Set<StudentSubject>();
    public DbSet<DeviceBinding> DeviceBindings => Set<DeviceBinding>();
    public DbSet<AuthSession> AuthSessions => Set<AuthSession>();
    public DbSet<SemesterPlan> SemesterPlans => Set<SemesterPlan>();
    public DbSet<ScheduledLecture> ScheduledLectures => Set<ScheduledLecture>();
    public DbSet<LectureSession> LectureSessions => Set<LectureSession>();
    public DbSet<QrToken> QrTokens => Set<QrToken>();
    public DbSet<AttendanceRecord> AttendanceRecords => Set<AttendanceRecord>();
    public DbSet<AttendanceAttempt> AttendanceAttempts => Set<AttendanceAttempt>();
    public DbSet<VisitRequest> VisitRequests => Set<VisitRequest>();
    public DbSet<NotificationDevice> NotificationDevices => Set<NotificationDevice>();
    public DbSet<OfflineGrant> OfflineGrants => Set<OfflineGrant>();
    public DbSet<TeacherInboxState> TeacherInboxStates => Set<TeacherInboxState>();
    public DbSet<NotificationOutbox> NotificationOutbox => Set<NotificationOutbox>();

    protected override void ConfigureConventions(ModelConfigurationBuilder b)
    {
        // The Flutter client rejects dates without a time zone, so every DateTime read back from SQL Server
        // must be marked UTC (the serializer then writes the trailing "Z").
        b.Properties<DateTime>().HaveConversion<UtcConverter>();
        b.Properties<DateTime?>().HaveConversion<NullableUtcConverter>();

        // Enums are stored as readable text.
        b.Properties<UserRole>().HaveConversion<string>().HaveMaxLength(20);
        b.Properties<LectureKind>().HaveConversion<string>().HaveMaxLength(20);
        b.Properties<ScheduledLectureStatus>().HaveConversion<string>().HaveMaxLength(20);
        b.Properties<VisitStatus>().HaveConversion<string>().HaveMaxLength(20);
    }

    protected override void OnModelCreating(ModelBuilder m)
    {
        // Lecture session ids come from a sequence so offline grants can reserve one in advance.
        m.HasSequence<int>("SessionIds").StartsAt(1000);
        m.Entity<LectureSession>().Property(x => x.Id).UseSequence("SessionIds");

        m.Entity<OfflineGrant>(e =>
        {
            e.HasIndex(x => x.ReservedSessionId).IsUnique();
            e.HasIndex(x => new { x.TeacherId, x.ScheduledLectureId });
        });

        m.Entity<TeacherInboxState>(e =>
        {
            e.HasKey(x => x.TeacherId);
            e.Property(x => x.TeacherId).ValueGeneratedNever();
        });

        m.Entity<NotificationOutbox>(e =>
        {
            e.HasIndex(x => new { x.TeacherId, x.CycleId }).IsUnique();
            e.HasIndex(x => new { x.SentAt, x.CancelledAt, x.NextAttemptAt });
        });

        m.Entity<User>(e =>
        {
            e.HasIndex(x => x.Username).IsUnique();
            e.HasIndex(x => x.Email).IsUnique().HasFilter("[Email] IS NOT NULL");
            e.HasOne(x => x.Subject).WithMany().HasForeignKey(x => x.SubjectId);
        });

        m.Entity<InviteCode>(e =>
        {
            e.HasIndex(x => x.CodeHash).IsUnique();
            e.HasOne(x => x.UsedByUser).WithMany().HasForeignKey(x => x.UsedByUserId);
        });

        m.Entity<StudentRecord>(e =>
        {
            e.HasIndex(x => x.UniversityNumber).IsUnique();
            e.HasIndex(x => x.UserId).IsUnique().HasFilter("[UserId] IS NOT NULL");
            e.HasOne(x => x.User).WithOne(x => x.StudentRecord).HasForeignKey<StudentRecord>(x => x.UserId);
            e.HasMany(x => x.Subjects).WithOne(x => x.StudentRecord).HasForeignKey(x => x.StudentRecordId);
        });

        m.Entity<StudentSubject>(e => e.HasKey(x => new { x.StudentRecordId, x.SubjectId }));

        m.Entity<DeviceBinding>(e =>
        {
            e.HasIndex(x => x.StudentRecordId).IsUnique();   // one device per student account
            e.HasIndex(x => x.DeviceId);
        });

        m.Entity<AuthSession>(e =>
        {
            e.HasIndex(x => x.TokenHash).IsUnique();
            e.HasIndex(x => new { x.UserId, x.RevokedAt });
        });

        m.Entity<SemesterPlan>(e => e.HasIndex(x => x.SubjectId).IsUnique());

        m.Entity<ScheduledLecture>(e =>
            e.HasIndex(x => new { x.SemesterPlanId, x.GroupNumber, x.WeekNumber, x.Kind, x.LectureNumber }).IsUnique());

        m.Entity<QrToken>(e =>
        {
            e.HasIndex(x => new { x.LectureSessionId, x.Token }).IsUnique();
            e.HasIndex(x => new { x.LectureSessionId, x.ExpiresAt });
        });

        m.Entity<AttendanceRecord>(e =>
            e.HasIndex(x => new { x.LectureSessionId, x.StudentRecordId }).IsUnique());

        m.Entity<AttendanceAttempt>(e =>
            e.HasIndex(x => new { x.StudentRecordId, x.LectureSessionId, x.QrTokenId, x.DeviceId, x.ScannedAt })
             .IsUnique().HasFilter(null));

        m.Entity<VisitRequest>(e =>
        {
            e.HasIndex(x => new { x.LectureSessionId, x.StudentRecordId }).IsUnique();
            e.HasIndex(x => x.Status);
        });

        m.Entity<NotificationDevice>(e =>
        {
            e.HasIndex(x => x.AuthSessionId).IsUnique();   // one device per session
            e.HasIndex(x => x.Fid).IsUnique();             // one session per installation
        });

        // SQL Server rejects multiple cascade paths; deletes are explicit in this system anyway.
        foreach (var fk in m.Model.GetEntityTypes().SelectMany(t => t.GetForeignKeys()))
            fk.DeleteBehavior = DeleteBehavior.Restrict;
    }
}

public sealed class UtcConverter() : ValueConverter<DateTime, DateTime>(
    v => v.ToUniversalTime(),
    v => DateTime.SpecifyKind(v, DateTimeKind.Utc));

public sealed class NullableUtcConverter() : ValueConverter<DateTime?, DateTime?>(
    v => v.HasValue ? v.Value.ToUniversalTime() : v,
    v => v.HasValue ? DateTime.SpecifyKind(v.Value, DateTimeKind.Utc) : v);
