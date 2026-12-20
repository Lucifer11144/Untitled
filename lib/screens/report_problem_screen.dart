import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:voyager/core/services/feedback_service.dart';
import 'package:voyager/core/state/auth_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({super.key});

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  final _message = TextEditingController();
  final _email = TextEditingController();
  String _category = 'Bug';
  bool _includeDiagnostics = true;
  bool _busy = false;
  bool _sent = false;
  bool _savedLocally = false;

  static const _categories = [
    'Bug',
    'Accessibility',
    'Routing',
    'Traffic',
    'Map data',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    final settings = context.read<SettingsProvider>().settings;
    _email.text = auth.user?.email ?? settings.email;
  }

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final message = _message.text.trim();
    if (message.length < 10) {
      showAppToast(context, 'Add a little more detail (at least 10 characters).');
      return;
    }
    setState(() {
      _busy = true;
      _savedLocally = false;
    });

    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    final report = <String, dynamic>{
      'category': _category,
      'message': message,
      'email': _email.text.trim(),
      'diagnostics': _includeDiagnostics
          ? {
              'version': info.version,
              'build': info.buildNumber,
              'platform': info.packageName,
            }
          : null,
      'createdAt': DateTime.now().toIso8601String(),
    };

    var delivered = false;
    try {
      delivered = await context.read<FeedbackService>().submit(
            category: _category,
            message: _includeDiagnostics
                ? '$message\n\nBuild ${info.version} (${info.buildNumber}) · ${info.packageName}'
                : message,
            email: _email.text.trim(),
          );
    } catch (_) {
      delivered = false;
    }

    if (!delivered) {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getStringList('untitled.feedback.pending') ?? [];
      pending.add(jsonEncode(report));
      await prefs.setStringList('untitled.feedback.pending', pending);
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = true;
      _savedLocally = !delivered;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    if (_sent) {
      return AppPage(
        title: 'Report a problem',
        leading: IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        child: SizedBox(
          height: 520,
          child: EmptyState(
            icon: _savedLocally
                ? Icons.cloud_off_outlined
                : Icons.check_circle_outline_rounded,
            title: _savedLocally ? 'Saved on this device' : 'Report sent',
            message: _savedLocally
                ? 'No connection or Firebase project was available, so the report '
                    'was saved locally. It stays private until delivery is possible.'
                : 'Thank you. Reports go to the voyager team with the details you '
                    'chose to include.',
            action: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to settings'),
            ),
          ),
        ),
      );
    }

    return AppPage(
      title: 'Report a problem',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tell us what broke, what felt wrong, or what would make the map easier '
            'to use. Be as specific as you can.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Category'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in _categories)
                _CategoryChip(
                  label: category,
                  selected: _category == category,
                  onTap: () => setState(() => _category = category),
                ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _message,
            minLines: 6,
            maxLines: 10,
            decoration: const InputDecoration(
              labelText: 'What happened?',
              hintText:
                  'For example: the map stayed blank when I switched to traffic.',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email (optional)',
              hintText: 'Only if you would like a reply',
              prefixIcon: Icon(Icons.alternate_email_rounded, size: 19),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _includeDiagnostics,
            onChanged: (value) => setState(() => _includeDiagnostics = value),
            title: Text('Include build details', style: theme.textTheme.titleMedium),
            subtitle: Text(
              'Version, build number, and platform. No location or personal data.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Send report'),
          ),
          const SizedBox(height: 12),
          Text(
            'Reports use Firebase when a project is configured. Otherwise they are '
            'saved locally and never silently discarded.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? colors.ink : colors.soft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? colors.ink : colors.hairline),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? colors.onAccent : colors.ink,
          ),
        ),
      ),
    );
  }
}

