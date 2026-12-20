import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/services/ai_service.dart';
import 'package:voyager/core/services/voice_recorder.dart';
import 'package:voyager/core/services/voice_service.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/screens/ai_settings_screen.dart';

class AssistantSheet extends StatefulWidget {
  const AssistantSheet({super.key});

  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<({String text, bool fromUser})> _messages = [
    (
      text:
          'Hello. I’m voyager’s assistant. I can explain settings, help with routes, '
          'and point you to the right place when a key or download is missing. '
          'What would you like to know?',
      fromUser: false,
    ),
  ];
  bool _sending = false;
  bool _voiceRecording = false;
  final _recorder = VoiceRecorder();

  static const _prompts = [
    'How do I enable high contrast?',
    'Why is traffic not showing?',
    'How do I get step-free routes?',
    'What stays on my device?',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final settings = context.read<SettingsProvider>().settings;
    setState(() {
      _messages.add((text: text, fromUser: true));
      _sending = true;
      _input.clear();
    });
    _scrollToBottom();

    final reply = await context.read<AiAssistantService>().reply(text, settings);
    if (!mounted) return;
    setState(() {
      _messages.add((text: reply, fromUser: false));
      _sending = false;
    });
    _scrollToBottom();

    // Speak the reply aloud if TTS is enabled.
    if (settings.voiceReplies) {
      await context.read<VoiceService>().speak(reply);
    }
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
      final transcript = await context.read<VoiceService>().transcribe(bytes);
      if (!mounted) return;
      if (transcript != null && transcript.isNotEmpty) {
        _input.text = transcript;
        await _send(transcript);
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

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(colors.sheetRadius)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: colors.hairline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 10, 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: colors.onAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Assistant', style: theme.textTheme.titleLarge),
                        Text(
                          settings.modelDownloaded
                              ? 'Local model ready · ${settings.modelSizeMb.round()} MB'
                              : 'Built-in guidance · on-device',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Assistant settings',
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AiSettingsScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.tune_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: _voiceRecording ? 'Stop recording' : 'Speak',
                    onPressed: _sending ? null : _toggleRecord,
                    icon: _voiceRecording
                        ? const Icon(Icons.mic_off_rounded, size: 20)
                        : const Icon(Icons.mic_none_rounded, size: 20),
                    color: _voiceRecording ? Colors.redAccent : null,
                  ),
                  IconButton(
                    tooltip: 'Close assistant',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(color: colors.hairline, height: 1),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                itemCount: _messages.length + 1,
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final prompt in _prompts)
                            _PromptChip(
                              label: prompt,
                              onTap: _sending ? null : () => _send(prompt),
                            ),
                        ],
                      ),
                    );
                  }
                  final message = _messages[index];
                  return _Bubble(
                    text: message.text,
                    fromUser: message.fromUser,
                  );
                },
              ),
            ),
            if (!settings.aiEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'The assistant is turned off. Enable it in Settings → AI Assistant.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Ask about voyager…',
                          prefixIcon:
                              Icon(Icons.chat_bubble_outline_rounded, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Send',
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.surface,
                              ),
                            )
                          : const Icon(Icons.arrow_upward_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: fromUser ? colors.accent : colors.background,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(colors.cardRadius),
            topRight: Radius.circular(colors.cardRadius),
            bottomLeft: Radius.circular(fromUser ? colors.cardRadius : 4),
            bottomRight: Radius.circular(fromUser ? 4 : colors.cardRadius),
          ),
          border: Border.all(
            color: fromUser ? colors.accent : colors.hairline,
          ),
        ),
        child: Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: fromUser ? colors.onAccent : colors.ink,
          ),
        ),
      ),
    );
  }
}

class _PromptChip extends StatelessWidget {
  const _PromptChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.soft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.hairline),
        ),
        child: Text(label, style: theme.textTheme.labelMedium),
      ),
    );
  }
}

