import 'dart:convert';

/// Khung giờ bắt đầu – kết thúc cho một thứ cụ thể trong tuần (HH:mm).
class DayTimeRange {
  final String startTime;
  final String endTime;

  const DayTimeRange({
    required this.startTime,
    required this.endTime,
  });

  bool get isValid => startTime.trim().isNotEmpty && endTime.trim().isNotEmpty;

  String get formatted => '$startTime - $endTime';

  Map<String, dynamic> toJson() => {
        'startTime': startTime,
        'endTime': endTime,
      };

  factory DayTimeRange.fromJson(Map<String, dynamic> json) {
    return DayTimeRange(
      startTime:
          ((json['startTime'] ?? json['start']) as String? ?? '').trim(),
      endTime: ((json['endTime'] ?? json['end']) as String? ?? '').trim(),
    );
  }
}

/// Model Mục lớn / Lịch trình hỗ trợ:
/// - Khung giờ tùy chọn (mặc định không có) và khung giờ riêng từng thứ trong tuần
/// - Chọn nhiều thứ trong tuần + công tắc lặp lại hằng tuần (mặc định TẮT = chỉ áp dụng tuần đang chọn)
/// - Hạn chót (dueDate) & cấu hình nhắc nhở
class ScheduleModel {
  final String id;
  final String userId;
  final String title;
  final int dayOfWeek; // 1 (Thứ 2) -> 7 (Chủ nhật)
  final String? scheduleDate; // yyyy-MM-dd (ngày cụ thể)
  final bool isRecurring; // true = lặp lại hằng tuần, false = chỉ trong tuần của scheduleDate
  final List<int> repeatDays; // VD: [1, 3, 5] = T2, T4, T6 (rỗng = chỉ 1 ngày scheduleDate)
  final String startTime; // HH:mm hoặc '' nếu không đặt khung giờ mặc định
  final String endTime; // HH:mm hoặc '' nếu không đặt khung giờ mặc định
  final Map<int, DayTimeRange> dayTimeRanges; // Khung giờ riêng theo từng thứ (1..7)
  final String location;
  final String note;
  final String colorHex;
  final int? dueDate; // epoch ms (hạn chót tùy chọn)
  final int remindBeforeMinutes;
  final int repeatCount;
  final int repeatIntervalSeconds;
  final int updatedAt;
  final bool isDeleted;
  final bool isSynced;

  const ScheduleModel({
    required this.id,
    required this.userId,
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
    this.repeatCount = 1,
    this.repeatIntervalSeconds = 60,
    required this.updatedAt,
    this.isDeleted = false,
    this.isSynced = false,
  });

  bool get hasTimeRange =>
      startTime.trim().isNotEmpty && endTime.trim().isNotEmpty;

  bool get hasCustomDayTimeRanges => dayTimeRanges.isNotEmpty;

  /// Lấy khung giờ hiệu lực cho đúng thứ [weekday] (1..7): ưu tiên khung giờ riêng của thứ đó,
  /// nếu không có thì rơi về khung giờ chung (startTime/endTime).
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

  /// Danh sách các thứ mà lịch này diễn ra.
  List<int> get effectiveRepeatDays {
    if (repeatDays.isNotEmpty) return repeatDays;
    if (isRecurring) return [dayOfWeek];
    return const [];
  }

  bool get hasRepeatDays => effectiveRepeatDays.isNotEmpty;

  /// Nhãn ngắn hiển thị trên badge thẻ lịch trình.
  String get repeatBadgeLabel {
    final days = effectiveRepeatDays;
    if (days.isEmpty) return '';
    final daysText = formatRepeatDaysLabel(days);
    return isRecurring ? 'Hằng tuần • $daysText' : 'Tuần này • $daysText';
  }

  /// Chuỗi mô tả ngắn ngày lặp (VD: "Hằng ngày", "T2, T4, T6").
  static String formatRepeatDaysLabel(List<int> days) {
    if (days.isEmpty) return 'Không lặp';
    final sorted = days.toSet().toList()..sort();
    if (sorted.length == 7) return 'Hằng ngày';
    if (sorted.length == 5 &&
        sorted.first == 1 &&
        sorted.last == 5) {
      return 'T2 – T6';
    }
    const labels = {
      1: 'T2',
      2: 'T3',
      3: 'T4',
      4: 'T5',
      5: 'T6',
      6: 'T7',
      7: 'CN',
    };
    return sorted.map((d) => labels[d] ?? 'T$d').join(', ');
  }

  static List<int> parseRepeatDays(dynamic raw) {
    if (raw == null) return const [];
    if (raw is List) {
      return raw
          .map((e) => int.tryParse(e.toString()))
          .whereType<int>()
          .where((d) => d >= 1 && d <= 7)
          .toSet()
          .toList()
        ..sort();
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return const [];
    return str
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .where((d) => d >= 1 && d <= 7)
        .toSet()
        .toList()
      ..sort();
  }

  static String encodeRepeatDays(List<int> days) {
    if (days.isEmpty) return '';
    final sorted = days.toSet().where((d) => d >= 1 && d <= 7).toList()..sort();
    return sorted.join(',');
  }

  static Map<int, DayTimeRange> parseDayTimeRanges(dynamic raw) {
    if (raw == null) return const {};
    Map<dynamic, dynamic>? decoded;
    if (raw is Map) {
      decoded = raw;
    } else if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == '{}') return const {};
      try {
        final obj = jsonDecode(trimmed);
        if (obj is Map) decoded = obj;
      } catch (_) {
        return const {};
      }
    }
    if (decoded == null || decoded.isEmpty) return const {};
    final result = <int, DayTimeRange>{};
    for (final entry in decoded.entries) {
      final day = int.tryParse(entry.key.toString().trim());
      if (day == null || day < 1 || day > 7) continue;
      if (entry.value is Map) {
        final range = DayTimeRange.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        if (range.isValid) {
          result[day] = range;
        }
      }
    }
    return result;
  }

  static Map<String, Map<String, dynamic>> dayTimeRangesToJsonMap(
    Map<int, DayTimeRange> ranges,
  ) {
    if (ranges.isEmpty) return const {};
    final map = <String, Map<String, dynamic>>{};
    final keys = ranges.keys.toList()..sort();
    for (final day in keys) {
      if (day < 1 || day > 7) continue;
      final r = ranges[day];
      if (r != null && r.isValid) {
        map[day.toString()] = r.toJson();
      }
    }
    return map;
  }

  static String encodeDayTimeRanges(Map<int, DayTimeRange> ranges) {
    final map = dayTimeRangesToJsonMap(ranges);
    return map.isEmpty ? '{}' : jsonEncode(map);
  }

  static DateTime mondayOf(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  /// Chuẩn hóa DateTime thành chuỗi yyyy-MM-dd.
  static String formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime _anchorDate() {
    if (scheduleDate != null && scheduleDate!.isNotEmpty) {
      final parsed = DateTime.tryParse(scheduleDate!);
      if (parsed != null) return parsed;
    }
    final created = DateTime.fromMillisecondsSinceEpoch(updatedAt);
    final createdMonday = mondayOf(created);
    return createdMonday.add(Duration(days: dayOfWeek - 1));
  }

  /// Kiểm tra lịch trình này có diễn ra vào đúng ngày [date] hay không:
  /// - Nếu [isRecurring] = true: lặp hằng tuần vào các thứ trong [repeatDays] (hoặc [dayOfWeek]).
  /// - Nếu [isRecurring] = false:
  ///   + Nếu có chọn nhiều thứ ([repeatDays] khác rỗng): chỉ diễn ra trong đúng tuần của [scheduleDate].
  ///   + Nếu không chọn thứ nào: chỉ diễn ra đúng ngày [scheduleDate].
  bool occursOnDate(DateTime date) {
    if (isRecurring) {
      final days = repeatDays.isNotEmpty ? repeatDays : [dayOfWeek];
      return days.contains(date.weekday);
    }
    final anchor = _anchorDate();
    if (repeatDays.isNotEmpty) {
      return mondayOf(anchor) == mondayOf(date) &&
          repeatDays.contains(date.weekday);
    }
    return formatIsoDate(anchor) == formatIsoDate(date);
  }

  ScheduleModel copyWith({
    String? id,
    String? userId,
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
    int? repeatCount,
    int? repeatIntervalSeconds,
    int? updatedAt,
    bool? isDeleted,
    bool? isSynced,
  }) {
    return ScheduleModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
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
      repeatCount: repeatCount ?? this.repeatCount,
      repeatIntervalSeconds:
          repeatIntervalSeconds ?? this.repeatIntervalSeconds,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'day_of_week': dayOfWeek,
      'schedule_date': scheduleDate,
      'is_recurring': isRecurring ? 1 : 0,
      'repeat_days': encodeRepeatDays(repeatDays),
      'start_time': startTime,
      'end_time': endTime,
      'day_time_ranges': encodeDayTimeRanges(dayTimeRanges),
      'location': location,
      'note': note,
      'color_hex': colorHex,
      'due_date': dueDate,
      'remind_before_minutes': remindBeforeMinutes,
      'repeat_count': repeatCount,
      'repeat_interval_seconds': repeatIntervalSeconds,
      'updated_at': updatedAt,
      'is_deleted': isDeleted ? 1 : 0,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  factory ScheduleModel.fromMap(Map<String, dynamic> map) {
    final isRec = (map['is_recurring'] as int? ?? 0) == 1;
    final parsedRepeat = parseRepeatDays(map['repeat_days']);
    final day = (map['day_of_week'] as int?) ?? 1;
    return ScheduleModel(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      title: map['title'] as String,
      dayOfWeek: day,
      scheduleDate: map['schedule_date'] as String?,
      isRecurring: isRec,
      repeatDays: parsedRepeat.isNotEmpty
          ? parsedRepeat
          : (isRec ? [day] : const []),
      startTime: (map['start_time'] as String?) ?? '',
      endTime: (map['end_time'] as String?) ?? '',
      dayTimeRanges: parseDayTimeRanges(map['day_time_ranges']),
      location: (map['location'] as String?) ?? '',
      note: (map['note'] as String?) ?? '',
      colorHex: (map['color_hex'] as String?) ?? '#DBEAFE',
      dueDate: map['due_date'] as int?,
      remindBeforeMinutes: (map['remind_before_minutes'] as int?) ?? 10,
      repeatCount: (map['repeat_count'] as int?) ?? 1,
      repeatIntervalSeconds: (map['repeat_interval_seconds'] as int?) ?? 60,
      updatedAt: map['updated_at'] as int,
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      isSynced: (map['is_synced'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'dayOfWeek': dayOfWeek,
      'scheduleDate': scheduleDate,
      'isRecurring': isRecurring,
      'repeatDays': repeatDays,
      'startTime': startTime,
      'endTime': endTime,
      'dayTimeRanges': dayTimeRangesToJsonMap(dayTimeRanges),
      'location': location,
      'note': note,
      'colorHex': colorHex,
      'dueDate': dueDate,
      'remindBeforeMinutes': remindBeforeMinutes,
      'repeatCount': repeatCount,
      'repeatIntervalSeconds': repeatIntervalSeconds,
      'updatedAt': updatedAt,
      'isDeleted': isDeleted,
    };
  }

  factory ScheduleModel.fromJson(
    Map<String, dynamic> json, {
    String? idOverride,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final day = (json['dayOfWeek'] as num?)?.toInt() ?? 1;
    final isRec = (json['isRecurring'] as bool?) ?? false;
    final parsedRepeat = parseRepeatDays(json['repeatDays']);
    return ScheduleModel(
      id: idOverride ?? (json['id'] as String? ?? ''),
      userId: (json['userId'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      dayOfWeek: day,
      scheduleDate: json['scheduleDate'] as String?,
      isRecurring: isRec,
      repeatDays: parsedRepeat.isNotEmpty
          ? parsedRepeat
          : (isRec ? [day] : const []),
      startTime: (json['startTime'] as String?) ?? '',
      endTime: (json['endTime'] as String?) ?? '',
      dayTimeRanges: parseDayTimeRanges(json['dayTimeRanges']),
      location: (json['location'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      colorHex: (json['colorHex'] as String?) ?? '#DBEAFE',
      dueDate: (json['dueDate'] as num?)?.toInt(),
      remindBeforeMinutes: (json['remindBeforeMinutes'] as num?)?.toInt() ?? 10,
      repeatCount: (json['repeatCount'] as num?)?.toInt() ?? 1,
      repeatIntervalSeconds:
          (json['repeatIntervalSeconds'] as num?)?.toInt() ?? 60,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? now,
      isDeleted: (json['isDeleted'] as bool?) ?? false,
      isSynced: true,
    );
  }
}
