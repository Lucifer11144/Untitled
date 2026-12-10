import 'package:material_ui/material_ui.dart';

import '../state/app_settings.dart';

/// Semantic monochrome tokens. Every visible surface is derived from these.
class AppColors {
  const AppColors({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.hairline,
    required this.soft,
    required this.nav,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color hairline;
  final Color soft;
  final Color nav;
  final Color accent;

  static const light = AppColors(
    background: Color(0xFFF6F6F3),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF0B0B0B),
    muted: Color(0xFF5C5C58),
    hairline: Color(0xFFD8D8D2),
    soft: Color(0xFFEDEDE8),
    nav: Color(0xF2FFFFFF),
    accent: Color(0xFF0B0B0B),
  );

  static const dark = AppColors(
    background: Color(0xFF0E0E0E),
    surface: Color(0xFF171717),
    ink: Color(0xFFF4F4F0),
    muted: Color(0xFFA8A8A2),
    hairline: Color(0xFF303030),
    soft: Color(0xFF222220),
    nav: Color(0xF21A1A1A),
    accent: Color(0xFFF4F4F0),
  );

  factory AppColors.forSettings(AppSettings settings) {
    final isDark = settings.themeMode == 'dark';
    final base = isDark ? dark : light;
    final highContrast = settings.highContrast;

    Color pick(String token, Color fallback) {
      final value = settings.colorOverrides[token];
      return value == null ? fallback : Color(value);
    }

    if (highContrast) {
      return AppColors(
        background: isDark ? Colors.black : Colors.white,
        surface: isDark ? Colors.black : Colors.white,
        ink: isDark ? Colors.white : Colors.black,
        muted: isDark ? Colors.white : Colors.black,
        hairline: isDark ? Colors.white : Colors.black,
        soft: isDark ? const Color(0xFF111111) : const Color(0xFFF1F1F1),
        nav: isDark ? Colors.black : Colors.white,
        accent: isDark ? Colors.white : Colors.black,
      );
    }

    return AppColors(
      background: pick('background', base.background),
      surface: pick('surface', base.surface),
      ink: pick('ink', base.ink),
      muted: pick('muted', base.muted),
      hairline: pick('hairline', base.hairline),
      soft: pick('soft', base.soft),
      nav: pick('nav', base.nav),
      accent: pick('accent', base.accent),
    );
  }

  Color byToken(String token) => switch (token) {
        'background' => background,
        'surface' => surface,
        'ink' => ink,
        'muted' => muted,
        'hairline' => hairline,
        'soft' => soft,
        'nav' => nav,
        'accent' => accent,
        _ => ink,
      };
}

class AppTheme {
  const AppTheme._();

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
      primary: colors.ink,
      onPrimary: colors.surface,
      secondary: colors.muted,
      onSecondary: colors.surface,
      error: colors.ink,
      onError: colors.surface,
      surface: colors.surface,
      onSurface: colors.ink,
    );

    final weightStrong = settings.boldText ? FontWeight.w800 : FontWeight.w600;
    final weightBody = settings.boldText ? FontWeight.w600 : FontWeight.w400;

    final baseTextTheme = TextTheme(
      displayLarge: TextStyle(
        fontSize: 46,
        height: 1.02,
        fontWeight: weightStrong,
        letterSpacing: -1.2,
        color: colors.ink,
      ),
      displayMedium: TextStyle(
        fontSize: 38,
        height: 1.06,
        fontWeight: weightStrong,
        letterSpacing: -0.8,
        color: colors.ink,
      ),
      headlineLarge: TextStyle(
        fontSize: 30,
        height: 1.1,
        fontWeight: weightStrong,
        letterSpacing: -0.4,
        color: colors.ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 25,
        height: 1.15,
        fontWeight: weightStrong,
        letterSpacing: -0.2,
        color: colors.ink,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        height: 1.2,
        fontWeight: weightStrong,
        color: colors.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        height: 1.3,
        fontWeight: weightStrong,
        color: colors.ink,
      ),
      bodyLarge: TextStyle(
        fontSize: 17,
        height: 1.52,
        fontWeight: weightBody,
        color: colors.ink,
      ),
      bodyMedium: TextStyle(
        fontSize: 15.5,
        height: 1.48,
        fontWeight: weightBody,
        color: colors.ink,
      ),
      bodySmall: TextStyle(
        fontSize: 13.5,
        height: 1.45,
        fontWeight: weightBody,
        color: colors.muted,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        height: 1.2,
        fontWeight: weightStrong,
        letterSpacing: 0.1,
        color: colors.ink,
      ),
      labelMedium: TextStyle(
        fontSize: 13,
        height: 1.2,
        fontWeight: weightStrong,
        letterSpacing: 0.1,
        color: colors.ink,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.2,
        fontWeight: weightStrong,
        letterSpacing: 1.4,
        color: colors.muted,
      ),
    );

    final textTheme = baseTextTheme;

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
    );
    final fieldRadius = BorderRadius.circular(18);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.background,
      fontFamily: 'SourceSerif4',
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
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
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
          borderSide: BorderSide(color: colors.ink, width: 1.6),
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
          backgroundColor: WidgetStatePropertyAll(colors.ink),
          foregroundColor: WidgetStatePropertyAll(colors.surface),
          minimumSize: WidgetStatePropertyAll(
            Size(0, settings.largeTargets ? 62 : 56),
          ),
          shape: WidgetStatePropertyAll(buttonShape),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(color: colors.surface),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(colors.ink),
          foregroundColor: WidgetStatePropertyAll(colors.surface),
          minimumSize: WidgetStatePropertyAll(
            Size(0, settings.largeTargets ? 62 : 56),
          ),
          shape: WidgetStatePropertyAll(buttonShape),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(color: colors.surface),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(colors.ink),
          minimumSize: WidgetStatePropertyAll(
            Size(0, settings.largeTargets ? 62 : 56),
          ),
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
          minimumSize: WidgetStatePropertyAll(
            Size(0, settings.largeTargets ? 56 : 48),
          ),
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
          shape: const WidgetStatePropertyAll(CircleBorder()),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.ink;
          return colors.muted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colors.ink.withValues(alpha: 0.24);
          }
          return colors.soft;
        }),
        trackOutlineColor: WidgetStatePropertyAll(colors.hairline),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.ink,
        inactiveTrackColor: colors.hairline,
        thumbColor: colors.ink,
        overlayColor: colors.ink.withValues(alpha: 0.08),
        trackHeight: 3,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: colors.hairline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: colors.hairline),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: colors.surface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.soft,
        selectedColor: colors.ink,
        labelStyle: textTheme.labelMedium,
        secondaryLabelStyle:
            textTheme.labelMedium?.copyWith(color: colors.surface),
        side: BorderSide(color: colors.hairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.ink,
          borderRadius: BorderRadius.circular(10),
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
