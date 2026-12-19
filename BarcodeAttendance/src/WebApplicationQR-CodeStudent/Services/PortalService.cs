using System.Globalization;
using System.Text.RegularExpressions;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using WebApplicationQR_CodeStudent.Models;
using DataKind = BarcodeAttendance.Data.LectureKind;
using WebKind = WebApplicationQR_CodeStudent.Models.LectureKind;

namespace WebApplicationQR_CodeStudent.Services;

/// <summary>
/// Everything the web portal needs from the database, shaped as the view models the Razor views already use.
/// Replaces the in-memory DemoPortalStore. Business rules for lectures and visits live in the shared
/// LectureService / VisitService / SemesterScheduler (the same code the mobile API runs).
/// </summary>
public sealed class PortalService(
    AppDbContext db,
    IPasswordHasher<User> hasher,
    LectureService lectures,
    VisitService visits,
    SemesterScheduler scheduler)
{
    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
    private static readonly string[] DayNames = ["الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس"];
    private static readonly string[] YearNames = ["الأولى", "الثانية", "الثالثة", "الرابعة", "الخامسة"];
    private const int DefaultCampusOffsetMinutes = 180;

    // The dummy hash keeps login time the same whether or not the account exists.
    private static readonly User DummyUser = new();
    private static readonly string DummyHash = new PasswordHasher<User>().HashPassword(DummyUser, "timing-equaliser");

    // ───────────── mapping helpers ─────────────

    private static WebKind K(DataKind k) => k == DataKind.Practical ? WebKind.Practical : WebKind.Theoretical;
    private static DataKind DK(WebKind k) => k == WebKind.Practical ? DataKind.Practical : DataKind.Theoretical;
    private static string KindAr(DataKind k) => k == DataKind.Practical ? "عملي" : "نظري";
    private static string S(int n) => n.ToString(Inv);
    private static string YearLabel(int year) => year is >= 1 and <= 5 ? $"السنة {YearNames[year - 1]}" : $"السنة {year}";
    private static string DateText(DateTime utc, int offsetMinutes) => utc.AddMinutes(offsetMinutes).ToString("yyyy/MM/dd", Inv);
    private static string TimeText(DateTime utc, int offsetMinutes) => utc.AddMinutes(offsetMinutes).ToString("HH:mm", Inv);

    /// <summary>The schedule has no weekday column yet, so the portal shows a derived one: theory on Sunday, practical on Monday–Wednesday by group.</summary>
    private static int DayIndex(ScheduledLecture l) => l.Kind == DataKind.Theoretical ? 0 : Math.Min(Math.Max(l.GroupNumber, 1), 4);

    private static PlannedLectureItem ToItem(ScheduledLecture l, SemesterPlan? plan)
    {
        var day = DayIndex(l);
        return new PlannedLectureItem
        {
            Id = S(l.Id),
            WeekNumber = l.WeekNumber,
            Group = S(l.GroupNumber),
            Kind = K(l.Kind),
            DayLabel = DayNames[day],
            DateNumeric = plan is null ? "" : plan.FirstSunday.AddDays((l.WeekNumber - 1) * 7 + day).ToString("yyyy/MM/dd", Inv),
            Status = l.Status switch
            {
                ScheduledLectureStatus.Planned => PlannedLectureStatus.Scheduled,
                ScheduledLectureStatus.Started => PlannedLectureStatus.Done,
                _ => PlannedLectureStatus.Skipped
            }
        };
    }

    private bool VerifyPassword(User? user, string password)
    {
        var result = hasher.VerifyHashedPassword(user ?? DummyUser, user?.PasswordHash ?? DummyHash, password);
        if (user is null || result == PasswordVerificationResult.Failed) return false;
        if (result == PasswordVerificationResult.SuccessRehashNeeded)
            user.PasswordHash = hasher.HashPassword(user, password); // saved with the caller's next SaveChanges
        return true;
    }

    // ───────────── accounts ─────────────

    /// <summary>Teacher or department head, by username or email. Null when the credentials are wrong.</summary>
    public async Task<User?> AuthenticateAsync(string identifier, string password, CancellationToken ct)
    {
        var user = await db.Users.FirstOrDefaultAsync(u =>
            (u.Role == UserRole.Admin || u.Role == UserRole.Teacher) &&
            (u.Username == identifier || u.Email == identifier), ct);

        if (!VerifyPassword(user, password) || !user!.IsActive) return null;
        await db.SaveChangesAsync(ct); // stores an upgraded hash, if any
        return user;
    }

    /// <summary>Creates a teacher account from an invite code. Returns an Arabic error text on failure.</summary>
    public async Task<(User? User, string? Error, string? SubjectName)> RegisterTeacherAsync(
        string fullName, string email, string username, string password, string enrollmentCode, CancellationToken ct)
    {
        if (!Regex.IsMatch(username, "^[a-zA-Z][a-zA-Z0-9_]{3,19}$"))
            return (null, "اسم المستخدم من 4 إلى 20 محرفاً: أحرف إنكليزية وأرقام و _ ويبدأ بحرف.", null);
        if (password.Length < 8) return (null, "يجب أن تتكوّن كلمة المرور من 8 محارف على الأقل.", null);

        var codeHash = Hashing.HashInviteCode(enrollmentCode);
        var invite = await db.InviteCodes.AsNoTracking().Include(i => i.Subject)
            .FirstOrDefaultAsync(i => i.CodeHash == codeHash && i.UsedByUserId == null, ct);
        if (invite is null) return (null, "رمز الدعوة غير صالح أو تم استخدامه مسبقاً.", null);

        if (await db.Users.AnyAsync(u => u.Username == username, ct)) return (null, "اسم المستخدم مستخدم مسبقاً.", null);
        if (await db.Users.AnyAsync(u => u.Email == email, ct)) return (null, "البريد الإلكتروني مستخدم مسبقاً.", null);

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var user = new User { Role = UserRole.Teacher, FullName = fullName, Email = email, Username = username, SubjectId = invite.SubjectId };
        user.PasswordHash = hasher.HashPassword(user, password);
        db.Users.Add(user);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            return (null, "اسم المستخدم أو البريد الإلكتروني مستخدم مسبقاً.", null);
        }

        // Atomic "use once": only one request can flip UsedByUserId from NULL.
        var consumed = await db.InviteCodes
            .Where(i => i.Id == invite.Id && i.UsedByUserId == null)
            .ExecuteUpdateAsync(s => s
                .SetProperty(i => i.UsedByUserId, (int?)user.Id)
                .SetProperty(i => i.UsedAt, (DateTime?)DateTime.UtcNow)
                .SetProperty(i => i.PlainCode, (string?)null), ct);
        if (consumed == 0) return (null, "رمز الدعوة غير صالح أو تم استخدامه مسبقاً.", null);

        await tx.CommitAsync(ct);
        return (user, null, invite.Subject!.Name);
    }

    public async Task<ProfileViewModel> GetProfileAsync(int userId, CancellationToken ct)
    {
        var user = await db.Users.AsNoTracking().Include(u => u.Subject).SingleAsync(u => u.Id == userId, ct);
        if (user.Role == UserRole.Admin)
            return new ProfileViewModel
            {
                Role = "Admin", FullName = user.FullName, Username = user.Username, Email = user.Email ?? "", SubjectName = "إدارة القسم"
            };

        var hint = await db.InviteCodes.AsNoTracking().Where(i => i.UsedByUserId == userId).Select(i => i.CodeHint).FirstOrDefaultAsync(ct);
        return new ProfileViewModel
        {
            Role = "Teacher",
            FullName = user.FullName,
            Username = user.Username,
            Email = user.Email ?? "",
            SubjectName = user.Subject?.Name ?? "",
            EnrollmentCodeHint = string.IsNullOrEmpty(hint) ? "" : "••••" + hint
        };
    }

    public async Task<User> UpdateNameAsync(int userId, string fullName, CancellationToken ct)
    {
        var user = await db.Users.SingleAsync(u => u.Id == userId, ct);
        user.FullName = fullName;
        await db.SaveChangesAsync(ct);
        return user;
    }

    /// <summary>Changes email and/or password. Returns an Arabic error text, or null on success.</summary>
    public async Task<string?> UpdateCredentialsAsync(
        int userId, string currentPassword, string? enrollmentCode, string newEmail, string? newPassword, CancellationToken ct)
    {
        var user = await db.Users.SingleAsync(u => u.Id == userId, ct);
        if (!VerifyPassword(user, currentPassword)) return "كلمة المرور الحالية غير صحيحة.";

        if (user.Role == UserRole.Teacher)
        {
            // Teachers must also prove they hold their original invite code.
            var codeHash = Hashing.HashInviteCode(enrollmentCode ?? "");
            var ownsCode = await db.InviteCodes.AnyAsync(i => i.UsedByUserId == userId && i.CodeHash == codeHash, ct);
            if (!ownsCode) return "تعديل بيانات الدخول يتطلب إدخال رمز الدعوة الأصلي الصحيح.";
        }

        var email = (newEmail ?? "").Trim();
        if (email.Length > 0 && !string.Equals(email, user.Email, StringComparison.OrdinalIgnoreCase))
        {
            if (await db.Users.AnyAsync(u => u.Email == email && u.Id != userId, ct)) return "البريد الإلكتروني مستخدم مسبقاً.";
            user.Email = email;
        }

        var changePassword = !string.IsNullOrWhiteSpace(newPassword);
        if (changePassword)
        {
            if (newPassword!.Length < 8) return "يجب أن تتكوّن كلمة المرور الجديدة من 8 محارف على الأقل.";
            if (VerifyPassword(user, newPassword)) return "كلمة المرور الجديدة مطابقة للحالية.";
            user.PasswordHash = hasher.HashPassword(user, newPassword);
        }

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            return "البريد الإلكتروني مستخدم مسبقاً.";
        }

        if (changePassword)
        {
            // The teacher's phone must sign in again with the new password.
            await db.NotificationDevices.Where(d => d.TeacherId == userId).ExecuteDeleteAsync(ct);
            await db.AuthSessions.Where(s => s.UserId == userId && s.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, (DateTime?)DateTime.UtcNow), ct);
        }
        return null;
    }

    // ───────────── teacher: dashboard, semester, lectures ─────────────

    private sealed record TeacherCtx(User Teacher, Subject Subject, SemesterPlan? Plan)
    {
        public int Offset => Plan?.CampusUtcOffsetMinutes ?? DefaultCampusOffsetMinutes;
    }

    private async Task<TeacherCtx> TeacherAsync(int userId, CancellationToken ct)
    {
        var teacher = await db.Users.AsNoTracking().Include(u => u.Subject)
            .FirstOrDefaultAsync(u => u.Id == userId && u.Role == UserRole.Teacher, ct);
        if (teacher?.Subject is null) throw new DomainException(403, "FORBIDDEN");
        var plan = await db.SemesterPlans.AsNoTracking().FirstOrDefaultAsync(p => p.SubjectId == teacher.Subject.Id, ct);
        return new TeacherCtx(teacher, teacher.Subject, plan);
    }

    private async Task<List<ScheduledLecture>> VisibleSlotsAsync(TeacherCtx t, CancellationToken ct)
    {
        if (t.Plan is null) return new List<ScheduledLecture>();
        var me = t.Teacher.Id;
        return await db.ScheduledLectures.AsNoTracking()
            .Where(l => l.SemesterPlanId == t.Plan.Id && (l.TeacherId == null || l.TeacherId == me))
            .ToListAsync(ct);
    }

    private static IEnumerable<ScheduledLecture> InOrder(IEnumerable<ScheduledLecture> slots) =>
        slots.OrderBy(l => l.WeekNumber).ThenBy(DayIndex).ThenBy(l => l.GroupNumber).ThenBy(l => l.LectureNumber);

    private async Task<ScheduledLecture?> NextSlotAsync(TeacherCtx t, CancellationToken ct) =>
        InOrder((await VisibleSlotsAsync(t, ct)).Where(l => l.Status == ScheduledLectureStatus.Planned)).FirstOrDefault();

    public async Task<TeacherDashboardViewModel> BuildDashboardAsync(int userId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var next = await NextSlotAsync(t, ct);
        var active = await lectures.GetActiveAsync(userId, ct);
        return new TeacherDashboardViewModel
        {
            SubjectName = t.Subject.Name,
            StudyYearLabel = YearLabel(t.Subject.StudyYear),
            ActiveSession = active is null
                ? null
                : new ActiveLectureSummary
                {
                    SessionId = active.Session.Id,
                    Group = S(active.Session.GroupNumber),
                    Kind = K(active.Session.Kind),
                    WeekNumber = active.Session.WeekNumber,
                    ExpiresAtUnix = new DateTimeOffset(active.Token.ExpiresAt).ToUnixTimeSeconds()
                },
            NextPlannedLecture = next is null ? null : ToItem(next, t.Plan),
            PendingVisitsCount = await db.VisitRequests.CountAsync(v => v.Status == VisitStatus.Pending && v.LectureSession!.TeacherId == userId, ct),
            CompletedLecturesCount = await db.LectureSessions.CountAsync(s => s.TeacherId == userId, ct),
            ActiveWeekNumber = t.Plan is null ? 0 : PlanCalendar.CurrentWeek(t.Plan, TimeHelper.NowUtc()),
            TotalWeeks = t.Plan?.WeeksCount ?? 0
        };
    }

    public sealed record SemesterPage(List<PlannedLectureItem> Items, string SubjectName, int ActiveWeek, string FirstSunday);

    public async Task<SemesterPage> GetSemesterPageAsync(int userId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var activeBySlot = await db.LectureSessions.AsNoTracking()
            .Where(s => s.TeacherId == userId && s.EndedAt == null && s.ScheduledLectureId != null)
            .GroupBy(s => s.ScheduledLectureId!.Value)
            .Select(g => new { SlotId = g.Key, SessionId = g.OrderByDescending(x => x.StartedAt).First().Id })
            .ToDictionaryAsync(x => x.SlotId, x => x.SessionId, ct);

        var items = InOrder(await VisibleSlotsAsync(t, ct)).Select(l =>
        {
            var item = ToItem(l, t.Plan);
            if (activeBySlot.TryGetValue(l.Id, out var sid)) item.ActiveSessionId = sid;
            return item;
        }).ToList();
        return new SemesterPage(
            items, t.Subject.Name,
            t.Plan is null ? 0 : PlanCalendar.CurrentWeek(t.Plan, TimeHelper.NowUtc()),
            t.Plan?.FirstSunday.ToString("yyyy/MM/dd", Inv) ?? "");
    }

    /// <summary>Starts the chosen planned slot (or the next one) and returns the new lecture's id.</summary>
    public async Task<int> StartDefaultAsync(int userId, string? lectureId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        int slotId;
        if (int.TryParse(lectureId, NumberStyles.None, Inv, out var parsed)) slotId = parsed;
        else slotId = (await NextSlotAsync(t, ct))?.Id ?? throw new DomainException(409, "NO_PLANNED_LECTURE");

        return (await lectures.StartPlannedAsync(userId, t.Subject.Id, slotId, ct)).Session.Id;
    }

    public async Task<int> StartOtherAsync(int userId, string kind, string group, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var dataKind = string.Equals(kind, "Theoretical", StringComparison.OrdinalIgnoreCase) ? DataKind.Theoretical : DataKind.Practical;
        var groupNumber = int.TryParse(group, NumberStyles.None, Inv, out var g) && g > 0 ? g : 1;
        return (await lectures.StartExtraAsync(userId, t.Subject.Id, dataKind, groupNumber, ct)).Session.Id;
    }

    public async Task SkipAsync(int userId, string lectureId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        if (!int.TryParse(lectureId, NumberStyles.None, Inv, out var slotId)) throw new DomainException(404, "LECTURE_UNAVAILABLE");
        await lectures.SkipAsync(userId, t.Subject.Id, slotId, ct);
    }

    /// <summary>Selector page for "another lecture", with the remaining planned slots for the live match preview.</summary>
    public async Task<ActiveLectureViewModel> GetOtherSelectorAsync(int userId, string? group, string? kind, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var planned = InOrder((await VisibleSlotsAsync(t, ct)).Where(l => l.Status == ScheduledLectureStatus.Planned))
            .Select(l => ToItem(l, t.Plan)).ToList();
        return new ActiveLectureViewModel
        {
            SubjectName = t.Subject.Name,
            Mode = "other",
            IsStarted = false,
            Group = string.IsNullOrWhiteSpace(group) ? "1" : group.Trim(),
            Kind = string.Equals(kind, "Theoretical", StringComparison.OrdinalIgnoreCase) ? WebKind.Theoretical : WebKind.Practical,
            ScheduledSlots = planned
        };
    }

    public async Task<ActiveLectureViewModel> GetLectureViewAsync(int userId, int sessionId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var session = await lectures.OwnedSessionAsync(userId, sessionId, ct);
        var token = await lectures.LatestTokenAsync(sessionId, ct) ?? throw new DomainException(404, "SESSION_NOT_FOUND");

        var label = session.ScheduledLectureId != null
            ? $"مرتبطة بخانة الجدول: الأسبوع {session.WeekNumber} — {KindAr(session.Kind)} الفئة {session.GroupNumber}"
            : "محاضرة إضافية خارج الجدول المجدول";

        return new ActiveLectureViewModel
        {
            SessionId = session.Id,
            SubjectName = t.Subject.Name,
            Group = S(session.GroupNumber),
            Kind = K(session.Kind),
            Mode = "default",
            MatchedSlotLabel = label,
            Token = token.Token,
            ExpiresAtUnix = new DateTimeOffset(token.ExpiresAt).ToUnixTimeSeconds(),
            IsStarted = true,
            IsEnded = session.EndedAt != null,
            Attendees = await AttendeesAsync(session.Id, session.GroupNumber, t.Offset, ct)
        };
    }

    private async Task<List<AttendeeRecord>> AttendeesAsync(int sessionId, int sessionGroup, int offset, CancellationToken ct)
    {
        var rows = await db.AttendanceRecords.AsNoTracking()
            .Where(r => r.LectureSessionId == sessionId)
            .OrderBy(r => r.ScannedAt)
            .Select(r => new
            {
                Number = r.StudentRecord!.UniversityNumber,
                Name = r.StudentRecord.FullName,
                Group = r.StudentRecord.GroupNumber,
                At = r.ScannedAt
            })
            .ToListAsync(ct);

        return rows.Select(r => new AttendeeRecord
        {
            UniversityNumber = r.Number,
            StudentName = r.Name,
            StudentGroup = S(r.Group),
            IsVisitor = r.Group != sessionGroup,
            ScannedAt = TimeText(r.At, offset)
        }).ToList();
    }

    // ----- used by the QR studio's buttons (AJAX) -----

    public async Task<(string Token, long ExpiresAtUnix)> RenewAsync(int userId, int sessionId, CancellationToken ct)
    {
        var renewed = await lectures.RenewAsync(userId, sessionId, ct);
        return (renewed.Token.Token, new DateTimeOffset(renewed.Token.ExpiresAt).ToUnixTimeSeconds());
    }

    public async Task EndAsync(int userId, int sessionId, CancellationToken ct) =>
        await lectures.EndAsync(userId, sessionId, DateTime.UtcNow, ct);

    public async Task<(bool Ended, List<AttendeeRecord> Attendees)> GetAttendeesAsync(int userId, int sessionId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var session = await lectures.OwnedSessionAsync(userId, sessionId, ct);
        return (session.EndedAt != null, await AttendeesAsync(sessionId, session.GroupNumber, t.Offset, ct));
    }

    // ───────────── teacher: visit requests ─────────────

    public async Task<List<VisitRequestItem>> GetVisitsAsync(int userId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var rows = await db.VisitRequests.AsNoTracking()
            .Where(v => v.Status == VisitStatus.Pending && v.LectureSession!.TeacherId == userId)
            .OrderBy(v => v.CreatedAt)
            .Select(v => new
            {
                v.Id,
                Name = v.StudentRecord!.FullName,
                Number = v.StudentRecord.UniversityNumber,
                Original = v.OriginalGroupNumber,
                Attended = v.AttendedGroupNumber,
                LectureAt = v.LectureSession!.StartedAt
            })
            .ToListAsync(ct);

        return rows.Select(r => new VisitRequestItem
        {
            Id = r.Id,
            StudentName = r.Name,
            UniversityNumber = r.Number,
            StudentGroup = S(r.Original),
            AttendedGroup = r.Attended is { } a ? S(a) : "",
            LectureDateNumeric = DateText(r.LectureAt, t.Offset)
        }).ToList();
    }

    public Task DecideVisitAsync(int userId, int visitId, bool accept, CancellationToken ct) =>
        visits.DecideByIdAsync(userId, visitId, accept, ct);

    // ───────────── teacher: attendance history and group table ─────────────

    public async Task<List<LectureHistoryItem>> GetHistoryAsync(int userId, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var sessions = await db.LectureSessions.AsNoTracking()
            .Where(s => s.TeacherId == userId)
            .OrderByDescending(s => s.StartedAt)
            .Take(100)
            .ToListAsync(ct);
        var ids = sessions.Select(s => s.Id).ToList();

        var records = await db.AttendanceRecords.AsNoTracking()
            .Where(r => ids.Contains(r.LectureSessionId))
            .OrderBy(r => r.ScannedAt)
            .Select(r => new
            {
                r.LectureSessionId,
                Number = r.StudentRecord!.UniversityNumber,
                Name = r.StudentRecord.FullName,
                Group = r.StudentRecord.GroupNumber,
                At = r.ScannedAt
            })
            .ToListAsync(ct);
        var bySession = records.ToLookup(r => r.LectureSessionId);

        return sessions.Select(s => new LectureHistoryItem
        {
            SessionId = s.Id,
            SubjectName = t.Subject.Name,
            WeekNumber = s.WeekNumber,
            Group = S(s.GroupNumber),
            Kind = K(s.Kind),
            DateNumeric = DateText(s.StartedAt, t.Offset),
            TimeRange = s.EndedAt is { } end
                ? $"{TimeText(s.StartedAt, t.Offset)} – {TimeText(end, t.Offset)}"
                : TimeText(s.StartedAt, t.Offset),
            IsEnded = s.EndedAt != null,
            Attendees = bySession[s.Id].Select(r => new AttendeeRecord
            {
                UniversityNumber = r.Number,
                StudentName = r.Name,
                StudentGroup = S(r.Group),
                IsVisitor = r.Group != s.GroupNumber,
                ScannedAt = TimeText(r.At, t.Offset)
            }).ToList()
        }).ToList();
    }

    private readonly record struct Slot(int Week, DataKind Kind, int Number);

    /// <summary>Same table the mobile API serves: roster rows, one column per (week, kind, lecture number).</summary>
    public async Task<GroupAttendanceViewModel> BuildGroupMatrixAsync(int userId, string year, string group, CancellationToken ct)
    {
        var t = await TeacherAsync(userId, ct);
        var studyYear = int.TryParse(year, NumberStyles.None, Inv, out var y) ? y : t.Subject.StudyYear;
        var groupNumber = int.TryParse(group, NumberStyles.None, Inv, out var g) ? g : 1;
        var subjectId = t.Subject.Id;

        var roster = await db.StudentRecords.AsNoTracking()
            .Where(r => r.StudyYear == studyYear && r.GroupNumber == groupNumber && r.Subjects.Any(x => x.SubjectId == subjectId))
            .OrderBy(r => r.FullName)
            .ToListAsync(ct);
        var rosterIds = roster.Select(r => r.Id).ToList();

        var sessions = await db.LectureSessions.AsNoTracking()
            .Where(s => s.SubjectId == subjectId && s.StudyYear == studyYear)
            .Select(s => new { s.Id, s.GroupNumber, s.WeekNumber, s.Kind, s.LectureNumber })
            .ToListAsync(ct);
        var present = await db.AttendanceRecords.AsNoTracking()
            .Where(r => rosterIds.Contains(r.StudentRecordId) && r.LectureSession!.SubjectId == subjectId)
            .Select(r => new
            {
                r.StudentRecordId,
                r.LectureSession!.WeekNumber,
                r.LectureSession.Kind,
                r.LectureSession.LectureNumber
            })
            .ToListAsync(ct);

        var scheduled = sessions.Where(s => s.GroupNumber == groupNumber).Select(s => new Slot(s.WeekNumber, s.Kind, s.LectureNumber)).ToHashSet();
        var presentBySlot = present
            .GroupBy(p => new Slot(p.WeekNumber, p.Kind, p.LectureNumber))
            .ToDictionary(x => x.Key, x => x.Select(p => p.StudentRecordId).ToHashSet());

        var columns = scheduled.Union(presentBySlot.Keys).OrderBy(c => c.Week).ThenBy(c => c.Kind).ThenBy(c => c.Number).ToList();

        var rows = roster.Select(st =>
        {
            var statuses = columns.Select(c =>
                presentBySlot.TryGetValue(c, out var ids) && ids.Contains(st.Id) ? "حاضر"
                : scheduled.Contains(c) ? "غير مسجّل"
                : "—").ToList();
            return new GroupMatrixRow
            {
                UniversityNumber = st.UniversityNumber,
                StudentName = st.FullName,
                IsCarryover = st.IsCarryover,
                SlotStatuses = statuses,
                PresentCount = statuses.Count(x => x == "حاضر")
            };
        }).ToList();

        return new GroupAttendanceViewModel
        {
            SelectedYear = S(studyYear),
            SelectedGroup = S(groupNumber),
            LectureColumns = columns.Select(c => $"أسبوع {c.Week} · {KindAr(c.Kind)}{(c.Number > 1 ? " " + c.Number : "")}").ToList(),
            Rows = rows
        };
    }

    public async Task<string> GetSubjectNameAsync(int userId, CancellationToken ct) => (await TeacherAsync(userId, ct)).Subject.Name;
}
