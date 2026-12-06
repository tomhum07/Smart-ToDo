using FirebaseAdmin;
using FirebaseAdmin.Messaging;
using Google.Apis.Auth.OAuth2;
using Microsoft.EntityFrameworkCore;
using SmartTodo.Api.Data;

namespace SmartTodo.Api.Services;

/// <summary>
/// Dịch vụ gửi thông báo đẩy Firebase Cloud Messaging (FCM v1) từ ASP.NET Core Web API.
/// Đọc cấu hình từ biến môi trường FIREBASE_SERVICE_ACCOUNT_JSON trên Render.
/// </summary>
public class FcmPushService
{
    private readonly ILogger<FcmPushService> _logger;
    private readonly bool _isConfigured;

    public bool IsConfigured => _isConfigured;

    public FcmPushService(ILogger<FcmPushService> logger)
    {
        _logger = logger;
        var json = Environment.GetEnvironmentVariable("FIREBASE_SERVICE_ACCOUNT_JSON");
        if (string.IsNullOrWhiteSpace(json))
        {
            _logger.LogInformation("FIREBASE_SERVICE_ACCOUNT_JSON chưa được cấu hình — bỏ qua FCM Push.");
            _isConfigured = false;
            return;
        }

        try
        {
            if (FirebaseApp.DefaultInstance is null)
            {
                FirebaseApp.Create(new AppOptions
                {
                    Credential = GoogleCredential.FromJson(json)
                });
            }
            _isConfigured = true;
            _logger.LogInformation("Firebase Admin SDK (FCM) đã khởi tạo thành công.");
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Không thể khởi tạo Firebase Admin SDK từ FIREBASE_SERVICE_ACCOUNT_JSON.");
            _isConfigured = false;
        }
    }

    /// <summary>
    /// Gửi FCM push tới toàn bộ thiết bị của danh sách [userUids] (tự dọn token đã hết hạn/unregistered).
    /// </summary>
    public async Task SendToUsersAsync(
        AppDbContext db,
        IEnumerable<string> userUids,
        string title,
        string body,
        Dictionary<string, string> data)
    {
        if (!_isConfigured) return;

        var uidList = userUids
            .Where(u => !string.IsNullOrWhiteSpace(u))
            .Distinct()
            .ToList();
        if (uidList.Count == 0) return;

        var tokenEntities = await db.UserDeviceTokens
            .Where(t => uidList.Contains(t.UserUid))
            .ToListAsync();

        var tokens = tokenEntities
            .Select(t => t.FcmToken)
            .Where(t => !string.IsNullOrWhiteSpace(t))
            .Distinct()
            .ToList();
        if (tokens.Count == 0) return;

        try
        {
            var message = new MulticastMessage
            {
                Tokens = tokens,
                Notification = new Notification
                {
                    Title = title,
                    Body = body
                },
                Android = new AndroidConfig
                {
                    Priority = Priority.High,
                    Notification = new AndroidNotification
                    {
                        ChannelId = "smart_todo_reminders_v3",
                        Sound = "default",
                        Priority = NotificationPriority.MAX
                    }
                },
                Data = data
            };

            var response = await FirebaseMessaging.DefaultInstance.SendEachForMulticastAsync(message);
            if (response.FailureCount > 0)
            {
                var invalidTokens = new List<string>();
                for (var i = 0; i < response.Responses.Count; i++)
                {
                    var resp = response.Responses[i];
                    if (!resp.IsSuccess && resp.Exception is FirebaseMessagingException fex &&
                        (fex.MessagingErrorCode == MessagingErrorCode.Unregistered ||
                         fex.MessagingErrorCode == MessagingErrorCode.InvalidArgument))
                    {
                        invalidTokens.Add(tokens[i]);
                    }
                }

                if (invalidTokens.Count > 0)
                {
                    var stale = tokenEntities.Where(e => invalidTokens.Contains(e.FcmToken)).ToList();
                    if (stale.Count > 0)
                    {
                        db.UserDeviceTokens.RemoveRange(stale);
                        await db.SaveChangesAsync();
                    }
                }
            }
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Gửi FCM multicast thất bại (không ảnh hưởng kết quả API).");
        }
    }
}
