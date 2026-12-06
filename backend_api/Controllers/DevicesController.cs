using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SmartTodo.Api.Data;
using SmartTodo.Api.Models;

namespace SmartTodo.Api.Controllers;

public record RegisterDeviceTokenRequest(
    string UserUid,
    string FcmToken,
    string? Platform = "android"
);

[ApiController]
[Route("api/[controller]")]
public class DevicesController(AppDbContext db) : ControllerBase
{
    /// <summary>
    /// Đăng ký hoặc cập nhật FCM token của thiết bị cho người dùng hiện tại.
    /// </summary>
    [HttpPost("token")]
    public async Task<IActionResult> RegisterToken([FromBody] RegisterDeviceTokenRequest req)
    {
        var uid = (req.UserUid ?? string.Empty).Trim();
        var token = (req.FcmToken ?? string.Empty).Trim();
        if (string.IsNullOrEmpty(uid) || string.IsNullOrEmpty(token))
        {
            return BadRequest(new { message = "Thiếu userUid hoặc fcmToken." });
        }

        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var existing = await db.UserDeviceTokens
            .FirstOrDefaultAsync(t => t.FcmToken == token);

        if (existing is null)
        {
            db.UserDeviceTokens.Add(new UserDeviceToken
            {
                UserUid = uid,
                FcmToken = token,
                Platform = string.IsNullOrWhiteSpace(req.Platform) ? "android" : req.Platform.Trim(),
                UpdatedAt = now
            });
        }
        else
        {
            existing.UserUid = uid;
            existing.Platform = string.IsNullOrWhiteSpace(req.Platform) ? existing.Platform : req.Platform.Trim();
            existing.UpdatedAt = now;
        }

        await db.SaveChangesAsync();
        return Ok(new { status = "registered" });
    }

    /// <summary>
    /// Gỡ FCM token khi người dùng đăng xuất để tránh nhận nhầm thông báo tài khoản cũ.
    /// </summary>
    [HttpDelete("token")]
    public async Task<IActionResult> UnregisterToken([FromQuery] string? fcmToken)
    {
        var token = (fcmToken ?? string.Empty).Trim();
        if (string.IsNullOrEmpty(token)) return NoContent();

        var existing = await db.UserDeviceTokens
            .FirstOrDefaultAsync(t => t.FcmToken == token);
        if (existing is not null)
        {
            db.UserDeviceTokens.Remove(existing);
            await db.SaveChangesAsync();
        }
        return NoContent();
    }
}
