import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/date_formatter.dart';
import '../../data/models/schedule_model.dart';
import '../../data/models/workspace_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/schedule_provider.dart';
import '../../providers/workspace_provider.dart';
import 'compact_picker_field.dart';
import 'full_screen_image_viewer.dart';
import 'schedule_days_time_section.dart';
import 'swipe_to_delete_tile.dart';
import 'workspace_members_sheet.dart';

/// Giao diện nội dung khi người dùng đang xem một Không gian Chia sẻ Nhóm (Shared Workspace).
/// Hiển thị Mục lớn chung, Công việc nhỏ có phân công thành viên & Ghi chú chung theo ngày.
class SharedWorkspaceBody extends StatefulWidget {
  final DateTime selectedDate;
  final ScrollController? scrollController;
  final ValueListenable<({String taskId, int nonce})?>? focusTaskRequest;

  const SharedWorkspaceBody({
    super.key,
    required this.selectedDate,
    this.scrollController,
    this.focusTaskRequest,
  });

  static TimeOfDay _parseTimeOfDay(String hhmm, TimeOfDay fallback) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  static Future<void> showEditScheduleDialog(
    BuildContext context,
    WorkspaceOverview overview,
    DateTime selectedDate,
    WorkspaceSchedule schedule,
  ) =>
      showAddScheduleDialog(
        context,
        overview,
        selectedDate,
        existingSchedule: schedule,
      );

  static Future<void> showAddScheduleDialog(
    BuildContext context,
    WorkspaceOverview overview,
    DateTime selectedDate, {
    WorkspaceSchedule? existingSchedule,
  }) async {
    final isEditing = existingSchedule != null;
    final titleCtrl =
        TextEditingController(text: existingSchedule?.title ?? '');
    final locationCtrl =
        TextEditingController(text: existingSchedule?.location ?? '');
    final noteCtrl = TextEditingController(text: existingSchedule?.note ?? '');
    TimeOfDay? startTime = (existingSchedule != null &&
            existingSchedule.hasTimeRange)
        ? _parseTimeOfDay(
            existingSchedule.startTime,
            const TimeOfDay(hour: 7, minute: 30),
          )
        : (existingSchedule != null && existingSchedule.hasCustomDayTimeRanges)
            ? _parseTimeOfDay(
                existingSchedule.dayTimeRanges.values.first.startTime,
                const TimeOfDay(hour: 7, minute: 30),
              )
            : null;
    TimeOfDay? endTime = (existingSchedule != null &&
            existingSchedule.hasTimeRange)
        ? _parseTimeOfDay(
            existingSchedule.endTime,
            const TimeOfDay(hour: 9, minute: 30),
          )
        : (existingSchedule != null && existingSchedule.hasCustomDayTimeRanges)
            ? _parseTimeOfDay(
                existingSchedule.dayTimeRanges.values.first.endTime,
                const TimeOfDay(hour: 9, minute: 30),
              )
            : null;
    final repeatDays = Set<int>.from(
      existingSchedule?.effectiveRepeatDays ?? const [],
    );
    var isRecurring = existingSchedule?.isRecurring ?? false;
    var usePerDayTimes =
        existingSchedule != null && existingSchedule.hasCustomDayTimeRanges;
    final perDayTimes = <int, ({TimeOfDay start, TimeOfDay end})>{};
    if (existingSchedule != null && existingSchedule.hasCustomDayTimeRanges) {
      for (final entry in existingSchedule.dayTimeRanges.entries) {
        perDayTimes[entry.key] = (
          start: _parseTimeOfDay(
            entry.value.startTime,
            const TimeOfDay(hour: 7, minute: 30),
          ),
          end: _parseTimeOfDay(
            entry.value.endTime,
            const TimeOfDay(hour: 9, minute: 30),
          ),
        );
      }
    }
    DateTime? dueDate = existingSchedule?.dueDate != null
        ? DateTime.fromMillisecondsSinceEpoch(existingSchedule!.dueDate!)
        : null;
    var remindBeforeMinutes = existingSchedule?.remindBeforeMinutes ?? 10;
    var isSaving = false;
    String? errorText;
    final messenger = ScaffoldMessenger.maybeOf(context);

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final shadTheme = ShadTheme.of(ctx);
            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
            final availableHeight =
                (MediaQuery.sizeOf(ctx).height - bottomInset)
                    .clamp(260.0, 900.0);
            final hasTimeRange = startTime != null && endTime != null;

            Future<void> pickDueDate() async {
              FocusScope.of(ctx).unfocus();
              HapticFeedback.selectionClick();
              final now = DateTime.now();
              final initial = dueDate ?? now.add(const Duration(hours: 1));
              final pickedDate = await showDatePicker(
                context: ctx,
                initialDate: initial,
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 5),
              );
              if (pickedDate == null || !ctx.mounted) return;
              final pickedTime = await showTimePicker(
                context: ctx,
                initialTime: TimeOfDay.fromDateTime(initial),
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              );
              if (!ctx.mounted) return;
              final time = pickedTime ?? const TimeOfDay(hour: 23, minute: 59);
              setModalState(() {
                dueDate = DateTime(
                  pickedDate.year,
                  pickedDate.month,
                  pickedDate.day,
                  time.hour,
                  time.minute,
                );
              });
            }

            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: availableHeight * 0.9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              isEditing
                                  ? 'Sửa Mục lớn chung'
                                  : 'Thêm Mục lớn chung',
                              style: shadTheme.textTheme.h4,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Ngày ${DateFormatter.formatDate(selectedDate)} • ${overview.workspace.name}',
                              style: shadTheme.textTheme.muted,
                            ),
                            const SizedBox(height: 14),
                            ShadInput(
                              controller: titleCtrl,
                              placeholder: const Text('VD: Họp tổng kết tuần'),
                            ),
                            const SizedBox(height: 12),
                            // Chọn các thứ, công tắc lặp hằng tuần & khung giờ (chung hoặc riêng từng thứ)
                            ScheduleDaysAndTimeSection(
                              selectedDays: repeatDays,
                              onToggleDay: (day) {
                                setModalState(() {
                                  if (repeatDays.contains(day)) {
                                    repeatDays.remove(day);
                                    perDayTimes.remove(day);
                                    if (repeatDays.length < 2) {
                                      usePerDayTimes = false;
                                    }
                                  } else {
                                    repeatDays.add(day);
                                    if (hasTimeRange &&
                                        !perDayTimes.containsKey(day)) {
                                      perDayTimes[day] = (
                                        start: startTime!,
                                        end: endTime!,
                                      );
                                    }
                                  }
                                });
                              },
                              isRecurring: isRecurring,
                              onRecurringChanged: (v) =>
                                  setModalState(() => isRecurring = v),
                              startTime: startTime,
                              endTime: endTime,
                              onAddDefaultTime: () {
                                setModalState(() {
                                  startTime =
                                      const TimeOfDay(hour: 7, minute: 30);
                                  endTime =
                                      const TimeOfDay(hour: 9, minute: 30);
                                });
                              },
                              onRemoveTime: () {
                                setModalState(() {
                                  startTime = null;
                                  endTime = null;
                                  usePerDayTimes = false;
                                  perDayTimes.clear();
                                });
                              },
                              onPickDefaultStart: () async {
                                final p = await showTimePicker(
                                  context: ctx,
                                  initialTime: startTime!,
                                  builder: (c, child) => MediaQuery(
                                    data: MediaQuery.of(c).copyWith(
                                      alwaysUse24HourFormat: true,
                                    ),
                                    child: child!,
                                  ),
                                );
                                if (p != null) {
                                  setModalState(() => startTime = p);
                                }
                              },
                              onPickDefaultEnd: () async {
                                final p = await showTimePicker(
                                  context: ctx,
                                  initialTime: endTime!,
                                  builder: (c, child) => MediaQuery(
                                    data: MediaQuery.of(c).copyWith(
                                      alwaysUse24HourFormat: true,
                                    ),
                                    child: child!,
                                  ),
                                );
                                if (p != null) {
                                  setModalState(() => endTime = p);
                                }
                              },
                              usePerDayTimes: usePerDayTimes,
                              onUsePerDayTimesChanged: (v) {
                                setModalState(() {
                                  usePerDayTimes = v;
                                  if (v && hasTimeRange) {
                                    for (final d in repeatDays) {
                                      perDayTimes.putIfAbsent(
                                        d,
                                        () =>
                                            (start: startTime!, end: endTime!),
                                      );
                                    }
                                  }
                                });
                              },
                              perDayTimes: perDayTimes,
                              onPickDayTime: (day, isStart) async {
                                FocusScope.of(ctx).unfocus();
                                final current = perDayTimes[day] ??
                                    (
                                      start: startTime ??
                                          const TimeOfDay(hour: 7, minute: 30),
                                      end: endTime ??
                                          const TimeOfDay(hour: 9, minute: 30),
                                    );
                                final picked = await showTimePicker(
                                  context: ctx,
                                  initialTime:
                                      isStart ? current.start : current.end,
                                  builder: (c, child) => MediaQuery(
                                    data: MediaQuery.of(c).copyWith(
                                      alwaysUse24HourFormat: true,
                                    ),
                                    child: child!,
                                  ),
                                );
                                if (picked != null) {
                                  setModalState(() {
                                    perDayTimes[day] = isStart
                                        ? (start: picked, end: current.end)
                                        : (start: current.start, end: picked);
                                  });
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            // Hạn chót & Nhắc trước
                            Row(
                              children: [
                                Expanded(
                                  child: ShadButton.outline(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    onPressed: pickDueDate,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.calendarClock,
                                          size: 16,
                                          color: dueDate != null
                                              ? shadTheme.colorScheme.primary
                                              : null,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            dueDate == null
                                                ? 'Chọn hạn chót (tùy chọn)'
                                                : DateFormatter.formatDateTime(
                                                    dueDate!,
                                                  ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (dueDate != null) ...[
                                  const SizedBox(width: 6),
                                  ShadButton.ghost(
                                    padding: const EdgeInsets.all(8),
                                    onPressed: () =>
                                        setModalState(() => dueDate = null),
                                    child: const Icon(LucideIcons.x, size: 16),
                                  ),
                                ],
                              ],
                            ),
                            if (dueDate != null) ...[
                              const SizedBox(height: 10),
                              CompactPickerField<int>(
                                label: 'Nhắc trước hạn chót',
                                sheetTitle: 'Nhắc trước hạn chót',
                                prefixIcon: LucideIcons.bell,
                                value: remindBeforeMinutes,
                                options: const [
                                  (0, 'Đúng giờ'),
                                  (1, '1 phút'),
                                  (5, '5 phút'),
                                  (10, '10 phút'),
                                  (15, '15 phút'),
                                  (30, '30 phút'),
                                  (60, '1 giờ'),
                                ]
                                    .map(
                                      (item) => PickerOption<int>(
                                        value: item.$1,
                                        label: item.$2,
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) => setModalState(
                                  () => remindBeforeMinutes = v,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            ShadInput(
                              controller: locationCtrl,
                              placeholder: const Text('Địa điểm (tùy chọn)'),
                            ),
                            const SizedBox(height: 10),
                            ShadInput(
                              controller: noteCtrl,
                              placeholder: const Text('Ghi chú thêm'),
                            ),
                            if (errorText != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                errorText!,
                                style: const TextStyle(
                                  color: Color(0xFFDC2626),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: ShadButton.outline(
                              onPressed:
                                  isSaving ? null : () => Navigator.pop(ctx),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ShadButton(
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      if (titleCtrl.text.trim().isEmpty) {
                                        setModalState(
                                          () => errorText =
                                              'Vui lòng nhập tên mục lớn.',
                                        );
                                        return;
                                      }
                                      if (hasTimeRange) {
                                        final timeErr =
                                            ScheduleDaysAndTimeSection
                                                .validateTimes(
                                          startTime: startTime,
                                          endTime: endTime,
                                          usePerDayTimes: usePerDayTimes,
                                          selectedDays: repeatDays,
                                          perDayTimes: perDayTimes,
                                        );
                                        if (timeErr != null) {
                                          setModalState(
                                            () => errorText = timeErr,
                                          );
                                          return;
                                        }
                                      }
                                      final sortedRepeat = repeatDays.toList()
                                        ..sort();
                                      final startStr =
                                          hasTimeRange ? fmt(startTime!) : '';
                                      final endStr =
                                          hasTimeRange ? fmt(endTime!) : '';
                                      final dayTimeRanges =
                                          ScheduleDaysAndTimeSection
                                              .buildDayTimeRangesMap(
                                        startTime: startTime,
                                        endTime: endTime,
                                        usePerDayTimes: usePerDayTimes,
                                        selectedDays: repeatDays,
                                        perDayTimes: perDayTimes,
                                      );
                                      if (isEditing) {
                                        final wsProvider =
                                            context.read<WorkspaceProvider>();
                                        HapticFeedback.lightImpact();
                                        Navigator.pop(ctx);
                                        wsProvider
                                            .updateSchedule(
                                              workspaceId:
                                                  overview.workspace.id,
                                              existing: existingSchedule,
                                              title: titleCtrl.text.trim(),
                                              date: selectedDate,
                                              isRecurring: isRecurring,
                                              repeatDays: sortedRepeat,
                                              startTime: startStr,
                                              endTime: endStr,
                                              dayTimeRanges: dayTimeRanges,
                                              location:
                                                  locationCtrl.text.trim(),
                                              note: noteCtrl.text.trim(),
                                              dueDate: dueDate
                                                  ?.millisecondsSinceEpoch,
                                              remindBeforeMinutes:
                                                  remindBeforeMinutes,
                                            )
                                            .catchError((Object e) {
                                          messenger?.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Lưu mục lớn thất bại: ${e.toString().replaceFirst('Exception: ', '')}',
                                              ),
                                            ),
                                          );
                                        });
                                        return;
                                      }
                                      setModalState(() {
                                        isSaving = true;
                                        errorText = null;
                                      });
                                      try {
                                        final auth =
                                            context.read<AuthProvider>();
                                        await context
                                            .read<WorkspaceProvider>()
                                            .addSchedule(
                                              workspaceId:
                                                  overview.workspace.id,
                                              title: titleCtrl.text.trim(),
                                              date: selectedDate,
                                              isRecurring: isRecurring,
                                              repeatDays: sortedRepeat,
                                              startTime: startStr,
                                              endTime: endStr,
                                              dayTimeRanges: dayTimeRanges,
                                              location:
                                                  locationCtrl.text.trim(),
                                              note: noteCtrl.text.trim(),
                                              dueDate: dueDate
                                                  ?.millisecondsSinceEpoch,
                                              remindBeforeMinutes:
                                                  remindBeforeMinutes,
                                              createdByName: auth.displayName,
                                            );
                                        HapticFeedback.lightImpact();
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          setModalState(() {
                                            isSaving = false;
                                            errorText = e
                                                .toString()
                                                .replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                );
                                          });
                                        }
                                      }
                                    },
                              child: isSaving
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text('Đang thêm...'),
                                      ],
                                    )
                                  : Text(
                                      isEditing
                                          ? 'Lưu thay đổi'
                                          : 'Thêm mục lớn',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
    locationCtrl.dispose();
    noteCtrl.dispose();
  }

  static Future<void> showEditTaskDialog(
    BuildContext context,
    WorkspaceOverview overview,
    WorkspaceTask task,
  ) =>
      showAddTaskDialog(
        context,
        overview,
        scheduleId: task.scheduleId,
        existingTask: task,
      );

  static Future<void> showAddTaskDialog(
    BuildContext context,
    WorkspaceOverview overview, {
    String? scheduleId,
    WorkspaceTask? existingTask,
  }) async {
    final isEditing = existingTask != null;
    final titleCtrl = TextEditingController(text: existingTask?.title ?? '');
    final descCtrl = TextEditingController(text: existingTask?.description ?? '');
    var priority = existingTask?.priority ?? 1;
    DateTime? dueDate = existingTask?.dueDate != null
        ? DateTime.fromMillisecondsSinceEpoch(existingTask!.dueDate!)
        : null;
    var remindBeforeMinutes = isEditing
        ? context
            .read<WorkspaceProvider>()
            .remindBeforeMinutesForTask(existingTask.id)
        : 10;
    WorkspaceMember? selectedAssignee;
    if (isEditing) {
      if (existingTask.assigneeUid != null) {
        for (final m in overview.members) {
          if (m.userUid == existingTask.assigneeUid) {
            selectedAssignee = m;
            break;
          }
        }
      }
    } else if (overview.members.isNotEmpty) {
      selectedAssignee = overview.members.first;
    }
    final currentUid = context.read<AuthProvider>().effectiveUserId;
    final isOwner = overview.workspace.ownerUid == currentUid;
    var allowMembersEdit = isEditing
        ? existingTask.allowMembersEdit
        : overview.workspace.allowMembersEditTasks;
    var isSaving = false;
    String? errorText;
    final messenger = ScaffoldMessenger.maybeOf(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final shadTheme = ShadTheme.of(ctx);
            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

            Future<void> pickDueDate() async {
              FocusScope.of(ctx).unfocus();
              final now = DateTime.now();
              final initial = dueDate ?? now.add(const Duration(hours: 1));
              final pickedDate = await showDatePicker(
                context: ctx,
                initialDate: initial,
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 5),
              );
              if (pickedDate == null || !ctx.mounted) return;
              final pickedTime = await showTimePicker(
                context: ctx,
                initialTime: TimeOfDay.fromDateTime(initial),
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              );
              if (!ctx.mounted) return;
              final time = pickedTime ?? const TimeOfDay(hour: 23, minute: 59);
              setModalState(() {
                dueDate = DateTime(
                  pickedDate.year,
                  pickedDate.month,
                  pickedDate.day,
                  time.hour,
                  time.minute,
                );
              });
            }

            final availableHeight =
                (MediaQuery.sizeOf(ctx).height - bottomInset).clamp(260.0, 900.0);

            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: availableHeight * 0.9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              isEditing
                                  ? 'Sửa Công việc nhóm'
                                  : 'Giao Công việc nhóm',
                              style: shadTheme.textTheme.h4,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isEditing
                                  ? 'Cập nhật nội dung, hạn chót & thành viên phụ trách.'
                                  : 'Phân công việc, đặt hạn chót & nhắc nhở cho thành viên.',
                              style: shadTheme.textTheme.muted,
                            ),
                            const SizedBox(height: 14),
                            ShadInput(
                              controller: titleCtrl,
                              placeholder: const Text(
                                'VD: Chuẩn bị slide thuyết trình',
                              ),
                            ),
                      const SizedBox(height: 10),
                      ShadInput(
                        controller: descCtrl,
                        placeholder: const Text('Mô tả chi tiết (tùy chọn)'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ShadButton.outline(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              onPressed: pickDueDate,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.calendarClock,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      dueDate == null
                                          ? 'Chọn hạn chót (Deadline)'
                                          : DateFormatter.formatDateTime(
                                              dueDate!,
                                            ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (dueDate != null) ...[
                            const SizedBox(width: 6),
                            ShadButton.ghost(
                              padding: const EdgeInsets.all(8),
                              onPressed: () =>
                                  setModalState(() => dueDate = null),
                              child: const Icon(LucideIcons.x, size: 16),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Gom gọn Mức ưu tiên & Nhắc trước hạn chót bằng CompactPickerField chuẩn Shadcn
                      Row(
                        children: [
                          Expanded(
                            child: CompactPickerField<int>(
                              label: 'Mức ưu tiên',
                              sheetTitle: 'Chọn mức độ ưu tiên',
                              value: priority,
                              options: [2, 1, 0]
                                  .map(
                                    (p) => PickerOption<int>(
                                      value: p,
                                      label: AppColors.priorityLabel(p),
                                      subtitle: p == 2
                                          ? 'Khẩn cấp, cần ưu tiên sớm'
                                          : p == 1
                                              ? 'Quan trọng vừa phải'
                                              : 'Không gấp, xử lý khi rảnh',
                                      leading: PriorityDot(
                                        color: AppColors.priorityColor(p),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setModalState(() => priority = v),
                            ),
                          ),
                          if (dueDate != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: CompactPickerField<int>(
                                label: 'Nhắc trước',
                                sheetTitle: 'Nhắc trước hạn chót',
                                prefixIcon: LucideIcons.bell,
                                value: remindBeforeMinutes,
                                options: const [
                                  (0, 'Đúng giờ'),
                                  (1, '1 phút'),
                                  (5, '5 phút'),
                                  (10, '10 phút'),
                                  (15, '15 phút'),
                                  (30, '30 phút'),
                                  (60, '1 giờ'),
                                ]
                                    .map(
                                      (item) => PickerOption<int>(
                                        value: item.$1,
                                        label: item.$2,
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) => setModalState(
                                  () => remindBeforeMinutes = v,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Thu gọn Giao cho thành viên bằng CompactPickerField
                      CompactPickerField<String?>(
                        label: 'Giao cho thành viên',
                        sheetTitle: 'Chọn người phụ trách',
                        prefixIcon: LucideIcons.users,
                        value: selectedAssignee?.userUid,
                        options: [
                          const PickerOption<String?>(
                            value: null,
                            label: 'Cả nhóm',
                            subtitle: 'Tất cả thành viên cùng phụ trách',
                          ),
                          ...overview.members.map(
                            (m) => PickerOption<String?>(
                              value: m.userUid,
                              label: m.displayName,
                              subtitle: m.role == 'Owner'
                                  ? 'Nhóm trưởng'
                                  : 'Thành viên',
                            ),
                          ),
                        ],
                        onChanged: (uid) {
                          setModalState(() {
                            if (uid == null) {
                              selectedAssignee = null;
                            } else {
                              selectedAssignee = overview.members.firstWhere(
                                (m) => m.userUid == uid,
                              );
                            }
                          });
                        },
                      ),
                      if (isOwner) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: shadTheme.colorScheme.background,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: shadTheme.colorScheme.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                allowMembersEdit
                                    ? LucideIcons.lockOpen
                                    : LucideIcons.lock,
                                size: 15,
                                color: allowMembersEdit
                                    ? shadTheme.colorScheme.primary
                                    : const Color(0xFFD97706),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Cho phép thành viên sửa / xóa',
                                      style: shadTheme.textTheme.small.copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Text(
                                      allowMembersEdit
                                          ? 'Thành viên trong nhóm có thể chỉnh sửa.'
                                          : 'Đã khóa: chỉ Nhóm trưởng được thay đổi.',
                                      style: shadTheme.textTheme.muted.copyWith(
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ShadSwitch(
                                value: allowMembersEdit,
                                onChanged: (v) {
                                  HapticFeedback.selectionClick();
                                  setModalState(() => allowMembersEdit = v);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (errorText != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errorText!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: ShadButton.outline(
                              onPressed:
                                  isSaving ? null : () => Navigator.pop(ctx),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ShadButton(
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      if (titleCtrl.text.trim().isEmpty) {
                                        setModalState(
                                          () => errorText =
                                              'Vui lòng nhập tiêu đề công việc.',
                                        );
                                        return;
                                      }
                                      if (isEditing) {
                                        // Cập nhật lạc quan (0ms), đóng ngay cho mượt và đồng bộ nền
                                        final wsProvider =
                                            context.read<WorkspaceProvider>();
                                        HapticFeedback.lightImpact();
                                        Navigator.pop(ctx);
                                        wsProvider
                                            .updateTask(
                                              workspaceId:
                                                  overview.workspace.id,
                                              existing: existingTask,
                                              title: titleCtrl.text.trim(),
                                              description: descCtrl.text.trim(),
                                              priority: priority,
                                              dueDate: dueDate
                                                  ?.millisecondsSinceEpoch,
                                              remindBeforeMinutes:
                                                  remindBeforeMinutes,
                                              assigneeUid:
                                                  selectedAssignee?.userUid,
                                              assigneeName:
                                                  selectedAssignee?.displayName,
                                              allowMembersEdit: isOwner
                                                  ? allowMembersEdit
                                                  : null,
                                              requesterUid: currentUid,
                                            )
                                            .catchError((Object e) {
                                          messenger?.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Lưu công việc thất bại: ${e.toString().replaceFirst('Exception: ', '')}',
                                              ),
                                            ),
                                          );
                                        });
                                        return;
                                      }
                                      setModalState(() {
                                        isSaving = true;
                                        errorText = null;
                                      });
                                      try {
                                        final wsProvider =
                                            context.read<WorkspaceProvider>();
                                        await wsProvider.addTask(
                                          workspaceId: overview.workspace.id,
                                          scheduleId: scheduleId,
                                          title: titleCtrl.text.trim(),
                                          description: descCtrl.text.trim(),
                                          priority: priority,
                                          dueDate:
                                              dueDate?.millisecondsSinceEpoch,
                                          remindBeforeMinutes:
                                              remindBeforeMinutes,
                                          assigneeUid:
                                              selectedAssignee?.userUid,
                                          assigneeName:
                                              selectedAssignee?.displayName,
                                          allowMembersEdit: isOwner
                                              ? allowMembersEdit
                                              : null,
                                          requesterUid: currentUid,
                                        );
                                        HapticFeedback.lightImpact();
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          setModalState(() {
                                            isSaving = false;
                                            errorText = e
                                                .toString()
                                                .replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                );
                                          });
                                        }
                                      }
                                    },
                              child: isSaving
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          isEditing
                                              ? 'Đang lưu...'
                                              : 'Đang giao việc...',
                                        ),
                                      ],
                                    )
                                  : Text(
                                      isEditing ? 'Lưu thay đổi' : 'Giao việc',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
    descCtrl.dispose();
  }

  static Future<void> showEditNoteDialog(
    BuildContext context,
    WorkspaceOverview overview,
    DateTime selectedDate,
    WorkspaceNote note,
  ) =>
      showAddNoteDialog(
        context,
        overview,
        selectedDate,
        existingNote: note,
      );

  static Future<void> showAddNoteDialog(
    BuildContext context,
    WorkspaceOverview overview,
    DateTime selectedDate, {
    WorkspaceNote? existingNote,
  }) async {
    final isEditing = existingNote != null;
    final titleCtrl = TextEditingController(text: existingNote?.title ?? '');
    final contentCtrl =
        TextEditingController(text: existingNote?.content ?? '');
    final picker = ImagePicker();
    final remoteImageUrls = List<String>.from(existingNote?.imageUrls ?? const []);
    final localImagePaths = <String>[];
    var isSaving = false;
    String? errorText;
    final messenger = ScaffoldMessenger.maybeOf(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final shadTheme = ShadTheme.of(ctx);
            final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
            final totalImages = remoteImageUrls.length + localImagePaths.length;

            Future<void> pickImages() async {
              final pickedFiles = await picker.pickMultiImage(
                imageQuality: 80,
                maxWidth: 1280,
              );
              if (pickedFiles.isEmpty) return;
              setModalState(() {
                for (final file in pickedFiles) {
                  if (!localImagePaths.contains(file.path)) {
                    localImagePaths.add(file.path);
                  }
                }
              });
            }

            List<GalleryImageItem> allGalleryItems() => [
                  ...remoteImageUrls.map(GalleryImageItem.network),
                  ...localImagePaths.map(GalleryImageItem.local),
                ];

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + bottomInset),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        isEditing
                            ? 'Sửa Ghi chú chung'
                            : 'Ghi chú chung theo ngày',
                        style: shadTheme.textTheme.h4,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ngày ${DateFormatter.formatDate(selectedDate)}',
                        style: shadTheme.textTheme.muted,
                      ),
                      const SizedBox(height: 14),
                      ShadInput(
                        controller: titleCtrl,
                        placeholder: const Text('Tiêu đề ghi chú nhóm'),
                        autofocus: !isEditing,
                      ),
                      const SizedBox(height: 10),
                      ShadInput(
                        controller: contentCtrl,
                        placeholder: const Text('Nội dung...'),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Ảnh đính kèm ($totalImages)',
                            style: shadTheme.textTheme.small.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (totalImages > 0)
                            ShadButton.ghost(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              onPressed: isSaving
                                  ? null
                                  : () => setModalState(() {
                                        remoteImageUrls.clear();
                                        localImagePaths.clear();
                                      }),
                              child: const Text('Xóa tất cả'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (totalImages > 0) ...[
                        SizedBox(
                          height: 100,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: totalImages,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, index) {
                              final isRemote = index < remoteImageUrls.length;
                              final imageWidget = isRemote
                                  ? CachedNetworkImage(
                                      imageUrl: remoteImageUrls[index],
                                      fit: BoxFit.cover,
                                    )
                                  : Image.file(
                                      File(
                                        localImagePaths[
                                            index - remoteImageUrls.length],
                                      ),
                                      fit: BoxFit.cover,
                                    );
                              return Stack(
                                children: [
                                  GestureDetector(
                                    onTap: () => FullScreenImageViewer.show(
                                      ctx,
                                      images: allGalleryItems(),
                                      initialIndex: index,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SizedBox(
                                        width: 100,
                                        height: 100,
                                        child: imageWidget,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: isSaving
                                          ? null
                                          : () => setModalState(() {
                                                if (isRemote) {
                                                  remoteImageUrls
                                                      .removeAt(index);
                                                } else {
                                                  localImagePaths.removeAt(
                                                    index -
                                                        remoteImageUrls.length,
                                                  );
                                                }
                                              }),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Colors.black54,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          LucideIcons.x,
                                          color: Colors.white,
                                          size: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ShadButton.outline(
                        onPressed: isSaving ? null : pickImages,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.imagePlus, size: 16),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                totalImages > 0
                                    ? 'Thêm ảnh khác từ thư viện'
                                    : 'Chọn ảnh từ thư viện (nhiều ảnh)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (errorText != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errorText!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ShadButton.outline(
                              onPressed:
                                  isSaving ? null : () => Navigator.pop(ctx),
                              child: const Text('Hủy'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ShadButton(
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      if (titleCtrl.text.trim().isEmpty) {
                                        setModalState(
                                          () => errorText =
                                              'Vui lòng nhập tiêu đề ghi chú.',
                                        );
                                        return;
                                      }
                                      if (isEditing &&
                                          localImagePaths.isEmpty) {
                                        // Không có ảnh mới cần upload -> cập nhật lạc quan 0ms và đóng ngay cho mượt
                                        final wsProvider =
                                            context.read<WorkspaceProvider>();
                                        HapticFeedback.lightImpact();
                                        Navigator.pop(ctx);
                                        wsProvider
                                            .updateNote(
                                              workspaceId:
                                                  overview.workspace.id,
                                              existing: existingNote,
                                              title: titleCtrl.text.trim(),
                                              content: contentCtrl.text.trim(),
                                              keptImageUrls:
                                                  List<String>.from(
                                                remoteImageUrls,
                                              ),
                                            )
                                            .catchError((Object e) {
                                          messenger?.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Lưu ghi chú thất bại: ${e.toString().replaceFirst('Exception: ', '')}',
                                              ),
                                            ),
                                          );
                                        });
                                        return;
                                      }
                                      setModalState(() {
                                        isSaving = true;
                                        errorText = null;
                                      });
                                      try {
                                        final wsProvider =
                                            context.read<WorkspaceProvider>();
                                        if (isEditing) {
                                          await wsProvider.updateNote(
                                            workspaceId: overview.workspace.id,
                                            existing: existingNote,
                                            title: titleCtrl.text.trim(),
                                            content: contentCtrl.text.trim(),
                                            keptImageUrls: List<String>.from(
                                              remoteImageUrls,
                                            ),
                                            newLocalImagePaths:
                                                List<String>.from(
                                              localImagePaths,
                                            ),
                                          );
                                        } else {
                                          final auth =
                                              context.read<AuthProvider>();
                                          await wsProvider.addNote(
                                            workspaceId: overview.workspace.id,
                                            date: selectedDate,
                                            title: titleCtrl.text.trim(),
                                            content: contentCtrl.text.trim(),
                                            authorName: auth.displayName,
                                            localImagePaths: List<String>.from(
                                              localImagePaths,
                                            ),
                                          );
                                        }
                                        HapticFeedback.lightImpact();
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          setModalState(() {
                                            isSaving = false;
                                            errorText = e
                                                .toString()
                                                .replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                );
                                          });
                                        }
                                      }
                                    },
                              child: isSaving
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text('Đang lưu...'),
                                      ],
                                    )
                                  : Text(
                                      isEditing
                                          ? 'Lưu thay đổi'
                                          : 'Lưu ghi chú',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
    contentCtrl.dispose();
  }

  @override
  State<SharedWorkspaceBody> createState() => _SharedWorkspaceBodyState();
}

class _SharedWorkspaceBodyState extends State<SharedWorkspaceBody>
    with WidgetsBindingObserver {
  bool _onlyMyTasks = false;
  WorkspaceProvider? _wsProvider;
  String? _syncedWorkspaceId;
  String? _highlightedTaskId;
  Timer? _highlightTimer;
  final Map<String, GlobalKey> _taskKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.focusTaskRequest?.addListener(_onFocusTaskRequested);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureRealtimeSync();
    });
  }

  @override
  void didUpdateWidget(covariant SharedWorkspaceBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusTaskRequest != widget.focusTaskRequest) {
      oldWidget.focusTaskRequest?.removeListener(_onFocusTaskRequested);
      widget.focusTaskRequest?.addListener(_onFocusTaskRequested);
    }
  }

  void _onFocusTaskRequested() {
    final req = widget.focusTaskRequest?.value;
    if (req == null || !mounted) return;
    _highlightTimer?.cancel();
    setState(() {
      if (_onlyMyTasks) _onlyMyTasks = false;
      _highlightedTaskId = req.taskId;
    });
    _highlightTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted && _highlightedTaskId == req.taskId) {
        setState(() => _highlightedTaskId = null);
      }
    });
    _scrollToTask(req.taskId);
  }

  void _scrollToTask(String taskId, {int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _taskKeys[taskId]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          alignment: 0.25,
        );
        return;
      }
      final sc = widget.scrollController;
      if (attempt == 0 && sc != null && sc.positions.length == 1) {
        sc.jumpTo(sc.position.maxScrollExtent);
        _scrollToTask(taskId, attempt: 1);
      }
    });
  }

  void _ensureRealtimeSync() {
    final activeWsId = context.read<ScheduleProvider>().activeWorkspace.id;
    final uid = context.read<AuthProvider>().effectiveUserId;
    _wsProvider = context.read<WorkspaceProvider>();
    if (_syncedWorkspaceId != activeWsId) {
      _syncedWorkspaceId = activeWsId;
      _wsProvider!.startRealtimeSync(activeWsId, currentUserUid: uid);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _wsProvider?.resumeRealtimeSync();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _wsProvider?.pauseRealtimeSync();
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    widget.focusTaskRequest?.removeListener(_onFocusTaskRequested);
    WidgetsBinding.instance.removeObserver(this);
    _wsProvider?.stopRealtimeSync(
      onlyIfWorkspaceId: _syncedWorkspaceId,
      notify: false,
    );
    super.dispose();
  }

  Future<void> _showAddScheduleDialog(
    BuildContext context,
    WorkspaceOverview overview,
  ) =>
      SharedWorkspaceBody.showAddScheduleDialog(
        context,
        overview,
        widget.selectedDate,
      );

  Future<void> _showEditScheduleDialog(
    BuildContext context,
    WorkspaceOverview overview,
    WorkspaceSchedule schedule,
  ) =>
      SharedWorkspaceBody.showEditScheduleDialog(
        context,
        overview,
        widget.selectedDate,
        schedule,
      );

  Future<void> _showAddTaskDialog(
    BuildContext context,
    WorkspaceOverview overview, {
    String? scheduleId,
  }) =>
      SharedWorkspaceBody.showAddTaskDialog(
        context,
        overview,
        scheduleId: scheduleId,
      );

  Future<void> _showEditTaskDialog(
    BuildContext context,
    WorkspaceOverview overview,
    WorkspaceTask task,
  ) =>
      SharedWorkspaceBody.showEditTaskDialog(context, overview, task);

  Future<void> _showAddNoteDialog(
    BuildContext context,
    WorkspaceOverview overview,
  ) =>
      SharedWorkspaceBody.showAddNoteDialog(
        context,
        overview,
        widget.selectedDate,
      );

  Future<void> _showEditNoteDialog(
    BuildContext context,
    WorkspaceOverview overview,
    WorkspaceNote note,
  ) =>
      SharedWorkspaceBody.showEditNoteDialog(
        context,
        overview,
        widget.selectedDate,
        note,
      );

  Future<void> _confirmDeleteSchedule(
    String workspaceId,
    WorkspaceSchedule schedule,
  ) async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: const Text('Xóa lịch trình chung?'),
        description: Text(
          'Bạn có chắc muốn xóa "${schedule.title}" khỏi nhóm không? Các công việc gắn bên trong cũng sẽ bị xóa.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<WorkspaceProvider>().deleteSchedule(
            workspaceId: workspaceId,
            scheduleId: schedule.id,
          );
    }
  }

  Future<void> _confirmDeleteTask(
    String workspaceId,
    WorkspaceTask task,
  ) async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: const Text('Xóa công việc nhóm?'),
        description: Text('Bạn có chắc muốn xóa "${task.title}" không?'),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final uid = context.read<AuthProvider>().effectiveUserId;
      try {
        await context.read<WorkspaceProvider>().deleteTask(
              workspaceId: workspaceId,
              taskId: task.id,
              requesterUid: uid,
            );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmDeleteNote(
    String workspaceId,
    WorkspaceNote note,
  ) async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: const Text('Xóa ghi chú chung?'),
        description: Text('Bạn có chắc muốn xóa ghi chú "${note.title}" không?'),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<WorkspaceProvider>().deleteNote(
            workspaceId: workspaceId,
            noteId: note.id,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wsProvider = context.watch<WorkspaceProvider>();
    final auth = context.watch<AuthProvider>();
    final shadTheme = ShadTheme.of(context);
    final overview = wsProvider.activeOverview;

    if (wsProvider.isLoading && overview == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (overview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.cloudOff, size: 42),
              const SizedBox(height: 10),
              Text(
                wsProvider.errorMessage ?? 'Không tải được dữ liệu Workspace.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ShadButton.outline(
                onPressed: () {
                  final id =
                      context.read<ScheduleProvider>().activeWorkspace.id;
                  wsProvider.loadOverview(id);
                },
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final isoSelected = ScheduleModel.formatIsoDate(widget.selectedDate);
    final selectedWeekday = widget.selectedDate.weekday;
    final daySchedules = overview.schedules
        .where((s) => s.occursOnDate(widget.selectedDate))
        .toList()
      ..sort(
        (a, b) => a
            .startTimeForWeekday(selectedWeekday)
            .compareTo(b.startTimeForWeekday(selectedWeekday)),
      );
    final dayNotes = overview.notes
        .where((n) => n.scheduleDate == null || n.scheduleDate == isoSelected)
        .toList();
    final standaloneTasks = overview.tasks.where((t) {
      if (t.scheduleId != null) return false;
      if (_onlyMyTasks && t.assigneeUid != auth.effectiveUserId) return false;
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () => wsProvider.loadOverview(overview.workspace.id),
      child: ListView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
        children: [
          // Thanh thông tin mã mời & thành viên nhóm
          ShadCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ShadBadge.secondary(
                            child: Text(
                              'Mã mời: ${overview.workspace.inviteCode}',
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => WorkspaceMembersSheet.show(context),
                            child: ShadBadge.outline(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.users, size: 11),
                                  const SizedBox(width: 4),
                                  Text('${overview.members.length} TV'),
                                ],
                              ),
                            ),
                          ),
                          if (wsProvider.isRealtimeActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 7,
                                    color: Color(0xFF16A34A),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Live',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Sao chép mã mời',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: overview.workspace.inviteCode),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã sao chép mã mời!')),
                        );
                      },
                      icon: const Icon(LucideIcons.copy, size: 16),
                    ),
                    IconButton(
                      tooltip: 'Quản lý nhóm & thành viên',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () => WorkspaceMembersSheet.show(context),
                      icon: const Icon(LucideIcons.settings, size: 16),
                    ),
                    IconButton(
                      tooltip: 'Làm mới',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () =>
                          wsProvider.loadOverview(overview.workspace.id),
                      icon: const Icon(LucideIcons.refreshCw, size: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Tất cả việc nhóm'),
                      selected: !_onlyMyTasks,
                      onSelected: (_) => setState(() => _onlyMyTasks = false),
                    ),
                    ChoiceChip(
                      label: const Text('Chỉ việc của tôi'),
                      selected: _onlyMyTasks,
                      onSelected: (_) => setState(() => _onlyMyTasks = true),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 1. Mục lớn chung của ngày đang chọn
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Lịch trình chung (${daySchedules.length})',
                style: shadTheme.textTheme.small.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              ShadButton.ghost(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                onPressed: () => _showAddScheduleDialog(context, overview),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.plus, size: 14),
                    SizedBox(width: 4),
                    Text('Thêm mục lớn'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (daySchedules.isEmpty)
            ShadCard(
              child: Text(
                'Chưa có mục lớn chung cho ngày ${DateFormatter.formatDate(widget.selectedDate)}.',
                style: shadTheme.textTheme.muted,
              ),
            )
          else
            ...daySchedules.map((s) {
              final childTasks = overview.tasks.where((t) {
                if (t.scheduleId != s.id) return false;
                if (_onlyMyTasks && t.assigneeUid != auth.effectiveUserId) {
                  return false;
                }
                return true;
              }).toList();

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwipeToDeleteTile(
                  key: ValueKey('swipe_ws_sched_${s.id}'),
                  onEdit: () => _showEditScheduleDialog(context, overview, s),
                  onDelete: () => _confirmDeleteSchedule(
                    overview.workspace.id,
                    s,
                  ),
                  child: ShadCard(
                    width: double.infinity,
                    radius: BorderRadius.circular(12),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (s.timeRangeForWeekday(selectedWeekday) !=
                                      null)
                                    ShadBadge.secondary(
                                      child: Text(
                                        s
                                            .timeRangeForWeekday(
                                              selectedWeekday,
                                            )!
                                            .formatted,
                                      ),
                                    ),
                                  if (s.hasRepeatDays)
                                    ShadBadge.outline(
                                      child: Text(
                                        s.repeatBadgeLabel,
                                        style: const TextStyle(fontSize: 10.5),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Giao việc nhỏ trong mục này',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _showAddTaskDialog(
                                context,
                                overview,
                                scheduleId: s.id,
                              ),
                              icon: const Icon(LucideIcons.userPlus, size: 16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.title,
                          style: shadTheme.textTheme.p.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (s.dueDate != null) ...[
                          const SizedBox(height: 4),
                          Builder(
                            builder: (_) {
                              final isOverdue = s.dueDate! <
                                  DateTime.now().millisecondsSinceEpoch;
                              final dueColor = isOverdue
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFFD97706);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: dueColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.clock,
                                      size: 11,
                                      color: dueColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Hạn: ${DateFormatter.formatEpochDateTime(s.dueDate!)}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: dueColor,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        if (s.location.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(s.location, style: shadTheme.textTheme.muted),
                        ],
                        if (childTasks.isNotEmpty) ...[
                          const Divider(height: 16),
                          ...childTasks.map((t) => _buildTaskRow(
                                context,
                                overview,
                                t,
                                wsProvider,
                                shadTheme,
                              )),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),

          const SizedBox(height: 14),

          // 2. Công việc lẻ chung
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Công việc nhóm khác (${standaloneTasks.length})',
                style: shadTheme.textTheme.small.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              ShadButton.ghost(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                onPressed: () => _showAddTaskDialog(context, overview),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.plus, size: 14),
                    SizedBox(width: 4),
                    Text('Giao việc'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (standaloneTasks.isEmpty)
            Text('Chưa có việc nhóm nào.', style: shadTheme.textTheme.muted)
          else
            ShadCard(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: standaloneTasks
                    .map((t) => _buildTaskRow(
                          context,
                          overview,
                          t,
                          wsProvider,
                          shadTheme,
                        ))
                    .toList(),
              ),
            ),

          const SizedBox(height: 16),

          // 3. Ghi chú chung theo ngày
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Ghi chú chung (${dayNotes.length})',
                style: shadTheme.textTheme.small.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              ShadButton.ghost(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                onPressed: () => _showAddNoteDialog(context, overview),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.plus, size: 14),
                    SizedBox(width: 4),
                    Text('Thêm ghi chú'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (dayNotes.isEmpty)
            Text('Chưa có ghi chú chung cho ngày này.',
                style: shadTheme.textTheme.muted)
          else
            ...dayNotes.map((n) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SwipeToDeleteTile(
                  key: ValueKey('swipe_ws_note_${n.id}'),
                  onEdit: () => _showEditNoteDialog(context, overview, n),
                  onDelete: () => _confirmDeleteNote(
                    overview.workspace.id,
                    n,
                  ),
                  child: ShadCard(
                    width: double.infinity,
                    radius: BorderRadius.circular(12),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          n.title,
                          style: shadTheme.textTheme.p.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (n.content.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(n.content, style: shadTheme.textTheme.muted),
                        ],
                        if (n.imageUrls.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 92,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: n.imageUrls.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, idx) {
                                final url = n.imageUrls[idx];
                                return GestureDetector(
                                  onTap: () => FullScreenImageViewer.show(
                                    context,
                                    images: n.imageUrls
                                        .map(GalleryImageItem.network)
                                        .toList(),
                                    initialIndex: idx,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      width: 92,
                                      height: 92,
                                      child: CachedNetworkImage(
                                        imageUrl: url,
                                        fit: BoxFit.cover,
                                        placeholder: (_, _) => Container(
                                          color: shadTheme.colorScheme.muted,
                                          alignment: Alignment.center,
                                          child: const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        ),
                                        errorWidget: (_, _, _) => Container(
                                          color: shadTheme.colorScheme.muted,
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            LucideIcons.imageOff,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                        if (n.authorName.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Bởi ${n.authorName}',
                            style: shadTheme.textTheme.muted
                                .copyWith(fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildTaskRow(
    BuildContext context,
    WorkspaceOverview overview,
    WorkspaceTask task,
    WorkspaceProvider wsProvider,
    ShadThemeData shadTheme,
  ) {
    final workspaceId = overview.workspace.id;
    final currentUid = context.read<AuthProvider>().effectiveUserId;
    final isOwner = overview.workspace.ownerUid == currentUid;
    final canModify = isOwner || task.allowMembersEdit;
    final isDone = task.isCompleted;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isOverdue = !isDone && task.dueDate != null && task.dueDate! < nowMs;
    final isDueSoon = !isDone &&
        task.dueDate != null &&
        !isOverdue &&
        task.dueDate! <= nowMs + const Duration(hours: 24).inMilliseconds;

    final dueColor = isOverdue
        ? const Color(0xFFDC2626)
        : isDueSoon
            ? const Color(0xFFD97706)
            : shadTheme.colorScheme.mutedForeground;

    final isHighlighted = _highlightedTaskId == task.id;
    final itemKey = _taskKeys.putIfAbsent(task.id, () => GlobalKey());

    return KeyedSubtree(
      key: itemKey,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: isHighlighted
            ? BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.75),
                  width: 1.5,
                ),
              )
            : null,
        child: SwipeToDeleteTile(
          key: ValueKey('swipe_ws_task_${task.id}'),
          actionWidth: 74,
          showIcon: false,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          allowDelete: canModify,
          onEdit: canModify
              ? () => _showEditTaskDialog(context, overview, task)
              : null,
          onDelete: () => _confirmDeleteTask(workspaceId, task),
          child: ColoredBox(
            color: isHighlighted
                ? Colors.transparent
                : shadTheme.colorScheme.card,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: isDone ? 0.48 : 1.0,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    visualDensity: VisualDensity.compact,
                    value: isDone,
                    onChanged: (_) {
                      HapticFeedback.selectionClick();
                      wsProvider.toggleTask(
                        workspaceId: workspaceId,
                        taskId: task.id,
                      );
                    },
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, right: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: shadTheme.textTheme.small.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration:
                                  isDone ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          if (task.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              task.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: shadTheme.textTheme.muted.copyWith(
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (!task.allowMembersEdit)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD97706)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.lock,
                                        size: 10,
                                        color: Color(0xFFD97706),
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'Đã khóa',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFD97706),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (task.assigneeName != null &&
                                  task.assigneeName!.isNotEmpty)
                                Text(
                                  'Phụ trách: ${task.assigneeName}',
                                  style: shadTheme.textTheme.muted
                                      .copyWith(fontSize: 11),
                                ),
                              if (task.dueDate != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: dueColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.clock,
                                        size: 11,
                                        color: dueColor,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        DateFormatter.formatEpochDateTime(
                                          task.dueDate!,
                                        ),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: dueColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
