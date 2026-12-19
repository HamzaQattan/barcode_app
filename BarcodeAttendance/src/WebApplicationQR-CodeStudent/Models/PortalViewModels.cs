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

    // Display models for the Razor views. The data now comes from the database through Services/PortalService.cs.
    public class PlannedLectureItem
    {
        public string Id { get; set; } = "";
        public int WeekNumber { get; set; }
        public string Group { get; set; } = "1";
        public LectureKind Kind { get; set; } = LectureKind.Practical;
        public string DayLabel { get; set; } = "";
        public string DateNumeric { get; set; } = "";
        public PlannedLectureStatus Status { get; set; } = PlannedLectureStatus.Scheduled;
        public int? ActiveSessionId { get; set; }

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Group == "الكل" ? "جميع الفئات" : $"الفئة {Group}";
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
        public bool IsEnded { get; set; }
        public List<AttendeeRecord> Attendees { get; set; } = new();

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Group == "الكل" ? "جميع الفئات" : $"الفئة {Group}";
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
        public string GroupLabel => Group == "الكل" ? "جميع الفئات" : $"الفئة {Group}";
        public string QrPayloadJson => $"{{\"s\":{SessionId},\"t\":\"{Token}\",\"e\":{ExpiresAtUnix}}}";
    }

    public class ActiveLectureSummary
    {
        public int SessionId { get; set; }
        public string Group { get; set; } = "1";
        public LectureKind Kind { get; set; } = LectureKind.Practical;
        public int WeekNumber { get; set; }
        public long ExpiresAtUnix { get; set; }

        public string KindArabic => Kind == LectureKind.Practical ? "عملي" : "نظري";
        public string GroupLabel => Group == "الكل" ? "جميع الفئات" : $"الفئة {Group}";
    }

    public class TeacherDashboardViewModel
    {
        public string SubjectName { get; set; } = "تقانات انترنت";
        public string StudyYearLabel { get; set; } = "السنة الثانية";
        public ActiveLectureSummary? ActiveSession { get; set; }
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
}
