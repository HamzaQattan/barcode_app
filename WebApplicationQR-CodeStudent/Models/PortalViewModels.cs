using System.Globalization;

namespace WebApplicationQR_CodeStudent.Models
{
    public enum LectureKind
    {
        Practical,
        Theoretical
    }

    public enum PlannedLectureStatus
    {
        Scheduled,
        Done,
        Skipped
    }

    public class PlannedLectureItem
    {
        public string Id { get; set; } = "";
        public int WeekNumber { get; set; }
        public string Group { get; set; } = "1";
        public LectureKind Kind { get; set; } = LectureKind.Practical;
        public string DayLabel { get; set; } = "";
        public string DateNumeric { get; set; } = "";
        public PlannedLectureStatus Status { get; set; } = PlannedLectureStatus.Scheduled;

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Kind == LectureKind.Theoretical ? "جميع الفئات" : $"الفئة {Group}";
        public string StatusArabic => Status switch
        {
            PlannedLectureStatus.Done => "منتهية",
            PlannedLectureStatus.Skipped => "تم التخطي",
            _ => "مجدولة"
        };
    }

    public class AttendeeRecord
    {
        public string UniversityNumber { get; set; } = "";
        public string StudentName { get; set; } = "";
        public string StudentGroup { get; set; } = "1";
        public bool IsVisitor { get; set; }
        public string ScannedAt { get; set; } = "";
    }

    public class LectureHistoryItem
    {
        public int SessionId { get; set; }
        public string SubjectName { get; set; } = "تقانات انترنت";
        public int WeekNumber { get; set; }
        public string Group { get; set; } = "1";
        public LectureKind Kind { get; set; } = LectureKind.Practical;
        public string DateNumeric { get; set; } = "";
        public string TimeRange { get; set; } = "";
        public List<AttendeeRecord> Attendees { get; set; } = new();

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Kind == LectureKind.Theoretical ? "جميع الفئات" : $"الفئة {Group}";
    }

    public class VisitRequestItem
    {
        public int Id { get; set; }
        public string StudentName { get; set; } = "";
        public string UniversityNumber { get; set; } = "";
        public string StudentGroup { get; set; } = "";
        public string AttendedGroup { get; set; } = "";
        public string LectureDateNumeric { get; set; } = "";
    }

    public class ActiveLectureViewModel
    {
        public int SessionId { get; set; }
        public string SubjectName { get; set; } = "تقانات انترنت";
        public string Group { get; set; } = "1";
        public LectureKind Kind { get; set; } = LectureKind.Practical;
        public string Mode { get; set; } = "default";
        public string? MatchedSlotLabel { get; set; }
        public string Token { get; set; } = "";
        public long ExpiresAtUnix { get; set; }
        public bool IsStarted { get; set; }
        public bool IsEnded { get; set; }
        public List<AttendeeRecord> Attendees { get; set; } = new();
        public List<PlannedLectureItem> ScheduledSlots { get; set; } = new();

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Kind == LectureKind.Theoretical ? "جميع الفئات" : $"الفئة {Group}";
        public string QrPayloadJson => $"{{\"s\":{SessionId},\"t\":\"{Token}\",\"e\":{ExpiresAtUnix}}}";
    }

    public class TeacherDashboardViewModel
    {
        public string SubjectName { get; set; } = "تقانات انترنت";
        public string StudyYearLabel { get; set; } = "السنة الثانية";
        public PlannedLectureItem? NextPlannedLecture { get; set; }
        public int PendingVisitsCount { get; set; }
        public int CompletedLecturesCount { get; set; }
        public int ActiveWeekNumber { get; set; }
        public int TotalWeeks { get; set; }
    }

    public class GroupMatrixRow
    {
        public string UniversityNumber { get; set; } = "";
        public string StudentName { get; set; } = "";
        public bool IsCarryover { get; set; }
        public List<string> SlotStatuses { get; set; } = new();
        public int PresentCount { get; set; }
    }

    public class GroupAttendanceViewModel
    {
        public string SelectedYear { get; set; } = "2";
        public string SelectedGroup { get; set; } = "2";
        public List<string> LectureColumns { get; set; } = new();
        public List<GroupMatrixRow> Rows { get; set; } = new();
    }

    public class AdminInviteCodeItem
    {
        public int Id { get; set; }
        public string Code { get; set; } = "";
        public int SubjectId { get; set; }
        public string SubjectName { get; set; } = "";
        public string RoleLabel { get; set; } = "عملي";
        public bool IsUsed { get; set; }
        public string? UsedByTeacher { get; set; }
    }

    public class AdminSubjectItem
    {
        public int Id { get; set; }
        public string Name { get; set; } = "";
        public int StudyYear { get; set; } = 2;
        public int TeacherSeatQuota { get; set; } = 2;
        public int PracticalPerWeek { get; set; } = 1;
        public int TheoreticalPerWeek { get; set; } = 1;
    }

    public class AdminStudentItem
    {
        public string UniversityNumber { get; set; } = "";
        public string FullName { get; set; } = "";
        public int StudyYear { get; set; } = 2;
        public string Group { get; set; } = "1";
        public bool IsCarryover { get; set; }
        public string AssignmentScope { get; set; } = "تعميم على كامل مواد السنة";
        public List<string> AssignedSubjectNames { get; set; } = new();
        public string? BoundDeviceId { get; set; }
        public string? BoundDeviceLabel { get; set; }
        public string? LastActiveNumeric { get; set; }
    }

    public class SemesterPlanSettings
    {
        public DateOnly FirstSunday { get; set; } = new(2026, 2, 15);
        public int WeeksCount { get; set; } = 14;
        public int ActiveWeek { get; set; } = 4;
        public string StudyDaysSummary { get; set; } = "الأحد – الخميس";
    }

    public class ProfileViewModel
    {
        public string Role { get; set; } = "Teacher";
        public string FullName { get; set; } = "";
        public string Username { get; set; } = "";
        public string Email { get; set; } = "";
        public string SubjectName { get; set; } = "";
        public string EnrollmentCodeHint { get; set; } = "";
    }

    /// <summary>
    /// Thread-safe in-memory store with static demo data synchronized with Flutter MockAttendanceApi and API_HANDOFF.md.
    /// Ready to be replaced with database/API repositories by the backend team.
    /// </summary>
    public class DemoPortalStore
    {
        private readonly object _sync = new();
        private int _nextSessionId = 410;
        private int _nextSubjectId = 4;
        private int _nextInviteId = 10;

        public string TeacherFullName { get; set; } = "أ. سامر العلي";
        public string TeacherUsername { get; set; } = "teacher";
        public string TeacherEmail { get; set; } = "teacher@example.edu";
        public string TeacherPassword { get; set; } = "1234";
        public string TeacherEnrollmentCode { get; set; } = "1215225";
        public string TeacherSubjectName { get; set; } = "تقانات انترنت";

        public string AdminFullName { get; set; } = "د. رئيس القسم";
        public string AdminUsername { get; set; } = "admin";
        public string AdminEmail { get; set; } = "admin@example.edu";
        public string AdminPassword { get; set; } = "1234";

        public SemesterPlanSettings SemesterSettings { get; } = new();
        public List<PlannedLectureItem> PlannedLectures { get; } = new();
        public List<LectureHistoryItem> LectureHistory { get; } = new();
        public List<VisitRequestItem> PendingVisits { get; } = new();
        public List<AdminSubjectItem> Subjects { get; } = new();
        public List<AdminInviteCodeItem> InviteCodes { get; } = new();
        public List<AdminStudentItem> Students { get; } = new();

        public DemoPortalStore()
        {
            SeedDemoData();
        }

        private void SeedDemoData()
        {
            Subjects.AddRange(new[]
            {
                new AdminSubjectItem { Id = 1, Name = "تقانات انترنت", StudyYear = 2, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 1 },
                new AdminSubjectItem { Id = 2, Name = "قواعد بيانات 2", StudyYear = 2, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 1 },
                new AdminSubjectItem { Id = 3, Name = "هندسة البرمجيات", StudyYear = 3, TeacherSeatQuota = 2, PracticalPerWeek = 1, TheoreticalPerWeek = 2 }
            });

            InviteCodes.AddRange(new[]
            {
                new AdminInviteCodeItem { Id = 1, Code = "1215225", SubjectId = 1, SubjectName = "تقانات انترنت", RoleLabel = "عملي", IsUsed = true, UsedByTeacher = "أ. سامر العلي" },
                new AdminInviteCodeItem { Id = 2, Code = "DEMO-COURSE-01", SubjectId = 1, SubjectName = "تقانات انترنت", RoleLabel = "نظري", IsUsed = false },
                new AdminInviteCodeItem { Id = 3, Code = "DB2-2026-A1", SubjectId = 2, SubjectName = "قواعد بيانات 2", RoleLabel = "عملي", IsUsed = false },
                new AdminInviteCodeItem { Id = 4, Code = "DB2-2026-B2", SubjectId = 2, SubjectName = "قواعد بيانات 2", RoleLabel = "نظري", IsUsed = true, UsedByTeacher = "د. ريم الخطيب" },
                new AdminInviteCodeItem { Id = 5, Code = "SE3-2026-K9", SubjectId = 3, SubjectName = "هندسة البرمجيات", RoleLabel = "نظري", IsUsed = false }
            });

            Students.AddRange(new[]
            {
                new AdminStudentItem
                {
                    UniversityNumber = "20260001", FullName = "ضوء القمر", StudyYear = 2, Group = "2", IsCarryover = false,
                    AssignmentScope = "تعميم على كامل مواد السنة",
                    AssignedSubjectNames = new() { "تقانات انترنت", "قواعد بيانات 2" },
                    BoundDeviceId = "DEV-SM-A54-8821", BoundDeviceLabel = "Samsung Galaxy A54", LastActiveNumeric = "2026/05/12"
                },
                new AdminStudentItem
                {
                    UniversityNumber = "20260002", FullName = "طارق منصور", StudyYear = 2, Group = "2", IsCarryover = false,
                    AssignmentScope = "تعميم على كامل مواد السنة",
                    AssignedSubjectNames = new() { "تقانات انترنت", "قواعد بيانات 2" },
                    BoundDeviceId = "DEV-IPH-14-3190", BoundDeviceLabel = "iPhone 14", LastActiveNumeric = "2026/05/12"
                },
                new AdminStudentItem
                {
                    UniversityNumber = "20260003", FullName = "نور الهدى خليل", StudyYear = 2, Group = "1", IsCarryover = false,
                    AssignmentScope = "تعميم على كامل مواد السنة",
                    AssignedSubjectNames = new() { "تقانات انترنت", "قواعد بيانات 2" },
                    BoundDeviceId = "DEV-XIA-13-7741", BoundDeviceLabel = "Xiaomi Redmi Note 13", LastActiveNumeric = "2026/05/11"
                },
                new AdminStudentItem
                {
                    UniversityNumber = "20260004", FullName = "كريم يوسف", StudyYear = 2, Group = "2", IsCarryover = false,
                    AssignmentScope = "تعميم على كامل مواد السنة",
                    AssignedSubjectNames = new() { "تقانات انترنت", "قواعد بيانات 2" },
                    BoundDeviceId = null, BoundDeviceLabel = null, LastActiveNumeric = null
                },
                new AdminStudentItem
                {
                    UniversityNumber = "20260005", FullName = "آية حسن", StudyYear = 2, Group = "3", IsCarryover = true,
                    AssignmentScope = "مواد محددة (حمل)",
                    AssignedSubjectNames = new() { "تقانات انترنت" },
                    BoundDeviceId = "DEV-SM-S23-4410", BoundDeviceLabel = "Samsung Galaxy S23", LastActiveNumeric = "2026/05/10"
                },
                new AdminStudentItem
                {
                    UniversityNumber = "20260006", FullName = "باسل سليمان", StudyYear = 3, Group = "1", IsCarryover = false,
                    AssignmentScope = "تعميم على كامل مواد السنة",
                    AssignedSubjectNames = new() { "هندسة البرمجيات" },
                    BoundDeviceId = "DEV-PIX-8-1022", BoundDeviceLabel = "Google Pixel 8", LastActiveNumeric = "2026/05/09"
                }
            });

            // Build 6 representative weeks (out of 14) with realistic statuses
            var start = SemesterSettings.FirstSunday;
            for (var w = 1; w <= 6; w++)
            {
                var weekStart = start.AddDays((w - 1) * 7);
                PlannedLectures.Add(new PlannedLectureItem
                {
                    Id = $"w{w}-th",
                    WeekNumber = w,
                    Group = "الكل",
                    Kind = LectureKind.Theoretical,
                    DayLabel = "الأحد",
                    DateNumeric = weekStart.ToString("yyyy/MM/dd", CultureInfo.InvariantCulture),
                    Status = w < 4 ? PlannedLectureStatus.Done : PlannedLectureStatus.Scheduled
                });
                PlannedLectures.Add(new PlannedLectureItem
                {
                    Id = $"w{w}-g1",
                    WeekNumber = w,
                    Group = "1",
                    Kind = LectureKind.Practical,
                    DayLabel = "الإثنين",
                    DateNumeric = weekStart.AddDays(1).ToString("yyyy/MM/dd", CultureInfo.InvariantCulture),
                    Status = w < 4 ? PlannedLectureStatus.Done : (w == 4 ? PlannedLectureStatus.Done : PlannedLectureStatus.Scheduled)
                });
                PlannedLectures.Add(new PlannedLectureItem
                {
                    Id = $"w{w}-g2",
                    WeekNumber = w,
                    Group = "2",
                    Kind = LectureKind.Practical,
                    DayLabel = "الثلاثاء",
                    DateNumeric = weekStart.AddDays(2).ToString("yyyy/MM/dd", CultureInfo.InvariantCulture),
                    Status = w < 3 ? PlannedLectureStatus.Done : (w == 3 ? PlannedLectureStatus.Skipped : PlannedLectureStatus.Scheduled)
                });
                PlannedLectures.Add(new PlannedLectureItem
                {
                    Id = $"w{w}-g3",
                    WeekNumber = w,
                    Group = "3",
                    Kind = LectureKind.Practical,
                    DayLabel = "الأربعاء",
                    DateNumeric = weekStart.AddDays(3).ToString("yyyy/MM/dd", CultureInfo.InvariantCulture),
                    Status = w < 4 ? PlannedLectureStatus.Done : PlannedLectureStatus.Scheduled
                });
            }

            LectureHistory.AddRange(new[]
            {
                new LectureHistoryItem
                {
                    SessionId = 403, SubjectName = "تقانات انترنت", WeekNumber = 4, Group = "1", Kind = LectureKind.Practical,
                    DateNumeric = "2026/03/09", TimeRange = "10:00 – 11:30",
                    Attendees = new()
                    {
                        new AttendeeRecord { UniversityNumber = "20260003", StudentName = "نور الهدى خليل", StudentGroup = "1", IsVisitor = false, ScannedAt = "10:04" },
                        new AttendeeRecord { UniversityNumber = "20260005", StudentName = "آية حسن", StudentGroup = "3", IsVisitor = true, ScannedAt = "10:07" }
                    }
                },
                new LectureHistoryItem
                {
                    SessionId = 402, SubjectName = "تقانات انترنت", WeekNumber = 3, Group = "الكل", Kind = LectureKind.Theoretical,
                    DateNumeric = "2026/03/01", TimeRange = "08:30 – 10:00",
                    Attendees = new()
                    {
                        new AttendeeRecord { UniversityNumber = "20260001", StudentName = "ضوء القمر", StudentGroup = "2", IsVisitor = false, ScannedAt = "08:33" },
                        new AttendeeRecord { UniversityNumber = "20260002", StudentName = "طارق منصور", StudentGroup = "2", IsVisitor = false, ScannedAt = "08:35" },
                        new AttendeeRecord { UniversityNumber = "20260003", StudentName = "نور الهدى خليل", StudentGroup = "1", IsVisitor = false, ScannedAt = "08:36" },
                        new AttendeeRecord { UniversityNumber = "20260005", StudentName = "آية حسن", StudentGroup = "3", IsVisitor = false, ScannedAt = "08:39" }
                    }
                },
                new LectureHistoryItem
                {
                    SessionId = 401, SubjectName = "تقانات انترنت", WeekNumber = 2, Group = "2", Kind = LectureKind.Practical,
                    DateNumeric = "2026/02/24", TimeRange = "12:00 – 13:30",
                    Attendees = new()
                    {
                        new AttendeeRecord { UniversityNumber = "20260001", StudentName = "ضوء القمر", StudentGroup = "2", IsVisitor = false, ScannedAt = "12:02" },
                        new AttendeeRecord { UniversityNumber = "20260002", StudentName = "طارق منصور", StudentGroup = "2", IsVisitor = false, ScannedAt = "12:06" }
                    }
                }
            });

            PendingVisits.AddRange(new[]
            {
                new VisitRequestItem
                {
                    Id = 1, StudentName = "ضوء القمر", UniversityNumber = "20260001",
                    StudentGroup = "2", AttendedGroup = "1", LectureDateNumeric = "2026/03/09"
                },
                new VisitRequestItem
                {
                    Id = 2, StudentName = "آية حسن", UniversityNumber = "20260005",
                    StudentGroup = "3", AttendedGroup = "2", LectureDateNumeric = "2026/03/10"
                },
                new VisitRequestItem
                {
                    Id = 3, StudentName = "طارق منصور", UniversityNumber = "20260002",
                    StudentGroup = "2", AttendedGroup = "3", LectureDateNumeric = "2026/03/11"
                }
            });
        }

        public PlannedLectureItem? GetNextPlannedLecture()
        {
            lock (_sync)
            {
                return PlannedLectures
                    .Where(l => l.Status == PlannedLectureStatus.Scheduled)
                    .OrderBy(l => l.WeekNumber)
                    .ThenBy(l => l.DateNumeric, StringComparer.Ordinal)
                    .FirstOrDefault();
            }
        }

        public bool SkipPlannedLecture(string id)
        {
            lock (_sync)
            {
                var item = PlannedLectures.FirstOrDefault(l => l.Id == id);
                if (item == null) return false;
                item.Status = PlannedLectureStatus.Skipped;
                return true;
            }
        }

        public ActiveLectureViewModel StartLecture(string mode, string? group, string? kindStr, string? lectureId)
        {
            lock (_sync)
            {
                PlannedLectureItem? matched = null;
                var kind = string.Equals(kindStr, "Theoretical", StringComparison.OrdinalIgnoreCase)
                    ? LectureKind.Theoretical
                    : LectureKind.Practical;
                var resolvedGroup = string.IsNullOrWhiteSpace(group) ? "2" : group.Trim();

                if (mode == "default")
                {
                    matched = (!string.IsNullOrWhiteSpace(lectureId)
                        ? PlannedLectures.FirstOrDefault(l => l.Id == lectureId && l.Status == PlannedLectureStatus.Scheduled)
                        : null) ?? GetNextPlannedLecture();

                    if (matched != null)
                    {
                        kind = matched.Kind;
                        resolvedGroup = matched.Group;
                        matched.Status = PlannedLectureStatus.Done;
                    }
                }
                else
                {
                    // Auto-match earliest scheduled lecture with matching kind + group
                    matched = PlannedLectures
                        .Where(l => l.Status == PlannedLectureStatus.Scheduled
                                    && l.Kind == kind
                                    && (kind == LectureKind.Theoretical || l.Group == resolvedGroup))
                        .OrderBy(l => l.WeekNumber)
                        .FirstOrDefault();

                    if (matched != null)
                    {
                        matched.Status = PlannedLectureStatus.Done;
                    }
                }

                var sessionId = ++_nextSessionId;
                var token = Convert.ToHexString(Guid.NewGuid().ToByteArray())[..12];
                var expiresUnix = DateTimeOffset.UtcNow.AddMinutes(15).ToUnixTimeSeconds();
                var now = DateTime.Now;
                var sampleAttendees = Students
                    .Where(s => s.StudyYear == 2 && (kind == LectureKind.Theoretical || s.Group == resolvedGroup))
                    .Take(2)
                    .Select((s, idx) => new AttendeeRecord
                    {
                        UniversityNumber = s.UniversityNumber,
                        StudentName = s.FullName,
                        StudentGroup = s.Group,
                        IsVisitor = false,
                        ScannedAt = now.AddMinutes(idx + 1).ToString("HH:mm", CultureInfo.InvariantCulture)
                    })
                    .ToList();

                LectureHistory.Insert(0, new LectureHistoryItem
                {
                    SessionId = sessionId,
                    SubjectName = TeacherSubjectName,
                    WeekNumber = matched?.WeekNumber ?? SemesterSettings.ActiveWeek,
                    Group = kind == LectureKind.Theoretical ? "الكل" : resolvedGroup,
                    Kind = kind,
                    DateNumeric = now.ToString("yyyy/MM/dd", CultureInfo.InvariantCulture),
                    TimeRange = now.ToString("HH:mm", CultureInfo.InvariantCulture),
                    Attendees = sampleAttendees
                });

                var slotLabel = matched != null
                    ? $"تمت المطابقة التلقائية: الأسبوع {matched.WeekNumber} — {(matched.Kind == LectureKind.Theoretical ? "نظري" : $"عملي الفئة {matched.Group}")} (منتهية)"
                    : "محاضرة إضافية خارج الجدول المجدول";

                return new ActiveLectureViewModel
                {
                    SessionId = sessionId,
                    SubjectName = TeacherSubjectName,
                    Group = kind == LectureKind.Theoretical ? "الكل" : resolvedGroup,
                    Kind = kind,
                    Mode = mode,
                    MatchedSlotLabel = slotLabel,
                    Token = token,
                    ExpiresAtUnix = expiresUnix,
                    IsStarted = true,
                    IsEnded = false,
                    Attendees = sampleAttendees,
                    ScheduledSlots = PlannedLectures.Where(l => l.Status == PlannedLectureStatus.Scheduled).ToList()
                };
            }
        }

        public bool HandleVisitDecision(int id, bool accept)
        {
            lock (_sync)
            {
                var item = PendingVisits.FirstOrDefault(v => v.Id == id);
                if (item == null) return false;
                PendingVisits.Remove(item);
                return true;
            }
        }

        public GroupAttendanceViewModel BuildGroupMatrix(string year, string group)
        {
            lock (_sync)
            {
                var yearNum = int.TryParse(year, out var y) ? y : 2;
                var normalizedGroup = string.IsNullOrWhiteSpace(group) ? "2" : group.Trim();

                var columns = new List<string> { "أسبوع 1", "أسبوع 2", "أسبوع 3", "أسبوع 4" };
                var roster = Students
                    .Where(s => s.StudyYear == yearNum && s.Group == normalizedGroup)
                    .ToList();

                var rows = new List<GroupMatrixRow>();
                for (var i = 0; i < roster.Count; i++)
                {
                    var st = roster[i];
                    var statuses = new List<string>
                    {
                        "حاضر",
                        i % 3 == 2 ? "غير مسجّل" : "حاضر",
                        normalizedGroup == "2" ? "—" : "حاضر",
                        i == 0 ? "حاضر" : "غير مسجّل"
                    };
                    rows.Add(new GroupMatrixRow
                    {
                        UniversityNumber = st.UniversityNumber,
                        StudentName = st.FullName,
                        IsCarryover = st.IsCarryover,
                        SlotStatuses = statuses,
                        PresentCount = statuses.Count(x => x == "حاضر")
                    });
                }

                return new GroupAttendanceViewModel
                {
                    SelectedYear = yearNum.ToString(CultureInfo.InvariantCulture),
                    SelectedGroup = normalizedGroup,
                    LectureColumns = columns,
                    Rows = rows
                };
            }
        }

        public AdminSubjectItem AddSubject(string name, int studyYear, int quota, int practical, int theoretical)
        {
            lock (_sync)
            {
                var sub = new AdminSubjectItem
                {
                    Id = _nextSubjectId++,
                    Name = name.Trim(),
                    StudyYear = Math.Clamp(studyYear, 1, 5),
                    TeacherSeatQuota = Math.Clamp(quota, 1, 10),
                    PracticalPerWeek = Math.Clamp(practical, 0, 5),
                    TheoreticalPerWeek = Math.Clamp(theoretical, 0, 5)
                };
                Subjects.Add(sub);
                // Auto-issue initial single-use invite code for the new subject
                IssueInviteCode(sub.Id, "عملي");
                return sub;
            }
        }

        public AdminInviteCodeItem? IssueInviteCode(int subjectId, string roleLabel)
        {
            lock (_sync)
            {
                var sub = Subjects.FirstOrDefault(s => s.Id == subjectId);
                if (sub == null) return null;
                var code = $"BC{sub.StudyYear}-{Random.Shared.Next(1000, 9999)}";
                var invite = new AdminInviteCodeItem
                {
                    Id = _nextInviteId++,
                    Code = code,
                    SubjectId = sub.Id,
                    SubjectName = sub.Name,
                    RoleLabel = string.IsNullOrWhiteSpace(roleLabel) ? "عملي" : roleLabel.Trim(),
                    IsUsed = false
                };
                InviteCodes.Insert(0, invite);
                return invite;
            }
        }

        public AdminInviteCodeItem? ReissueInviteCode(int inviteId)
        {
            lock (_sync)
            {
                var existing = InviteCodes.FirstOrDefault(c => c.Id == inviteId);
                if (existing == null) return null;
                existing.Code = $"RE-{Random.Shared.Next(10000, 99999)}";
                existing.IsUsed = false;
                existing.UsedByTeacher = null;
                return existing;
            }
        }

        public bool AddStudent(string uniNumber, string fullName, int year, string group, bool isCarryover, string scopeMode, List<int>? subjectIds)
        {
            lock (_sync)
            {
                if (string.IsNullOrWhiteSpace(uniNumber) || string.IsNullOrWhiteSpace(fullName))
                    return false;
                if (Students.Any(s => s.UniversityNumber.Equals(uniNumber.Trim(), StringComparison.OrdinalIgnoreCase)))
                    return false;

                List<string> assignedNames;
                string scopeLabel;
                if (scopeMode == "selected" && subjectIds != null && subjectIds.Count > 0)
                {
                    assignedNames = Subjects.Where(s => subjectIds.Contains(s.Id)).Select(s => s.Name).ToList();
                    scopeLabel = isCarryover ? "مواد محددة (حمل)" : "مواد محددة";
                }
                else
                {
                    assignedNames = Subjects.Where(s => s.StudyYear == year).Select(s => s.Name).ToList();
                    if (assignedNames.Count == 0) assignedNames.Add("جميع مواد السنة");
                    scopeLabel = "تعميم على كامل مواد السنة";
                }

                Students.Insert(0, new AdminStudentItem
                {
                    UniversityNumber = uniNumber.Trim(),
                    FullName = fullName.Trim(),
                    StudyYear = Math.Clamp(year, 1, 5),
                    Group = string.IsNullOrWhiteSpace(group) ? "1" : group.Trim(),
                    IsCarryover = isCarryover,
                    AssignmentScope = scopeLabel,
                    AssignedSubjectNames = assignedNames
                });
                return true;
            }
        }

        public bool UnbindStudentDevice(string uniNumber)
        {
            lock (_sync)
            {
                var st = Students.FirstOrDefault(s => s.UniversityNumber == uniNumber);
                if (st == null) return false;
                st.BoundDeviceId = null;
                st.BoundDeviceLabel = null;
                st.LastActiveNumeric = null;
                return true;
            }
        }
    }
}
