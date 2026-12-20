import 'package:material_ui/material_ui.dart';

import 'package:voyager/core/state/app_settings.dart';
import 'package:voyager/core/theme/app_themes.dart';

export 'package:voyager/core/theme/app_themes.dart'
    show AppColors, AppThemeId, ThemeBackdrop;

/// Builds the Material theme from the centralized tokens in
/// `app_themes.dart` (Hive / Bloom / Glass / Graphite × Light / Dark).
class AppTheme {
  const AppTheme._();

  /// Legacy token list kept for source compatibility; the Appearance
  /// screen no longer renders per-token controls.
  static const colorTokens = <({String key, String label})>[
    (key: 'background', label: 'Background'),
    (key: 'surface', label: 'Surface'),
    (key: 'ink', label: 'Primary text'),
    (key: 'muted', label: 'Secondary text'),
    (key: 'hairline', label: 'Borders'),
    (key: 'soft', label: 'Soft fill'),
    (key: 'nav', label: 'Navigation'),
    (key: 'accent', label: 'Accent'),
  ];

  static ThemeData build(AppSettings settings) {
    final colors = AppColors.forSettings(settings);
    final isDark = settings.themeMode == 'dark';
    final brightness = isDark ? Brightness.dark : Brightness.light;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      secondary: colors.muted,
      onSecondary: colors.surface,
      error: colors.ink,
      onError: colors.surface,
      surface: colors.surface,
      onSurface: colors.ink,
    );

    final weightStrong = settings.boldText ? FontWeight.w800 : FontWeight.w600;
    final weightBody = settings.boldText ? FontWeight.w600 : FontWeight.w400;
    final heading = colors.headingFamily;
    final body = colors.bodyFamily;
    final label = colors.labelFamily;

    TextStyle style(
      String family,
      double size,
      double height,
      FontWeight weight,
      Color color, {
      double? letterSpacing,
      double? tracking,
    }) =>
        TextStyle(
          fontFamily: family,
          fontSize: size,
          height: height,
          fontWeight: weight,
          letterSpacing: letterSpacing ?? tracking,
          color: color,
        );

    final baseTextTheme = TextTheme(
      displayLarge: style(
          heading, 46, 1.02, weightStrong, colors.ink,
          letterSpacing: -1.2),
      displayMedium: style(
          heading, 38, 1.06, weightStrong, colors.ink,
          letterSpacing: -0.8),
      headlineLarge: style(
          heading, 30, 1.1, weightStrong, colors.ink,
          letterSpacing: -0.4),
      headlineMedium: style(
          heading, 25, 1.15, weightStrong, colors.ink,
          letterSpacing: -0.2),
      titleLarge:
          style(heading, 21, 1.2, weightStrong, colors.ink),
      titleMedium:
          style(heading, 17, 1.3, weightStrong, colors.ink),
      bodyLarge: style(body, 17, 1.52, weightBody, colors.ink),
      bodyMedium: style(body, 15.5, 1.48, weightBody, colors.ink),
      bodySmall: style(body, 13.5, 1.45, weightBody, colors.muted),
      labelLarge: style(
        label,
        15,
        1.2,
        weightStrong,
        colors.ink,
        tracking: colors.labelTracking,
      ),
      labelMedium: style(
        label,
        13,
        1.2,
        weightStrong,
        colors.ink,
        tracking: colors.labelTracking,
      ),
      labelSmall: style(
        label,
        11,
        1.2,
        weightStrong,
        colors.muted,
        tracking: colors.labelTracking,
      ),
    );

    final textTheme = baseTextTheme;

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(colors.buttonRadius),
    );
    final fieldRadius = BorderRadius.circular(colors.fieldRadius);
    final buttonMinHeight = settings.largeTargets ? 62.0 : 56.0;
    final textButtonMinHeight = settings.largeTargets ? 56.0 : 48.0;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.background,
      fontFamily: body,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: settings.largeTargets
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: colors.ink),
      ),
      dividerTheme: DividerThemeData(
        color: colors.hairline,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: colors.dropShadows ? 1 : 0,
        shadowColor: colors.ink.withValues(alpha: 0.08),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(colors.cardRadius),
          side: BorderSide(
            color: settings.highContrast ? colors.ink : colors.hairline,
            width: settings.highContrast ? 1.5 : 1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        hintStyle: textTheme.bodyMedium?.copyWith(color: colors.muted),
        labelStyle: textTheme.bodyMedium?.copyWith(color: colors.muted),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(color: colors.ink),
        prefixIconColor: colors.muted,
        suffixIconColor: colors.muted,
        border: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: colors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(
            color: settings.highContrast ? colors.ink : colors.hairline,
            width: settings.highContrast ? 1.5 : 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: colors.accent, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: colors.ink, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: colors.ink, width: 1.8),
        ),
        errorStyle: textTheme.bodySmall?.copyWith(
          color: colors.ink,
          fontWeight: weightStrong,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(colors.accent),
          foregroundColor: WidgetStatePropertyAll(colors.onAccent),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonMinHeight)),
          shape: WidgetStatePropertyAll(buttonShape),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(color: colors.onAccent),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(colors.accent),
          foregroundColor: WidgetStatePropertyAll(colors.onAccent),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonMinHeight)),
          shape: WidgetStatePropertyAll(buttonShape),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(color: colors.onAccent),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(colors.ink),
          minimumSize: WidgetStatePropertyAll(Size(0, buttonMinHeight)),
          shape: WidgetStatePropertyAll(buttonShape),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: settings.highContrast ? colors.ink : colors.hairline,
              width: settings.highContrast ? 1.5 : 1,
            ),
          ),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(colors.ink),
          minimumSize: WidgetStatePropertyAll(Size(0, textButtonMinHeight)),
          shape: WidgetStatePropertyAll(buttonShape),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(colors.ink),
          minimumSize: WidgetStatePropertyAll(
            Size.square(settings.largeTargets ? 56 : 48),
          ),
          shape: WidgetStatePropertyAll(buttonShape),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.onAccent;
          return colors.muted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.accent;
          return colors.soft;
        }),
        trackOutlineColor: WidgetStatePropertyAll(colors.hairline),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.accent,
        inactiveTrackColor: colors.hairline,
        thumbColor: colors.accent,
        overlayColor: colors.accent.withValues(alpha: 0.12),
        trackHeight: 3,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: colors.hairline,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(colors.sheetRadius)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(colors.dialogRadius),
          side: BorderSide(color: colors.hairline),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.ink,
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: colors.surface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(colors.cardRadius),
        ),
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.soft,
        selectedColor: colors.accent,
        labelStyle: textTheme.labelMedium,
        secondaryLabelStyle:
            textTheme.labelMedium?.copyWith(color: colors.onAccent),
        side: BorderSide(color: colors.hairline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(colors.pillRadius),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.ink,
          borderRadius: BorderRadius.circular(
            colors.cardRadius < 10 ? colors.cardRadius : 10,
          ),
        ),
        textStyle: textTheme.bodySmall?.copyWith(color: colors.surface),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(colors.muted.withValues(alpha: 0.5)),
        radius: const Radius.circular(999),
        thickness: const WidgetStatePropertyAll(4),
      ),
    );
  }
}
