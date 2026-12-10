import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/data/notifications.dart';
import '../core/models/models.dart';
import '../core/services/traffic_service.dart';
import '../core/state/map_view_provider.dart';
import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';
import '../widgets/untitled_map.dart';
import 'assistant_sheet.dart';
import 'device_screen.dart';
import 'extensions_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'search_sheet.dart';
import 'settings_screen.dart';
import 'data_sources_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final layout =
          MapLayout.fromId(context.read<SettingsProvider>().settings.mapLayout);
      if (layout == MapLayout.traffic) {
        context
            .read<MapViewProvider>()
            .loadTraffic(context.read<TomTomTrafficService>());
      }
    });
  }

  void _selectLayout(MapLayout layout) {
    final settings = context.read<SettingsProvider>();
    settings.setMapLayout(layout.name);
    Navigator.of(context).pop();
    if (layout == MapLayout.traffic) {
      context
          .read<MapViewProvider>()
          .loadTraffic(context.read<TomTomTrafficService>());
    }
  }

  void _openLayers() {
    final settings = context.read<SettingsProvider>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final current = MapLayout.fromId(settings.settings.mapLayout);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Map layout', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(
                  'Every layout stays keyless except live traffic.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                for (final layout in MapLayout.values) ...[
                  _LayoutOption(
                    layout: layout,
                    selected: layout == current,
                    onTap: () => _selectLayout(layout),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _openSearch() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.94,
        child: SearchSheet(),
      ),
    );
  }

  void _openAssistant() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.9,
        child: AssistantSheet(),
      ),
    );
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final map = context.watch<MapViewProvider>();
    final layout = MapLayout.fromId(settings.mapLayout);
    final unread = appNotifications
        .where((item) => !settings.readNotificationIds.contains(item.id))
        .length;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: UntitledMap(
              layout: layout,
              route: map.route,
              destination: map.destination,
              incidents: layout == MapLayout.traffic ? map.incidents : const [],
              trafficKey:
                  layout == MapLayout.traffic ? map.trafficKey : null,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      colors.background.withValues(alpha: 0.72),
                      colors.background.withValues(alpha: 0.0),
                      colors.background.withValues(alpha: 0.0),
                      colors.background.withValues(alpha: 0.5),
                    ],
                    stops: const [0, 0.18, 0.8, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      MonoCircleButton(
                        icon: Icons.tune_rounded,
                        tooltip: 'Settings',
                        filled: true,
                        onTap: () => _push(const SettingsScreen()),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.86),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.hairline),
                        ),
                        child: Text(
                          layout.label,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      const Spacer(),
                      MonoCircleButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: unread == 0
                            ? 'Notifications'
                            : '$unread unread notifications',
                        badge: unread,
                        onTap: () => _push(const NotificationsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    label: 'Search places and routes',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: _openSearch,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: colors.hairline),
                            boxShadow: [
                              BoxShadow(
                                color: colors.ink.withValues(alpha: 0.08),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.search_rounded,
                                  size: 21, color: colors.ink),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Search places, routes, quiet corners',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: colors.soft,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: colors.hairline),
                                ),
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 15,
                                  color: colors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (layout == MapLayout.traffic)
            Positioned(
              left: 18,
              right: 92,
              bottom: 132 + bottomInset,
              child: _TrafficBanner(
                loading: map.trafficLoading,
                message: map.trafficError,
                configured: map.trafficConfigured,
                onTap: () => _push(const DataSourcesScreen()),
              ),
            ),
          if (map.destination != null && map.route != null)
            Positioned(
              left: 18,
              right: 18,
              bottom: (layout == MapLayout.traffic ? 190 : 132) + bottomInset,
              child: _RouteCard(
                destination: map.destination!,
                distance: map.route!.distanceLabel,
                duration: map.route!.durationLabel,
                preview: map.route!.isPreview,
                profile: map.profile.name,
                onClear: map.clearRoute,
              ),
            ),
          Positioned(
            right: 18,
            bottom: 132 + bottomInset,
            child: Column(
              children: [
                MonoCircleButton(
                  icon: Icons.layers_outlined,
                  tooltip: 'Map layout: ${layout.label}',
                  onTap: _openLayers,
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12 + bottomInset,
            child: BlurPanel(
              radius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (settings.aiEnabled)
                    _NavItem(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI',
                      onTap: _openAssistant,
                    ),
                  _NavItem(
                    icon: Icons.phone_iphone_rounded,
                    label: 'Device',
                    onTap: () => _push(const DeviceScreen()),
                  ),
                  _NavItem(
                    icon: Icons.person_outline_rounded,
                    label: 'Profile',
                    onTap: () => _push(const ProfileScreen()),
                  ),
                  _NavItem(
                    icon: Icons.extension_outlined,
                    label: 'Extensions',
                    onTap: () => _push(const ExtensionsScreen()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(icon, size: 21, color: colors.ink),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 0.3,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LayoutOption extends StatelessWidget {
  const _LayoutOption({
    required this.layout,
    required this.selected,
    required this.onTap,
  });

  final MapLayout layout;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? colors.ink : colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? colors.ink : colors.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              _iconFor(layout),
              size: 20,
              color: selected ? colors.surface : colors.ink,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    layout.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: selected ? colors.surface : colors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    layout.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? colors.surface : colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 20, color: colors.surface),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(MapLayout layout) => switch (layout) {
        MapLayout.ink => Icons.map_outlined,
        MapLayout.satellite => Icons.satellite_alt_outlined,
        MapLayout.terrain => Icons.terrain_rounded,
        MapLayout.transit => Icons.directions_transit_rounded,
        MapLayout.traffic => Icons.traffic_rounded,
      };
}

class _TrafficBanner extends StatelessWidget {
  const _TrafficBanner({
    required this.loading,
    required this.message,
    required this.configured,
    required this.onTap,
  });

  final bool loading;
  final String? message;
  final bool configured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!loading && message == null) return const SizedBox.shrink();
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.hairline),
          ),
          child: Row(
            children: [
              if (loading)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.ink,
                  ),
                )
              else
                Icon(
                  configured
                      ? Icons.traffic_rounded
                      : Icons.key_off_rounded,
                  size: 18,
                  color: colors.ink,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  loading
                      ? 'Loading live traffic…'
                      : (message ?? 'Live traffic is ready.'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.destination,
    required this.distance,
    required this.duration,
    required this.preview,
    required this.profile,
    required this.onClear,
  });

  final Place destination;
  final String distance;
  final String duration;
  final bool preview;
  final String profile;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.hairline),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        destination.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (preview) ...[
                      const SizedBox(width: 8),
                      const MonoPill(label: 'Preview'),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$distance · $duration · ${_profileLabel(profile)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Clear route',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  String _profileLabel(String profile) {
    switch (profile) {
      case 'wheelchair':
        return 'Step-free';
      case 'cycle':
        return 'Cycling';
      case 'drive':
        return 'Driving';
      default:
        return 'Walking';
    }
  }
}
