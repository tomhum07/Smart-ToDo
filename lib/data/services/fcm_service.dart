import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_constants.dart';
import '../models/workspace_models.dart';
import 'notification_service.dart';

/// Top-level background handler bắt buộc cho Firebase Cloud Messaging khi app ở nền hoặc đã tắt hẳn.
/// Ngoài thông báo đẩy hệ thống do Android tự hiển thị, handler này còn đặt sẵn báo thức cục bộ
/// (AlarmManager) cho hạn chót của công việc / mục lớn nhóm ngay cả khi người dùng chưa mở app.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('FCM background Firebase init bỏ qua: $e');
  }
  await FcmService.handleRemoteDataScheduling(message.data);
}

/// Quản lý Firebase Cloud Messaging (FCM):
/// - Đăng ký & cập nhật FCM token với .NET Backend (`/api/devices/token`)
/// - Nhận push ở foreground/background/terminated
/// - Tự đặt lịch báo thức cục bộ cho hạn chót từ payload FCM
class FcmService {
  FcmService._();

  static final FcmService instance = FcmService._();

  bool _initialized = false;
  String? _activeUserUid;
  String? _lastRegisteredToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;

  Future<void> initialize() async {
    if (_initialized) return;
    if (Firebase.apps.isEmpty) return;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      unawaited(
        messaging
            .requestPermission(alert: true, badge: true, sound: true)
            .timeout(const Duration(seconds: 5))
            .catchError((_) => const NotificationSettings(
                  alert: AppleNotificationSetting.notSupported,
                  announcement: AppleNotificationSetting.notSupported,
                  authorizationStatus: AuthorizationStatus.notDetermined,
                  badge: AppleNotificationSetting.notSupported,
                  carPlay: AppleNotificationSetting.notSupported,
                  criticalAlert: AppleNotificationSetting.notSupported,
                  lockScreen: AppleNotificationSetting.notSupported,
                  notificationCenter: AppleNotificationSetting.notSupported,
                  providesAppNotificationSettings:
                      AppleNotificationSetting.notSupported,
                  showPreviews: AppleShowPreviewSetting.notSupported,
                  sound: AppleNotificationSetting.notSupported,
                  timeSensitive: AppleNotificationSetting.notSupported,
                )),
      );

      _onMessageSub = FirebaseMessaging.onMessage.listen((message) async {
        await handleRemoteDataScheduling(message.data);
        final notif = message.notification;
        final title = notif?.title ?? (message.data['title'] as String?);
        final body = notif?.body ?? '';
        if (title != null && title.isNotEmpty) {
          await NotificationService.instance.showRemotePushNotification(
            title: title,
            body: body.isNotEmpty ? body : 'Bạn có cập nhật mới trong nhóm.',
            payload: message.data['taskId']?.toString() ??
                message.data['scheduleId']?.toString() ??
                'fcm',
          );
        }
      });

      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        final uid = _activeUserUid;
        if (uid != null && uid.isNotEmpty && uid != 'local_guest_user') {
          unawaited(_sendTokenToBackend(userUid: uid, token: newToken));
        }
      });

      _initialized = true;
    } catch (e) {
      debugPrint('Bỏ qua lỗi khởi tạo FcmService: $e');
    }
  }

  /// Đăng ký FCM token hiện tại của thiết bị cho [userUid] lên Backend .NET.
  Future<void> registerTokenForUser(String userUid) async {
    if (userUid.isEmpty || userUid == 'local_guest_user') return;
    if (!ApiConstants.isDotNetConfigured || Firebase.apps.isEmpty) return;

    _activeUserUid = userUid;
    if (!_initialized) {
      await initialize();
    }

    try {
      final token = await FirebaseMessaging.instance
          .getToken()
          .timeout(const Duration(seconds: 10));
      if (token == null || token.isEmpty) return;
      await _sendTokenToBackend(userUid: userUid, token: token);
    } catch (e) {
      debugPrint('Bỏ qua lỗi lấy/đăng ký FCM token: $e');
    }
  }

  /// Gỡ FCM token khỏi Backend khi người dùng đăng xuất.
  Future<void> unregisterCurrentToken() async {
    _activeUserUid = null;
    if (!ApiConstants.isDotNetConfigured) return;

    try {
      var token = _lastRegisteredToken;
      if ((token == null || token.isEmpty) && Firebase.apps.isNotEmpty) {
        token = await FirebaseMessaging.instance
            .getToken()
            .timeout(const Duration(seconds: 5));
      }
      if (token == null || token.isEmpty) return;

      await http
          .delete(Uri.parse(ApiConstants.deleteDeviceTokenUrl(token)))
          .timeout(const Duration(seconds: 10));
      _lastRegisteredToken = null;
    } catch (e) {
      debugPrint('Bỏ qua lỗi gỡ FCM token khi đăng xuất: $e');
    }
  }

  Future<void> _sendTokenToBackend({
    required String userUid,
    required String token,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(ApiConstants.deviceTokenUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userUid': userUid,
              'fcmToken': token,
              'platform': defaultTargetPlatform.name,
            }),
          )
          .timeout(const Duration(seconds: 90));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _lastRegisteredToken = token;
      }
    } catch (e) {
      debugPrint('Bỏ qua lỗi gửi FCM token lên Backend: $e');
    }
  }

  /// Đặt sẵn báo thức cục bộ (AlarmManager) từ payload `data` của FCM (dùng cho cả foreground & background).
  static Future<void> handleRemoteDataScheduling(
    Map<String, dynamic> data,
  ) async {
    if (data.isEmpty) return;
    final type = data['type']?.toString() ?? '';
    final workspaceName = data['workspaceName']?.toString() ?? 'Nhóm';
    final title = data['title']?.toString() ?? '';
    final dueDateMs = int.tryParse(data['dueDate']?.toString() ?? '');

    if (type == 'workspace_task') {
      final taskId = data['taskId']?.toString() ?? '';
      final isCompleted = data['isCompleted']?.toString() == 'true';
      if (taskId.isEmpty) return;

      if (isCompleted || dueDateMs == null) {
        await NotificationService.instance.cancelWorkspaceTaskReminder(taskId);
        return;
      }

      final task = WorkspaceTask(
        id: taskId,
        workspaceId: data['workspaceId']?.toString() ?? '',
        title: title,
        dueDate: dueDateMs,
        assigneeName: data['assigneeName']?.toString(),
        isCompleted: false,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await NotificationService.instance.scheduleWorkspaceTaskReminder(
        task,
        workspaceName: workspaceName,
      );
    } else if (type == 'workspace_schedule') {
      final scheduleId = data['scheduleId']?.toString() ?? '';
      if (scheduleId.isEmpty) return;

      if (dueDateMs == null) {
        await NotificationService.instance
            .cancelScheduleReminder('ws_$scheduleId');
        return;
      }
      final remindBefore =
          int.tryParse(data['remindBeforeMinutes']?.toString() ?? '') ?? 10;
      await NotificationService.instance.scheduleScheduleReminder(
        scheduleId: 'ws_$scheduleId',
        title: title,
        dueDate: dueDateMs,
        remindBeforeMinutes: remindBefore,
        workspaceName: workspaceName,
      );
    }
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _onMessageSub?.cancel();
  }
}
