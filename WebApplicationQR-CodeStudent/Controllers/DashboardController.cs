using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Models;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public class DashboardController : Controller
    {
        private readonly DemoPortalStore _store;

        public DashboardController(DemoPortalStore store)
        {
            _store = store;
        }

        private bool IsTeacher => HttpContext.Session.GetString("UserRole") == "Teacher";

        public IActionResult Index()
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            var model = new TeacherDashboardViewModel
            {
                SubjectName = _store.TeacherSubjectName,
                StudyYearLabel = "السنة الثانية",
                NextPlannedLecture = _store.GetNextPlannedLecture(),
                PendingVisitsCount = _store.PendingVisits.Count,
                CompletedLecturesCount = _store.LectureHistory.Count,
                ActiveWeekNumber = _store.SemesterSettings.ActiveWeek,
                TotalWeeks = _store.SemesterSettings.WeeksCount
            };

            return View(model);
        }

        [HttpGet]
        public IActionResult Lecture(string mode = "default", string? lectureId = null, string? group = null, string? kind = null)
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            if (string.Equals(mode, "other", StringComparison.OrdinalIgnoreCase))
            {
                // Show quick selector for "محاضرة أخرى" with automatic earliest-slot schedule matching
                var vm = new ActiveLectureViewModel
                {
                    SubjectName = _store.TeacherSubjectName,
                    Mode = "other",
                    IsStarted = false,
                    Group = string.IsNullOrWhiteSpace(group) ? "2" : group,
                    Kind = string.Equals(kind, "Theoretical", StringComparison.OrdinalIgnoreCase)
                        ? LectureKind.Theoretical
                        : LectureKind.Practical,
                    ScheduledSlots = _store.PlannedLectures
                        .Where(l => l.Status == PlannedLectureStatus.Scheduled)
                        .OrderBy(l => l.WeekNumber)
                        .ToList()
                };
                return View(vm);
            }

            // Default lecture starts immediately on the active QR studio
            var started = _store.StartLecture("default", group, kind, lectureId);
            return View(started);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult StartOtherLecture(string group, string kind)
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            var started = _store.StartLecture("other", group, kind, null);
            return View("Lecture", started);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult SkipPlanned(string lectureId, string returnTo = "Index")
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            if (_store.SkipPlannedLecture(lectureId))
            {
                TempData["SuccessMessage"] = "تم تخطي المحاضرة المجدولة وتحديث الجدول.";
            }

            return returnTo == "Semester"
                ? RedirectToAction("Semester")
                : RedirectToAction("Index");
        }

        [HttpGet]
        public IActionResult Semester()
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            ViewBag.SubjectName = _store.TeacherSubjectName;
            ViewBag.ActiveWeek = _store.SemesterSettings.ActiveWeek;
            ViewBag.StudyDays = _store.SemesterSettings.StudyDaysSummary;
            ViewBag.FirstSunday = _store.SemesterSettings.FirstSunday.ToString("yyyy/MM/dd", System.Globalization.CultureInfo.InvariantCulture);

            return View(_store.PlannedLectures.OrderBy(l => l.WeekNumber).ToList());
        }

        [HttpGet]
        public IActionResult Visits()
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");
            return View(_store.PendingVisits.ToList());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult VisitDecision(int id, bool accept)
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            if (_store.HandleVisitDecision(id, accept))
            {
                TempData["SuccessMessage"] = accept
                    ? "تم قبول طلب الحضور من فئة أخرى."
                    : "تم رفض طلب الحضور من فئة أخرى.";
            }
            return RedirectToAction("Visits");
        }
    }
}
