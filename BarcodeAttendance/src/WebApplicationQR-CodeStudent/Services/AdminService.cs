using System.Globalization;
using BarcodeAttendance.Data;
using Microsoft.EntityFrameworkCore;
using WebApplicationQR_CodeStudent.Models;
using DataKind = BarcodeAttendance.Data.LectureKind;

namespace WebApplicationQR_CodeStudent.Services;

/// <summary>Department head features: subjects, invite codes, the official student roster, devices, semester settings.</summary>
public sealed class AdminService(AppDbContext db, SemesterScheduler scheduler)
{
    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
    private const int CampusOffsetMinutes = 180;

    public sealed record Summary(int Subjects, int AvailableInvites, int Students, int BoundDevices, int ActiveWeek, int TotalWeeks);

    public async Task<Summary> GetSummaryAsync(CancellationToken ct)
    {
        var semester = await GetSemesterAsync(ct);
        return new Summary(
            await db.Subjects.CountAsync(ct),
            await db.InviteCodes.CountAsync(i => i.UsedByUserId == null, ct),
            await db.StudentRecords.CountAsync(ct),
            await db.DeviceBindings.CountAsync(ct),
            semester.ActiveWeek,
            semester.WeeksCount);
    }

    // ───────────── subjects and invite codes ─────────────

    public async Task<List<AdminSubjectItem>> GetSubjectsAsync(CancellationToken ct) =>
        await db.Subjects.AsNoTracking().OrderBy(s => s.Id)
            .Select(s => new AdminSubjectItem
            {
                Id = s.Id, Name = s.Name, StudyYear = s.StudyYear, TeacherSeatQuota = s.TeacherSeatQuota,
                PracticalPerWeek = s.PracticalPerWeek, TheoreticalPerWeek = s.TheoreticalPerWeek
            })
            .ToListAsync(ct);

    public async Task<List<AdminInviteCodeItem>> GetInvitesAsync(CancellationToken ct)
    {
        var rows = await db.InviteCodes.AsNoTracking()
            .OrderByDescending(i => i.Id)
            .Select(i => new
            {
                i.Id,
                i.PlainCode,
                i.CodeHint,
                i.SubjectId,
                SubjectName = i.Subject!.Name,
                i.Kind,
                UsedBy = i.UsedByUser != null ? i.UsedByUser.FullName : null,
                IsUsed = i.UsedByUserId != null
            })
            .ToListAsync(ct);

        return rows.Select(r => new AdminInviteCodeItem
        {
            Id = r.Id,
            // Unused codes are readable so they can be copied; used ones show only their last characters.
            Code = r.PlainCode ?? "••••" + r.CodeHint,
            SubjectId = r.SubjectId,
            SubjectName = r.SubjectName,
            RoleLabel = r.Kind == DataKind.Practical ? "عملي" : "نظري",
            IsUsed = r.IsUsed,
            UsedByTeacher = r.UsedBy
        }).ToList();
    }

    public async Task<(Subject Subject, string Code)> AddSubjectAsync(
        string name, int studyYear, int quota, int practical, int theoretical, CancellationToken ct)
    {
        var subject = new Subject
        {
            Name = name.Trim(),
            StudyYear = Math.Clamp(studyYear, 1, 5),
            TeacherSeatQuota = Math.Clamp(quota, 1, 10),
            PracticalPerWeek = Math.Clamp(practical, 0, 5),
            TheoreticalPerWeek = Math.Clamp(theoretical, 0, 5)
        };
        db.Subjects.Add(subject);
        await db.SaveChangesAsync(ct);

        // A subject added mid-semester follows the semester settings the department already chose.
        var existing = await db.SemesterPlans.AsNoTracking().OrderBy(p => p.Id).FirstOrDefaultAsync(ct);
        if (existing != null) await scheduler.ApplySettingsAsync(existing.FirstSunday, existing.WeeksCount, ct);

        var code = await CreateInviteAsync(subject.Id, DataKind.Practical, ct);
        return (subject, code);
    }

    /// <summary>New single-use invite for a subject. Refused once the subject's teacher seats are used up.</summary>
    public async Task<(string? Code, string? Error)> IssueInviteAsync(int subjectId, string? roleLabel, CancellationToken ct)
    {
        var subject = await db.Subjects.AsNoTracking().FirstOrDefaultAsync(s => s.Id == subjectId, ct);
        if (subject is null) return (null, "المادة غير موجودة.");

        if (await db.InviteCodes.CountAsync(i => i.SubjectId == subjectId, ct) >= subject.TeacherSeatQuota)
            return (null, $"وصلت المادة إلى الحد الأقصى لمقاعد المدرّسين ({subject.TeacherSeatQuota}).");

        var kind = roleLabel?.Trim() == "نظري" ? DataKind.Theoretical : DataKind.Practical;
        return (await CreateInviteAsync(subjectId, kind, ct), null);
    }

    /// <summary>
    /// Lost code: an unused invite gets a new code in place. A used invite is left untouched (the teacher still needs
    /// it to change credentials) and a new invite is issued instead, which counts against the subject's seats.
    /// </summary>
    public async Task<(string? Code, string? Error)> ReissueInviteAsync(int inviteId, CancellationToken ct)
    {
        var invite = await db.InviteCodes.FirstOrDefaultAsync(i => i.Id == inviteId, ct);
        if (invite is null) return (null, "رمز الدعوة غير موجود.");

        if (invite.UsedByUserId != null) return await IssueInviteAsync(invite.SubjectId, invite.Kind == DataKind.Practical ? "عملي" : "نظري", ct);

        var code = InviteCodes.NewCode();
        invite.CodeHash = Hashing.HashInviteCode(code);
        invite.PlainCode = code;
        invite.CodeHint = InviteCodes.HintOf(code);
        await db.SaveChangesAsync(ct);
        return (code, null);
    }

    private async Task<string> CreateInviteAsync(int subjectId, DataKind kind, CancellationToken ct)
    {
        var code = InviteCodes.NewCode();
        db.InviteCodes.Add(new InviteCode
        {
            SubjectId = subjectId,
            Kind = kind,
            CodeHash = Hashing.HashInviteCode(code),
            PlainCode = code,
            CodeHint = InviteCodes.HintOf(code)
        });
        await db.SaveChangesAsync(ct);
        return code;
    }

    // ───────────── students and devices ─────────────

    public async Task<List<AdminStudentItem>> GetStudentsAsync(int? year, string? group, string? query, CancellationToken ct)
    {
        var q = db.StudentRecords.AsNoTracking().AsQueryable();
        if (year is > 0) q = q.Where(r => r.StudyYear == year.Value);
        if (int.TryParse(group?.Trim(), NumberStyles.None, Inv, out var g)) q = q.Where(r => r.GroupNumber == g);
        var text = (query ?? "").Trim();
        if (text.Length > 0) q = q.Where(r => r.UniversityNumber.Contains(text) || r.FullName.Contains(text));

        var records = await q.Include(r => r.Subjects).ThenInclude(s => s.Subject).OrderByDescending(r => r.Id).ToListAsync(ct);
        var ids = records.Select(r => r.Id).ToList();
        var bindings = await db.DeviceBindings.AsNoTracking().Where(b => ids.Contains(b.StudentRecordId))
            .ToDictionaryAsync(b => b.StudentRecordId, ct);
        var subjectsByYear = (await db.Subjects.AsNoTracking().ToListAsync(ct)).ToLookup(s => s.StudyYear, s => s.Id);

        return records.Select(r =>
        {
            var assigned = r.Subjects.Select(x => x.SubjectId).ToHashSet();
            var yearIds = subjectsByYear[r.StudyYear].ToList();
            var coversYear = yearIds.Count > 0 && yearIds.All(assigned.Contains);
            bindings.TryGetValue(r.Id, out var binding);
            return new AdminStudentItem
            {
                UniversityNumber = r.UniversityNumber,
                FullName = r.FullName,
                StudyYear = r.StudyYear,
                Group = r.GroupNumber.ToString(Inv),
                IsCarryover = r.IsCarryover,
                AssignmentScope = coversYear ? "تعميم على كامل مواد السنة" : (r.IsCarryover ? "مواد محددة (حمل)" : "مواد محددة"),
                AssignedSubjectNames = r.Subjects.Select(x => x.Subject!.Name).ToList(),
                BoundDeviceId = binding?.DeviceId,
                BoundDeviceLabel = binding?.Label,
                LastActiveNumeric = binding is null
                    ? null
                    : (binding.LastActiveAt ?? binding.BoundAt).AddMinutes(CampusOffsetMinutes).ToString("yyyy/MM/dd", Inv)
            };
        }).ToList();
    }

    public async Task<bool> AddStudentAsync(
        string universityNumber, string fullName, int studyYear, string group, bool isCarryover,
        string scopeMode, List<int>? subjectIds, CancellationToken ct)
    {
        var number = (universityNumber ?? "").Trim();
        var name = (fullName ?? "").Trim();
        if (number.Length == 0 || name.Length == 0 || number.Length > 32) return false;
        if (!int.TryParse((group ?? "").Trim(), NumberStyles.None, Inv, out var groupNumber) || groupNumber < 1) groupNumber = 1;
        var year = Math.Clamp(studyYear, 1, 5);

        if (await db.StudentRecords.AnyAsync(r => r.UniversityNumber == number, ct)) return false;

        List<int> assigned;
        if (scopeMode == "selected" && subjectIds is { Count: > 0 })
            assigned = await db.Subjects.Where(s => subjectIds.Contains(s.Id)).Select(s => s.Id).ToListAsync(ct);
        else
            assigned = await db.Subjects.Where(s => s.StudyYear == year).Select(s => s.Id).ToListAsync(ct);

        var record = new StudentRecord
        {
            UniversityNumber = number, FullName = name, StudyYear = year, GroupNumber = groupNumber, IsCarryover = isCarryover
        };
        record.Subjects.AddRange(assigned.Select(id => new StudentSubject { SubjectId = id }));
        db.StudentRecords.Add(record);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            return false; // the same number was added at the same moment
        }

        // A student in a new group needs that group's lecture slots.
        foreach (var subjectId in assigned) await scheduler.EnsureSlotsAsync(subjectId, ct);
        return true;
    }

    /// <summary>Frees the student's phone binding and signs the student out everywhere.</summary>
    public async Task<bool> UnbindDeviceAsync(string universityNumber, CancellationToken ct)
    {
        var record = await db.StudentRecords.AsNoTracking().FirstOrDefaultAsync(r => r.UniversityNumber == universityNumber, ct);
        if (record is null) return false;

        await db.DeviceBindings.Where(b => b.StudentRecordId == record.Id).ExecuteDeleteAsync(ct);
        if (record.UserId is { } userId)
            await db.AuthSessions.Where(s => s.UserId == userId && s.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, (DateTime?)DateTime.UtcNow), ct);
        return true;
    }

    // ───────────── semester ─────────────

    public async Task<SemesterPlanSettings> GetSemesterAsync(CancellationToken ct)
    {
        var plan = await db.SemesterPlans.AsNoTracking().OrderBy(p => p.Id).FirstOrDefaultAsync(ct);
        if (plan is null)
        {
            var today = DateOnly.FromDateTime(DateTime.UtcNow);
            return new SemesterPlanSettings { FirstSunday = today.AddDays(-(int)today.DayOfWeek), WeeksCount = 14, ActiveWeek = 1 };
        }
        return new SemesterPlanSettings
        {
            FirstSunday = plan.FirstSunday,
            WeeksCount = plan.WeeksCount,
            ActiveWeek = PlanCalendar.CurrentWeek(plan, TimeHelper.NowUtc())
        };
    }

    /// <summary>One calendar for every subject; the lecture slots are regenerated to match.</summary>
    public Task UpdateSemesterAsync(DateOnly firstSunday, int weeksCount, CancellationToken ct) =>
        scheduler.ApplySettingsAsync(firstSunday, Math.Clamp(weeksCount, 4, 20), ct);
}
