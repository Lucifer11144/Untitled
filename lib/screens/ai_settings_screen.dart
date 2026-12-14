import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/config/app_config.dart';
import '../core/services/model_manager.dart';
import '../core/services/secret_store.dart';
import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';

class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  final _manager = ModelManager();
  final _hf = TextEditingController();
  final _openAi = TextEditingController();
  final _gemini = TextEditingController();
  StreamSubscription<ModelDownloadProgress>? _download;
  bool _loading = true;
  bool _downloading = false;
  bool _deleting = false;
  double _progress = 0;
  double _storedMb = 0;
  bool _hfSaved = false;
  bool _openAiSaved = false;
  bool _geminiSaved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final secrets = context.read<SecretStore>();
    final hf = await secrets.read(SecretStore.huggingFaceKey);
    final openAi = await secrets.read(SecretStore.openAiKey);
    final gemini = await secrets.read(SecretStore.geminiKey);
    final size = await _manager.existingSizeMb();
    if (!mounted) return;
    setState(() {
      _hf.text = hf ?? '';
      _openAi.text = openAi ?? '';
      _gemini.text = gemini ?? '';
      _hfSaved = (hf ?? '').isNotEmpty;
      _openAiSaved = (openAi ?? '').isNotEmpty;
      _geminiSaved = (gemini ?? '').isNotEmpty;
      _storedMb = size;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _download?.cancel();
    _hf.dispose();
    _openAi.dispose();
    _gemini.dispose();
    super.dispose();
  }

  Future<void> _startDownload() async {
    if (kIsWeb) {
      showAppToast(
        context,
        'Model downloads run in the Android and iOS apps. '
        'On the web, the assistant uses built-in guidance.',
      );
      return;
    }
    final settings = context.read<SettingsProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Download the local model?'),
        content: Text(
          '${AppConfig.modelName} is about ${AppConfig.modelSizeMb} MB. '
          'The download uses your connection and stays in app storage. '
          'You can delete it at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _downloading = true;
      _progress = 0;
    });
    _download = _manager.download().listen(
      (event) {
        if (!mounted) return;
        setState(() => _progress = event.fraction);
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _downloading = false);
        showAppToast(
          context,
          error is ModelDownloadException
              ? error.message
              : 'The model download failed. Try again later.',
        );
      },
      onDone: () async {
        final size = await _manager.existingSizeMb();
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _progress = 1;
          _storedMb = size;
        });
        settings.update((value) {
          value.modelDownloaded = size > 0;
          value.modelSizeMb = size;
        });
        if (!mounted) return;
        showAppToast(context, 'Local model downloaded and ready to store.');
      },
      cancelOnError: true,
    );
  }

  Future<void> _deleteModel() async {
    if (kIsWeb) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete the local model?'),
        content: const Text(
          'The model file will be removed from this device. You can download it '
          'again from this screen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    await _manager.delete();
    if (!mounted) return;
    setState(() {
      _deleting = false;
      _storedMb = 0;
      _progress = 0;
    });
    context.read<SettingsProvider>().update((value) {
      value.modelDownloaded = false;
      value.modelSizeMb = 0;
    });
    if (!mounted) return;
    showAppToast(context, 'Local model removed.');
  }

  Future<void> _saveKeys() async {
    final secrets = context.read<SecretStore>();
    Future<void> save(String key, String value) async {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        await secrets.delete(key);
      } else {
        await secrets.write(key, trimmed);
      }
    }

    await Future.wait([
      save(SecretStore.huggingFaceKey, _hf.text),
      save(SecretStore.openAiKey, _openAi.text),
      save(SecretStore.geminiKey, _gemini.text),
    ]);
    if (!mounted) return;
    setState(() {
      _hfSaved = _hf.text.trim().isNotEmpty;
      _openAiSaved = _openAi.text.trim().isNotEmpty;
      _geminiSaved = _gemini.text.trim().isNotEmpty;
    });
    if (!mounted) return;
    showAppToast(context, 'Provider keys saved securely.');
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final ready = _storedMb > 0 || settings.modelDownloaded;

    return AppPage(
      title: 'AI Assistant',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'untitled answers on-device first. Cloud providers are optional and '
            'only receive the text you send them.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Local model'),
          Container(
            padding: const EdgeInsets.all(18),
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
                        Icons.memory_rounded,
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
                            AppConfig.modelName,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            'Default · about ${AppConfig.modelSizeMb} MB',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    MonoPill(
                      label: ready ? 'Downloaded' : 'Not downloaded',
                      filled: ready,
                      icon: ready
                          ? Icons.check_rounded
                          : Icons.download_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_downloading) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: _progress == 0 ? null : _progress,
                      backgroundColor: colors.hairline,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Downloading · ${(_progress * 100).round()}%',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  ready
                      ? 'Stored on this device (${_storedMb > 0 ? _storedMb.round() : settings.modelSizeMb.round()} MB). '
                          'untitled 0.1 answers with bundled on-device guidance; the GGUF file is kept ready for the native runtime.'
                      : 'Skip the download and the assistant still explains untitled with built-in on-device guidance. Download the GGUF file to keep the full model ready for later.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _downloading
                            ? null
                            : (ready ? _deleteModel : _startDownload),
                        child: _deleting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(ready ? 'Delete model' : 'Download model'),
                      ),
                    ),
                    if (!ready) ...[
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => showAppToast(
                          context,
                          'Skipped. You can download the model here whenever you like.',
                        ),
                        child: const Text('Skip'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.auto_awesome_rounded,
                title: 'Assistant enabled',
                subtitle: 'Show the assistant in the bottom navigation',
                trailing: Switch(
                  value: settings.aiEnabled,
                  onChanged: (value) =>
                      settingsProvider.setBool('aiEnabled', value),
                ),
              ),
              SettingsRow(
                icon: Icons.storage_outlined,
                title: 'Model storage',
                subtitle: _loading
                    ? 'Checking…'
                    : '${_storedMb.toStringAsFixed(0)} MB used',
              ),
            ],
          ),
          const SectionLabel('Optional cloud keys'),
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
                _KeyField(
                  title: 'Hugging Face',
                  controller: _hf,
                  saved: _hfSaved,
                  hint: 'hf_…',
                ),
                const SizedBox(height: 12),
                _KeyField(
                  title: 'OpenAI',
                  controller: _openAi,
                  saved: _openAiSaved,
                  hint: 'sk-…',
                ),
                const SizedBox(height: 12),
                _KeyField(
                  title: 'Google Gemini',
                  controller: _gemini,
                  saved: _geminiSaved,
                  hint: 'AIza…',
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _saveKeys,
                  child: const Text('Save provider keys'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Keys are stored in secure storage on this device. Leaving a '
                  'field empty removes that key.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Privacy: built-in guidance runs entirely on-device. If you add a cloud '
            'key, untitled sends only the text of your question plus a short app '
            'context to that provider.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _KeyField extends StatelessWidget {
  const _KeyField({
    required this.title,
    required this.controller,
    required this.saved,
    required this.hint,
  });

  final String title;
  final TextEditingController controller;
  final bool saved;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const Spacer(),
            if (saved)
              Icon(Icons.check_circle_rounded, size: 17, color: colors.ink),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.key_outlined, size: 18),
          ),
        ),
      ],
    );
  }
}
