import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../data/models/schedule_model.dart';
import '../data/models/workspace_models.dart';
import '../data/remote/supabase_storage_service.dart';
import '../data/remote/workspace_api_service.dart';
import '../data/services/notification_service.dart';
import 'schedule_provider.dart';

/// Quản lý trạng thái Không gian Chia sẻ Nhóm (Shared Workspace) kết nối .NET Web API,
/// hỗ trợ đồng bộ Realtime (Firebase Realtime DB signal + polling dự phòng) và thông báo hạn chót việc nhóm.
class WorkspaceProvider extends ChangeNotifier {
  final WorkspaceApiService _api;
  final NotificationService _notifications;
  final SupabaseStorageService _storage;

  List<WorkspaceSummary> _workspaces = [];
  final Map<String, WorkspaceOverview> _overviewCache = {};
  final Map<String, String> _overviewSignatures = {};
  final Map<String, Set<String>> _knownTaskIdsByWorkspace = {};
  final Map<String, Set<String>> _knownScheduleIdsByWorkspace = {};
  final Map<String, int> _taskRemindMinutes = {};
  final Map<String, String> _scheduledTaskSignatures = {};
  final Map<String, String> _scheduledScheduleSignatures = {};

  WorkspaceOverview? _activeOverview;
  bool _isLoading = false;
  bool _isLoadingWorkspaces = false;
  String? _errorMessage;
  String? _removedWorkspaceNotice;

  String? _currentUserUid;
  String? _realtimeWorkspaceId;
  bool _isRealtimeActive = false;
  bool _isRefreshingSilently = false;
  Timer? _pollingTimer;
  StreamSubscription<DatabaseEvent>? _rtdbSignalSub;
  int _lastSignalTimestamp = 0;

  WorkspaceProvider({
    WorkspaceApiService? api,
    NotificationService? notifications,
    SupabaseStorageService? storage,
  })  : _api = api ?? WorkspaceApiService(),
        _notifications = notifications ?? NotificationService.instance,
        _storage = storage ?? SupabaseStorageService() {
    unawaited(_restoreTaskRemindMinutes());
  }

  static const String _remindMinutesCacheKey = 'ws_task_remind_minutes_v1';

  int remindBeforeMinutesForTask(String taskId) =>
      _taskRemindMinutes[taskId] ?? 10;

  Future<void> _restoreTaskRemindMinutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_remindMinutesCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in decoded.entries) {
        final mins = (entry.value as num?)?.toInt();
        if (mins != null) {
          _taskRemindMinutes[entry.key] = mins;
        }
      }
    } catch (e) {
      debugPrint('Bỏ qua lỗi đọc cấu hình nhắc trước việc nhóm: $e');
    }
  }

  Future<void> _saveTaskRemindMinutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _remindMinutesCacheKey,
        jsonEncode(_taskRemindMinutes),
      );
    } catch (e) {
      debugPrint('Bỏ qua lỗi lưu cấu hình nhắc trước việc nhóm: $e');
    }
  }

  List<WorkspaceSummary> get workspaces => List.unmodifiable(_workspaces);
  Map<String, WorkspaceOverview> get overviewCache =>
      Map.unmodifiable(_overviewCache);
  WorkspaceOverview? get activeOverview => _activeOverview;
  bool get isLoading => _isLoading;
  bool get isLoadingWorkspaces => _isLoadingWorkspaces;
  String? get errorMessage => _errorMessage;
  String? get removedWorkspaceNotice => _removedWorkspaceNotice;
  bool get isConfigured => ApiConstants.isDotNetConfigured;
  bool get isRealtimeActive => _isRealtimeActive;

  String? consumeRemovedWorkspaceNotice() {
    final msg = _removedWorkspaceNotice;
    _removedWorkspaceNotice = null;
    return msg;
  }

  /// Tải ngầm overview cho tất cả các nhóm đã tham gia và tự động đồng bộ lịch thông báo
  /// (cả công việc con lẫn Mục lớn chung) mà không cần người dùng bấm mở từng nhóm.
  Future<void> prefetchAllOverviews({bool forceRefresh = false}) async {
    if (!isConfigured || _workspaces.isEmpty) return;
    var updatedAny = false;
    for (final ws in List<WorkspaceSummary>.from(_workspaces)) {
      if (!forceRefresh && _overviewCache.containsKey(ws.id)) continue;
      try {
        final fresh = await _api.getOverview(ws.id);
        final changed = _applyOverview(
          fresh,
          isRealtimeUpdate: false,
          updateActiveOverview: _activeOverview?.workspace.id == ws.id,
        );
        if (changed) {
          updatedAny = true;
        }
      } catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('404') || msg.contains('không tồn tại')) {
          _evictWorkspaceLocally(ws.id);
        }
      }
    }
    if (updatedAny) {
      notifyListeners();
    }
  }

  void _evictWorkspaceLocally(String workspaceId, {String? notice}) {
    stopRealtimeSync(onlyIfWorkspaceId: workspaceId, notify: false);
    final taskIds = _knownTaskIdsByWorkspace.remove(workspaceId);
    if (taskIds != null) {
      for (final id in taskIds) {
        _scheduledTaskSignatures.remove(id);
        _taskRemindMinutes.remove(id);
        unawaited(_notifications.cancelWorkspaceTaskReminder(id));
      }
    }
    final scheduleIds = _knownScheduleIdsByWorkspace.remove(workspaceId);
    if (scheduleIds != null) {
      for (final id in scheduleIds) {
        _scheduledScheduleSignatures.remove(id);
        unawaited(_notifications.cancelScheduleReminder('ws_$id'));
      }
    }
    _overviewCache.remove(workspaceId);
    _overviewSignatures.remove(workspaceId);
    _workspaces = _workspaces.where((w) => w.id != workspaceId).toList();
    if (_activeOverview?.workspace.id == workspaceId) {
      _activeOverview = null;
    }
    if (_currentUserUid != null && _currentUserUid != 'local_guest_user') {
      unawaited(_saveCachedWorkspaces(_currentUserUid!));
    }
    if (notice != null) {
      _removedWorkspaceNotice = notice;
    }
    notifyListeners();
  }

  List<WorkspaceOption> toWorkspaceOptions() => _workspaces
      .map(
        (w) => WorkspaceOption(
          id: w.id,
          name: w.name,
          inviteCode: w.inviteCode,
          isPersonal: false,
        ),
      )
      .toList();

  static String _cacheKey(String userUid) => 'cached_workspaces_$userUid';

  /// Khôi phục ngay danh sách Workspace đã lưu cục bộ (0ms) khi mở app hoặc chuyển tài khoản.
  Future<void> restoreCachedWorkspaces(String userUid) async {
    if (userUid == 'local_guest_user') return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(userUid));
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List)
          .map(
            (e) =>
                WorkspaceSummary.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      if (list.isNotEmpty) {
        _workspaces = list;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Bỏ qua lỗi đọc cache Workspace: $e');
    }
  }

  Future<void> _saveCachedWorkspaces(String userUid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_workspaces.map((w) => w.toJson()).toList());
      await prefs.setString(_cacheKey(userUid), encoded);
    } catch (e) {
      debugPrint('Bỏ qua lỗi lưu cache Workspace: $e');
    }
  }

  Future<void> loadMyWorkspaces(String userUid) async {
    _currentUserUid = userUid;
    if (!isConfigured || userUid == 'local_guest_user') return;
    if (_isLoadingWorkspaces) return;

    // Hiển thị ngay danh sách Workspace đã cache cục bộ (0ms) trong lúc chờ server Render thức dậy
    if (_workspaces.isEmpty) {
      await restoreCachedWorkspaces(userUid);
    }

    _isLoadingWorkspaces = true;
    _errorMessage = null;
    notifyListeners();

    try {
      List<WorkspaceSummary>? fetched;
      Object? lastError;

      // Tự động thử lại tối đa 2 lần nếu Render Free tier đang khởi động (502/503/timeout)
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          fetched = await _api.getMyWorkspaces(userUid);
          lastError = null;
          break;
        } catch (e) {
          lastError = e;
          if (attempt < 2) {
            await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
          }
        }
      }

      if (fetched != null) {
        _workspaces = fetched;
        await _saveCachedWorkspaces(userUid);
      } else if (lastError != null) {
        _errorMessage = lastError.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      _isLoadingWorkspaces = false;
      notifyListeners();
    }
  }

  Future<void> loadOverview(String workspaceId, {String? currentUserUid}) async {
    if (currentUserUid != null) {
      _currentUserUid = currentUserUid;
    }
    if (!isConfigured || workspaceId == ScheduleProvider.personalWorkspace.id) {
      stopRealtimeSync();
      _activeOverview = null;
      notifyListeners();
      return;
    }

    // Hiển thị ngay dữ liệu đã cache để chuyển Workspace mượt 0ms, sau đó làm mới ngầm
    final cached = _overviewCache[workspaceId];
    if (cached != null) {
      _activeOverview = cached;
      _errorMessage = null;
      notifyListeners();
    } else {
      _activeOverview = null;
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final fresh = await _api.getOverview(workspaceId);
      _applyOverview(fresh, isRealtimeUpdate: false);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('404') || msg.contains('không tồn tại')) {
        _evictWorkspaceLocally(
          workspaceId,
          notice: 'Nhóm này đã bị xóa hoặc không còn tồn tại.',
        );
      } else {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Bắt đầu đồng bộ Realtime cho 1 Shared Workspace (Firebase RTDB pulse + polling 4 giây).
  void startRealtimeSync(String workspaceId, {required String currentUserUid}) {
    _currentUserUid = currentUserUid;
    if (!isConfigured || workspaceId == ScheduleProvider.personalWorkspace.id) {
      stopRealtimeSync();
      return;
    }
    if (_realtimeWorkspaceId == workspaceId && _isRealtimeActive) return;

    stopRealtimeSync(notify: false);
    _realtimeWorkspaceId = workspaceId;
    _isRealtimeActive = true;
    _lastSignalTimestamp = 0;

    // 1. Lắng nghe xung báo thay đổi tức thì qua Firebase Realtime Database (< 300ms)
    if (Firebase.apps.isNotEmpty) {
      try {
        _rtdbSignalSub = FirebaseDatabase.instance
            .ref('workspaces_sync/$workspaceId/lastUpdated')
            .onValue
            .listen(
          (event) {
            final value = event.snapshot.value;
            final ts = value is num ? value.toInt() : 0;
            if (ts > 0 && ts != _lastSignalTimestamp) {
              final wasInitialized = _lastSignalTimestamp != 0;
              _lastSignalTimestamp = ts;
              if (wasInitialized) {
                _silentRefresh(workspaceId);
              }
            }
          },
          onError: (Object e) {
            debugPrint('Firebase RTDB workspace pulse không khả dụng, dùng polling: $e');
          },
        );
      } catch (e) {
        debugPrint('Bỏ qua RTDB listener cho workspace: $e');
      }
    }

    // 2. Polling dự phòng mỗi 4 giây (chỉ notifyListeners nếu dữ liệu thực sự thay đổi)
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _silentRefresh(workspaceId);
    });

    notifyListeners();
  }

  /// Tạm dừng polling khi app vào nền để tiết kiệm pin/mạng.
  void pauseRealtimeSync() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  /// Tiếp tục polling và làm mới ngay khi app quay lại foreground.
  void resumeRealtimeSync() {
    final wsId = _realtimeWorkspaceId;
    if (!_isRealtimeActive || wsId == null) return;
    _pollingTimer?.cancel();
    _silentRefresh(wsId);
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _silentRefresh(wsId);
    });
  }

  /// Dừng đồng bộ Realtime (có thể giới hạn chỉ dừng nếu vẫn đang đồng bộ đúng workspaceId đó).
  void stopRealtimeSync({String? onlyIfWorkspaceId, bool notify = true}) {
    if (onlyIfWorkspaceId != null &&
        _realtimeWorkspaceId != onlyIfWorkspaceId) {
      return;
    }
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _rtdbSignalSub?.cancel();
    _rtdbSignalSub = null;
    _realtimeWorkspaceId = null;
    if (_isRealtimeActive) {
      _isRealtimeActive = false;
      if (notify) notifyListeners();
    }
  }

  Future<void> _silentRefresh(String workspaceId) async {
    if (_isRefreshingSilently || !isConfigured) return;
    if (_realtimeWorkspaceId != workspaceId) return;

    _isRefreshingSilently = true;
    try {
      final fresh = await _api.getOverview(workspaceId);
      if (_realtimeWorkspaceId != workspaceId) return;
      final changed = _applyOverview(fresh, isRealtimeUpdate: true);
      if (changed) {
        notifyListeners();
      }
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('404') || msg.contains('không tồn tại')) {
        _evictWorkspaceLocally(
          workspaceId,
          notice: 'Nhóm này đã bị nhóm trưởng xóa.',
        );
      } else {
        debugPrint('Làm mới ngầm Workspace tạm hoãn: $e');
      }
    } finally {
      _isRefreshingSilently = false;
    }
  }

  /// Phát xung báo thay đổi lên Firebase Realtime DB để các máy khác trong nhóm cập nhật ngay lập tức.
  Future<void> _broadcastWorkspacePulse(String workspaceId) async {
    if (Firebase.apps.isEmpty) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      _lastSignalTimestamp = now;
      await FirebaseDatabase.instance
          .ref('workspaces_sync/$workspaceId/lastUpdated')
          .set(now)
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Bỏ qua gửi xung RTDB workspace: $e');
    }
  }

  bool _applyOverview(
    WorkspaceOverview fresh, {
    required bool isRealtimeUpdate,
    bool updateActiveOverview = true,
  }) {
    final wsId = fresh.workspace.id;

    // Kiểm tra realtime: nếu tài khoản hiện tại đã bị kick hoặc rời nhóm -> xóa ngay khỏi máy & đẩy về Cá nhân
    final uid = _currentUserUid;
    if (uid != null &&
        uid != 'local_guest_user' &&
        !fresh.members.any((m) => m.userUid == uid)) {
      _evictWorkspaceLocally(
        wsId,
        notice:
            'Bạn đã bị mời ra khỏi nhóm "${fresh.workspace.name}" hoặc không còn là thành viên.',
      );
      return false;
    }

    final newSig = _computeSignature(fresh);
    final oldSig = _overviewSignatures[wsId];
    final previousTaskIds = _knownTaskIdsByWorkspace[wsId];
    final previousScheduleIds = _knownScheduleIdsByWorkspace[wsId];

    _overviewCache[wsId] = fresh;
    _overviewSignatures[wsId] = newSig;
    if (updateActiveOverview &&
        (_activeOverview == null || _activeOverview!.workspace.id == wsId)) {
      _activeOverview = fresh;
    }

    final changed = oldSig != newSig;
    // Chỉ đồng bộ lại lịch thông báo khi dữ liệu thực sự thay đổi (tránh hủy & đặt lại báo thức mỗi 4 giây!)
    if (changed || previousTaskIds == null || previousScheduleIds == null) {
      _syncWorkspaceTaskNotifications(
        fresh,
        previousTaskIds: previousTaskIds,
        notifyNewAssignments: isRealtimeUpdate && previousTaskIds != null,
      );
      _syncWorkspaceScheduleNotifications(
        fresh,
        previousScheduleIds: previousScheduleIds,
      );
      _knownTaskIdsByWorkspace[wsId] = fresh.tasks.map((t) => t.id).toSet();
      _knownScheduleIdsByWorkspace[wsId] =
          fresh.schedules.map((s) => s.id).toSet();
    }

    return changed;
  }

  String _computeSignature(WorkspaceOverview o) {
    final buf = StringBuffer()
      ..write(o.workspace.id)
      ..write('|ae:')
      ..write(o.workspace.allowMembersEditTasks)
      ..write('|m:')
      ..write(o.members.length);
    for (final m in o.members) {
      buf.write(',${m.id}:${m.displayName}');
    }
    buf.write('|s:${o.schedules.length}');
    for (final s in o.schedules) {
      buf.write(',${s.id}:${s.dueDate}:${s.updatedAt}');
    }
    buf.write('|t:${o.tasks.length}');
    for (final t in o.tasks) {
      buf.write(
        ',${t.id}:${t.isCompleted}:${t.dueDate}:${t.allowMembersEdit}:${t.updatedAt}',
      );
    }
    buf.write('|n:${o.notes.length}');
    for (final n in o.notes) {
      buf.write(',${n.id}:${n.updatedAt}:${n.imageUrls.length}');
    }
    return buf.toString();
  }

  void _syncWorkspaceTaskNotifications(
    WorkspaceOverview overview, {
    Set<String>? previousTaskIds,
    required bool notifyNewAssignments,
  }) {
    final uid = _currentUserUid;
    final currentIds = overview.tasks.map((t) => t.id).toSet();

    // Hủy thông báo của các công việc đã bị xóa khỏi workspace
    if (previousTaskIds != null) {
      for (final oldId in previousTaskIds) {
        if (!currentIds.contains(oldId)) {
          _scheduledTaskSignatures.remove(oldId);
          _notifications.cancelWorkspaceTaskReminder(oldId);
        }
      }
    }

    for (final task in overview.tasks) {
      final isForMe = uid == null ||
          task.assigneeUid == null ||
          task.assigneeUid!.isEmpty ||
          task.assigneeUid == uid;

      if (task.isCompleted || !isForMe) {
        if (_scheduledTaskSignatures.remove(task.id) != null) {
          _notifications.cancelWorkspaceTaskReminder(task.id);
        }
        continue;
      }

      // Nếu có việc mới được giao cho mình qua realtime sync -> bắn thông báo ngay
      if (notifyNewAssignments &&
          previousTaskIds != null &&
          !previousTaskIds.contains(task.id) &&
          uid != null &&
          task.assigneeUid == uid) {
        _notifications.showWorkspaceTaskAssignedNotification(
          task,
          workspaceName: overview.workspace.name,
        );
      }

      // Chỉ đặt lại lịch thông báo hạn chót nếu cấu hình hạn chót/nhắc trước của task này thay đổi
      if (task.dueDate != null) {
        final remindMins = _taskRemindMinutes[task.id] ?? 10;
        final taskSig = '${task.dueDate}|${task.title}|$remindMins';
        if (_scheduledTaskSignatures[task.id] != taskSig) {
          _scheduledTaskSignatures[task.id] = taskSig;
          _notifications.scheduleWorkspaceTaskReminder(
            task,
            workspaceName: overview.workspace.name,
            remindBeforeMinutes: remindMins,
          );
        }
      } else if (_scheduledTaskSignatures.remove(task.id) != null) {
        _notifications.cancelWorkspaceTaskReminder(task.id);
      }
    }
  }

  /// Đồng bộ đặt/hủy thông báo nhắc hạn chót cho toàn bộ Mục lớn chung (`WorkspaceSchedule`)
  /// để mọi thành viên trong nhóm đều nhận được nhắc nhở (không chỉ người tạo).
  void _syncWorkspaceScheduleNotifications(
    WorkspaceOverview overview, {
    Set<String>? previousScheduleIds,
  }) {
    final currentIds = overview.schedules.map((s) => s.id).toSet();

    if (previousScheduleIds != null) {
      for (final oldId in previousScheduleIds) {
        if (!currentIds.contains(oldId)) {
          _scheduledScheduleSignatures.remove(oldId);
          unawaited(_notifications.cancelScheduleReminder('ws_$oldId'));
        }
      }
    }

    for (final schedule in overview.schedules) {
      if (schedule.dueDate != null) {
        final sig =
            '${schedule.dueDate}|${schedule.title}|${schedule.remindBeforeMinutes}';
        if (_scheduledScheduleSignatures[schedule.id] != sig) {
          _scheduledScheduleSignatures[schedule.id] = sig;
          unawaited(
            _notifications.scheduleScheduleReminder(
              scheduleId: 'ws_${schedule.id}',
              title: schedule.title,
              dueDate: schedule.dueDate,
              remindBeforeMinutes: schedule.remindBeforeMinutes,
              workspaceName: overview.workspace.name,
            ),
          );
        }
      } else if (_scheduledScheduleSignatures.remove(schedule.id) != null) {
        unawaited(_notifications.cancelScheduleReminder('ws_${schedule.id}'));
      }
    }
  }

  Future<WorkspaceSummary> createWorkspace({
    required String name,
    String description = '',
    required String ownerUid,
    required String ownerName,
    String ownerEmail = '',
  }) async {
    final created = await _api.createWorkspace(
      name: name,
      description: description,
      ownerUid: ownerUid,
      ownerName: ownerName,
      ownerEmail: ownerEmail,
    );
    await loadMyWorkspaces(ownerUid);
    await loadOverview(created.id, currentUserUid: ownerUid);
    return created;
  }

  Future<WorkspaceSummary> joinByCode({
    required String inviteCode,
    required String userUid,
    required String displayName,
    String email = '',
  }) async {
    final joined = await _api.joinByCode(
      inviteCode: inviteCode,
      userUid: userUid,
      displayName: displayName,
      email: email,
    );
    await _broadcastWorkspacePulse(joined.id);
    await loadMyWorkspaces(userUid);
    await loadOverview(joined.id, currentUserUid: userUid);
    return joined;
  }

  Future<void> leaveWorkspace({
    required String workspaceId,
    required String userUid,
  }) async {
    await _api.leaveWorkspace(workspaceId: workspaceId, userUid: userUid);
    _broadcastWorkspacePulseInBackground(workspaceId);
    _evictWorkspaceLocally(workspaceId);
    await loadMyWorkspaces(userUid);
  }

  Future<void> kickMember({
    required String workspaceId,
    required String targetUid,
    required String requesterUid,
  }) async {
    final previous = _overviewCache[workspaceId];
    // Cập nhật ngay trên UI (Optimistic)
    _updateCachedOverview(workspaceId, (cur) {
      final remaining =
          cur.members.where((m) => m.userUid != targetUid).toList();
      final updatedSummary = WorkspaceSummary(
        id: cur.workspace.id,
        name: cur.workspace.name,
        description: cur.workspace.description,
        inviteCode: cur.workspace.inviteCode,
        ownerUid: cur.workspace.ownerUid,
        ownerName: cur.workspace.ownerName,
        memberCount: remaining.length,
        createdAt: cur.workspace.createdAt,
      );
      return cur.copyWith(
        workspace: updatedSummary,
        members: remaining,
      );
    });

    try {
      await _api.kickMember(
        workspaceId: workspaceId,
        targetUid: targetUid,
        requesterUid: requesterUid,
      );
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  /// Cập nhật cache cục bộ ngay lập tức (Optimistic UI) để thao tác mượt 0ms,
  /// không cần chờ gọi lại GET /overview.
  void _updateCachedOverview(
    String workspaceId,
    WorkspaceOverview Function(WorkspaceOverview current) transform,
  ) {
    final current = _overviewCache[workspaceId] ??
        (_activeOverview?.workspace.id == workspaceId ? _activeOverview : null);
    if (current == null) return;
    final updated = transform(current);
    _overviewCache[workspaceId] = updated;
    _overviewSignatures[workspaceId] = _computeSignature(updated);
    _knownTaskIdsByWorkspace[workspaceId] =
        updated.tasks.map((t) => t.id).toSet();
    if (_activeOverview?.workspace.id == workspaceId) {
      _activeOverview = updated;
    }
    notifyListeners();
  }

  /// Phát xung RTDB ngầm (fire-and-forget) để không bao giờ chặn UI.
  void _broadcastWorkspacePulseInBackground(String workspaceId) {
    unawaited(_broadcastWorkspacePulse(workspaceId));
  }

  Future<void> updateWorkspaceSettings({
    required String workspaceId,
    required String requesterUid,
    required bool allowMembersEditTasks,
  }) async {
    final previous = _overviewCache[workspaceId];
    final now = DateTime.now().millisecondsSinceEpoch;
    _updateCachedOverview(
      workspaceId,
      (cur) => cur.copyWith(
        workspace: cur.workspace.copyWith(
          allowMembersEditTasks: allowMembersEditTasks,
        ),
        tasks: cur.tasks
            .map(
              (t) => t.copyWith(
                allowMembersEdit: allowMembersEditTasks,
                updatedAt: now,
              ),
            )
            .toList(),
      ),
    );
    try {
      final updatedSummary = await _api.updateWorkspaceSettings(
        workspaceId: workspaceId,
        requesterUid: requesterUid,
        allowMembersEditTasks: allowMembersEditTasks,
      );
      _updateCachedOverview(
        workspaceId,
        (cur) => cur.copyWith(workspace: updatedSummary),
      );
      _workspaces = _workspaces
          .map((w) => w.id == workspaceId ? updatedSummary : w)
          .toList();
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> addSchedule({
    required String workspaceId,
    required String title,
    required DateTime date,
    bool isRecurring = false,
    List<int> repeatDays = const [],
    String startTime = '',
    String endTime = '',
    Map<int, DayTimeRange> dayTimeRanges = const {},
    String location = '',
    String note = '',
    String colorHex = '#DBEAFE',
    int? dueDate,
    int remindBeforeMinutes = 10,
    required String createdByName,
  }) async {
    final created = await _api.createSchedule(
      workspaceId: workspaceId,
      title: title,
      dayOfWeek: date.weekday,
      scheduleDate: ScheduleModel.formatIsoDate(date),
      isRecurring: isRecurring,
      repeatDays: repeatDays,
      startTime: startTime,
      endTime: endTime,
      dayTimeRanges: dayTimeRanges,
      location: location,
      note: note,
      colorHex: colorHex,
      dueDate: dueDate,
      remindBeforeMinutes: remindBeforeMinutes,
      createdByName: createdByName,
    );
    if (created.dueDate != null) {
      unawaited(
        _notifications.scheduleScheduleReminder(
          scheduleId: 'ws_${created.id}',
          title: created.title,
          dueDate: created.dueDate,
          remindBeforeMinutes: created.remindBeforeMinutes,
          workspaceName: _activeOverview?.workspace.name ?? 'Nhóm',
        ),
      );
    }
    _updateCachedOverview(workspaceId, (cur) {
      final list = [...cur.schedules, created]
        ..sort((a, b) {
          final d = a.dayOfWeek.compareTo(b.dayOfWeek);
          return d != 0 ? d : a.startTime.compareTo(b.startTime);
        });
      return cur.copyWith(schedules: list);
    });
    _broadcastWorkspacePulseInBackground(workspaceId);
  }

  Future<void> updateSchedule({
    required String workspaceId,
    required WorkspaceSchedule existing,
    required String title,
    required DateTime date,
    bool isRecurring = false,
    List<int> repeatDays = const [],
    String startTime = '',
    String endTime = '',
    Map<int, DayTimeRange> dayTimeRanges = const {},
    String location = '',
    String note = '',
    String? colorHex,
    int? dueDate,
    int remindBeforeMinutes = 10,
  }) async {
    final previous = _overviewCache[workspaceId];
    final now = DateTime.now().millisecondsSinceEpoch;
    final isoDate = ScheduleModel.formatIsoDate(date);
    final optimistic = existing.copyWith(
      title: title,
      dayOfWeek: date.weekday,
      scheduleDate: isoDate,
      isRecurring: isRecurring,
      repeatDays: repeatDays,
      startTime: startTime,
      endTime: endTime,
      dayTimeRanges: Map<int, DayTimeRange>.from(dayTimeRanges),
      location: location,
      note: note,
      colorHex: colorHex ?? existing.colorHex,
      dueDate: dueDate,
      clearDueDate: dueDate == null,
      remindBeforeMinutes: remindBeforeMinutes,
      updatedAt: now,
    );

    _updateCachedOverview(workspaceId, (cur) {
      final list = cur.schedules
          .map((s) => s.id == existing.id ? optimistic : s)
          .toList()
        ..sort((a, b) {
          final d = a.dayOfWeek.compareTo(b.dayOfWeek);
          return d != 0 ? d : a.startTime.compareTo(b.startTime);
        });
      return cur.copyWith(schedules: list);
    });

    if (dueDate != null) {
      unawaited(
        _notifications.scheduleScheduleReminder(
          scheduleId: 'ws_${existing.id}',
          title: title,
          dueDate: dueDate,
          remindBeforeMinutes: remindBeforeMinutes,
          workspaceName: _activeOverview?.workspace.name ?? 'Nhóm',
        ),
      );
    } else {
      unawaited(_notifications.cancelScheduleReminder('ws_${existing.id}'));
    }

    try {
      final updated = await _api.updateSchedule(
        workspaceId: workspaceId,
        scheduleId: existing.id,
        title: title,
        dayOfWeek: date.weekday,
        scheduleDate: isoDate,
        isRecurring: isRecurring,
        repeatDays: repeatDays,
        startTime: startTime,
        endTime: endTime,
        dayTimeRanges: dayTimeRanges,
        location: location,
        note: note,
        colorHex: colorHex ?? existing.colorHex,
        dueDate: dueDate,
        remindBeforeMinutes: remindBeforeMinutes,
        createdByName: existing.createdByName,
      );
      _updateCachedOverview(workspaceId, (cur) {
        final list = cur.schedules
            .map((s) => s.id == existing.id ? updated : s)
            .toList()
          ..sort((a, b) {
            final d = a.dayOfWeek.compareTo(b.dayOfWeek);
            return d != 0 ? d : a.startTime.compareTo(b.startTime);
          });
        return cur.copyWith(schedules: list);
      });
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> deleteSchedule({
    required String workspaceId,
    required String scheduleId,
  }) async {
    final previous = _overviewCache[workspaceId];
    // Xóa ngay trên UI (Optimistic)
    _updateCachedOverview(
      workspaceId,
      (cur) => cur.copyWith(
        schedules: cur.schedules.where((s) => s.id != scheduleId).toList(),
        tasks: cur.tasks.where((t) => t.scheduleId != scheduleId).toList(),
      ),
    );
    try {
      await _api.deleteSchedule(
        workspaceId: workspaceId,
        scheduleId: scheduleId,
      );
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      // Hoàn tác nếu server lỗi
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> addTask({
    required String workspaceId,
    String? scheduleId,
    required String title,
    String description = '',
    int priority = 1,
    int? dueDate,
    int remindBeforeMinutes = 10,
    String? assigneeUid,
    String? assigneeName,
    bool? allowMembersEdit,
    String? requesterUid,
  }) async {
    final created = await _api.createTask(
      workspaceId: workspaceId,
      scheduleId: scheduleId,
      title: title,
      description: description,
      priority: priority,
      dueDate: dueDate,
      assigneeUid: assigneeUid,
      assigneeName: assigneeName,
      allowMembersEdit: allowMembersEdit,
      requesterUid: requesterUid ?? _currentUserUid,
    );

    if (dueDate != null) {
      _taskRemindMinutes[created.id] = remindBeforeMinutes;
      unawaited(_saveTaskRemindMinutes());
      _scheduledTaskSignatures[created.id] =
          '${created.dueDate}|${created.title}|$remindBeforeMinutes';
      final wsName = _activeOverview?.workspace.name ?? 'Nhóm';
      unawaited(
        _notifications.scheduleWorkspaceTaskReminder(
          created,
          workspaceName: wsName,
          remindBeforeMinutes: remindBeforeMinutes,
        ),
      );
    }

    _updateCachedOverview(workspaceId, (cur) {
      final list = [...cur.tasks, created]..sort(_compareWorkspaceTasks);
      return cur.copyWith(tasks: list);
    });
    _broadcastWorkspacePulseInBackground(workspaceId);
  }

  Future<void> updateTask({
    required String workspaceId,
    required WorkspaceTask existing,
    required String title,
    String description = '',
    int priority = 1,
    int? dueDate,
    int remindBeforeMinutes = 10,
    String? assigneeUid,
    String? assigneeName,
    bool? allowMembersEdit,
    String? requesterUid,
  }) async {
    final previous = _overviewCache[workspaceId];
    final now = DateTime.now().millisecondsSinceEpoch;
    final optimistic = existing.copyWith(
      title: title,
      description: description,
      priority: priority,
      dueDate: dueDate,
      clearDueDate: dueDate == null,
      assigneeUid: assigneeUid,
      assigneeName: assigneeName,
      clearAssignee: assigneeUid == null,
      allowMembersEdit: allowMembersEdit ?? existing.allowMembersEdit,
      updatedAt: now,
    );

    _updateCachedOverview(workspaceId, (cur) {
      final list = cur.tasks
          .map((t) => t.id == existing.id ? optimistic : t)
          .toList()
        ..sort(_compareWorkspaceTasks);
      return cur.copyWith(tasks: list);
    });

    if (dueDate != null && !optimistic.isCompleted) {
      _taskRemindMinutes[existing.id] = remindBeforeMinutes;
      unawaited(_saveTaskRemindMinutes());
      _scheduledTaskSignatures[existing.id] =
          '$dueDate|$title|$remindBeforeMinutes';
      final wsName = _activeOverview?.workspace.name ?? 'Nhóm';
      unawaited(
        _notifications.scheduleWorkspaceTaskReminder(
          optimistic,
          workspaceName: wsName,
          remindBeforeMinutes: remindBeforeMinutes,
        ),
      );
    } else {
      _scheduledTaskSignatures.remove(existing.id);
      unawaited(_notifications.cancelWorkspaceTaskReminder(existing.id));
    }

    try {
      final updated = await _api.updateTask(
        workspaceId: workspaceId,
        taskId: existing.id,
        scheduleId: existing.scheduleId,
        title: title,
        description: description,
        priority: priority,
        isCompleted: existing.isCompleted,
        dueDate: dueDate,
        assigneeUid: assigneeUid,
        assigneeName: assigneeName,
        allowMembersEdit: allowMembersEdit,
        requesterUid: requesterUid ?? _currentUserUid,
      );
      _updateCachedOverview(workspaceId, (cur) {
        final list = cur.tasks
            .map((t) => t.id == existing.id ? updated : t)
            .toList()
          ..sort(_compareWorkspaceTasks);
        return cur.copyWith(tasks: list);
      });
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> toggleTask({
    required String workspaceId,
    required String taskId,
  }) async {
    final previous = _overviewCache[workspaceId];
    WorkspaceTask? optimisticTask;

    // Lật trạng thái checkbox ngay lập tức (0ms)
    _updateCachedOverview(workspaceId, (cur) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final list = cur.tasks.map((t) {
        if (t.id != taskId) return t;
        optimisticTask = t.copyWith(isCompleted: !t.isCompleted, updatedAt: now);
        return optimisticTask!;
      }).toList()
        ..sort(_compareWorkspaceTasks);
      return cur.copyWith(tasks: list);
    });

    if (optimisticTask != null) {
      if (optimisticTask!.isCompleted) {
        _scheduledTaskSignatures.remove(taskId);
        unawaited(_notifications.cancelWorkspaceTaskReminder(taskId));
      } else if (optimisticTask!.dueDate != null) {
        final wsName = _activeOverview?.workspace.name ?? 'Nhóm';
        final remindMins = _taskRemindMinutes[taskId] ?? 10;
        _scheduledTaskSignatures[taskId] =
            '${optimisticTask!.dueDate}|${optimisticTask!.title}|$remindMins';
        unawaited(
          _notifications.scheduleWorkspaceTaskReminder(
            optimisticTask!,
            workspaceName: wsName,
            remindBeforeMinutes: remindMins,
          ),
        );
      }
    }

    try {
      final updated = await _api.toggleTask(
        workspaceId: workspaceId,
        taskId: taskId,
      );
      _updateCachedOverview(workspaceId, (cur) {
        final list = cur.tasks
            .map((t) => t.id == taskId ? updated : t)
            .toList()
          ..sort(_compareWorkspaceTasks);
        return cur.copyWith(tasks: list);
      });
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> deleteTask({
    required String workspaceId,
    required String taskId,
    String? requesterUid,
  }) async {
    final previous = _overviewCache[workspaceId];
    _scheduledTaskSignatures.remove(taskId);
    _taskRemindMinutes.remove(taskId);
    unawaited(_saveTaskRemindMinutes());
    unawaited(_notifications.cancelWorkspaceTaskReminder(taskId));

    // Xóa ngay trên UI (0ms)
    _updateCachedOverview(
      workspaceId,
      (cur) => cur.copyWith(
        tasks: cur.tasks.where((t) => t.id != taskId).toList(),
      ),
    );

    try {
      await _api.deleteTask(
        workspaceId: workspaceId,
        taskId: taskId,
        requesterUid: requesterUid ?? _currentUserUid,
      );
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> addNote({
    required String workspaceId,
    required DateTime date,
    required String title,
    String content = '',
    String colorHex = '#FEF3C7',
    required String authorName,
    List<String> localImagePaths = const [],
  }) async {
    final uploadedUrls = <String>[];
    if (localImagePaths.isNotEmpty) {
      if (!ApiConstants.isSupabaseConfigured) {
        throw Exception(
          'Chưa cấu hình Supabase Storage để tải ảnh lên ghi chú nhóm.',
        );
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < localImagePaths.length; i++) {
        final file = File(localImagePaths[i]);
        if (!await file.exists()) continue;
        final url = await _storage.uploadNoteImage(
          imageFile: file,
          userId: 'ws_$workspaceId',
          noteId: 'note_${now}_$i',
        );
        uploadedUrls.add(url);
      }
    }

    final created = await _api.createNote(
      workspaceId: workspaceId,
      scheduleDate: ScheduleModel.formatIsoDate(date),
      title: title,
      content: content,
      colorHex: colorHex,
      authorName: authorName,
      imageUrls: uploadedUrls,
    );
    _updateCachedOverview(
      workspaceId,
      (cur) => cur.copyWith(notes: [created, ...cur.notes]),
    );
    _broadcastWorkspacePulseInBackground(workspaceId);
  }

  Future<void> updateNote({
    required String workspaceId,
    required WorkspaceNote existing,
    required String title,
    String content = '',
    List<String> keptImageUrls = const [],
    List<String> newLocalImagePaths = const [],
  }) async {
    final previous = _overviewCache[workspaceId];
    final now = DateTime.now().millisecondsSinceEpoch;

    // Nếu không có ảnh mới cần upload -> cập nhật lạc quan ngay lập tức (0ms)
    if (newLocalImagePaths.isEmpty) {
      final optimistic = existing.copyWith(
        title: title,
        content: content,
        imageUrls: List<String>.from(keptImageUrls),
        updatedAt: now,
      );
      _updateCachedOverview(
        workspaceId,
        (cur) => cur.copyWith(
          notes: cur.notes
              .map((n) => n.id == existing.id ? optimistic : n)
              .toList(),
        ),
      );
    }

    try {
      final finalImageUrls = List<String>.from(keptImageUrls);
      if (newLocalImagePaths.isNotEmpty) {
        if (!ApiConstants.isSupabaseConfigured) {
          throw Exception(
            'Chưa cấu hình Supabase Storage để tải ảnh lên ghi chú nhóm.',
          );
        }
        for (var i = 0; i < newLocalImagePaths.length; i++) {
          final file = File(newLocalImagePaths[i]);
          if (!await file.exists()) continue;
          final url = await _storage.uploadNoteImage(
            imageFile: file,
            userId: 'ws_$workspaceId',
            noteId: 'note_${now}_$i',
          );
          finalImageUrls.add(url);
        }
      }

      final updated = await _api.updateNote(
        workspaceId: workspaceId,
        noteId: existing.id,
        scheduleDate: existing.scheduleDate,
        title: title,
        content: content,
        colorHex: existing.colorHex,
        authorName: existing.authorName,
        imageUrls: finalImageUrls,
      );
      _updateCachedOverview(
        workspaceId,
        (cur) => cur.copyWith(
          notes:
              cur.notes.map((n) => n.id == existing.id ? updated : n).toList(),
        ),
      );
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> deleteNote({
    required String workspaceId,
    required String noteId,
  }) async {
    final previous = _overviewCache[workspaceId];
    _updateCachedOverview(
      workspaceId,
      (cur) => cur.copyWith(
        notes: cur.notes.where((n) => n.id != noteId).toList(),
      ),
    );
    try {
      await _api.deleteNote(workspaceId: workspaceId, noteId: noteId);
      _broadcastWorkspacePulseInBackground(workspaceId);
    } catch (e) {
      if (previous != null) {
        _overviewCache[workspaceId] = previous;
        _overviewSignatures[workspaceId] = _computeSignature(previous);
        if (_activeOverview?.workspace.id == workspaceId) {
          _activeOverview = previous;
        }
        notifyListeners();
      }
      rethrow;
    }
  }

  static int _compareWorkspaceTasks(WorkspaceTask a, WorkspaceTask b) {
    if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
    final p = b.priority.compareTo(a.priority);
    if (p != 0) return p;
    if (a.dueDate != null && b.dueDate != null) {
      return a.dueDate!.compareTo(b.dueDate!);
    }
    if (a.dueDate != null) return -1;
    if (b.dueDate != null) return 1;
    return b.updatedAt.compareTo(a.updatedAt);
  }

  void reset() {
    stopRealtimeSync(notify: false);
    _workspaces = [];
    _overviewCache.clear();
    _overviewSignatures.clear();
    _knownTaskIdsByWorkspace.clear();
    _knownScheduleIdsByWorkspace.clear();
    _taskRemindMinutes.clear();
    _scheduledTaskSignatures.clear();
    _scheduledScheduleSignatures.clear();
    _activeOverview = null;
    _isLoading = false;
    _isLoadingWorkspaces = false;
    _errorMessage = null;
    _currentUserUid = null;
    notifyListeners();
  }

  @override
  void dispose() {
    stopRealtimeSync(notify: false);
    super.dispose();
  }
}
