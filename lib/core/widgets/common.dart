import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/voyager_logo.dart';

void showAppToast(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class MonoCircleButton extends StatelessWidget {
  const MonoCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.filled = false,
    this.size = 48,
    this.badge,
    this.subtle = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;
  final double size;
  final int? badge;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final isPill = colors.buttonRadius >= 100;
    final background = filled
        ? colors.accent
        : subtle
            ? colors.accentSoft
            : colors.nav;
    final foreground = filled ? colors.onAccent : colors.ink;

    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: isPill
              ? const CircleBorder()
              : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(colors.buttonRadius),
                ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: background,
              shape: isPill ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: isPill
                  ? null
                  : BorderRadius.circular(colors.buttonRadius),
              border: Border.all(
                color: filled ? colors.accent : colors.hairline,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(icon, size: size * 0.44, color: foreground),
                if (badge != null && badge! > 0)
                  Positioned(
                    right: size * 0.16,
                    top: size * 0.14,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.child,
    this.title,
    this.actions = const [],
    this.leading,
    this.padding = const EdgeInsets.fromLTRB(22, 8, 22, 32),
    this.scroll = true,
  });

  final Widget child;
  final String? title;
  final List<Widget> actions;
  final Widget? leading;
  final EdgeInsets padding;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    // Watching settings rebuilds pages when theme/mode changes; the
    // coloured backdrop itself is painted by ThemeBackdrop in main.dart.
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final content = Padding(padding: padding, child: child);
    final watermarkSize = MediaQuery.sizeOf(context).shortestSide * 0.92;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: title == null
          ? null
          : AppBar(
              leading: leading,
              title: Text(title!),
              actions: actions,
            ),
      body: Stack(
        children: [
          // Faint brand watermark behind every settings-like page.
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: VoyagerMark(
                  size: watermarkSize,
                  color: colors.ink.withValues(alpha: 0.045),
                ),
              ),
            ),
          ),
          SafeArea(
            top: title == null,
            child: scroll
                ? SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: content,
                  )
                : content,
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
      child: Row(
        children: [
          Text(
            text.toUpperCase(),
            style: theme.textTheme.labelSmall,
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(height: 1, color: colors.hairline),
    );
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(color: colors.hairline),
        boxShadow: colors.dropShadows
            ? [
                BoxShadow(
                  color: colors.ink.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(colors.cardRadius),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i != children.length - 1) const Hairline(indent: 64),
            ],
          ],
        ),
      ),
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Semantics(
      button: onTap != null,
      label: title,
      hint: subtitle,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.soft,
                  borderRadius: BorderRadius.circular(
                    colors.pillRadius >= 100 ? 999 : colors.buttonRadius,
                  ),
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: destructive ? colors.ink : colors.ink,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                trailing!,
              ] else if (onTap != null)
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class MonoPill extends StatelessWidget {
  const MonoPill({
    super.key,
    required this.label,
    this.icon,
    this.filled = false,
  });

  final String label;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? colors.accent : colors.accentSoft,
        borderRadius: BorderRadius.circular(colors.pillRadius),
        border: Border.all(
            color: filled ? colors.accent : colors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon,
                size: 13, color: filled ? colors.onAccent : colors.ink),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: filled ? colors.onAccent : colors.ink,
              letterSpacing: colors.labelTracking,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: colors.soft,
                borderRadius: BorderRadius.circular(
                  colors.pillRadius >= 100 ? 999 : colors.buttonRadius,
                ),
                border: Border.all(color: colors.hairline),
              ),
              child: Icon(icon, size: 32, color: colors.ink),
            ),
            const SizedBox(height: 22),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
            if (action != null) ...[
              const SizedBox(height: 22),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class BlurPanel extends StatelessWidget {
  const BlurPanel({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding = const EdgeInsets.all(8),
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    // Graphite's sharp cards win over the legacy large pill radius;
    // Glass/others keep the caller's (pill/bar) radius.
    final effectiveRadius =
        colors.cardRadius < 10 ? colors.cardRadius : radius;
    return ClipRRect(
      borderRadius: BorderRadius.circular(effectiveRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: colors.blurSigma,
          sigmaY: colors.blurSigma,
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: colors.nav,
            borderRadius: BorderRadius.circular(effectiveRadius),
            border: Border.all(color: colors.hairline),
          ),
          child: child,
        ),
      ),
    );
  }
}
