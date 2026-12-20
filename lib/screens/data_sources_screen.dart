import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/services/routing_service.dart';
import 'package:voyager/core/services/secret_store.dart';
import 'package:voyager/core/services/traffic_service.dart';
import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class DataSourcesScreen extends StatefulWidget {
  const DataSourcesScreen({super.key});

  @override
  State<DataSourcesScreen> createState() => _DataSourcesScreenState();
}

class _DataSourcesScreenState extends State<DataSourcesScreen> {
  final _ors = TextEditingController();
  final _tomtom = TextEditingController();
  bool _orsObscure = true;
  bool _tomtomObscure = true;
  bool _orsSaved = false;
  bool _tomtomSaved = false;
  bool _loaded = false;
  bool _testingOrs = false;
  bool _testingTomTom = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final secrets = context.read<SecretStore>();
    final ors = await secrets.read(SecretStore.orsKey);
    final tomtom = await secrets.read(SecretStore.tomtomKey);
    if (!mounted) return;
    setState(() {
      _ors.text = ors ?? '';
      _tomtom.text = tomtom ?? '';
      _orsSaved = (ors ?? '').isNotEmpty;
      _tomtomSaved = (tomtom ?? '').isNotEmpty;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _ors.dispose();
    _tomtom.dispose();
    super.dispose();
  }

  Future<void> _saveOrs() async {
    final value = _ors.text.trim();
    if (value.isEmpty) {
      await context.read<SecretStore>().delete(SecretStore.orsKey);
    } else {
      await context.read<SecretStore>().write(SecretStore.orsKey, value);
    }
    if (!mounted) return;
    setState(() => _orsSaved = value.isNotEmpty);
    showAppToast(
      context,
      value.isEmpty ? 'ORS key removed.' : 'ORS key saved securely.',
    );
  }

  Future<void> _testOrs() async {
    setState(() => _testingOrs = true);
    final result = await context.read<RoutingService>().testConnection();
    if (!mounted) return;
    setState(() => _testingOrs = false);
    showAppToast(context, result.message);
  }

  Future<void> _saveTomTom() async {
    final value = _tomtom.text.trim();
    if (value.isEmpty) {
      await context.read<SecretStore>().delete(SecretStore.tomtomKey);
    } else {
      await context.read<SecretStore>().write(SecretStore.tomtomKey, value);
    }
    if (!mounted) return;
    setState(() => _tomtomSaved = value.isNotEmpty);
    showAppToast(
      context,
      value.isEmpty ? 'TomTom key removed.' : 'TomTom key saved securely.',
    );
    if (value.isNotEmpty && mounted) {
      await context.read<MapViewProvider>().loadTraffic(
        context.read<TomTomTrafficService>(),
      );
    }
  }

  Future<void> _testTomTom() async {
    setState(() => _testingTomTom = true);
    final result = await context.read<TomTomTrafficService>().testConnection();
    if (!mounted) return;
    setState(() => _testingTomTom = false);
    showAppToast(context, result.message);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return AppPage(
      title: 'Map data',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Keys are stored in secure storage on this device. They are never '
            'written to Firestore or bundled in the app.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Routing · OpenRouteService'),
          Container(
            padding: const EdgeInsets.all(16),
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
                    Expanded(
                      child: Text(
                        'Accessible directions',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    MonoPill(
                      label: _orsSaved ? 'Key saved' : 'Preview only',
                      filled: _orsSaved,
                      icon: _orsSaved
                          ? Icons.check_rounded
                          : Icons.key_off_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Walking, cycling, driving, and a dedicated wheelchair profile. '
                  'Without a key, voyager shows a clearly marked preview route.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _ors,
                  obscureText: _orsObscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'ORS API key',
                    hintText: 'Paste a key from openrouteservice.org',
                    prefixIcon: const Icon(Icons.key_outlined, size: 19),
                    suffixIcon: IconButton(
                      tooltip: _orsObscure ? 'Show key' : 'Hide key',
                      onPressed: () =>
                          setState(() => _orsObscure = !_orsObscure),
                      icon: Icon(
                        _orsObscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _loaded ? _saveOrs : null,
                        child: const Text('Save key'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _testingOrs ? null : _testOrs,
                        child: _testingOrs
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Test'),
                      ),
                    ),
                  ],
                ),
                if (_orsSaved) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      _ors.clear();
                      _saveOrs();
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('Remove key'),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'The routing layer sits behind a service interface, so a proxy '
                  'can replace direct calls later without changing the UI.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SectionLabel('Traffic · TomTom'),
          Container(
            padding: const EdgeInsets.all(16),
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
                    Expanded(
                      child: Text(
                        'Live flow and incidents',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    MonoPill(
                      label: _tomtomSaved ? 'Key saved' : 'Not configured',
                      filled: _tomtomSaved,
                      icon: _tomtomSaved
                          ? Icons.check_rounded
                          : Icons.key_off_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'TomTom is the only traffic provider in this build. It sits '
                  'behind an adapter, so other providers can be added later. '
                  'No traffic is invented when a key is missing.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _tomtom,
                  obscureText: _tomtomObscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'TomTom API key',
                    hintText: 'Paste a key from developer.tomtom.com',
                    prefixIcon: const Icon(Icons.key_outlined, size: 19),
                    suffixIcon: IconButton(
                      tooltip: _tomtomObscure ? 'Show key' : 'Hide key',
                      onPressed: () =>
                          setState(() => _tomtomObscure = !_tomtomObscure),
                      icon: Icon(
                        _tomtomObscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _loaded ? _saveTomTom : null,
                        child: const Text('Save key'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _testingTomTom ? null : _testTomTom,
                        child: _testingTomTom
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Test'),
                      ),
                    ),
                  ],
                ),
                if (_tomtomSaved) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      _tomtom.clear();
                      _saveTomTom();
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('Remove key'),
                  ),
                ],
              ],
            ),
          ),
          const SectionLabel('Map sources'),
          SettingsGroup(
            children: const [
              SettingsRow(
                icon: Icons.map_outlined,
                title: 'Street styles',
                subtitle: 'OpenStreetMap · Esri canvas',
              ),
              SettingsRow(
                icon: Icons.satellite_alt_outlined,
                title: 'Satellite imagery',
                subtitle: 'EOxCloudless 2025 · Copernicus Sentinel',
              ),
              SettingsRow(
                icon: Icons.terrain_rounded,
                title: 'Terrain',
                subtitle: 'OpenTopoMap · CC-BY-SA',
              ),
              SettingsRow(
                icon: Icons.directions_transit_rounded,
                title: 'Transit',
                subtitle: 'Station geometry from OpenStreetMap',
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Satellite imagery is free for non-commercial use with attribution. '
            'If you later ship commercially, review the EOxCloudless licence and '
            'switch providers if needed.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

