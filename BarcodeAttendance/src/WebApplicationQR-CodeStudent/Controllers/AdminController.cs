using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Services;

namespace WebApplicationQR_CodeStudent.Controllers
{
    [Authorize(Roles = "Admin")]
    public class AdminController : PortalControllerBase
    {
        private readonly AdminService _admin;

        public AdminController(AdminService admin)
        {
            _admin = admin;
        }

        [HttpGet]
        public async Task<IActionResult> Index(CancellationToken ct)
        {
            var s = await _admin.GetSummaryAsync(ct);
            ViewBag.SubjectsCount = s.Subjects;
            ViewBag.AvailableInvitesCount = s.AvailableInvites;
            ViewBag.StudentsCount = s.Students;
            ViewBag.BoundDevicesCount = s.BoundDevices;
            ViewBag.ActiveWeek = s.ActiveWeek;
            ViewBag.TotalWeeks = s.TotalWeeks;
            return View();
        }

        [HttpGet]
        public async Task<IActionResult> Subjects(CancellationToken ct)
        {
            ViewBag.InviteCodes = await _admin.GetInvitesAsync(ct);
            return View(await _admin.GetSubjectsAsync(ct));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> AddSubject(string name, int studyYear, int teacherSeatQuota, int practicalPerWeek, int theoreticalPerWeek, CancellationToken ct)
        {
            if (string.IsNullOrWhiteSpace(name))
            {
                TempData["ErrorMessage"] = "يرجى إدخال اسم المادة.";
                return RedirectToAction("Subjects");
            }

            var (subject, code) = await _admin.AddSubjectAsync(name, studyYear, teacherSeatQuota, practicalPerWeek, theoreticalPerWeek, ct);
            TempData["SuccessMessage"] = $"تمت إضافة مادة «{subject.Name}» وإصدار رمز دعوة أولي لها: {code}";
            return RedirectToAction("Subjects");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> IssueInvite(int subjectId, string roleLabel, CancellationToken ct)
        {
            var (code, error) = await _admin.IssueInviteAsync(subjectId, roleLabel, ct);
            if (code != null) TempData["SuccessMessage"] = $"تم إصدار رمز الدعوة الجديد: {code}";
            else TempData["ErrorMessage"] = error;
            return RedirectToAction("Subjects");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ReissueInvite(int inviteId, CancellationToken ct)
        {
            var (code, error) = await _admin.ReissueInviteAsync(inviteId, ct);
            if (code != null) TempData["SuccessMessage"] = $"تمت إعادة إصدار رمز الدعوة: {code}";
            else TempData["ErrorMessage"] = error;
            return RedirectToAction("Subjects");
        }

        [HttpGet]
        public async Task<IActionResult> Students(int? year = null, string? group = null, CancellationToken ct = default)
        {
            ViewBag.SelectedYear = year;
            ViewBag.SelectedGroup = group ?? "";
            ViewBag.Subjects = await _admin.GetSubjectsAsync(ct);
            return View(await _admin.GetStudentsAsync(year, group, null, ct));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> AddStudent(string universityNumber, string fullName, int studyYear, string group, bool isCarryover, string scopeMode, List<int>? subjectIds, CancellationToken ct)
        {
            if (!await _admin.AddStudentAsync(universityNumber, fullName, studyYear, group, isCarryover, scopeMode, subjectIds, ct))
            {
                TempData["ErrorMessage"] = "تعذّرت الإضافة — تأكد من تعبئة الرقم الجامعي والاسم وعدم تكرار الرقم الجامعي.";
                return RedirectToAction("Students");
            }

            TempData["SuccessMessage"] = $"تمت إضافة الطالب «{fullName.Trim()}» إلى الكشف الرسمي.";
            return RedirectToAction("Students");
        }

        [HttpGet]
        public async Task<IActionResult> Semester(CancellationToken ct)
        {
            ViewBag.Subjects = await _admin.GetSubjectsAsync(ct);
            return View(await _admin.GetSemesterAsync(ct));
        }

        /// <summary>The "active week" is calculated from the dates, so the posted activeWeek value is ignored.</summary>
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> UpdateSemester(string firstSunday, int weeksCount, int activeWeek, CancellationToken ct)
        {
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

            await _admin.UpdateSemesterAsync(parsedDate, weeksCount, ct);
            TempData["SuccessMessage"] = "تم حفظ إعدادات الفصل الدراسي (أيام الدوام: الأحد – الخميس) وتحديث جداول المواد.";
            return RedirectToAction("Semester");
        }

        [HttpGet]
        public async Task<IActionResult> Devices(string? query = null, CancellationToken ct = default)
        {
            var q = (query ?? "").Trim();
            ViewBag.Query = q;
            return View(await _admin.GetStudentsAsync(null, null, q, ct));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> UnbindDevice(string universityNumber, CancellationToken ct)
        {
            if (await _admin.UnbindDeviceAsync(universityNumber, ct))
                TempData["SuccessMessage"] = $"تم فك ربط الجهاز وإلغاء الجلسات السابقة للرقم الجامعي {universityNumber}.";
            else
                TempData["ErrorMessage"] = "لم يتم العثور على الطالب المطلوب.";
            return RedirectToAction("Devices");
        }
    }
}
