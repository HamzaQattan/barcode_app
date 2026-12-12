using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Models;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public class AttendanceController : Controller
    {
        private readonly DemoPortalStore _store;

        public AttendanceController(DemoPortalStore store)
        {
            _store = store;
        }

        private bool IsTeacher => HttpContext.Session.GetString("UserRole") == "Teacher";

        /// <summary>
        /// Read-only lecture history & scanned attendees list.
        /// Manual attendance editing is strictly disabled per system rules.
        /// </summary>
        [HttpGet]
        public IActionResult Index(int? sessionId = null)
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            var sessions = _store.LectureHistory.ToList();
            var selected = sessionId.HasValue
                ? sessions.FirstOrDefault(s => s.SessionId == sessionId.Value) ?? sessions.FirstOrDefault()
                : sessions.FirstOrDefault();

            ViewBag.SelectedSessionId = selected?.SessionId;
            ViewBag.SelectedSession = selected;
            return View(sessions);
        }

        /// <summary>
        /// Full group attendance matrix filtered by study year & group.
        /// </summary>
        [HttpGet]
        public IActionResult Groups(string year = "2", string group = "2")
        {
            if (!IsTeacher) return RedirectToAction("Login", "Account");

            var matrix = _store.BuildGroupMatrix(year, group);
            ViewBag.SubjectName = _store.TeacherSubjectName;
            return View(matrix);
        }
    }
}
