import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../data/models/schedule_model.dart';
import 'compact_picker_field.dart';

/// Khu vực chọn:
/// 1. Các thứ áp dụng trong tuần (T2..CN)
/// 2. Công tắc "Lặp lại hằng tuần" (mặc định TẮT = chỉ áp dụng tuần đang chọn)
/// 3. Khung giờ chung (tùy chọn) + công tắc "Khung giờ riêng từng thứ" khi chọn >= 2 thứ
class ScheduleDaysAndTimeSection extends StatelessWidget {
  final Set<int> selectedDays;
  final ValueChanged<int> onToggleDay;
  final bool isRecurring;
  final ValueChanged<bool> onRecurringChanged;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final VoidCallback onAddDefaultTime;
  final VoidCallback onRemoveTime;
  final Future<void> Function() onPickDefaultStart;
  final Future<void> Function() onPickDefaultEnd;
  final bool usePerDayTimes;
  final ValueChanged<bool> onUsePerDayTimesChanged;
  final Map<int, ({TimeOfDay start, TimeOfDay end})> perDayTimes;
  final Future<void> Function(int day, bool isStart) onPickDayTime;

  const ScheduleDaysAndTimeSection({
    super.key,
    required this.selectedDays,
    required this.onToggleDay,
    required this.isRecurring,
    required this.onRecurringChanged,
    required this.startTime,
    required this.endTime,
    required this.onAddDefaultTime,
    required this.onRemoveTime,
    required this.onPickDefaultStart,
    required this.onPickDefaultEnd,
    required this.usePerDayTimes,
    required this.onUsePerDayTimesChanged,
    required this.perDayTimes,
    required this.onPickDayTime,
  });

  bool get _hasTimeRange => startTime != null && endTime != null;

  static String formatTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static TimeOfDay parseTimeOfDay(
    String raw, [
    TimeOfDay fallback = const TimeOfDay(hour: 7, minute: 30),
  ]) {
    final parts = raw.split(':');
    if (parts.length < 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  static String shortDayLabel(int day) {
    const labels = {
      1: 'T2',
      2: 'T3',
      3: 'T4',
      4: 'T5',
      5: 'T6',
      6: 'T7',
      7: 'CN',
    };
    return labels[day] ?? 'T$day';
  }

  /// Kiểm tra hợp lệ giờ kết thúc > giờ bắt đầu (trả về chuỗi lỗi hoặc null).
  static String? validateTimes({
    required TimeOfDay? startTime,
    required TimeOfDay? endTime,
    required bool usePerDayTimes,
    required Set<int> selectedDays,
    required Map<int, ({TimeOfDay start, TimeOfDay end})> perDayTimes,
  }) {
    if (startTime == null || endTime == null) return null;

    if (usePerDayTimes && selectedDays.length >= 2) {
      final sorted = selectedDays.toList()..sort();
      for (final day in sorted) {
        final pair = perDayTimes[day] ?? (start: startTime, end: endTime);
        final sm = pair.start.hour * 60 + pair.start.minute;
        final em = pair.end.hour * 60 + pair.end.minute;
        if (em <= sm) {
          return '${shortDayLabel(day)}: Giờ kết thúc phải sau giờ bắt đầu.';
        }
      }
      return null;
    }

    final sm = startTime.hour * 60 + startTime.minute;
    final em = endTime.hour * 60 + endTime.minute;
    if (em <= sm) {
      return 'Giờ kết thúc phải sau giờ bắt đầu.';
    }
    return null;
  }

  /// Tạo map `dayTimeRanges` sạch để lưu xuống DB/API (chỉ lưu khi bật giờ riêng từng thứ).
  static Map<int, DayTimeRange> buildDayTimeRangesMap({
    required TimeOfDay? startTime,
    required TimeOfDay? endTime,
    required bool usePerDayTimes,
    required Set<int> selectedDays,
    required Map<int, ({TimeOfDay start, TimeOfDay end})> perDayTimes,
  }) {
    if (startTime == null ||
        endTime == null ||
        !usePerDayTimes ||
        selectedDays.length < 2) {
      return const {};
    }
    final sorted = selectedDays.toList()..sort();
    final result = <int, DayTimeRange>{};
    for (final day in sorted) {
      final pair = perDayTimes[day] ?? (start: startTime, end: endTime);
      result[day] = DayTimeRange(
        startTime: formatTimeOfDay(pair.start),
        endTime: formatTimeOfDay(pair.end),
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);
    final primary = shadTheme.colorScheme.primary;
    final border = shadTheme.colorScheme.border;
    final sortedDays = selectedDays.toList()..sort();
    final canUsePerDay = _hasTimeRange && sortedDays.length >= 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Chọn các thứ trong tuần
        RepeatDaysSelector(
          label: 'Chọn các thứ trong tuần',
          selectedDays: selectedDays,
          onToggleDay: onToggleDay,
        ),
        const SizedBox(height: 10),

        // 2. Công tắc Lặp lại hằng tuần (mặc định TẮT)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isRecurring
                ? primary.withValues(alpha: 0.08)
                : shadTheme.colorScheme.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isRecurring ? primary.withValues(alpha: 0.45) : border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.repeat,
                size: 16,
                color: isRecurring
                    ? primary
                    : shadTheme.colorScheme.mutedForeground,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lặp lại hằng tuần',
                      style: shadTheme.textTheme.small.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isRecurring
                          ? 'Tự động lặp lại vào các thứ đã chọn mỗi tuần'
                          : (sortedDays.isEmpty
                              ? 'Chỉ diễn ra duy nhất ngày đang chọn'
                              : 'Chỉ diễn ra trong tuần đang chọn, không lặp tuần sau'),
                      style: shadTheme.textTheme.muted.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isRecurring,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  onRecurringChanged(v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Khung giờ (tùy chọn)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Khung giờ (tùy chọn)',
              style: shadTheme.textTheme.muted.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_hasTimeRange)
              ShadButton.ghost(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onRemoveTime();
                },
                child: const Text(
                  'Bỏ khung giờ',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),

        if (!_hasTimeRange)
          ShadButton.outline(
            onPressed: () {
              HapticFeedback.selectionClick();
              onAddDefaultTime();
            },
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.clock, size: 15),
                SizedBox(width: 8),
                Text('Thêm khung giờ'),
              ],
            ),
          )
        else ...[
          if (!usePerDayTimes || !canUsePerDay)
            Row(
              children: [
                Expanded(
                  child: ShadButton.outline(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    onPressed: onPickDefaultStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Từ: ${formatTimeOfDay(startTime!)}'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ShadButton.outline(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    onPressed: onPickDefaultEnd,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Đến: ${formatTimeOfDay(endTime!)}'),
                    ),
                  ),
                ),
              ],
            ),

          if (canUsePerDay) ...[
            if (!usePerDayTimes) const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: usePerDayTimes
                    ? primary.withValues(alpha: 0.08)
                    : shadTheme.colorScheme.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color:
                      usePerDayTimes ? primary.withValues(alpha: 0.45) : border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.clock3,
                    size: 15,
                    color: usePerDayTimes
                        ? primary
                        : shadTheme.colorScheme.mutedForeground,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Khung giờ riêng từng thứ',
                      style: shadTheme.textTheme.small.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: usePerDayTimes,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      onUsePerDayTimesChanged(v);
                    },
                  ),
                ],
              ),
            ),

            if (usePerDayTimes) ...[
              const SizedBox(height: 8),
              ...sortedDays.map((day) {
                final pair = perDayTimes[day] ??
                    (start: startTime!, end: endTime!);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          shortDayLabel(day),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ShadButton.outline(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          onPressed: () => onPickDayTime(day, true),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(formatTimeOfDay(pair.start)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '–',
                          style: shadTheme.textTheme.muted.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ShadButton.outline(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          onPressed: () => onPickDayTime(day, false),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(formatTimeOfDay(pair.end)),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ],
      ],
    );
  }
}
