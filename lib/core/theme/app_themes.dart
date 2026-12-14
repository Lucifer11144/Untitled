import 'dart:ui' as ui show Paint, Path, PaintingStyle;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_settings.dart';
import '../state/settings_provider.dart';

/// The four selectable themes, in the exact order shown in Appearance.
enum AppThemeId {
  hive('hive', 'Hive'),
  bloom('bloom', 'Bloom'),
  glass('glass', 'Glass'),
  graphite('graphite', 'Graphite');

  const AppThemeId(this.id, this.label);

  final String id;
  final String label;

  static const List<AppThemeId> ordered = <AppThemeId>[
    AppThemeId.hive,
    AppThemeId.bloom,
    AppThemeId.glass,
    AppThemeId.graphite,
  ];

  static AppThemeId fromId(String? value) => AppThemeId.values.firstWhere(
        (theme) => theme.id == value,
        orElse: () => AppThemeId.graphite,
      );
}

/// Centralized design tokens for every visible surface.
///
/// One [AppColors] instance is the token set for a (theme, mode) pair:
/// colours, radii, backdrop pattern/blur and font roles all live here so
/// cards, buttons, inputs, sheets and navigation adapt together.
class AppColors {
  const AppColors({
    required this.background,
    required this.backgroundAlt,
    required this.surface,
    required this.featured,
    required this.ink,
    required this.muted,
    required this.hairline,
    required this.soft,
    required this.nav,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.patternColor,
    required this.cardRadius,
    required this.buttonRadius,
    required this.fieldRadius,
    required this.sheetRadius,
    required this.dialogRadius,
    required this.pillRadius,
    required this.blurSigma,
    required this.headingFamily,
    required this.bodyFamily,
    required this.labelFamily,
    required this.labelTracking,
    required this.isGlass,
    required this.dropShadows,
  });

  /// Scaffold / backdrop base colour.
  final Color background;

  /// Gradient end colour (Glass, subtle washes elsewhere).
  final Color backgroundAlt;

  /// Card / surface colour.
  final Color surface;

  /// Hero / featured card colour.
  final Color featured;

  /// Primary text and primary fill (legacy alias semantics preserved).
  final Color ink;
  final Color muted;
  final Color hairline;
  final Color soft;
  final Color nav;

  /// Active pill / toggle fill.
  final Color accent;

  /// Text/icon colour on [accent].
  final Color onAccent;

  /// Soft active-pill / active-nav fill.
  final Color accentSoft;

  /// Honeycomb pattern stroke colour; transparent means no pattern.
  final Color patternColor;

  final double cardRadius;
  final double buttonRadius;
  final double fieldRadius;
  final double sheetRadius;
  final double dialogRadius;
  final double pillRadius;

  /// Native backdrop blur sigma (Glass = 20).
  final double blurSigma;

  final String headingFamily;
  final String bodyFamily;
  final String labelFamily;

  /// Extra letter-spacing for label styles (Graphite tracked mono labels).
  final double labelTracking;

  final bool isGlass;

  /// Graphite is flat (false); other themes keep their subtle elevation.
  final bool dropShadows;

  bool get hasPattern => patternColor.a > 0;

  // ---------------------------------------------------------------------------
  // Hive — warm honey, geometric sans
  // ---------------------------------------------------------------------------
  static const hiveLight = AppColors(
    background: Color(0xFFF5EFE6),
    backgroundAlt: Color(0xFFF9F3E8),
    surface: Color(0xFFF3E6D6),
    featured: Color(0xFFF6DFC2),
    ink: Color(0xFF241B12),
    muted: Color(0xFF6E6154),
    hairline: Color(0xFFE4D2BC),
    soft: Color(0xFFEFE3D0),
    nav: Color(0xE0F3E6D6),
    accent: Color(0xFF8C581A),
    onAccent: Color(0xFFFFFDF9),
    accentSoft: Color(0xFFEAD3B5),
    patternColor: Color(0x14B47828), // rgba(180, 120, 40, 0.08)
    cardRadius: 16,
    buttonRadius: 999,
    fieldRadius: 16,
    sheetRadius: 20,
    dialogRadius: 20,
    pillRadius: 999,
    blurSigma: 14,
    headingFamily: 'Inter',
    bodyFamily: 'Inter',
    labelFamily: 'Inter',
    labelTracking: 0.2,
    isGlass: false,
    dropShadows: true,
  );

  static const hiveDark = AppColors(
    background: Color(0xFF14110E),
    backgroundAlt: Color(0xFF1A1611),
    surface: Color(0xFF1E1A16),
    featured: Color(0xFF42311A),
    ink: Color(0xFFF5F0EB),
    muted: Color(0xFFA39A90),
    hairline: Color(0xFF332B22),
    soft: Color(0xFF2A231B),
    nav: Color(0xE01E1A16),
    accent: Color(0xFFE5A952),
    onAccent: Color(0xFF14110E),
    accentSoft: Color(0xFF42311A),
    patternColor: Color(0x0FD99B43), // rgba(217, 155, 67, 0.06)
    cardRadius: 16,
    buttonRadius: 999,
    fieldRadius: 16,
    sheetRadius: 20,
    dialogRadius: 20,
    pillRadius: 999,
    blurSigma: 14,
    headingFamily: 'Inter',
    bodyFamily: 'Inter',
    labelFamily: 'Inter',
    labelTracking: 0.2,
    isGlass: false,
    dropShadows: true,
  );

  // ---------------------------------------------------------------------------
  // Bloom — blush rose / lavender, rounded sans
  // ---------------------------------------------------------------------------
  static const bloomLight = AppColors(
    background: Color(0xFFFDF6F6),
    backgroundAlt: Color(0xFFFBEEEE),
    surface: Color(0xFFF9EBEB),
    featured: Color(0xFFF6DDDD),
    ink: Color(0xFF24191A),
    muted: Color(0xFF786668),
    hairline: Color(0xFFEFDBDB),
    soft: Color(0xFFF5E1E1),
    nav: Color(0xE6F9EBEB),
    accent: Color(0xFF9E2A2B),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFF3D8D8),
    patternColor: Color(0x00000000),
    cardRadius: 24,
    buttonRadius: 999,
    fieldRadius: 24,
    sheetRadius: 28,
    dialogRadius: 24,
    pillRadius: 999,
    blurSigma: 14,
    headingFamily: 'Nunito',
    bodyFamily: 'Nunito',
    labelFamily: 'Nunito',
    labelTracking: 0.2,
    isGlass: false,
    dropShadows: true,
  );

  static const bloomDark = AppColors(
    background: Color(0xFF131118),
    backgroundAlt: Color(0xFF17131F),
    surface: Color(0xFF1C1924),
    featured: Color(0xFF272133),
    ink: Color(0xFFF3F0F8),
    muted: Color(0xFF9E98AD),
    hairline: Color(0xFF2A2638),
    soft: Color(0xFF262131),
    nav: Color(0xE61C1924),
    accent: Color(0xFFA78BFA),
    onAccent: Color(0xFF211A33),
    accentSoft: Color(0x596D5CAE), // soft lavender active pill
    patternColor: Color(0x00000000),
    cardRadius: 24,
    buttonRadius: 999,
    fieldRadius: 24,
    sheetRadius: 28,
    dialogRadius: 24,
    pillRadius: 999,
    blurSigma: 14,
    headingFamily: 'Nunito',
    bodyFamily: 'Nunito',
    labelFamily: 'Nunito',
    labelTracking: 0.2,
    isGlass: false,
    dropShadows: true,
  );

  // ---------------------------------------------------------------------------
  // Glass — frosted translucent panels over an ambient gradient
  // ---------------------------------------------------------------------------
  static const glassLight = AppColors(
    background: Color(0xFFF6EAE8),
    backgroundAlt: Color(0xFFF3EFEA),
    surface: Color(0x9EFFFAFA), // rgba(255, 250, 250, 0.62)
    featured: Color(0xB8FFF5F5),
    ink: Color(0xFF221A1B),
    muted: Color(0xFF6E6264),
    hairline: Color(0xB3FFFFFF), // rgba(255, 255, 255, 0.7) inner highlight
    soft: Color(0x1F9E2A2B), // rgba(158, 42, 43, 0.12)
    nav: Color(0x9EFFFAFA),
    accent: Color(0xFF9E2A2B),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0x1F9E2A2B),
    patternColor: Color(0x00000000),
    cardRadius: 24,
    buttonRadius: 999,
    fieldRadius: 20,
    sheetRadius: 28,
    dialogRadius: 24,
    pillRadius: 999,
    blurSigma: 20,
    headingFamily: 'SourceSerif4',
    bodyFamily: 'Inter',
    labelFamily: 'Inter',
    labelTracking: 0.2,
    isGlass: true,
    dropShadows: true,
  );

  static const glassDark = AppColors(
    background: Color(0xFF110F1A),
    backgroundAlt: Color(0xFF1B1629),
    surface: Color(0x8C1E1B2E), // rgba(30, 27, 46, 0.55)
    featured: Color(0x993C345E),
    ink: Color(0xFFFFFFFF),
    muted: Color(0xFFB4B0C4),
    hairline: Color(0x1FFFFFFF), // rgba(255, 255, 255, 0.12)
    soft: Color(0x1FC4B5FD),
    nav: Color(0x8C1E1B2E),
    accent: Color(0xFFC4B5FD),
    onAccent: Color(0xFF1B1629),
    accentSoft: Color(0x38C4B5FD), // rgba(196, 181, 253, 0.22)
    patternColor: Color(0x00000000),
    cardRadius: 24,
    buttonRadius: 999,
    fieldRadius: 20,
    sheetRadius: 28,
    dialogRadius: 24,
    pillRadius: 999,
    blurSigma: 20,
    headingFamily: 'SourceSerif4',
    bodyFamily: 'Inter',
    labelFamily: 'Inter',
    labelTracking: 0.2,
    isGlass: true,
    dropShadows: true,
  );

  // ---------------------------------------------------------------------------
  // Graphite — archival paper / obsidian, editorial serif + tracked mono
  // ---------------------------------------------------------------------------
  static const graphiteLight = AppColors(
    background: Color(0xFFF4F2EC),
    backgroundAlt: Color(0xFFF4F2EC),
    surface: Color(0xFFFAF8F4),
    featured: Color(0xFFECE8DE),
    ink: Color(0xFF181818),
    muted: Color(0xFF6B6860),
    hairline: Color(0xFFDCD8CE),
    soft: Color(0xFFECE8DF),
    nav: Color(0xEBFAF8F4),
    accent: Color(0xFF1A1A1A),
    onAccent: Color(0xFFFAF8F4),
    accentSoft: Color(0xFFE4E0D3),
    patternColor: Color(0x00000000),
    cardRadius: 6,
    buttonRadius: 6,
    fieldRadius: 6,
    sheetRadius: 8,
    dialogRadius: 6,
    pillRadius: 6,
    blurSigma: 8,
    headingFamily: 'SourceSerif4',
    bodyFamily: 'SourceSerif4',
    labelFamily: 'JetBrainsMono',
    labelTracking: 1.1, // ~0.08em at label sizes: uppercase-tracked mono
    isGlass: false,
    dropShadows: false,
  );

  static const graphiteDark = AppColors(
    background: Color(0xFF0B0B0C),
    backgroundAlt: Color(0xFF0B0B0C),
    surface: Color(0xFF121214),
    featured: Color(0xFF17171A),
    ink: Color(0xFFFAFAFA),
    muted: Color(0xFF8E8E93),
    hairline: Color(0xFF27272A),
    soft: Color(0xFF1C1C1F),
    nav: Color(0xEB121214),
    accent: Color(0xFFF4F4F5),
    onAccent: Color(0xFF09090B),
    accentSoft: Color(0xFF27272A),
    patternColor: Color(0x00000000),
    cardRadius: 8,
    buttonRadius: 6,
    fieldRadius: 6,
    sheetRadius: 8,
    dialogRadius: 8,
    pillRadius: 6,
    blurSigma: 8,
    headingFamily: 'SourceSerif4',
    bodyFamily: 'SourceSerif4',
    labelFamily: 'JetBrainsMono',
    labelTracking: 1.1,
    isGlass: false,
    dropShadows: false,
  );

  /// The token pair for a theme + mode.
  static AppColors resolve(AppThemeId theme, bool dark) => switch (theme) {
        AppThemeId.hive => dark ? hiveDark : hiveLight,
        AppThemeId.bloom => dark ? bloomDark : bloomLight,
        AppThemeId.glass => dark ? glassDark : glassLight,
        AppThemeId.graphite => dark ? graphiteDark : graphiteLight,
      };

  /// Backwards-compatible defaults (pre-theme builds / legacy tests):
  /// Light = Graphite Light shape with its archival paper colours is NOT
  /// used here; these keep the old monochrome values addressable.
  static const light = graphiteLight;
  static const dark = graphiteDark;

  factory AppColors.forSettings(AppSettings settings) {
    final isDark = settings.themeMode == 'dark';
    final base = resolve(AppThemeId.fromId(settings.themeId), isDark);

    if (settings.highContrast) {
      // Accessibility feature (unchanged): pure black/white overrides the
      // palette while keeping the selected theme's shape/typography.
      return AppColors(
        background: isDark ? Colors.black : Colors.white,
        backgroundAlt: isDark ? Colors.black : Colors.white,
        surface: isDark ? Colors.black : Colors.white,
        featured: isDark ? Colors.black : Colors.white,
        ink: isDark ? Colors.white : Colors.black,
        muted: isDark ? Colors.white : Colors.black,
        hairline: isDark ? Colors.white : Colors.black,
        soft: isDark ? const Color(0xFF111111) : const Color(0xFFF1F1F1),
        nav: isDark ? Colors.black : Colors.white,
        accent: isDark ? Colors.white : Colors.black,
        onAccent: isDark ? Colors.black : Colors.white,
        accentSoft: isDark
            ? const Color(0xFF111111)
            : const Color(0xFFF1F1F1),
        patternColor: const Color(0x00000000),
        cardRadius: base.cardRadius,
        buttonRadius: base.buttonRadius,
        fieldRadius: base.fieldRadius,
        sheetRadius: base.sheetRadius,
        dialogRadius: base.dialogRadius,
        pillRadius: base.pillRadius,
        blurSigma: base.blurSigma,
        headingFamily: base.headingFamily,
        bodyFamily: base.bodyFamily,
        labelFamily: base.labelFamily,
        labelTracking: base.labelTracking,
        isGlass: false,
        dropShadows: base.dropShadows,
      );
    }

    // NOTE: legacy per-token colour overrides are intentionally no longer
    // applied — Appearance now offers only Mode + Theme. Stored values are
    // still decoded for migration compatibility (see AppSettings).
    return base;
  }

  Color byToken(String token) => switch (token) {
        'background' => background,
        'surface' => surface,
        'featured' => featured,
        'ink' => ink,
        'muted' => muted,
        'hairline' => hairline,
        'soft' => soft,
        'nav' => nav,
        'accent' => accent,
        'onAccent' => onAccent,
        'accentSoft' => accentSoft,
        _ => ink,
      };

  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? accent,
    Color? onAccent,
  }) =>
      AppColors(
        background: background ?? this.background,
        backgroundAlt: backgroundAlt,
        surface: surface ?? this.surface,
        featured: featured,
        ink: ink ?? this.ink,
        muted: muted ?? this.muted,
        hairline: hairline,
        soft: soft,
        nav: nav,
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        accentSoft: accentSoft,
        patternColor: patternColor,
        cardRadius: cardRadius,
        buttonRadius: buttonRadius,
        fieldRadius: fieldRadius,
        sheetRadius: sheetRadius,
        dialogRadius: dialogRadius,
        pillRadius: pillRadius,
        blurSigma: blurSigma,
        headingFamily: headingFamily,
        bodyFamily: bodyFamily,
        labelFamily: labelFamily,
        labelTracking: labelTracking,
        isGlass: isGlass,
        dropShadows: dropShadows,
      );
}

/// Paints the theme backdrop behind the whole app: ambient gradient plus
/// the honeycomb pattern (Hive) when the active tokens define one.
class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [colors.background, colors.backgroundAlt],
            ),
          ),
        ),
        if (colors.hasPattern)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _HoneycombPainter(colors.patternColor),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _HoneycombPainter extends CustomPainter {
  const _HoneycombPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    const r = 16.0;
    final dx = r * 1.5;
    final dy = r * 1.7320508075688772; // sqrt(3) * r
    var column = 0;
    for (var x = -r; x < size.width + r; x += dx, column++) {
      final yOffset = column.isOdd ? dy / 2 : 0.0;
      for (var y = -r + yOffset; y < size.height + r; y += dy) {
        final path = ui.Path();
        for (var i = 0; i < 6; i++) {
          final angle = (3.141592653589793 / 3) * i; // flat-top hexagon
          final px = x + r * _cos(angle);
          final py = y + r * _sin(angle);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        canvas.drawPath(path, paint);
      }
    }
  }

  // Small trig helpers avoid importing dart:math here just for cos/sin
  // lookups at multiples of 60 degrees.
  double _cos(double angle) {
    const values = [1.0, 0.5, -0.5, -1.0, -0.5, 0.5];
    final index = ((angle / (3.141592653589793 / 3)).round()) % 6;
    return values[index < 0 ? index + 6 : index];
  }

  double _sin(double angle) {
    const values = [0.0, 0.8660254037844387, 0.8660254037844387, 0.0, -0.8660254037844387, -0.8660254037844387];
    final index = ((angle / (3.141592653589793 / 3)).round()) % 6;
    return values[index < 0 ? index + 6 : index];
  }

  @override
  bool shouldRepaint(covariant _HoneycombPainter oldDelegate) =>
      oldDelegate.color != color;
}
