import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/services/storage_service.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  StorageSummary? _summary;
  bool _loading = true;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final summary = await context.read<StorageService>().summary();
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loading = false;
    });
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear cached tiles?'),
        content: const Text(
          'Cached map tiles and temporary files will be removed. Your settings '
          'and downloads stay untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    await context.read<StorageService>().clearCache();
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    setState(() => _clearing = false);
    showAppToast(context, 'Cache cleared.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final summary = _summary;
    final appMb = summary?.appMb ?? 0;
    final cacheMb = summary?.cacheMb ?? 0;

    return AppPage(
      title: 'Storage',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Map tiles and the assistant model live here. Nothing is uploaded '
            'unless you choose a cloud provider.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('This device'),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: CircularProgressIndicator(color: colors.ink),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(colors.cardRadius),
                border: Border.all(color: colors.hairline),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _Metric(
                          label: 'App data',
                          value: '${appMb.toStringAsFixed(1)} MB',
                        ),
                      ),
                      Expanded(
                        child: _Metric(
                          label: 'Cache',
                          value: '${cacheMb.toStringAsFixed(1)} MB',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Divider(color: colors.hairline, height: 1),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _Metric(
                          label: 'Free',
                          value: '${(summary?.freeGb ?? 0).toStringAsFixed(1)} GB',
                        ),
                      ),
                      Expanded(
                        child: _Metric(
                          label: 'Total',
                          value:
                              '${(summary?.totalGb ?? 0).toStringAsFixed(1)} GB',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _clearing ? null : _clearCache,
                  child: _clearing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Clear cache'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading ? null : _load,
                  child: const Text('Refresh'),
                ),
              ),
            ],
          ),
          const SectionLabel('Offline maps'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.download_for_offline_outlined,
                title: 'Offline regions',
                subtitle: 'No regions downloaded yet',
                trailing: const MonoPill(label: 'None'),
              ),
              SettingsRow(
                icon: Icons.auto_awesome_rounded,
                title: 'Assistant model',
                subtitle: settings.modelDownloaded
                    ? '${settings.modelSizeMb.round()} MB · local'
                    : 'Not downloaded',
                trailing: MonoPill(
                  label: settings.modelDownloaded ? 'Ready' : 'Optional',
                  filled: settings.modelDownloaded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Offline region downloads arrive with the next map release. The '
            'assistant model uses real storage and can be managed in Settings → '
            'AI Assistant.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          Text(
            'voyager never silently deletes your downloads. Clearing cache only '
            'removes temporary files.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.titleLarge),
      ],
    );
  }
}

