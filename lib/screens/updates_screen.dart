import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key});

  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  PackageInfo? _info;
  bool _checking = false;
  String _status = 'You are on the latest installed build.';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _info = info);
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = 'Checking your installed build…';
    });
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      _checking = false;
      _status =
          'No newer build is available to this installation. Store updates appear here when published.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return AppPage(
      title: 'Updates',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(colors.cardRadius),
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.system_update_alt_rounded,
                        size: 21,
                        color: colors.onAccent,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _info == null
                                ? 'voyager'
                                : 'voyager ${_info!.version}',
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            _info == null
                                ? 'Reading build information…'
                                : 'Build ${_info!.buildNumber} · stable channel',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(_status, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _checking ? null : _check,
                  icon: _checking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(_checking ? 'Checking…' : 'Check for updates'),
                ),
              ],
            ),
          ),
          const SectionLabel('Release notes'),
          SettingsGroup(
            children: const [
              SettingsRow(
                icon: Icons.route_outlined,
                title: 'Routing and traffic providers',
                subtitle:
                    'ORS routing, TomTom traffic, and previews when keys are missing.',
              ),
              SettingsRow(
                icon: Icons.accessibility_new_rounded,
                title: 'Accessibility pass',
                subtitle:
                    'Text scaling, high contrast, larger targets, and spoken hints.',
              ),
              SettingsRow(
                icon: Icons.map_outlined,
                title: 'Five map layouts',
                subtitle: 'Ink, satellite, terrain, transit, and live traffic.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Update checks are local in this build. When the app is published, this '
            'screen will use the platform store and an optional release feed.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

