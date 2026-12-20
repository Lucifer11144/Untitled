import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/screens/extension_details_screen.dart';
import 'package:voyager/screens/extension_launcher.dart';

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  ExtensionState _state = const ExtensionState();
  StreamSubscription<ExtensionState>? _subscription;
  String? _working;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _subscription = ExtensionBridge.states.listen(
      (state) {
        if (mounted) setState(() => _state = state);
      },
      onError: (Object error) {
        if (mounted) setState(() => _error = error.toString());
      },
    );
    _load();
  }

  Future<void> _load() async {
    try {
      final state = await ExtensionBridge.getState();
      if (mounted) setState(() => _state = state);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Extensions are available on Android only. $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(String key, Future<ExtensionState> Function() action) async {
    setState(() {
      _working = key;
      _error = null;
    });
    try {
      final state = await action();
      if (mounted) setState(() => _state = state);
    } catch (error) {
      if (mounted) setState(() => _error = _messageFor(error));
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _repositories() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _RepositoriesDialog(
        repositories: _state.repositories,
        onAdd: (url, fingerprint) async {
          final state = await ExtensionBridge.addRepository(url, fingerprint);
          if (mounted) setState(() => _state = state);
          return state;
        },
        onRemove: (url) async {
          final state = await ExtensionBridge.removeRepository(url);
          if (mounted) setState(() => _state = state);
          return state;
        },
      ),
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<SettingsProvider>().colors;
    final installedByPkg = {
      for (final item in _state.installed) item.packageName: item,
    };
    // Hide available entries already installed at the same (or newer)
    // versionCode so INSTALLED and AVAILABLE never disagree.
    final available = _state.available.where((item) {
      final installed = installedByPkg[item.packageName];
      return installed == null || item.versionCode > installed.versionCode;
    }).toList(growable: false);

    return AppPage(
      title: 'Extensions',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      actions: [
        IconButton(
          tooltip: 'Repositories',
          onPressed: _repositories,
          icon: const Icon(Icons.storage_outlined),
        ),
        IconButton(
          tooltip: 'Refresh repositories',
          onPressed: _loading || _working != null
              ? null
              : () => _run('refresh', ExtensionBridge.refresh),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Extensions execute with this app's permissions. "
            'Install only from repositories you trust.',
          ),
          const SizedBox(height: 14),
          if (_error != null || _state.error != null)
            _ErrorBanner(message: _error ?? _state.error!),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            const SectionLabel('Installed'),
            if (_state.installed.isEmpty)
              const Text('No extensions installed.')
            else
              for (final item in _state.installed)
                Card(
                  child: ListTile(
                    leading:
                        Icon(Icons.extension_rounded, color: colors.accent),
                    title: Text(item.name),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'v${item.version} (${item.versionCode}) \u2022 '
                          '${item.loaded ? 'Loaded' : 'Not loaded'} \u2022 '
                          '${item.repositoryUrl}',
                        ),
                        if (!item.loaded &&
                            item.loadError?.trim().isNotEmpty == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'Load error: ${item.loadError}',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                    isThreeLine: !item.loaded &&
                        item.loadError?.trim().isNotEmpty == true,
                    onTap: () {
                      if (extensionWebsiteUrl(item) != null) {
                        openExtensionWebsite(context, item);
                        return;
                      }
                      Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) =>
                            ExtensionDetailsScreen(extension: item),
                      ));
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Details for ${item.name}',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ExtensionDetailsScreen(extension: item),
                              ),
                            );
                          },
                          icon: const Icon(Icons.info_outline_rounded),
                        ),
                        IconButton(
                          tooltip: 'Uninstall ${item.name}',
                          onPressed: _working != null
                              ? null
                              : () => _run(item.id,
                                  () => ExtensionBridge.uninstall(item.id)),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 10),
            const SectionLabel('Available'),
            if (available.isEmpty)
              const Text('No extensions found. Refresh or add a repository.'),
            for (final item in available)
              Card(
                child: ListTile(
                  leading:
                      Icon(Icons.extension_outlined, color: colors.accent),
                  title: Text(item.name),
                  subtitle: Text(
                    'v${item.version} \u2022 ${item.repositoryUrl}'
                    '${item.updateAvailable ? ' \u2022 Update available' : ''}',
                  ),
                  trailing: _working == item.packageName
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : FilledButton(
                          onPressed: _working != null ||
                                  (installedByPkg.containsKey(item.packageName) &&
                                      !item.updateAvailable)
                              ? null
                              : () => _run(item.packageName,
                                  () => ExtensionBridge.install(item.packageName)),
                          child: Text(item.updateAvailable
                              ? 'Update'
                              : 'Install'),
                        ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<SettingsProvider>().colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.hairline),
      ),
      child: Text(
        message,
        style: TextStyle(color: colors.ink),
      ),
    );
  }
}

/// Prefer the host's message over the verbose `PlatformException(...)` wrapper.
String _messageFor(Object error) {
  if (error is PlatformException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) return message;
  }
  return error.toString();
}

class _RepositoriesDialog extends StatefulWidget {
  const _RepositoriesDialog({
    required this.repositories,
    required this.onAdd,
    required this.onRemove,
  });

  final List<ExtensionRepositoryInfo> repositories;
  final Future<ExtensionState> Function(String url, String fingerprint) onAdd;
  final Future<ExtensionState> Function(String url) onRemove;

  @override
  State<_RepositoriesDialog> createState() => _RepositoriesDialogState();
}

class _RepositoriesDialogState extends State<_RepositoriesDialog> {
  final _url = TextEditingController();
  final _fingerprint = TextEditingController();
  final _httpsPattern = RegExp(r'^https://', caseSensitive: false);
  final _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');
  late List<ExtensionRepositoryInfo> _repositories;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repositories = List<ExtensionRepositoryInfo>.of(widget.repositories);
  }

  @override
  void dispose() {
    _url.dispose();
    _fingerprint.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final url = _url.text.trim();
    final fingerprint = _fingerprint.text.trim();
    final validation = url.isEmpty
        ? 'Enter an HTTPS repository URL.'
        : !_httpsPattern.hasMatch(url)
            ? 'Repository URLs must start with https://.'
            : !_sha256Pattern.hasMatch(fingerprint)
                ? 'Enter the 64-character trusted signer SHA-256 fingerprint.'
                : null;
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = await widget.onAdd(url, fingerprint);
      if (!mounted) return;
      _url.clear();
      _fingerprint.clear();
      setState(() {
        _repositories = state.repositories;
        _busy = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _messageFor(error);
          _busy = false;
        });
      }
    }
  }

  Future<void> _remove(String url) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = await widget.onRemove(url);
      if (!mounted) return;
      setState(() {
        _repositories = state.repositories;
        _busy = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _messageFor(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Extension repositories'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final repo in _repositories)
                  ListTile(
                    dense: true,
                    title: Text(repo.url),
                    subtitle: Text(repo.bundled
                        ? 'Bundled local repository'
                        : 'Signer SHA-256: ${repo.signerSha256}'),
                    trailing: repo.bundled
                        ? const Icon(Icons.lock_outline)
                        : IconButton(
                            tooltip: 'Remove repository',
                            onPressed:
                                _busy ? null : () => _remove(repo.url),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                  ),
                const Divider(),
                TextField(
                  controller: _url,
                  decoration:
                      const InputDecoration(labelText: 'HTTPS repository URL'),
                ),
                TextField(
                  controller: _fingerprint,
                  decoration: const InputDecoration(
                    labelText: 'Trusted APK signer SHA-256',
                  ),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: _busy ? null : _add,
            child: Text(_busy ? 'Adding\u2026' : 'Add repository'),
          ),
        ],
      );
}
