using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Services;

namespace WebApplicationQR_CodeStudent.Controllers
{
    [Authorize(Roles = "Teacher")]
    public class AttendanceController : PortalControllerBase
    {
        private readonly PortalService _portal;

        public AttendanceController(PortalService portal)
        {
            _portal = portal;
        }

        /// <summary>
        /// Read-only lecture history and scanned attendees list.
        /// Manual attendance editing is strictly disabled per system rules.
        /// </summary>
        [HttpGet]
        public async Task<IActionResult> Index(int? sessionId = null, CancellationToken ct = default)
        {
            var sessions = await _portal.GetHistoryAsync(CurrentUserId, ct);
            var selected = sessionId.HasValue
                ? sessions.FirstOrDefault(s => s.SessionId == sessionId.Value) ?? sessions.FirstOrDefault()
                : sessions.FirstOrDefault();

            ViewBag.SelectedSessionId = selected?.SessionId;
            ViewBag.SelectedSession = selected;
            return View(sessions);
        }

        /// <summary>Group attendance table for a study year and group (the same table the mobile app shows).</summary>
        [HttpGet]
        public async Task<IActionResult> Groups(string year = "2", string group = "2", CancellationToken ct = default)
        {
            var matrix = await _portal.BuildGroupMatrixAsync(CurrentUserId, year, group, ct);
            ViewBag.SubjectName = await _portal.GetSubjectNameAsync(CurrentUserId, ct);
            return View(matrix);
        }
    }
}
