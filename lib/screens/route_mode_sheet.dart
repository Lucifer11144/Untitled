import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/extensions/extension_route_modes.dart';

/// Modal sheet that lets the user pick a navigation mode (+ sub-mode) and
/// persists the choice as the default. The caller re-runs the route with the
/// new mode (e.g. [MapViewProvider.reRoute]).
///
/// Installed extensions extend this selector: `Reclaim Buses` replaces `Bus`
/// and `RailRadar` adds `Train`. Tapping either extension-backed option
/// returns that mode immediately so the caller can open its website in the
/// in-app WebView.
class RouteModeSheet extends StatefulWidget {
  const RouteModeSheet({super.key, required this.current});

  final RouteMode current;

  @override
  State<RouteModeSheet> createState() => _RouteModeSheetState();
}

class _RouteModeSheetState extends State<RouteModeSheet> {
  late RouteMode _selected;
  ExtensionRouteModes _extensionModes = const ExtensionRouteModes();
  StreamSubscription<ExtensionState>? _extensionSubscription;

  @override
  void initState() {
    super.initState();
    _selected = widget.current;
    _loadExtensionModes();
    _extensionSubscription = ExtensionBridge.states.listen(
      (state) {
        if (!mounted) return;
        _applyExtensionModes(ExtensionRouteModes.fromState(state));
      },
      onError: (_) {},
    );
  }

  Future<void> _loadExtensionModes() async {
    final modes = await ExtensionRouteModes.load();
    if (!mounted) return;
    _applyExtensionModes(modes);
  }

  void _applyExtensionModes(ExtensionRouteModes modes) {
    setState(() {
      _extensionModes = modes;
      final available = modes.modes;
      if (!available.any((mode) => mode.id == _selected.id)) {
        _selected = modes.fallbackFor(_selected);
      }
    });
  }

  void _selectMode(RouteMode mode) {
    if (_extensionModes.extensionFor(mode) != null) {
      Navigator.of(context).pop(mode);
      return;
    }
    setState(() => _selected = mode);
  }

  @override
  void dispose() {
    _extensionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final colors = AppColors.forSettings(settings.settings);
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Route mode',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Choose how voyager plans your route. The mode sets the profile '
              'and route preferences; sub-modes fine-tune walking and cycling.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            ..._buildModeGroups(context, colors, theme),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_selected),
                    child: const Text('Use route mode'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildModeGroups(
      BuildContext context, AppColors colors, ThemeData theme) {
    final groups = <String, List<RouteMode>>{};
    for (final mode in _extensionModes.modes) {
      groups.putIfAbsent(mode.label, () => []).add(mode);
    }
    final widgets = <Widget>[];
    groups.forEach((label, modes) {
      widgets.add(_ModeGroup(
        label: label,
        modes: modes,
        selected: _selected,
        onModeSelected: _selectMode,
      ));
      widgets.add(const SizedBox(height: 12));
    });
    return widgets;
  }
}

class _ModeGroup extends StatelessWidget {
  const _ModeGroup({
    required this.label,
    required this.modes,
    required this.selected,
    required this.onModeSelected,
  });

  final String label;
  final List<RouteMode> modes;
  final RouteMode selected;
  final void Function(RouteMode) onModeSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colors.muted,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 10),
        for (final mode in modes) ...[
          _ModeOption(
            mode: mode,
            selected: mode.id == selected.id,
            onTap: () => onModeSelected(mode),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final RouteMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final theme = Theme.of(context);
    final bool needsKey = mode.needsTomTom;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          border: Border.all(
            color: selected ? colors.accent : colors.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? colors.onAccent : colors.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                mode.icon,
                size: 20,
                color: selected ? colors.onAccent : colors.ink,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mode.displayLabel,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: selected
                                ? colors.onAccent
                                : colors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: colors.onAccent,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mode.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected
                          ? colors.onAccent.withValues(alpha: 0.9)
                          : colors.muted,
                    ),
                  ),
                  if (needsKey) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Needs a TomTom key (Settings → Map data → TomTom Traffic).',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                  if (mode.isEmergency) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Guidance only — never overrides traffic rules or signals.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

