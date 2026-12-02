import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../data/models/task_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/schedule_provider.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/compact_picker_field.dart';

/// Màn hình Thêm / Chỉnh sửa Công việc nhỏ (gắn vào Mục lớn hoặc Việc khác / Tự do).
class TaskFormScreen extends StatefulWidget {
  final TaskModel? task;
  final String? initialScheduleId;

  const TaskFormScreen({super.key, this.task, this.initialScheduleId});

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _customCategoryController = TextEditingController();

  String? _scheduleId;
  late String _selectedCategory;
  late int _priority;
  DateTime? _dueDate;
  late int _remindBeforeMinutes;
  late int _repeatCount;
  late int _repeatIntervalSeconds;
  String? _validationError;
  bool _isSaving = false;

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _scheduleId = t?.scheduleId ?? widget.initialScheduleId;
    _titleController.text = t?.title ?? '';
    _descController.text = t?.description ?? '';

    final rawCat = t?.category ?? AppColors.defaultCategories.first;
    if (AppColors.defaultCategories.contains(rawCat)) {
      _selectedCategory = rawCat;
    } else {
      _selectedCategory = 'Khác';
      _customCategoryController.text = rawCat;
    }

    _priority = t?.priority ?? 1;
    _dueDate = t?.dueDate != null
        ? DateTime.fromMillisecondsSinceEpoch(t!.dueDate!)
        : null;
    _remindBeforeMinutes = t?.remindBeforeMinutes ?? 10;
    _repeatCount = t?.repeatCount ?? 1;
    _repeatIntervalSeconds = t?.repeatIntervalSeconds ?? 60;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  String get _resolvedCategory {
    if (_selectedCategory == 'Khác') {
      final custom = _customCategoryController.text.trim();
      return custom.isNotEmpty ? custom : 'Khác';
    }
    return _selectedCategory;
  }

  Future<void> _pickDueDate() async {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final initialDate = _dueDate ?? now.add(const Duration(minutes: 15));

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
      setState(() => _validationError = 'Vui lòng nhập tiêu đề công việc.');
      return;
    }

    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    final auth = context.read<AuthProvider>();
    final taskProvider = context.read<TaskProvider>();
    final category = _resolvedCategory;

    try {
      if (_isEditing) {
        final updated = widget.task!.copyWith(
          scheduleId: _scheduleId,
          clearScheduleId: _scheduleId == null,
          title: title,
          description: _descController.text.trim(),
          category: category,
          priority: _priority,
          dueDate: _dueDate?.millisecondsSinceEpoch,
          clearDueDate: _dueDate == null,
          remindBeforeMinutes: _remindBeforeMinutes,
          repeatIntervalSeconds: _repeatIntervalSeconds,
          repeatCount: _repeatCount,
        );
        await taskProvider.updateTask(updated);
      } else {
        await taskProvider.addTask(
          userId: auth.effectiveUserId,
          scheduleId: _scheduleId,
          title: title,
          description: _descController.text.trim(),
          category: category,
          priority: _priority,
          dueDate: _dueDate?.millisecondsSinceEpoch,
          remindBeforeMinutes: _remindBeforeMinutes,
          repeatIntervalSeconds: _repeatIntervalSeconds,
          repeatCount: _repeatCount,
        );
      }
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  static String _prioritySubtitle(int p) {
    switch (p) {
      case 2:
        return 'Khẩn cấp, cần ưu tiên hoàn thành sớm';
      case 1:
        return 'Quan trọng vừa phải';
      default:
        return 'Không gấp, xử lý khi rảnh';
    }
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);
    final schedules = context.watch<ScheduleProvider>().allSchedules;
    final validScheduleId =
        schedules.any((s) => s.id == _scheduleId) ? _scheduleId : null;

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
        title: Text(_isEditing ? 'Chỉnh sửa công việc' : 'Thêm công việc'),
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
                    Text('Tiêu đề *', style: shadTheme.textTheme.small),
                    const SizedBox(height: 6),
                    ShadInput(
                      controller: _titleController,
                      placeholder: const Text('VD: Hoàn thành báo cáo tuần'),
                    ),
                    const SizedBox(height: 12),
                    Text('Mô tả chi tiết', style: shadTheme.textTheme.small),
                    const SizedBox(height: 6),
                    ShadInput(
                      controller: _descController,
                      placeholder: const Text('Ghi chú thêm cho công việc...'),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 14),

                    // Gom gọn Danh mục & Ưu tiên trên 1 hàng bằng CompactPickerField chuẩn Shadcn
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: CompactPickerField<String>(
                            label: 'Danh mục',
                            sheetTitle: 'Chọn danh mục',
                            prefixIcon: LucideIcons.tag,
                            value: _selectedCategory,
                            options: AppColors.defaultCategories
                                .map(
                                  (cat) => PickerOption<String>(
                                    value: cat,
                                    label: cat,
                                    subtitle: cat == 'Khác'
                                        ? 'Tự nhập tên danh mục riêng'
                                        : null,
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedCategory = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: CompactPickerField<int>(
                            label: 'Mức ưu tiên',
                            sheetTitle: 'Chọn mức độ ưu tiên',
                            value: _priority,
                            options: [2, 1, 0]
                                .map(
                                  (p) => PickerOption<int>(
                                    value: p,
                                    label: AppColors.priorityLabel(p),
                                    subtitle: _prioritySubtitle(p),
                                    leading: PriorityDot(
                                      color: AppColors.priorityColor(p),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _priority = v),
                          ),
                        ),
                      ],
                    ),

                    // Khi chọn "Khác" -> trượt mượt ô nhập danh mục tùy chỉnh
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _selectedCategory == 'Khác'
                          ? Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: ShadInput(
                                controller: _customCategoryController,
                                placeholder: const Text(
                                  'Nhập danh mục tùy chỉnh (VD: Mua sắm, Sức khỏe...)',
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),

                    const SizedBox(height: 12),

                    // Thu gọn phần Thuộc mục lớn (Lịch trình)
                    CompactPickerField<String?>(
                      label: 'Thuộc mục lớn (Lịch trình)',
                      sheetTitle: 'Gắn vào Mục lớn',
                      prefixIcon: LucideIcons.calendar,
                      value: validScheduleId,
                      options: [
                        const PickerOption<String?>(
                          value: null,
                          label: 'Việc khác / Tự do',
                          subtitle: 'Công việc lẻ không gắn lịch cố định',
                        ),
                        ...schedules.map(
                          (s) => PickerOption<String?>(
                            value: s.id,
                            label: s.title,
                            subtitle:
                                '${DateFormatter.dayOfWeekLabel(s.dayOfWeek)} • ${s.startTime} - ${s.endTime}',
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _scheduleId = v),
                    ),

                    const SizedBox(height: 14),

                    // Hạn chót & Nhắc nhở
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
                                        ? 'Chọn ngày & giờ hạn chót'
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
                                                (count) => PickerOption<int>(
                                                  value: count,
                                                  label: '$count lần',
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
                                    label: 'Khoảng cách giữa các lần nhắc',
                                    sheetTitle: 'Khoảng cách nhắc lại',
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

                    if (_validationError != null) ...[
                      const SizedBox(height: 12),
                      ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: const Text('Thiếu thông tin'),
                        description: Text(_validationError!),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ShadButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isEditing ? 'Lưu thay đổi' : 'Tạo công việc'),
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
