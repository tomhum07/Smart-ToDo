import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Một lựa chọn hiển thị trong [CompactPickerField].
class PickerOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final Widget? leading;

  const PickerOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
  });
}

/// Ô chọn gọn gàng đồng bộ hoàn toàn với Shadcn UI (bo góc, viền, chiều cao khớp ShadInput).
/// Khi chạm sẽ mở BottomSheet chọn bo tròn mượt mà, dễ bấm bằng ngón cái trên điện thoại
/// thay vì popup Dropdown mặc định thô cứng của Material.
class CompactPickerField<T> extends StatelessWidget {
  final String label;
  final String? sheetTitle;
  final T value;
  final List<PickerOption<T>> options;
  final ValueChanged<T> onChanged;
  final IconData? prefixIcon;

  const CompactPickerField({
    super.key,
    required this.label,
    this.sheetTitle,
    required this.value,
    required this.options,
    required this.onChanged,
    this.prefixIcon,
  });

  PickerOption<T>? get _selectedOption {
    for (final opt in options) {
      if (opt.value == value) return opt;
    }
    return options.isNotEmpty ? options.first : null;
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);
    final selected = _selectedOption;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: shadTheme.textTheme.muted.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Material(
          color: shadTheme.colorScheme.background,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openSheetWithSentinel(context),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: shadTheme.colorScheme.border),
              ),
              child: Row(
                children: [
                  if (selected?.leading != null) ...[
                    selected!.leading!,
                    const SizedBox(width: 8),
                  ] else if (prefixIcon != null) ...[
                    Icon(
                      prefixIcon,
                      size: 15,
                      color: shadTheme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text(
                      selected?.label ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: shadTheme.textTheme.small.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.chevronsUpDown,
                    size: 14,
                    color: shadTheme.colorScheme.mutedForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openSheetWithSentinel(BuildContext context) async {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();

    final result = await showModalBottomSheet<_PickerSelection<T>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final shadTheme = ShadTheme.of(sheetCtx);
        final primary = shadTheme.colorScheme.primary;
        final border = shadTheme.colorScheme.border;
        final maxHeight = MediaQuery.sizeOf(sheetCtx).height * 0.62;

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    sheetTitle ?? label,
                    style: shadTheme.textTheme.h4,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, index) {
                      final opt = options[index];
                      final isSelected = opt.value == value;
                      return Material(
                        color: isSelected
                            ? primary.withValues(alpha: 0.12)
                            : shadTheme.colorScheme.card,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(
                              sheetCtx,
                              _PickerSelection<T>(opt.value),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? primary.withValues(alpha: 0.55)
                                    : border.withValues(alpha: 0.7),
                                width: isSelected ? 1.4 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                if (opt.leading != null) ...[
                                  opt.leading!,
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        opt.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: shadTheme.textTheme.p.copyWith(
                                          fontSize: 14,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isSelected
                                              ? primary
                                              : shadTheme
                                                  .colorScheme.foreground,
                                        ),
                                      ),
                                      if (opt.subtitle != null &&
                                          opt.subtitle!.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          opt.subtitle!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: shadTheme.textTheme.muted
                                              .copyWith(fontSize: 11.5),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      LucideIcons.check,
                                      size: 13,
                                      color: shadTheme
                                          .colorScheme.primaryForeground,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (result != null) {
      onChanged(result.value);
    }
  }
}

class _PickerSelection<T> {
  final T value;
  const _PickerSelection(this.value);
}

/// Chấm tròn màu mức ưu tiên kèm viền mờ tinh tế.
class PriorityDot extends StatelessWidget {
  final Color color;
  final double size;

  const PriorityDot({super.key, required this.color, this.size = 9});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 4,
            spreadRadius: 1,
          ),
        ],
      ),
    );
  }
}

/// Bộ chọn lặp lại theo từng ngày trong tuần kiểu Báo thức (T2..CN).
class RepeatDaysSelector extends StatelessWidget {
  final Set<int> selectedDays;
  final ValueChanged<int> onToggleDay;
  final String label;

  const RepeatDaysSelector({
    super.key,
    required this.selectedDays,
    required this.onToggleDay,
    this.label = 'Lặp lại theo ngày',
  });

  static const _dayItems = <(int, String)>[
    (1, 'T2'),
    (2, 'T3'),
    (3, 'T4'),
    (4, 'T5'),
    (5, 'T6'),
    (6, 'T7'),
    (7, 'CN'),
  ];

  String _summaryLabel() {
    if (selectedDays.isEmpty) return 'Không lặp';
    final sorted = selectedDays.toList()..sort();
    if (sorted.length == 7) return 'Hằng ngày';
    if (sorted.length == 5 && sorted.first == 1 && sorted.last == 5) {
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

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);
    final primary = shadTheme.colorScheme.primary;
    final primaryFg = shadTheme.colorScheme.primaryForeground;
    final border = shadTheme.colorScheme.border;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: shadTheme.textTheme.muted.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              _summaryLabel(),
              style: shadTheme.textTheme.muted.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: selectedDays.isNotEmpty ? primary : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: _dayItems.map((item) {
            final (day, shortName) = item;
            final isSelected = selectedDays.contains(day);
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  color: isSelected
                      ? primary
                      : shadTheme.colorScheme.background,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onToggleDay(day);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? primary : border,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          shortName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? primaryFg
                                : shadTheme.colorScheme.foreground,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
