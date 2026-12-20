import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/services/model_manager.dart';
import 'package:voyager/core/services/secret_store.dart';
import 'package:voyager/core/services/voice_recorder.dart';
import 'package:voyager/core/services/voice_service.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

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
  bool _voiceSaved = false;
  bool _voiceRecording = false;
  bool _voiceTesting = false;
  bool _speakReplies = false;
  final _voiceModel = TextEditingController();
  final _voiceEndpoint = TextEditingController();
  final _voiceKey = TextEditingController();
  final _recorder = VoiceRecorder();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final secrets = context.read<SecretStore>();
    final settings = context.read<SettingsProvider>().settings;
    final hf = await secrets.read(SecretStore.huggingFaceKey);
    final openAi = await secrets.read(SecretStore.openAiKey);
    final gemini = await secrets.read(SecretStore.geminiKey);
    final voiceKey = await secrets.read(SecretStore.voiceApiKey);
    final size = await _manager.existingSizeMb();
    if (!mounted) return;
    setState(() {
      _hf.text = hf ?? '';
      _openAi.text = openAi ?? '';
      _gemini.text = gemini ?? '';
      _voiceKey.text = voiceKey ?? '';
      _voiceModel.text = settings.voiceModelId ?? '';
      _voiceEndpoint.text = settings.voiceEndpoint ?? '';
      _speakReplies = settings.voiceReplies;
      _hfSaved = (hf ?? '').isNotEmpty;
      _openAiSaved = (openAi ?? '').isNotEmpty;
      _geminiSaved = (gemini ?? '').isNotEmpty;
      _voiceSaved = (voiceKey ?? '').isNotEmpty;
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
    _voiceModel.dispose();
    _voiceEndpoint.dispose();
    _voiceKey.dispose();
    _recorder.dispose();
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
      save(SecretStore.voiceApiKey, _voiceKey.text),
    ]);
    if (!mounted) return;
    context.read<SettingsProvider>().update((value) {
      value.voiceModelId = _voiceModel.text.trim().isEmpty
          ? null
          : _voiceModel.text.trim();
      value.voiceEndpoint = _voiceEndpoint.text.trim().isEmpty
          ? null
          : _voiceEndpoint.text.trim();
      value.voiceReplies = _speakReplies;
    });
    if (!mounted) return;
    setState(() {
      _hfSaved = _hf.text.trim().isNotEmpty;
      _openAiSaved = _openAi.text.trim().isNotEmpty;
      _geminiSaved = _gemini.text.trim().isNotEmpty;
      _voiceSaved = _voiceKey.text.trim().isNotEmpty;
    });
    showAppToast(context, 'Provider keys saved securely.');
  }

  Future<void> _toggleRecord() async {
    if (_voiceRecording) {
      final bytes = await _recorder.stop();
      if (!mounted) return;
      setState(() => _voiceRecording = false);
      if (bytes == null || bytes.isEmpty) {
        showAppToast(context, 'No audio captured. Try again.');
        return;
      }
      final service = context.read<VoiceService>();
      final transcript = await service.transcribe(bytes);
      if (!mounted) return;
      if (transcript != null && transcript.isNotEmpty) {
        showAppToast(context, 'Heard: “$transcript”');
      } else {
        showAppToast(context, "Couldn't transcribe. Try typing instead.");
      }
      return;
    }
    final granted = await _recorder.requestPermission();
    if (!granted) {
      if (!mounted) return;
      showAppToast(context, 'Microphone permission is required for voice.');
      return;
    }
    if (!mounted) return;
    setState(() => _voiceRecording = true);
    await _recorder.start();
  }

  Future<void> _testVoiceModel() async {
    if (!mounted) return;
    setState(() => _voiceTesting = true);
    final service = context.read<VoiceService>();
    final ok = await service.testModel(_voiceModel.text.trim().isEmpty
        ? null
        : _voiceModel.text.trim());
    if (!mounted) return;
    setState(() => _voiceTesting = false);
    showAppToast(
      context,
      ok
          ? 'Voice model reachable.'
          : 'Could not reach the voice model. Check the ID / endpoint.',
    );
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
            'voyager answers on-device first. Cloud providers are optional and '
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
                          'Voyager 0.1 answers with bundled on-device guidance; the GGUF file is kept ready for the native runtime.'
                      : 'Skip the download and the assistant still explains voyager with built-in on-device guidance. Download the GGUF file to keep the full model ready for later.',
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
          const SectionLabel('Voice assistant'),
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
                        'Speech-to-text model',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    MonoPill(
                      label: _voiceSaved ? 'Key saved' : 'Optional',
                      filled: _voiceSaved,
                      icon: _voiceSaved
                          ? Icons.check_rounded
                          : Icons.key_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _voiceModel,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Model ID',
                    hintText: 'openai/whisper-tiny.en',
                    prefixIcon: const Icon(Icons.model_training_rounded,
                        size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _voiceEndpoint,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Endpoint (optional)',
                    hintText: 'https://api-inference.huggingface.co/models/…',
                    prefixIcon: const Icon(Icons.web_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                _KeyField(
                  title: 'API key (optional)',
                  controller: _voiceKey,
                  saved: _voiceSaved,
                  hint: 'hf_…',
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _voiceTesting ? null : _testVoiceModel,
                        child: _voiceTesting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Test model'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saveKeys,
                        child: const Text('Save voice settings'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.mic_rounded,
                      size: 20,
                      color: _voiceRecording ? colors.accent : colors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _voiceRecording
                            ? 'Listening… tap to stop'
                            : 'Tap the mic in the assistant to speak your question.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    FilledButton(
                      onPressed: _toggleRecord,
                      child: Text(
                        _voiceRecording ? 'Stop' : 'Test mic',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SettingsRow(
                  icon: Icons.volume_up_rounded,
                  title: 'Speak replies aloud',
                  subtitle: 'Read assistant answers with device TTS',
                  trailing: Switch(
                    value: _speakReplies,
                    onChanged: (value) =>
                        settingsProvider.setBool('voiceReplies', value),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Default: ${AppConfig.voiceModelId} via Hugging Face Inference. '
                  'Audio is only sent when you press the mic; replies stay '
                  'text-only unless “Speak replies aloud” is on.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Privacy: built-in guidance runs entirely on-device. If you add a cloud '
            'key, Voyager sends only the text of your question plus a short app '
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

