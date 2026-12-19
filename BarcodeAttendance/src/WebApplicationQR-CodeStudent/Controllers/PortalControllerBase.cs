using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;

namespace WebApplicationQR_CodeStudent.Controllers
{
    public abstract class PortalControllerBase : Controller
    {
        /// <summary>Id of the signed-in user (from the authentication cookie).</summary>
        protected int CurrentUserId => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    }
}
