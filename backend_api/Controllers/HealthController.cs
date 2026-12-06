using Microsoft.AspNetCore.Mvc;
using SmartTodo.Api.Data;
using SmartTodo.Api.Services;

namespace SmartTodo.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class HealthController(AppDbContext db, FcmPushService fcm) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get()
    {
        var canConnect = await db.Database.CanConnectAsync();
        return Ok(new
        {
            status = "ok",
            database = canConnect ? "connected" : "disconnected",
            fcmConfigured = fcm.IsConfigured,
            provider = db.Database.ProviderName,
            timestampUtc = DateTimeOffset.UtcNow
        });
    }
}
