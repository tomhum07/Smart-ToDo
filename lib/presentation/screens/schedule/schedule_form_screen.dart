import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../data/models/schedule_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/schedule_provider.dart';
import '../../widgets/compact_picker_field.dart';
import '../../widgets/schedule_days_time_section.dart';

/// Màn hình Thêm / Chỉnh sửa Mục lớn (Cá nhân):
/// - Khung giờ mặc định không có (tùy chọn bật thêm)
/// - Lặp lại theo từng ngày trong tuần kiểu báo thức (T2..CN)
/// - Hạn chót & thời gian nhắc nhở giống phần Công việc
class ScheduleFormScreen extends StatefulWidget {
  final ScheduleModel? schedule;

  const ScheduleFormScreen({super.key, this.schedule});

  @override
  State<ScheduleFormScreen> createState() => _ScheduleFormScreenState();
}

class _ScheduleFormScreenState extends State<ScheduleFormScreen> {
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _noteController = TextEditingController();

  late DateTime _selectedDate;
  late Set<int> _repeatDays;
  late bool _isRecurring;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  late bool _usePerDayTimes;
  final Map<int, ({TimeOfDay start, TimeOfDay end})> _perDayTimes = {};
  DateTime? _dueDate;
  late int _remindBeforeMinutes;
  late int _repeatCount;
  late int _repeatIntervalSeconds;
  late String _colorHex;
  String? _validationError;
  bool _isSaving = false;

  bool get _isEditing => widget.schedule != null;
  bool get _hasTimeRange => _startTime != null && _endTime != null;

  @override
  void initState() {
    super.initState();
    final s = widget.schedule;
    final defaultDate = context.read<ScheduleProvider>().selectedDate;
    _titleController.text = s?.title ?? '';
    _locationController.text = s?.location ?? '';
    _noteController.text = s?.note ?? '';
    _selectedDate = (s?.scheduleDate != null
            ? DateTime.tryParse(s!.scheduleDate!)
            : null) ??
        defaultDate;
    _repeatDays = Set<int>.from(s?.effectiveRepeatDays ?? const []);
    _isRecurring = s?.isRecurring ?? false;
    if (s != null && s.hasTimeRange) {
      _startTime = _parseTime(s.startTime);
      _endTime = _parseTime(s.endTime);
    } else if (s != null && s.hasCustomDayTimeRanges) {
      final first = s.dayTimeRanges.values.first;
      _startTime = _parseTime(first.startTime);
      _endTime = _parseTime(first.endTime);
    }
    _usePerDayTimes = s != null && s.hasCustomDayTimeRanges;
    if (s != null && s.hasCustomDayTimeRanges) {
      for (final entry in s.dayTimeRanges.entries) {
        _perDayTimes[entry.key] = (
          start: _parseTime(entry.value.startTime),
          end: _parseTime(entry.value.endTime),
        );
      }
    }
    _dueDate = s?.dueDate != null
        ? DateTime.fromMillisecondsSinceEpoch(s!.dueDate!)
        : null;
    _remindBeforeMinutes = s?.remindBeforeMinutes ?? 10;
    _repeatCount = s?.repeatCount ?? 1;
    _repeatIntervalSeconds = s?.repeatIntervalSeconds ?? 60;
    _colorHex = s?.colorHex ?? AppColors.noteColorHexes[2];
  }

  TimeOfDay _parseTime(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.isNotEmpty ? parts[0] : '7') ?? 7;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime({required bool isStart}) async {
    FocusScope.of(context).unfocus();
    final initial = isStart
        ? (_startTime ?? const TimeOfDay(hour: 7, minute: 30))
        : (_endTime ?? const TimeOfDay(hour: 9, minute: 30));
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
        _endTime ??= TimeOfDay(
          hour: (picked.hour + 1).clamp(0, 23),
          minute: picked.minute,
        );
      } else {
        _endTime = picked;
        _startTime ??= const TimeOfDay(hour: 7, minute: 30);
      }
    });
  }

  Future<void> _pickDueDate() async {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final initialDate = _dueDate ?? now.add(const Duration(hours: 1));

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted) return;

    final time = pickedTime ?? const TimeOfDay(hour: 23, minute: 59);
    setState(() {
      _dueDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(
        () => _validationError = 'Vui lòng nhập tên sự kiện / mục lớn.',
      );
      return;
    }

    if (_hasTimeRange) {
      final timeErr = ScheduleDaysAndTimeSection.validateTimes(
        startTime: _startTime,
        endTime: _endTime,
        usePerDayTimes: _usePerDayTimes,
        selectedDays: _repeatDays,
        perDayTimes: _perDayTimes,
      );
      if (timeErr != null) {
        setState(() => _validationError = timeErr);
        return;
      }
    }

    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    final auth = context.read<AuthProvider>();
    final scheduleProvider = context.read<ScheduleProvider>();
    final dayTimeRanges = ScheduleDaysAndTimeSection.buildDayTimeRangesMap(
      startTime: _startTime,
      endTime: _endTime,
      usePerDayTimes: _usePerDayTimes,
      selectedDays: _repeatDays,
      perDayTimes: _perDayTimes,
    );

    try {
      await scheduleProvider.saveSchedule(
        existing: widget.schedule,
        userId: auth.effectiveUserId,
        title: title,
        dayOfWeek: _selectedDate.weekday,
        scheduleDate: _selectedDate,
        isRecurring: _isRecurring,
        repeatDays: _repeatDays.toList()..sort(),
        startTime: _hasTimeRange ? _formatTime(_startTime!) : '',
        endTime: _hasTimeRange ? _formatTime(_endTime!) : '',
        dayTimeRanges: dayTimeRanges,
        location: _locationController.text.trim(),
        note: _noteController.text.trim(),
        colorHex: _colorHex,
        dueDate: _dueDate?.millisecondsSinceEpoch,
        remindBeforeMinutes: _remindBeforeMinutes,
        repeatCount: _repeatCount,
        repeatIntervalSeconds: _repeatIntervalSeconds,
      );
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);

    const remindOptions = <(int, String)>[
      (0, 'Không nhắc'),
      (1, '1 phút'),
      (5, '5 phút'),
      (10, '10 phút'),
      (15, '15 phút'),
      (30, '30 phút'),
      (60, '1 giờ'),
      (1440, '1 ngày'),
    ];
    const intervalOptions = <(int, String)>[
      (30, '30 giây'),
      (60, '1 phút'),
      (120, '2 phút'),
      (300, '5 phút'),
      (600, '10 phút'),
    ];

    final effectiveRemind =
        remindOptions.any((e) => e.$1 == _remindBeforeMinutes)
            ? _remindBeforeMinutes
            : 10;
    final effectiveRepeat =
        (_repeatCount >= 1 && _repeatCount <= 5) ? _repeatCount : 1;
    final effectiveInterval =
        intervalOptions.any((e) => e.$1 == _repeatIntervalSeconds)
            ? _repeatIntervalSeconds
            : 60;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Chỉnh sửa mục lớn' : 'Thêm mục lớn mới'),
      ),
      body: SafeArea(
        child: ResponsiveCenterContainer(
          maxWidth: 720,
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 14,
            ),
            children: [
              ShadCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tên sự kiện / Mục lớn *',
                      style: shadTheme.textTheme.small,
                    ),
                    const SizedBox(height: 6),
                    ShadInput(
                      controller: _titleController,
                      placeholder: const Text('VD: Họp kế hoạch tuần'),
                    ),
                    const SizedBox(height: 14),

                    // Ngày diễn ra
                    Text(
                      'Ngày diễn ra',
                      style: shadTheme.textTheme.muted.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ShadButton.outline(
                      onPressed: _pickDate,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.calendar, size: 16),
                          const SizedBox(width: 8),
                          Text(
                            '${DateFormatter.dayOfWeekLabel(_selectedDate.weekday)}, ${DateFormatter.formatDate(_selectedDate)}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Chọn các thứ, công tắc lặp hằng tuần & khung giờ (chung hoặc riêng từng thứ)
                    ScheduleDaysAndTimeSection(
                      selectedDays: _repeatDays,
                      onToggleDay: (day) {
                        setState(() {
                          if (_repeatDays.contains(day)) {
                            _repeatDays.remove(day);
                            _perDayTimes.remove(day);
                            if (_repeatDays.length < 2) {
                              _usePerDayTimes = false;
                            }
                          } else {
                            _repeatDays.add(day);
                            if (_hasTimeRange && !_perDayTimes.containsKey(day)) {
                              _perDayTimes[day] = (
                                start: _startTime!,
                                end: _endTime!,
                              );
                            }
                          }
                        });
                      },
                      isRecurring: _isRecurring,
                      onRecurringChanged: (v) =>
                          setState(() => _isRecurring = v),
                      startTime: _startTime,
                      endTime: _endTime,
                      onAddDefaultTime: () {
                        setState(() {
                          _startTime = const TimeOfDay(hour: 7, minute: 30);
                          _endTime = const TimeOfDay(hour: 9, minute: 30);
                        });
                      },
                      onRemoveTime: () {
                        setState(() {
                          _startTime = null;
                          _endTime = null;
                          _usePerDayTimes = false;
                          _perDayTimes.clear();
                        });
                      },
                      onPickDefaultStart: () => _pickTime(isStart: true),
                      onPickDefaultEnd: () => _pickTime(isStart: false),
                      usePerDayTimes: _usePerDayTimes,
                      onUsePerDayTimesChanged: (v) {
                        setState(() {
                          _usePerDayTimes = v;
                          if (v && _hasTimeRange) {
                            for (final d in _repeatDays) {
                              _perDayTimes.putIfAbsent(
                                d,
                                () => (start: _startTime!, end: _endTime!),
                              );
                            }
                          }
                        });
                      },
                      perDayTimes: _perDayTimes,
                      onPickDayTime: (day, isStart) async {
                        FocusScope.of(context).unfocus();
                        final current = _perDayTimes[day] ??
                            (
                              start: _startTime ??
                                  const TimeOfDay(hour: 7, minute: 30),
                              end: _endTime ??
                                  const TimeOfDay(hour: 9, minute: 30),
                            );
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: isStart ? current.start : current.end,
                          builder: (c, child) => MediaQuery(
                            data: MediaQuery.of(c)
                                .copyWith(alwaysUse24HourFormat: true),
                            child: child!,
                          ),
                        );
                        if (picked == null || !mounted) return;
                        setState(() {
                          _perDayTimes[day] = isStart
                              ? (start: picked, end: current.end)
                              : (start: current.start, end: picked);
                        });
                      },
                    ),
                    const SizedBox(height: 14),

                    // Hạn chót & Thời gian thông báo (như phần Công việc)
                    Text(
                      'Hạn chót & Nhắc nhở',
                      style: shadTheme.textTheme.muted.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ShadButton.outline(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            onPressed: _pickDueDate,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.calendarClock,
                                  size: 16,
                                  color: _dueDate != null
                                      ? shadTheme.colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _dueDate == null
                                        ? 'Chọn hạn chót (tùy chọn)'
                                        : DateFormatter.formatDateTime(
                                            _dueDate!,
                                          ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_dueDate != null) ...[
                          const SizedBox(width: 6),
                          ShadButton.ghost(
                            padding: const EdgeInsets.all(8),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _dueDate = null);
                            },
                            child: const Icon(LucideIcons.x, size: 18),
                          ),
                        ],
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _dueDate == null
                          ? const SizedBox.shrink()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: CompactPickerField<int>(
                                        label: 'Nhắc trước',
                                        sheetTitle: 'Nhắc trước hạn chót',
                                        prefixIcon: LucideIcons.bell,
                                        value: effectiveRemind,
                                        options: remindOptions
                                            .map(
                                              (item) => PickerOption<int>(
                                                value: item.$1,
                                                label: item.$2,
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (v) => setState(
                                          () => _remindBeforeMinutes = v,
                                        ),
                                      ),
                                    ),
                                    if (effectiveRemind > 0) ...[
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: CompactPickerField<int>(
                                          label: 'Số lần nhắc',
                                          sheetTitle: 'Số lần nhắc lại',
                                          prefixIcon: LucideIcons.repeat,
                                          value: effectiveRepeat,
                                          options: [1, 2, 3, 4, 5]
                                              .map(
                                                (c) => PickerOption<int>(
                                                  value: c,
                                                  label: '$c lần',
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (v) => setState(
                                            () => _repeatCount = v,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (effectiveRemind > 0 &&
                                    effectiveRepeat > 1) ...[
                                  const SizedBox(height: 10),
                                  CompactPickerField<int>(
                                    label: 'Khoảng cách nhắc',
                                    sheetTitle: 'Khoảng cách giữa các lần nhắc',
                                    prefixIcon: LucideIcons.timer,
                                    value: effectiveInterval,
                                    options: intervalOptions
                                        .map(
                                          (item) => PickerOption<int>(
                                            value: item.$1,
                                            label: item.$2,
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) => setState(
                                      () => _repeatIntervalSeconds = v,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 14),

                    Text('Địa điểm / Phòng học', style: shadTheme.textTheme.small),
                    const SizedBox(height: 6),
                    ShadInput(
                      controller: _locationController,
                      placeholder: const Text('VD: Phòng B4-202 hoặc Google Meet'),
                    ),
                    const SizedBox(height: 12),
                    Text('Ghi chú thêm', style: shadTheme.textTheme.small),
                    const SizedBox(height: 6),
                    ShadInput(
                      controller: _noteController,
                      placeholder: const Text('Mô tả thêm (tùy chọn)...'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 14),
                    Text('Màu nhận diện', style: shadTheme.textTheme.small),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: AppColors.noteColorHexes.map((hex) {
                        final isSelected = _colorHex == hex;
                        return GestureDetector(
                          onTap: () => setState(() => _colorHex = hex),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.fromHex(hex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? shadTheme.colorScheme.primary
                                    : Colors.grey.shade400,
                                width: isSelected ? 3 : 1,
                              ),
                            ),
                            child: isSelected
                                ? const Icon(
                                    LucideIcons.check,
                                    size: 15,
                                    color: Colors.black87,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    if (_validationError != null) ...[
                      const SizedBox(height: 12),
                      ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: const Text('Thông tin chưa hợp lệ'),
                        description: Text(_validationError!),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ShadButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isEditing ? 'Lưu thay đổi' : 'Thêm mục lớn'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
