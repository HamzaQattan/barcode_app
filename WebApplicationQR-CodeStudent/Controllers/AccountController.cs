using Microsoft.AspNetCore.Mvc;
using WebApplicationQR_CodeStudent.Models;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public class AccountController : Controller
    {
        private readonly DemoPortalStore _store;

        public AccountController(DemoPortalStore store)
        {
            _store = store;
        }

        [HttpGet]
        public IActionResult Login(string? roleHint = null)
        {
            var existingRole = HttpContext.Session.GetString("UserRole");
            if (existingRole == "Admin") return RedirectToAction("Index", "Admin");
            if (existingRole == "Teacher") return RedirectToAction("Index", "Dashboard");

            ViewBag.RoleHint = roleHint;
            return View();
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult Login(string identifier, string password)
        {
            var id = (identifier ?? "").Trim();
            var pass = password ?? "";

            if (string.IsNullOrWhiteSpace(id) || string.IsNullOrWhiteSpace(pass))
            {
                ViewBag.Error = "يرجى إدخال اسم المستخدم أو البريد الإلكتروني وكلمة المرور.";
                return View();
            }

            // Admin / Department Head login
            if ((id.Equals(_store.AdminUsername, StringComparison.OrdinalIgnoreCase)
                 || id.Equals(_store.AdminEmail, StringComparison.OrdinalIgnoreCase))
                && pass == _store.AdminPassword)
            {
                HttpContext.Session.SetString("UserRole", "Admin");
                HttpContext.Session.SetString("DisplayName", _store.AdminFullName);
                return RedirectToAction("Index", "Admin");
            }

            // Teacher login (supports username or email)
            if ((id.Equals(_store.TeacherUsername, StringComparison.OrdinalIgnoreCase)
                 || id.Equals(_store.TeacherEmail, StringComparison.OrdinalIgnoreCase))
                && pass == _store.TeacherPassword)
            {
                HttpContext.Session.SetString("UserRole", "Teacher");
                HttpContext.Session.SetString("DisplayName", _store.TeacherFullName);
                return RedirectToAction("Index", "Dashboard");
            }

            ViewBag.Error = "بيانات الدخول غير صحيحة. جرّب حساب المدرّس (teacher / 1234) أو رئيس القسم (admin / 1234).";
            ViewBag.Identifier = id;
            return View();
        }

        [HttpGet]
        public IActionResult Register()
        {
            return View();
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult Register(string fullName, string email, string username, string password, string enrollmentCode)
        {
            var cleanName = (fullName ?? "").Trim();
            var cleanEmail = (email ?? "").Trim();
            var cleanUser = (username ?? "").Trim();
            var cleanCode = (enrollmentCode ?? "").Trim();

            ViewBag.FullName = cleanName;
            ViewBag.Email = cleanEmail;
            ViewBag.Username = cleanUser;
            ViewBag.EnrollmentCode = cleanCode;

            if (string.IsNullOrWhiteSpace(cleanName) || string.IsNullOrWhiteSpace(cleanEmail)
                || string.IsNullOrWhiteSpace(cleanUser) || string.IsNullOrWhiteSpace(password)
                || string.IsNullOrWhiteSpace(cleanCode))
            {
                ViewBag.Error = "يرجى تعبئة جميع الحقول المطلوبة بما فيها رمز الدعوة الصادر عن القسم.";
                return View();
            }

            if (password.Length < 4)
            {
                ViewBag.Error = "يجب أن تتكوّن كلمة المرور من 4 محارف على الأقل.";
                return View();
            }

            var validInvite = _store.InviteCodes.FirstOrDefault(c =>
                c.Code.Equals(cleanCode, StringComparison.OrdinalIgnoreCase) && !c.IsUsed);

            // Also allow the primary demo codes for seamless testing
            var isDemoAllowed = cleanCode.Equals("1215225", StringComparison.OrdinalIgnoreCase)
                                || cleanCode.Equals("DEMO-COURSE-01", StringComparison.OrdinalIgnoreCase);

            if (validInvite == null && !isDemoAllowed)
            {
                ViewBag.Error = "رمز الدعوة غير صالح أو تم استخدامه مسبقاً. الرموز التجريبية المتاحة: DEMO-COURSE-01 أو 1215225.";
                return View();
            }

            if (validInvite != null)
            {
                validInvite.IsUsed = true;
                validInvite.UsedByTeacher = cleanName;
                _store.TeacherSubjectName = validInvite.SubjectName;
            }

            _store.TeacherFullName = cleanName;
            _store.TeacherEmail = cleanEmail;
            _store.TeacherUsername = cleanUser;
            _store.TeacherPassword = password;
            _store.TeacherEnrollmentCode = cleanCode;

            HttpContext.Session.SetString("UserRole", "Teacher");
            HttpContext.Session.SetString("DisplayName", cleanName);
            TempData["SuccessMessage"] = $"تم إنشاء حساب المدرّس وربطه بمادة «{_store.TeacherSubjectName}» بنجاح.";
            return RedirectToAction("Index", "Dashboard");
        }

        [HttpGet]
        public IActionResult ForgotPassword()
        {
            return View();
        }

        [HttpGet]
        public IActionResult Profile()
        {
            var role = HttpContext.Session.GetString("UserRole");
            if (string.IsNullOrEmpty(role)) return RedirectToAction("Login");

            var model = role == "Admin"
                ? new ProfileViewModel
                {
                    Role = "Admin",
                    FullName = _store.AdminFullName,
                    Username = _store.AdminUsername,
                    Email = _store.AdminEmail,
                    SubjectName = "إدارة القسم"
                }
                : new ProfileViewModel
                {
                    Role = "Teacher",
                    FullName = _store.TeacherFullName,
                    Username = _store.TeacherUsername,
                    Email = _store.TeacherEmail,
                    SubjectName = _store.TeacherSubjectName,
                    EnrollmentCodeHint = _store.TeacherEnrollmentCode
                };

            return View(model);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult UpdateName(string fullName)
        {
            var role = HttpContext.Session.GetString("UserRole");
            if (string.IsNullOrEmpty(role)) return RedirectToAction("Login");

            var clean = (fullName ?? "").Trim();
            if (string.IsNullOrWhiteSpace(clean))
            {
                TempData["ErrorMessage"] = "الاسم الكامل مطلوب.";
                return RedirectToAction("Profile");
            }

            if (role == "Admin") _store.AdminFullName = clean;
            else _store.TeacherFullName = clean;

            HttpContext.Session.SetString("DisplayName", clean);
            TempData["SuccessMessage"] = "تم تحديث الاسم بنجاح.";
            return RedirectToAction("Profile");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult UpdateCredentials(string currentPassword, string? enrollmentCode, string newEmail, string? newPassword)
        {
            var role = HttpContext.Session.GetString("UserRole");
            if (string.IsNullOrEmpty(role)) return RedirectToAction("Login");

            if (role == "Teacher")
            {
                if (currentPassword != _store.TeacherPassword)
                {
                    TempData["ErrorMessage"] = "كلمة المرور الحالية غير صحيحة.";
                    return RedirectToAction("Profile");
                }
                if (!string.Equals((enrollmentCode ?? "").Trim(), _store.TeacherEnrollmentCode, StringComparison.OrdinalIgnoreCase))
                {
                    TempData["ErrorMessage"] = "تعديل بيانات الدخول يتطلب إدخال رمز الدعوة الأصلي الصحيح.";
                    return RedirectToAction("Profile");
                }
                if (!string.IsNullOrWhiteSpace(newEmail)) _store.TeacherEmail = newEmail.Trim();
                if (!string.IsNullOrWhiteSpace(newPassword)) _store.TeacherPassword = newPassword;
            }
            else
            {
                if (currentPassword != _store.AdminPassword)
                {
                    TempData["ErrorMessage"] = "كلمة المرور الحالية غير صحيحة.";
                    return RedirectToAction("Profile");
                }
                if (!string.IsNullOrWhiteSpace(newEmail)) _store.AdminEmail = newEmail.Trim();
                if (!string.IsNullOrWhiteSpace(newPassword)) _store.AdminPassword = newPassword;
            }

            TempData["SuccessMessage"] = "تم تحديث بيانات الدخول بنجاح.";
            return RedirectToAction("Profile");
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public IActionResult Logout()
        {
            HttpContext.Session.Clear();
            return RedirectToAction("Index", "Home");
        }
    }
}
