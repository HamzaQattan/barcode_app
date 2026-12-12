using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Models;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public class AdminController : Controller
    {
        private readonly DemoPortalStore _store;

        public AdminController(DemoPortalStore store)
        {
            _store = store;
        }

        private bool IsAdmin => HttpContext.Session.GetString("UserRole") == "Admin";

        [HttpGet]
        public IActionResult Index()
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            ViewBag.SubjectsCount = _store.Subjects.Count;
            ViewBag.AvailableInvitesCount = _store.InviteCodes.Count(c => !c.IsUsed);
            ViewBag.StudentsCount = _store.Students.Count;
            ViewBag.BoundDevicesCount = _store.Students.Count(s => !string.IsNullOrEmpty(s.BoundDeviceId));
            ViewBag.ActiveWeek = _store.SemesterSettings.ActiveWeek;
            ViewBag.TotalWeeks = _store.SemesterSettings.WeeksCount;
            return View();
        }

        [HttpGet]
        public IActionResult Subjects()
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            ViewBag.InviteCodes = _store.InviteCodes.ToList();
            return View(_store.Subjects.ToList());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult AddSubject(string name, int studyYear, int teacherSeatQuota, int practicalPerWeek, int theoreticalPerWeek)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            if (string.IsNullOrWhiteSpace(name))
            {
                TempData["ErrorMessage"] = "يرجى إدخال اسم المادة.";
                return RedirectToAction("Subjects");
            }

            var sub = _store.AddSubject(name, studyYear, teacherSeatQuota, practicalPerWeek, theoreticalPerWeek);
            TempData["SuccessMessage"] = $"تمت إضافة مادة «{sub.Name}» وإصدار رمز دعوة أولي لها.";
            return RedirectToAction("Subjects");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult IssueInvite(int subjectId, string roleLabel)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            var created = _store.IssueInviteCode(subjectId, roleLabel);
            if (created != null)
            {
                TempData["SuccessMessage"] = $"تم إصدار رمز الدعوة الجديد: {created.Code}";
            }
            return RedirectToAction("Subjects");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult ReissueInvite(int inviteId)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            var updated = _store.ReissueInviteCode(inviteId);
            if (updated != null)
            {
                TempData["SuccessMessage"] = $"تمت إعادة إصدار رمز الدعوة: {updated.Code}";
            }
            return RedirectToAction("Subjects");
        }

        [HttpGet]
        public IActionResult Students(int? year = null, string? group = null)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            var list = _store.Students.AsEnumerable();
            if (year.HasValue && year.Value > 0) list = list.Where(s => s.StudyYear == year.Value);
            if (!string.IsNullOrWhiteSpace(group)) list = list.Where(s => s.Group == group.Trim());

            ViewBag.SelectedYear = year;
            ViewBag.SelectedGroup = group ?? "";
            ViewBag.Subjects = _store.Subjects.ToList();
            return View(list.ToList());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult AddStudent(string universityNumber, string fullName, int studyYear, string group, bool isCarryover, string scopeMode, List<int>? subjectIds)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            if (!_store.AddStudent(universityNumber, fullName, studyYear, group, isCarryover, scopeMode, subjectIds))
            {
                TempData["ErrorMessage"] = "تعذّرت الإضافة — تأكد من تعبئة الرقم الجامعي والاسم وعدم تكرار الرقم الجامعي.";
                return RedirectToAction("Students");
            }

            TempData["SuccessMessage"] = $"تمت إضافة الطالب «{fullName.Trim()}» إلى الكشف الرسمي.";
            return RedirectToAction("Students");
        }

        [HttpGet]
        public IActionResult Semester()
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            ViewBag.Subjects = _store.Subjects.ToList();
            return View(_store.SemesterSettings);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult UpdateSemester(string firstSunday, int weeksCount, int activeWeek)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            if (!DateOnly.TryParse(firstSunday, out var parsedDate))
            {
                TempData["ErrorMessage"] = "تنسيق تاريخ بداية الفصل غير صالح.";
                return RedirectToAction("Semester");
            }

            if (parsedDate.DayOfWeek != DayOfWeek.Sunday)
            {
                TempData["ErrorMessage"] = "يجب أن يكون تاريخ بداية الفصل الدراسي يوم أحد (Sunday) وفق قواعد الجدولة.";
                return RedirectToAction("Semester");
            }

            _store.SemesterSettings.FirstSunday = parsedDate;
            _store.SemesterSettings.WeeksCount = Math.Clamp(weeksCount, 4, 20);
            _store.SemesterSettings.ActiveWeek = Math.Clamp(activeWeek, 1, _store.SemesterSettings.WeeksCount);
            TempData["SuccessMessage"] = "تم حفظ إعدادات الفصل الدراسي (أيام الدوام: الأحد – الخميس).";
            return RedirectToAction("Semester");
        }

        [HttpGet]
        public IActionResult Devices(string? query = null)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            var q = (query ?? "").Trim();
            var list = _store.Students.AsEnumerable();
            if (!string.IsNullOrWhiteSpace(q))
            {
                list = list.Where(s =>
                    s.UniversityNumber.Contains(q, StringComparison.OrdinalIgnoreCase)
                    || s.FullName.Contains(q, StringComparison.OrdinalIgnoreCase));
            }

            ViewBag.Query = q;
            return View(list.ToList());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult UnbindDevice(string universityNumber)
        {
            if (!IsAdmin) return RedirectToAction("Login", "Account", new { roleHint = "admin" });

            if (_store.UnbindStudentDevice(universityNumber))
            {
                TempData["SuccessMessage"] = $"تم فك ربط الجهاز وإلغاء الجلسات السابقة للرقم الجامعي {universityNumber}.";
            }
            else
            {
                TempData["ErrorMessage"] = "لم يتم العثور على الطالب المطلوب.";
            }
            return RedirectToAction("Devices");
        }
    }
}
