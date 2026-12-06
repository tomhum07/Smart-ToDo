import 'schedule_model.dart';

/// Thông tin tóm tắt 1 Không gian Chia sẻ Nhóm (Shared Workspace).
class WorkspaceSummary {
  final String id;
  final String name;
  final String description;
  final String inviteCode;
  final String ownerUid;
  final String ownerName;
  final int memberCount;
  final bool allowMembersEditTasks;
  final int createdAt;

  const WorkspaceSummary({
    required this.id,
    required this.name,
    this.description = '',
    required this.inviteCode,
    required this.ownerUid,
    required this.ownerName,
    this.memberCount = 1,
    this.allowMembersEditTasks = true,
    required this.createdAt,
  });

  WorkspaceSummary copyWith({
    int? memberCount,
    bool? allowMembersEditTasks,
  }) {
    return WorkspaceSummary(
      id: id,
      name: name,
      description: description,
      inviteCode: inviteCode,
      ownerUid: ownerUid,
      ownerName: ownerName,
      memberCount: memberCount ?? this.memberCount,
      allowMembersEditTasks:
          allowMembersEditTasks ?? this.allowMembersEditTasks,
      createdAt: createdAt,
    );
  }

  factory WorkspaceSummary.fromJson(Map<String, dynamic> json) {
    return WorkspaceSummary(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      inviteCode: (json['inviteCode'] as String?) ?? '',
      ownerUid: (json['ownerUid'] as String?) ?? '',
      ownerName: (json['ownerName'] as String?) ?? '',
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 1,
      allowMembersEditTasks: (json['allowMembersEditTasks'] as bool?) ?? true,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'inviteCode': inviteCode,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'memberCount': memberCount,
        'allowMembersEditTasks': allowMembersEditTasks,
        'createdAt': createdAt,
      };
}

class WorkspaceMember {
  final String id;
  final String userUid;
  final String displayName;
  final String email;
  final String role; // Owner | Member
  final int joinedAt;

  const WorkspaceMember({
    required this.id,
    required this.userUid,
    required this.displayName,
    this.email = '',
    this.role = 'Member',
    required this.joinedAt,
  });

  factory WorkspaceMember.fromJson(Map<String, dynamic> json) {
    return WorkspaceMember(
      id: (json['id'] as String?) ?? '',
      userUid: (json['userUid'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'Member',
      joinedAt: (json['joinedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkspaceSchedule {
  final String id;
  final String workspaceId;
  final String title;
  final int dayOfWeek;
  final String? scheduleDate;
  final bool isRecurring;
  final List<int> repeatDays;
  final String startTime;
  final String endTime;
  final Map<int, DayTimeRange> dayTimeRanges;
  final String location;
  final String note;
  final String colorHex;
  final int? dueDate;
  final int remindBeforeMinutes;
  final String createdByName;
  final int updatedAt;

  const WorkspaceSchedule({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.dayOfWeek,
    this.scheduleDate,
    this.isRecurring = false,
    this.repeatDays = const [],
    this.startTime = '',
    this.endTime = '',
    this.dayTimeRanges = const {},
    this.location = '',
    this.note = '',
    this.colorHex = '#DBEAFE',
    this.dueDate,
    this.remindBeforeMinutes = 10,
    this.createdByName = '',
    required this.updatedAt,
  });

  bool get hasTimeRange =>
      startTime.trim().isNotEmpty && endTime.trim().isNotEmpty;

  bool get hasCustomDayTimeRanges => dayTimeRanges.isNotEmpty;

  DayTimeRange? timeRangeForWeekday(int weekday) {
    final custom = dayTimeRanges[weekday];
    if (custom != null && custom.isValid) return custom;
    if (hasTimeRange) {
      return DayTimeRange(startTime: startTime, endTime: endTime);
    }
    return null;
  }

  bool hasTimeRangeForWeekday(int weekday) =>
      timeRangeForWeekday(weekday) != null;

  String startTimeForWeekday(int weekday) =>
      timeRangeForWeekday(weekday)?.startTime ?? startTime;

  String endTimeForWeekday(int weekday) =>
      timeRangeForWeekday(weekday)?.endTime ?? endTime;

  List<int> get effectiveRepeatDays {
    if (repeatDays.isNotEmpty) return repeatDays;
    if (isRecurring) return [dayOfWeek];
    return const [];
  }

  bool get hasRepeatDays => effectiveRepeatDays.isNotEmpty;

  String get repeatBadgeLabel {
    final days = effectiveRepeatDays;
    if (days.isEmpty) return '';
    final daysText = ScheduleModel.formatRepeatDaysLabel(days);
    return isRecurring ? 'Hằng tuần • $daysText' : 'Tuần này • $daysText';
  }

  DateTime _anchorDate() {
    if (scheduleDate != null && scheduleDate!.isNotEmpty) {
      final parsed = DateTime.tryParse(scheduleDate!);
      if (parsed != null) return parsed;
    }
    final created = updatedAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(updatedAt)
        : DateTime.now();
    return ScheduleModel.mondayOf(created)
        .add(Duration(days: dayOfWeek - 1));
  }

  bool occursOnDate(DateTime date) {
    if (isRecurring) {
      final days = repeatDays.isNotEmpty ? repeatDays : [dayOfWeek];
      return days.contains(date.weekday);
    }
    final anchor = _anchorDate();
    if (repeatDays.isNotEmpty) {
      return ScheduleModel.mondayOf(anchor) == ScheduleModel.mondayOf(date) &&
          repeatDays.contains(date.weekday);
    }
    return ScheduleModel.formatIsoDate(anchor) ==
        ScheduleModel.formatIsoDate(date);
  }

  WorkspaceSchedule copyWith({
    String? title,
    int? dayOfWeek,
    String? scheduleDate,
    bool? isRecurring,
    List<int>? repeatDays,
    String? startTime,
    String? endTime,
    Map<int, DayTimeRange>? dayTimeRanges,
    String? location,
    String? note,
    String? colorHex,
    int? dueDate,
    bool clearDueDate = false,
    int? remindBeforeMinutes,
    int? updatedAt,
  }) {
    return WorkspaceSchedule(
      id: id,
      workspaceId: workspaceId,
      title: title ?? this.title,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      scheduleDate: scheduleDate ?? this.scheduleDate,
      isRecurring: isRecurring ?? this.isRecurring,
      repeatDays: repeatDays ?? this.repeatDays,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      dayTimeRanges: dayTimeRanges ?? this.dayTimeRanges,
      location: location ?? this.location,
      note: note ?? this.note,
      colorHex: colorHex ?? this.colorHex,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      remindBeforeMinutes: remindBeforeMinutes ?? this.remindBeforeMinutes,
      createdByName: createdByName,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WorkspaceSchedule.fromJson(Map<String, dynamic> json) {
    final day = (json['dayOfWeek'] as num?)?.toInt() ?? 1;
    final isRec = (json['isRecurring'] as bool?) ?? false;
    final parsedRepeat = ScheduleModel.parseRepeatDays(json['repeatDays']);
    return WorkspaceSchedule(
      id: (json['id'] as String?) ?? '',
      workspaceId: (json['workspaceId'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      dayOfWeek: day,
      scheduleDate: json['scheduleDate'] as String?,
      isRecurring: isRec,
      repeatDays: parsedRepeat.isNotEmpty
          ? parsedRepeat
          : (isRec ? [day] : const []),
      startTime: (json['startTime'] as String?) ?? '',
      endTime: (json['endTime'] as String?) ?? '',
      dayTimeRanges: ScheduleModel.parseDayTimeRanges(json['dayTimeRanges']),
      location: (json['location'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      colorHex: (json['colorHex'] as String?) ?? '#DBEAFE',
      dueDate: (json['dueDate'] as num?)?.toInt(),
      remindBeforeMinutes: (json['remindBeforeMinutes'] as num?)?.toInt() ?? 10,
      createdByName: (json['createdByName'] as String?) ?? '',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkspaceTask {
  final String id;
  final String workspaceId;
  final String? scheduleId;
  final String title;
  final String description;
  final int priority;
  final bool isCompleted;
  final int? dueDate;
  final String? assigneeUid;
  final String? assigneeName;
  final bool allowMembersEdit;
  final int updatedAt;

  const WorkspaceTask({
    required this.id,
    required this.workspaceId,
    this.scheduleId,
    required this.title,
    this.description = '',
    this.priority = 1,
    this.isCompleted = false,
    this.dueDate,
    this.assigneeUid,
    this.assigneeName,
    this.allowMembersEdit = true,
    required this.updatedAt,
  });

  WorkspaceTask copyWith({
    String? scheduleId,
    bool clearScheduleId = false,
    String? title,
    String? description,
    int? priority,
    bool? isCompleted,
    int? dueDate,
    bool clearDueDate = false,
    String? assigneeUid,
    String? assigneeName,
    bool clearAssignee = false,
    bool? allowMembersEdit,
    int? updatedAt,
  }) {
    return WorkspaceTask(
      id: id,
      workspaceId: workspaceId,
      scheduleId: clearScheduleId ? null : (scheduleId ?? this.scheduleId),
      title: title ?? this.title,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      isCompleted: isCompleted ?? this.isCompleted,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      assigneeUid: clearAssignee ? null : (assigneeUid ?? this.assigneeUid),
      assigneeName: clearAssignee ? null : (assigneeName ?? this.assigneeName),
      allowMembersEdit: allowMembersEdit ?? this.allowMembersEdit,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WorkspaceTask.fromJson(Map<String, dynamic> json) {
    return WorkspaceTask(
      id: (json['id'] as String?) ?? '',
      workspaceId: (json['workspaceId'] as String?) ?? '',
      scheduleId: json['scheduleId'] as String?,
      title: (json['title'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priority: (json['priority'] as num?)?.toInt() ?? 1,
      isCompleted: (json['isCompleted'] as bool?) ?? false,
      dueDate: (json['dueDate'] as num?)?.toInt(),
      assigneeUid: json['assigneeUid'] as String?,
      assigneeName: json['assigneeName'] as String?,
      allowMembersEdit: (json['allowMembersEdit'] as bool?) ?? true,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkspaceNote {
  final String id;
  final String workspaceId;
  final String? scheduleDate;
  final String title;
  final String content;
  final String colorHex;
  final String authorName;
  final List<String> imageUrls;
  final int updatedAt;

  const WorkspaceNote({
    required this.id,
    required this.workspaceId,
    this.scheduleDate,
    required this.title,
    this.content = '',
    this.colorHex = '#FEF3C7',
    this.authorName = '',
    this.imageUrls = const [],
    required this.updatedAt,
  });

  WorkspaceNote copyWith({
    String? title,
    String? content,
    String? colorHex,
    List<String>? imageUrls,
    int? updatedAt,
  }) {
    return WorkspaceNote(
      id: id,
      workspaceId: workspaceId,
      scheduleDate: scheduleDate,
      title: title ?? this.title,
      content: content ?? this.content,
      colorHex: colorHex ?? this.colorHex,
      authorName: authorName,
      imageUrls: imageUrls ?? this.imageUrls,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WorkspaceNote.fromJson(Map<String, dynamic> json) {
    final rawImages = json['imageUrls'];
    final parsedImages = rawImages is List
        ? rawImages
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    return WorkspaceNote(
      id: (json['id'] as String?) ?? '',
      workspaceId: (json['workspaceId'] as String?) ?? '',
      scheduleDate: json['scheduleDate'] as String?,
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      colorHex: (json['colorHex'] as String?) ?? '#FEF3C7',
      authorName: (json['authorName'] as String?) ?? '',
      imageUrls: parsedImages,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkspaceOverview {
  final WorkspaceSummary workspace;
  final List<WorkspaceMember> members;
  final List<WorkspaceSchedule> schedules;
  final List<WorkspaceTask> tasks;
  final List<WorkspaceNote> notes;

  const WorkspaceOverview({
    required this.workspace,
    required this.members,
    required this.schedules,
    required this.tasks,
    required this.notes,
  });

  WorkspaceOverview copyWith({
    WorkspaceSummary? workspace,
    List<WorkspaceMember>? members,
    List<WorkspaceSchedule>? schedules,
    List<WorkspaceTask>? tasks,
    List<WorkspaceNote>? notes,
  }) {
    return WorkspaceOverview(
      workspace: workspace ?? this.workspace,
      members: members ?? this.members,
      schedules: schedules ?? this.schedules,
      tasks: tasks ?? this.tasks,
      notes: notes ?? this.notes,
    );
  }

  factory WorkspaceOverview.fromJson(Map<String, dynamic> json) {
    return WorkspaceOverview(
      workspace: WorkspaceSummary.fromJson(
        json['workspace'] as Map<String, dynamic>,
      ),
      members: ((json['members'] as List?) ?? [])
          .map((e) => WorkspaceMember.fromJson(e as Map<String, dynamic>))
          .toList(),
      schedules: ((json['schedules'] as List?) ?? [])
          .map((e) => WorkspaceSchedule.fromJson(e as Map<String, dynamic>))
          .toList(),
      tasks: ((json['tasks'] as List?) ?? [])
          .map((e) => WorkspaceTask.fromJson(e as Map<String, dynamic>))
          .toList(),
      notes: ((json['notes'] as List?) ?? [])
          .map((e) => WorkspaceNote.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
