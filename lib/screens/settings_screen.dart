import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/auth_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/extensions/extension_route_modes.dart';
import 'package:voyager/widgets/map_provider_selection_dialog.dart';
import 'package:voyager/screens/about_screen.dart';
import 'package:voyager/screens/accessibility_screen.dart';
import 'package:voyager/screens/ai_settings_screen.dart';
import 'package:voyager/screens/appearance_screen.dart';
import 'package:voyager/screens/community_screen.dart';
import 'package:voyager/screens/data_sources_screen.dart';
import 'package:voyager/screens/extension_launcher.dart';
import 'package:voyager/screens/extensions_screen.dart';
import 'package:voyager/screens/login_screen.dart';
import 'package:voyager/screens/notifications_screen.dart';
import 'package:voyager/screens/report_problem_screen.dart';
import 'package:voyager/screens/route_mode_sheet.dart';
import 'package:voyager/screens/storage_screen.dart';
import 'package:voyager/screens/scene_assist_settings_screen.dart';
import 'package:voyager/screens/strava_settings_screen.dart';
import 'package:voyager/screens/transit_settings_screen.dart';
import 'package:voyager/screens/tts_settings_screen.dart';
import 'package:voyager/screens/updates_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ExtensionRouteModes _extensionModes = const ExtensionRouteModes();
  StreamSubscription<ExtensionState>? _extensionSubscription;

  @override
  void initState() {
    super.initState();
    _extensionSubscription = ExtensionBridge.states.listen(
      (state) => _applyExtensionModes(ExtensionRouteModes.fromState(state)),
      onError: (_) {},
    );
    unawaited(_loadExtensionModes());
  }

  Future<void> _loadExtensionModes() async {
    _applyExtensionModes(await ExtensionRouteModes.load());
  }

  void _applyExtensionModes(ExtensionRouteModes modes) {
    if (!mounted) return;
    setState(() => _extensionModes = modes);
    final provider = context.read<SettingsProvider>();
    final current = provider.routeMode;
    if (current.id == 'train' && !modes.hasRailRadar) {
      provider.setRouteMode(modes.fallbackFor(current).id);
    }
  }

  Future<void> _pickDefaultRoute(
    SettingsProvider settingsProvider,
    RouteMode current,
  ) async {
    final chosen = await showModalBottomSheet<RouteMode?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RouteModeSheet(current: current),
    );
    if (chosen == null || !mounted) return;
    final modes = await ExtensionRouteModes.load();
    if (!mounted) return;
    final extension = modes.extensionFor(chosen);
    if (extension != null) {
      if (chosen.id != settingsProvider.settings.routeModeId) {
        settingsProvider.setRouteMode(chosen.id);
      }
      openExtensionWebsite(context, extension);
      return;
    }
    if (chosen.id == 'train') return;
    if (chosen.id != settingsProvider.settings.routeModeId) {
      settingsProvider.setRouteMode(chosen.id);
    }
  }

  @override
  void dispose() {
    _extensionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();
    final defaultRoute = _extensionModes.fallbackFor(settingsProvider.routeMode);

    void push(Widget page) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    }

    return AppPage(
      title: 'Settings',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.spa_rounded,
                    size: 21,
                    color: colors.onAccent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'voyager',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(width: 8),
                          const MonoPill(label: 'Beta'),
                        ],
                      ),
                      Text(
                        'A quiet map for everyone · Public Beta',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionLabel('Map'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.alt_route_rounded,
                title: 'Map data',
                subtitle: 'Routing, traffic, and provider keys',
                onTap: () => push(const DataSourcesScreen()),
              ),
              SettingsRow(
                icon: Icons.layers_outlined,
                title: 'Default layout',
                subtitle: MapLayoutLabel.of(settings.mapLayout),
                trailing: MonoPill(
                  label: MapLayoutLabel.short(settings.mapLayout),
                ),
              ),
              SettingsRow(
                icon: Icons.map_rounded,
                title: 'Default map',
                subtitle: 'OpenStreetMap',
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => const MapProviderSelectionDialog(),
                ),
              ),
              SettingsRow(
                icon: Icons.navigation_outlined,
                title: 'Accessible routing',
                subtitle: 'Prefer step-free, stair-free routes',
                trailing: Switch(
                  value: settings.accessibleRouting,
                  onChanged: (value) =>
                      settingsProvider.setBool('accessibleRouting', value),
                ),
              ),
              SettingsRow(
                icon: Icons.alt_route_rounded,
                title: 'Default route',
                subtitle: defaultRoute.displayLabel,
                onTap: () =>
                    _pickDefaultRoute(settingsProvider, defaultRoute),
              ),
            ],
          ),
          const SectionLabel('Experience'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.accessibility_new_rounded,
                title: 'Accessibility',
                subtitle: 'Text, contrast, motion, and controls',
                onTap: () => push(const AccessibilityScreen()),
              ),
              SettingsRow(
                icon: Icons.palette_outlined,
                title: 'Appearance',
                subtitle: 'Light, dark, and colour tokens',
                onTap: () => push(const AppearanceScreen()),
              ),
              SettingsRow(
                icon: Icons.auto_awesome_rounded,
                title: 'AI Assistant',
                subtitle: settings.modelDownloaded
                    ? 'Local model ready · ${settings.modelSizeMb.round()} MB'
                    : 'Local model, optional API keys',
                onTap: () => push(const AiSettingsScreen()),
              ),
              SettingsRow(
                icon: Icons.volume_up_rounded,
                title: 'Voice & TTS',
                subtitle: 'Voice guidance, language, and voice packs',
                onTap: () => push(const TtsSettingsScreen()),
              ),
              SettingsRow(
                icon: Icons.directions_transit_rounded,
                title: 'City Transit',
                subtitle: 'GTFS bus routes and stop departures',
                onTap: () => push(const TransitSettingsScreen()),
              ),
              SettingsRow(
                icon: Icons.directions_run_rounded,
                title: 'Strava',
                subtitle: 'Connect Strava, record walks as exercise',
                onTap: () => push(const StravaSettingsScreen()),
              ),
              SettingsRow(
                icon: Icons.view_in_ar_rounded,
                title: 'AR Scene Assist',
                subtitle: 'On-device camera obstacle cues',
                onTap: () => push(const SceneAssistSettingsScreen()),
              ),
              SettingsRow(
                icon: Icons.storage_outlined,
                title: 'Storage',
                subtitle: 'Maps, cache, and downloads',
                onTap: () => push(const StorageScreen()),
              ),
              SettingsRow(
                icon: Icons.extension_outlined,
                title: 'Extensions',
                subtitle: 'Extensions will live here.',
                onTap: () => push(const ExtensionsScreen()),
              ),
              SettingsRow(
                icon: Icons.notifications_outlined,
                title: 'Notifications',
                subtitle: 'Updates, features, and visual alerts',
                onTap: () => push(const NotificationsScreen()),
              ),
            ],
          ),
          const SectionLabel('Support'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.directions_car_outlined,
                title: 'Android Auto',
                subtitle: 'Coming soon',
                trailing: const MonoPill(label: 'Soon'),
                onTap: () => showAndroidAutoSheet(context),
              ),
              SettingsRow(
                icon: Icons.system_update_alt_rounded,
                title: 'Updates',
                subtitle: 'Version and release notes',
                onTap: () => push(const UpdatesScreen()),
              ),
              SettingsRow(
                icon: Icons.people_outline_rounded,
                title: 'Community',
                subtitle: 'A shared space, later',
                onTap: () => push(const CommunityScreen()),
              ),
              SettingsRow(
                icon: Icons.flag_outlined,
                title: 'Report a problem',
                subtitle: 'Tell us what broke or felt wrong',
                onTap: () => push(const ReportProblemScreen()),
              ),
              SettingsRow(
                icon: Icons.info_outline_rounded,
                title: 'About',
                subtitle: 'Licences, credits, and privacy',
                onTap: () => push(const AboutScreen()),
              ),
            ],
          ),
          const SectionLabel('Account'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.badge_outlined,
                title: (auth.user?.displayName.isNotEmpty ?? false)
                    ? auth.user!.displayName
                    : (auth.isSignedIn ? 'Signed in' : 'Guest session'),
                subtitle: auth.user?.email.isNotEmpty == true
                    ? auth.user!.email
                    : 'Local settings on this device',
              ),
              if (auth.isSignedIn)
                SettingsRow(
                  icon: Icons.logout_rounded,
                  title: 'Sign out',
                  subtitle: 'Keep downloads on this device',
                  destructive: true,
                  onTap: () async {
                    await context.read<AuthProvider>().signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (_) => false,
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 26),
          Center(
            child: Column(
              children: [
                Text(
                  'voyager · v0.1.0-beta',
                  style: theme.textTheme.labelSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'Monochrome by default. Yours to change.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void showAndroidAutoSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final settings = context.watch<SettingsProvider>().settings;
      final colors = AppColors.forSettings(settings);
      final theme = Theme.of(context);
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Android Auto', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 10),
              Text(
                'A driving-safe layout is planned for a later release. It will use '
                'the same routing and traffic providers, with larger controls and '
                'voice-first guidance.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Understood'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class MapLayoutLabel {
  const MapLayoutLabel._();

  static String of(String id) {
    switch (id) {
      case 'blueprint':
        return 'Blueprint streets';
      case 'paper':
        return 'Paper streets';
      case 'midnight':
        return 'Midnight streets';
      case 'streets':
        return 'Colour streets';
      case 'auto':
        return 'Auto (matches appearance)';
      case 'satellite':
        return 'Satellite imagery';
      case 'terrain':
        return 'Terrain and contours';
      case 'transit':
        return 'Transit stations';
      case 'traffic':
        return 'Live traffic';
      case 'ink':
        return 'Ink street map';
      default:
        return 'Auto (matches appearance)';
    }
  }

  static String short(String id) {
    switch (id) {
      case 'blueprint':
        return 'Blueprint';
      case 'paper':
        return 'Paper';
      case 'midnight':
        return 'Midnight';
      case 'streets':
        return 'Streets';
      case 'auto':
        return 'Auto';
      case 'satellite':
        return 'Satellite';
      case 'terrain':
        return 'Terrain';
      case 'transit':
        return 'Transit';
      case 'traffic':
        return 'Traffic';
      case 'ink':
        return 'Ink';
      default:
        return 'Auto';
    }
  }
}

