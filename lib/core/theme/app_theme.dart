import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Các bảng màu chủ đạo của shadcn_ui để người dùng tùy biến trong mục Hồ sơ -> Hệ thống.
enum AppColorPalette {
  zinc('Zinc', Color(0xFF18181B)),
  blue('Xanh dương', Color(0xFF2563EB)),
  green('Xanh lá', Color(0xFF16A34A)),
  rose('Hồng đỏ', Color(0xFFE11D48)),
  orange('Cam', Color(0xFFEA580C)),
  violet('Tím', Color(0xFF7C3AED));

  final String label;
  final Color previewColor;

  const AppColorPalette(this.label, this.previewColor);

  static AppColorPalette fromName(String? name) {
    return AppColorPalette.values.firstWhere(
      (e) => e.name == name,
      orElse: () => AppColorPalette.zinc,
    );
  }
}

/// Cấu hình giao diện Sáng / Tối đồng bộ 100% giữa shadcn_ui và toàn bộ Material 3 widgets
/// (NavigationBar, NavigationRail, FAB, ChoiceChip, Checkbox, ProgressIndicator, AppBar).
class AppTheme {
  AppTheme._();

  static ShadColorScheme colorSchemeFor(
    AppColorPalette palette,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    final ShadColorScheme base;
    switch (palette) {
      case AppColorPalette.zinc:
        base = isDark
            ? const ShadZincColorScheme.dark()
            : const ShadZincColorScheme.light();
      case AppColorPalette.blue:
        base = isDark
            ? const ShadBlueColorScheme.dark()
            : const ShadBlueColorScheme.light();
      case AppColorPalette.green:
        base = isDark
            ? const ShadGreenColorScheme.dark()
            : const ShadGreenColorScheme.light();
      case AppColorPalette.rose:
        base = isDark
            ? const ShadRoseColorScheme.dark()
            : const ShadRoseColorScheme.light();
      case AppColorPalette.orange:
        base = isDark
            ? const ShadOrangeColorScheme.dark()
            : const ShadOrangeColorScheme.light();
      case AppColorPalette.violet:
        base = isDark
            ? const ShadVioletColorScheme.dark()
            : const ShadVioletColorScheme.light();
    }

    if (!isDark) return base;

    // Nền đen tuyệt đối #000000 tối ưu cho màn hình AMOLED
    return ShadColorScheme(
      background: const Color(0xFF000000),
      foreground: base.foreground,
      card: const Color(0xFF0D0D0F),
      cardForeground: base.cardForeground,
      popover: const Color(0xFF0D0D0F),
      popoverForeground: base.popoverForeground,
      primary: base.primary,
      primaryForeground: base.primaryForeground,
      secondary: const Color(0xFF16161A),
      secondaryForeground: base.secondaryForeground,
      muted: const Color(0xFF16161A),
      mutedForeground: base.mutedForeground,
      accent: const Color(0xFF1A1A1F),
      accentForeground: base.accentForeground,
      destructive: base.destructive,
      destructiveForeground: base.destructiveForeground,
      border: const Color(0xFF222227),
      input: const Color(0xFF222227),
      ring: base.ring,
      selection: base.selection,
    );
  }

  static ShadThemeData shadTheme(
    AppColorPalette palette,
    Brightness brightness,
  ) {
    return ShadThemeData(
      brightness: brightness,
      colorScheme: colorSchemeFor(palette, brightness),
    );
  }

  static ThemeData materialTheme(
    AppColorPalette palette,
    Brightness brightness,
  ) {
    final colors = colorSchemeFor(palette, brightness);
    final isDark = brightness == Brightness.dark;
    final indicatorTint = colors.primary.withValues(alpha: isDark ? 0.24 : 0.14);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.background,
      colorScheme: isDark
          ? ColorScheme.dark(
              primary: colors.primary,
              onPrimary: colors.primaryForeground,
              primaryContainer: indicatorTint,
              onPrimaryContainer: colors.primary,
              secondary: colors.secondary,
              onSecondary: colors.secondaryForeground,
              secondaryContainer: indicatorTint,
              onSecondaryContainer: colors.primary,
              surface: colors.background,
              onSurface: colors.foreground,
              error: colors.destructive,
              onError: colors.destructiveForeground,
            )
          : ColorScheme.light(
              primary: colors.primary,
              onPrimary: colors.primaryForeground,
              primaryContainer: indicatorTint,
              onPrimaryContainer: colors.primary,
              secondary: colors.secondary,
              onSecondary: colors.secondaryForeground,
              secondaryContainer: indicatorTint,
              onSecondaryContainer: colors.primary,
              surface: colors.background,
              onSurface: colors.foreground,
              error: colors.destructive,
              onError: colors.destructiveForeground,
            ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF0A0A0C) : colors.background,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? const Color(0xFF0D0D0F) : colors.card,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: isDark ? const Color(0xFF000000) : colors.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: indicatorTint,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.primary : colors.mutedForeground,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            height: 1.35,
            leadingDistribution: TextLeadingDistribution.even,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.primary : colors.mutedForeground,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.card,
        indicatorColor: indicatorTint,
        selectedIconTheme: IconThemeData(color: colors.primary),
        unselectedIconTheme: IconThemeData(color: colors.mutedForeground),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          height: 1.35,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w700,
          color: colors.primary,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 12,
          height: 1.35,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w500,
          color: colors.mutedForeground,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.primaryForeground,
      ),
      chipTheme: ChipThemeData(
        selectedColor: colors.primary,
        checkmarkColor: colors.primaryForeground,
        secondaryLabelStyle: TextStyle(
          color: colors.primaryForeground,
          fontWeight: FontWeight.w600,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(colors.primaryForeground),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
      ),
    );
  }
}
