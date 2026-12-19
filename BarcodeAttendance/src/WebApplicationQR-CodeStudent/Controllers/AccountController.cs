using System.Security.Claims;
using BarcodeAttendance.Data;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Services;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public class AccountController : PortalControllerBase
    {
        private readonly PortalService _portal;

        public AccountController(PortalService portal)
        {
            _portal = portal;
        }

        private async Task SignInAsync(BarcodeAttendance.Data.User user)
        {
            var claims = new List<Claim>
            {
                new(ClaimTypes.NameIdentifier, user.Id.ToString()),
                new(ClaimTypes.Name, user.FullName),
                new(ClaimTypes.Role, user.Role.ToString())
            };
            var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
            await HttpContext.SignInAsync(
                CookieAuthenticationDefaults.AuthenticationScheme,
                new ClaimsPrincipal(identity),
                new AuthenticationProperties { IsPersistent = false });
        }

        [HttpGet]
        public IActionResult Login()
        {
            if (User.IsInRole("Admin")) return RedirectToAction("Index", "Admin");
            if (User.IsInRole("Teacher")) return RedirectToAction("Index", "Dashboard");

            return View();
        }

        private bool WantsJson()
        {
            if (string.Equals(Request.Headers["X-Requested-With"], "XMLHttpRequest", StringComparison.OrdinalIgnoreCase))
                return true;
            var accept = Request.Headers.Accept.ToString();
            return accept.Contains("application/json", StringComparison.OrdinalIgnoreCase)
                && !accept.Contains("text/html", StringComparison.OrdinalIgnoreCase);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Login(string identifier, string password, CancellationToken ct)
        {
            var id = (identifier ?? "").Trim();
            var pass = password ?? "";
            var wantsJson = WantsJson();

            if (string.IsNullOrWhiteSpace(id) || string.IsNullOrWhiteSpace(pass))
            {
                const string missingMsg = "يرجى إدخال اسم المستخدم أو البريد الإلكتروني وكلمة المرور.";
                if (wantsJson) return BadRequest(new { ok = false, error = missingMsg });
                ViewBag.Error = missingMsg;
                return View();
            }

            var user = await _portal.AuthenticateAsync(id, pass, ct);
            if (user == null)
            {
                const string invalidMsg = "بيانات الدخول غير صحيحة.";
                if (wantsJson) return Unauthorized(new { ok = false, error = invalidMsg });
                ViewBag.Error = invalidMsg;
                ViewBag.Identifier = id;
                return View();
            }

            await SignInAsync(user);
            var redirectUrl = user.Role == UserRole.Admin
                ? Url.Action("Index", "Admin") ?? "/Admin"
                : Url.Action("Index", "Dashboard") ?? "/Dashboard";

            if (wantsJson)
            {
                return Ok(new
                {
                    ok = true,
                    fullName = user.FullName,
                    role = user.Role.ToString(),
                    roleLabel = user.Role == UserRole.Admin ? "رئيس القسم" : "المدرّس",
                    redirectUrl
                });
            }

            return LocalRedirect(redirectUrl);
        }

        [HttpGet]
        public IActionResult Register()
        {
            return View();
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Register(string fullName, string email, string username, string password, string enrollmentCode, CancellationToken ct)
        {
            var cleanName = (fullName ?? "").Trim();
            var cleanEmail = (email ?? "").Trim();
            var cleanUser = (username ?? "").Trim();
            var cleanCode = (enrollmentCode ?? "").Trim();
            var wantsJson = WantsJson();

            ViewBag.FullName = cleanName;
            ViewBag.Email = cleanEmail;
            ViewBag.Username = cleanUser;
            ViewBag.EnrollmentCode = cleanCode;

            if (string.IsNullOrWhiteSpace(cleanName) || string.IsNullOrWhiteSpace(cleanEmail)
                || string.IsNullOrWhiteSpace(cleanUser) || string.IsNullOrWhiteSpace(password)
                || string.IsNullOrWhiteSpace(cleanCode))
            {
                const string missingMsg = "يرجى تعبئة جميع الحقول المطلوبة بما فيها رمز الدعوة الصادر عن القسم.";
                if (wantsJson) return BadRequest(new { ok = false, error = missingMsg });
                ViewBag.Error = missingMsg;
                return View();
            }

            var (user, error, subjectName) = await _portal.RegisterTeacherAsync(cleanName, cleanEmail, cleanUser, password, cleanCode, ct);
            if (user == null)
            {
                var errMsg = error ?? "تعذّر إنشاء الحساب. تحقق من البيانات المدخلة.";
                if (wantsJson) return BadRequest(new { ok = false, error = errMsg });
                ViewBag.Error = errMsg;
                return View();
            }

            await SignInAsync(user);
            var redirectUrl = Url.Action("Index", "Dashboard") ?? "/Dashboard";
            TempData["SuccessMessage"] = $"تم إنشاء حساب المدرّس وربطه بمادة «{subjectName}» بنجاح.";

            if (wantsJson)
            {
                return Ok(new
                {
                    ok = true,
                    fullName = user.FullName,
                    subjectName = subjectName ?? "",
                    roleLabel = "المدرّس",
                    redirectUrl
                });
            }

            return LocalRedirect(redirectUrl);
        }

        [HttpGet]
        public IActionResult ForgotPassword()
        {
            return View();
        }

        [Authorize]
        [HttpGet]
        public async Task<IActionResult> Profile(CancellationToken ct)
        {
            return View(await _portal.GetProfileAsync(CurrentUserId, ct));
        }

        [Authorize]
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> UpdateName(string fullName, CancellationToken ct)
        {
            var clean = (fullName ?? "").Trim();
            if (string.IsNullOrWhiteSpace(clean))
            {
                TempData["ErrorMessage"] = "الاسم الكامل مطلوب.";
                return RedirectToAction("Profile");
            }

            var user = await _portal.UpdateNameAsync(CurrentUserId, clean, ct);
            await SignInAsync(user); // refresh the name stored in the cookie
            TempData["SuccessMessage"] = "تم تحديث الاسم بنجاح.";
            return RedirectToAction("Profile");
        }

        [Authorize]
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> UpdateCredentials(string currentPassword, string? enrollmentCode, string newEmail, string? newPassword, CancellationToken ct)
        {
            var error = await _portal.UpdateCredentialsAsync(CurrentUserId, currentPassword ?? "", enrollmentCode, newEmail, newPassword, ct);
            if (error != null) TempData["ErrorMessage"] = error;
            else TempData["SuccessMessage"] = "تم تحديث بيانات الدخول بنجاح.";
            return RedirectToAction("Profile");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Logout()
        {
            await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
            return RedirectToAction("Index", "Home");
        }
    }
}
