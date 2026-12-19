using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace BarcodeAttendance.Data;

/// <summary>
/// Development-only demo data, mirroring the web app's DemoPortalStore and the Flutter mock.
/// Never call this in production.
/// </summary>
public static class DbSeeder
{
    public const string AdminPassword = "Admin#1234";
    public const string TeacherPassword = "Teacher#1234";

    public static async Task SeedAsync(AppDbContext db, CancellationToken ct = default)
    {
        if (await db.Users.AnyAsync(ct)) return;

        var hasher = new PasswordHasher<User>();
        var now = DateTime.UtcNow;

        var internet = new Subject { Name = "تقانات انترنت", StudyYear = 2, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 1 };
        var db2 = new Subject { Name = "قواعد بيانات 2", StudyYear = 2, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 1 };
        var se = new Subject { Name = "هندسة البرمجيات", StudyYear = 3, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 2 };
        db.Subjects.AddRange(internet, db2, se);

        var admin = new User { Role = UserRole.Admin, FullName = "د. رئيس القسم", Email = "admin@example.edu", Username = "admin", CreatedAt = now };
        admin.PasswordHash = hasher.HashPassword(admin, AdminPassword);

        var teacher = new User { Role = UserRole.Teacher, FullName = "أ. سامر العلي", Email = "teacher@example.edu", Username = "teacher", CreatedAt = now };
        teacher.PasswordHash = hasher.HashPassword(teacher, TeacherPassword);
        teacher.Subject = internet;

        db.Users.AddRange(admin, teacher);
        await db.SaveChangesAsync(ct);

        db.InviteCodes.AddRange(
            Invite("1215225", internet, LectureKind.Practical, teacher.Id, now),
            Invite("DEMO-COURSE-01", internet, LectureKind.Theoretical),
            Invite("DB2-2026-A1", db2, LectureKind.Practical),
            Invite("DB2-2026-B2", db2, LectureKind.Theoretical),
            Invite("SE3-2026-K9", se, LectureKind.Theoretical));

        // Roster only: students create their own accounts (Features:StudentRegistration is on in Development).
        var roster = new (string Number, string Name, int Year, int Group, bool Carry, Subject[] Subjects)[]
        {
            ("20260001", "ضوء القمر", 2, 2, false, new[] { internet, db2 }),
            ("20260002", "طارق منصور", 2, 2, false, new[] { internet, db2 }),
            ("20260003", "نور الهدى خليل", 2, 1, false, new[] { internet, db2 }),
            ("20260004", "كريم يوسف", 2, 2, false, new[] { internet, db2 }),
            ("20260005", "آية حسن", 2, 3, true, new[] { internet }),
            ("20260006", "باسل سليمان", 3, 1, false, new[] { se }),
        };
        foreach (var r in roster)
        {
            var rec = new StudentRecord { UniversityNumber = r.Number, FullName = r.Name, StudyYear = r.Year, GroupNumber = r.Group, IsCarryover = r.Carry };
            rec.Subjects.AddRange(r.Subjects.Select(s => new StudentSubject { Subject = s }));
            db.StudentRecords.Add(rec);
        }

        await db.SaveChangesAsync(ct);

        // Semester: week 3 is the current week, so "today" falls inside the plan while developing.
        // The scheduler creates a plan and one slot per (week, group, kind) for every subject.
        var today = DateOnly.FromDateTime(now);
        var firstSunday = today.AddDays(-(int)today.DayOfWeek - 14);
        await new SemesterScheduler(db).ApplySettingsAsync(firstSunday, 14, ct);
    }

    private static InviteCode Invite(string code, Subject subject, LectureKind kind, int? usedBy = null, DateTime? usedAt = null) => new()
    {
        CodeHash = Hashing.HashInviteCode(code),
        CodeHint = InviteCodes.HintOf(code),
        PlainCode = usedBy is null ? code : null, // only unused codes stay readable
        Subject = subject,
        Kind = kind,
        UsedByUserId = usedBy,
        UsedAt = usedAt
    };
}
