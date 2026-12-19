using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Services;

namespace WebApplicationQR_CodeStudent.Controllers
{
    [Authorize(Roles = "Teacher")]
    public class DashboardController : PortalControllerBase
    {
        private readonly PortalService _portal;

        public DashboardController(PortalService portal)
        {
            _portal = portal;
        }

        public async Task<IActionResult> Index(CancellationToken ct)
        {
            try
            {
                return View(await _portal.BuildDashboardAsync(CurrentUserId, ct));
            }
            catch (DomainException ex)
            {
                TempData["ErrorMessage"] = DomainMessages.Arabic(ex.Code);
                return RedirectToAction("Index", "Home");
            }
        }

        /// <summary>
        /// Shows a running lecture (sessionId), the "other lecture" selector (mode=other), or starts a planned
        /// lecture (the existing "start" links) and redirects to the running lecture so a page refresh never starts a second one.
        /// </summary>
        [HttpGet]
        public async Task<IActionResult> Lecture(string mode = "default", string? lectureId = null, string? group = null, string? kind = null, int? sessionId = null, CancellationToken ct = default)
        {
            try
            {
                if (sessionId.HasValue)
                    return View(await _portal.GetLectureViewAsync(CurrentUserId, sessionId.Value, ct));

                if (string.Equals(mode, "other", StringComparison.OrdinalIgnoreCase))
                    return View(await _portal.GetOtherSelectorAsync(CurrentUserId, group, kind, ct));

                var startedId = await _portal.StartDefaultAsync(CurrentUserId, lectureId, ct);
                return RedirectToAction(nameof(Lecture), new { sessionId = startedId });
            }
            catch (DomainException ex)
            {
                TempData["ErrorMessage"] = DomainMessages.Arabic(ex.Code);
                return RedirectToAction("Index");
            }
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> StartOtherLecture(string group, string kind, CancellationToken ct)
        {
            try
            {
                var startedId = await _portal.StartOtherAsync(CurrentUserId, kind, group, ct);
                return RedirectToAction(nameof(Lecture), new { sessionId = startedId });
            }
            catch (DomainException ex)
            {
                TempData["ErrorMessage"] = DomainMessages.Arabic(ex.Code);
                return RedirectToAction("Index");
            }
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> SkipPlanned(string lectureId, string returnTo = "Index", CancellationToken ct = default)
        {
            try
            {
                await _portal.SkipAsync(CurrentUserId, lectureId, ct);
                TempData["SuccessMessage"] = "تم تخطي المحاضرة المجدولة وتحديث الجدول.";
            }
            catch (DomainException ex)
            {
                TempData["ErrorMessage"] = DomainMessages.Arabic(ex.Code);
            }

            return returnTo == "Semester"
                ? RedirectToAction("Semester")
                : RedirectToAction("Index");
        }

        [HttpGet]
        public async Task<IActionResult> Semester(CancellationToken ct)
        {
            var page = await _portal.GetSemesterPageAsync(CurrentUserId, ct);
            ViewBag.SubjectName = page.SubjectName;
            ViewBag.ActiveWeek = page.ActiveWeek;
            ViewBag.StudyDays = "الأحد – الخميس";
            ViewBag.FirstSunday = page.FirstSunday;
            return View(page.Items);
        }

        [HttpGet]
        public async Task<IActionResult> Visits(CancellationToken ct)
        {
            return View(await _portal.GetVisitsAsync(CurrentUserId, ct));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> VisitDecision(int id, bool accept, CancellationToken ct)
        {
            try
            {
                await _portal.DecideVisitAsync(CurrentUserId, id, accept, ct);
                TempData["SuccessMessage"] = accept
                    ? "تم قبول طلب الحضور من فئة أخرى."
                    : "تم رفض طلب الحضور من فئة أخرى.";
            }
            catch (DomainException ex)
            {
                TempData["ErrorMessage"] = DomainMessages.Arabic(ex.Code);
            }
            return RedirectToAction("Visits");
        }

        // ───────────── QR studio buttons (called with fetch) ─────────────

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> RenewQr(int sessionId, CancellationToken ct)
        {
            try
            {
                var (token, expiresAtUnix) = await _portal.RenewAsync(CurrentUserId, sessionId, ct);
                return Json(new { token, expiresAtUnix });
            }
            catch (DomainException ex)
            {
                return StatusCode(ex.Status, new { code = ex.Code, message = DomainMessages.Arabic(ex.Code) });
            }
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> EndLecture(int sessionId, CancellationToken ct)
        {
            try
            {
                await _portal.EndAsync(CurrentUserId, sessionId, ct);
                return Json(new { ended = true });
            }
            catch (DomainException ex)
            {
                return StatusCode(ex.Status, new { code = ex.Code, message = DomainMessages.Arabic(ex.Code) });
            }
        }

        [HttpGet]
        public async Task<IActionResult> LectureAttendees(int sessionId, CancellationToken ct)
        {
            try
            {
                var (ended, attendees) = await _portal.GetAttendeesAsync(CurrentUserId, sessionId, ct);
                return Json(new
                {
                    ended,
                    attendees = attendees.Select(a => new { name = a.StudentName, number = a.UniversityNumber, at = a.ScannedAt, visitor = a.IsVisitor })
                });
            }
            catch (DomainException ex)
            {
                return StatusCode(ex.Status, new { code = ex.Code });
            }
        }
    }
}
