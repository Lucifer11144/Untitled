import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/screens/extension_launcher.dart';

/// Metadata and load-status details for an installed extension. The primary
/// action opens the extension's website in the reusable in-app WebView.
class ExtensionDetailsScreen extends StatefulWidget {
  const ExtensionDetailsScreen({super.key, required this.extension});

  final ExtensionInfo extension;

  @override
  State<ExtensionDetailsScreen> createState() => _ExtensionDetailsScreenState();
}

class _ExtensionDetailsScreenState extends State<ExtensionDetailsScreen> {
  late ExtensionInfo _extension;
  StreamSubscription<ExtensionState>? _subscription;
  bool _reloading = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _extension = widget.extension;
    _subscription = ExtensionBridge.states.listen(
      (state) {
        if (!mounted) return;
        final matches =
            state.installed.where((item) => item.id == _extension.id).toList();
        if (matches.isNotEmpty) {
          setState(() => _extension = matches.last);
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _reload() async {
    setState(() {
      _reloading = true;
      _notice = null;
    });
    try {
      final state = await ExtensionBridge.reloadExtensions();
      if (!mounted) return;
      final matches =
          state.installed.where((item) => item.id == _extension.id).toList();
      setState(() {
        if (matches.isNotEmpty) _extension = matches.last;
        _notice = _extension.loaded
            ? 'Extension loaded.'
            : _extension.loadError ?? 'Extension is still not loaded.';
      });
    } catch (error) {
      if (mounted) setState(() => _notice = _cleanError(error));
    } finally {
      if (mounted) setState(() => _reloading = false);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorColor = theme.colorScheme.error;
    final website = extensionWebsiteUrl(_extension);
    return AppPage(
      title: _extension.name,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _extension.name,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  _MetadataRow(
                    label: 'Version',
                    value: 'v${_extension.version} '
                        '(versionCode ${_extension.versionCode})',
                  ),
                  _MetadataRow(label: 'Id', value: _extension.id),
                  _MetadataRow(
                    label: 'Package',
                    value: _extension.packageName,
                  ),
                  if (_extension.provider.trim().isNotEmpty)
                    _MetadataRow(
                      label: 'Provider',
                      value: _extension.provider,
                    ),
                  if (_extension.description.trim().isNotEmpty)
                    _MetadataRow(
                      label: 'Description',
                      value: _extension.description,
                    ),
                  if (_extension.homepage.trim().isNotEmpty)
                    _MetadataRow(
                      label: 'Homepage',
                      value: _extension.homepage,
                    ),
                  if (website != null)
                    _MetadataRow(label: 'Website', value: website),
                  _MetadataRow(
                    label: 'Repository',
                    value: _extension.repositoryUrl,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Load status: '
                    '${_extension.loaded ? 'Loaded' : 'Not loaded'}',
                    style: theme.textTheme.titleSmall,
                  ),
                  if (!_extension.loaded) ...[
                    const SizedBox(height: 6),
                    Text(
                      _extension.loadError?.trim().isNotEmpty == true
                          ? _extension.loadError!
                          : 'The extension did not load. Retry loading the installed APK.',
                      style: TextStyle(color: errorColor),
                    ),
                  ],
                  if (_reloading) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _reloading ? null : _reload,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry load'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 8),
            Text(
              _notice!,
              style: TextStyle(
                color: _extension.loadError != null && !_extension.loaded
                    ? errorColor
                    : theme.colorScheme.onSurface,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: website == null
                  ? null
                  : () => openExtensionWebsite(context, _extension),
              icon: const Icon(Icons.public_rounded),
              label: const Text('Open website'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: theme.textTheme.labelMedium,
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

String _cleanError(Object error) {
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}
