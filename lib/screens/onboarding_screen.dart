import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/data/onboarding_questions.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/voyager_logo.dart';
import 'package:voyager/screens/main_shell.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  final Map<String, List<String>> _answers = {};
  int _index = 0;
  Set<String> _applyKeys = {};

  int get _pageCount => onboardingQuestions.length + 1;
  bool get _onSummary => _index == onboardingQuestions.length;

  Set<String> get _recommendedKeys {
    final keys = <String>{};
    for (final question in onboardingQuestions) {
      final selected = _answers[question.id] ?? const [];
      for (final option in question.options) {
        if (selected.contains(option.id)) keys.addAll(option.recommends);
      }
    }
    return keys;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle(OnboardingQuestion question, OnboardingOption option) {
    setState(() {
      final selected = List<String>.from(_answers[question.id] ?? const []);
      if (question.multi) {
        if (selected.contains(option.id)) {
          selected.remove(option.id);
        } else {
          selected.add(option.id);
        }
      } else {
        selected
          ..clear()
          ..add(option.id);
      }
      _answers[question.id] = selected;
    });
  }

  void _next() {
    if (_index >= onboardingQuestions.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _back() {
    if (_index == 0) return;
    _controller.previousPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _skip() async {
    context.read<SettingsProvider>().completeOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  Future<void> _finish({required bool apply}) async {
    final settings = context.read<SettingsProvider>();
    settings.saveOnboardingAnswers(_answers);
    if (apply) settings.applyRecommendations(_applyKeys);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _onSummary ? 'Your quiet setup' : 'voyager',
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _skip,
                    child: Text(
                      _onSummary ? 'Open map' : 'Skip to map',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: (_index + 1) / _pageCount,
                      backgroundColor: colors.hairline,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        _onSummary
                            ? 'Recommendations'
                            : 'Step ${_index + 1} of ${onboardingQuestions.length}',
                        style: theme.textTheme.labelSmall,
                      ),
                      const Spacer(),
                      if (_onSummary)
                        Text(
                          '${_applyKeys.length} selected',
                          style: theme.textTheme.labelSmall,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pageCount,
                onPageChanged: (index) {
                  setState(() {
                    _index = index;
                    if (index == onboardingQuestions.length) {
                      _applyKeys = _recommendedKeys;
                    }
                  });
                },
                itemBuilder: (context, index) {
                  if (index == onboardingQuestions.length) {
                    return _RecommendationPage(
                      answers: _answers,
                      applyKeys: _applyKeys,
                      onToggle: (key) => setState(() {
                        if (_applyKeys.contains(key)) {
                          _applyKeys.remove(key);
                        } else {
                          _applyKeys.add(key);
                        }
                      }),
                    );
                  }
                  final item = onboardingQuestions[index];
                  return _QuestionPage(
                    question: item,
                    selected: _answers[item.id] ?? const [],
                    onSelect: (option) => _toggle(item, option),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              child: Row(
                children: [
                  if (_index > 0)
                    OutlinedButton(
                      onPressed: _back,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 56),
                      ),
                      child: const Text('Back'),
                    ),
                  if (_index > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _onSummary
                        ? FilledButton(
                            onPressed: () => _finish(apply: true),
                            child: Text(
                              _applyKeys.isEmpty
                                  ? 'Use defaults'
                                  : 'Apply ${_applyKeys.length} recommendations',
                            ),
                          )
                        : FilledButton(
                            onPressed: _next,
                            child: Text(
                              _index == onboardingQuestions.length - 1
                                  ? 'See recommendations'
                                  : 'Continue',
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionPage extends StatelessWidget {
  const _QuestionPage({
    required this.question,
    required this.selected,
    required this.onSelect,
  });

  final OnboardingQuestion question;
  final List<String> selected;
  final ValueChanged<OnboardingOption> onSelect;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.eyebrow.toUpperCase(),
            style: theme.textTheme.labelSmall,
          ),
          const SizedBox(height: 10),
          Text(question.title, style: theme.textTheme.displayMedium),
          const SizedBox(height: 10),
          Text(
            question.helper,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          if (question.multi) ...[
            const SizedBox(height: 8),
            Text(
              'Select all that apply',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 24),
          for (final option in question.options) ...[
            _OptionTile(
              option: option,
              selected: selected.contains(option.id),
              multi: question.multi,
              onTap: () => onSelect(option),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.selected,
    required this.multi,
    required this.onTap,
  });

  final OnboardingOption option;
  final bool selected;
  final bool multi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      hint: option.description,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          child: AnimatedContainer(
            duration: settings.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: selected ? colors.accent : colors.surface,
              borderRadius: BorderRadius.circular(colors.cardRadius),
              border: Border.all(
                color: selected ? colors.ink : colors.hairline,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: multi ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius:
                        multi ? BorderRadius.circular(12) : null,
                    color: selected ? colors.onAccent : colors.soft,
                    border: Border.all(
                      color: selected ? colors.surface : colors.hairline,
                    ),
                  ),
                  child: Icon(
                    option.icon ?? Icons.circle_outlined,
                    size: 20,
                    color: selected ? colors.ink : colors.ink,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: selected ? colors.onAccent : colors.ink,
                        ),
                      ),
                      if (option.description != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          option.description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: selected ? colors.onAccent : colors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? (multi
                          ? Icons.check_box_rounded
                          : Icons.check_circle_rounded)
                      : (multi
                          ? Icons.check_box_outline_blank_rounded
                          : Icons.circle_outlined),
                  size: 22,
                  color: selected ? colors.onAccent : colors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecommendationPage extends StatelessWidget {
  const _RecommendationPage({
    required this.answers,
    required this.applyKeys,
    required this.onToggle,
  });

  final Map<String, List<String>> answers;
  final Set<String> applyKeys;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    final recommended = <String>{};
    for (final question in onboardingQuestions) {
      final selected = answers[question.id] ?? const [];
      for (final option in question.options) {
        if (selected.contains(option.id)) recommended.addAll(option.recommends);
      }
    }
    final entries = recommended
        .map((key) => recommendationCatalog[key])
        .whereType<RecommendationInfo>()
        .toList();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('READY', style: theme.textTheme.labelSmall),
          const SizedBox(height: 10),
          Text(
            'A few settings, made for you.',
            style: theme.textTheme.displayMedium,
          ),
          const SizedBox(height: 10),
          Text(
            entries.isEmpty
                ? 'Your answers suggest keeping the balanced defaults. You can change everything later in Settings.'
                : 'Based on your answers, these suggestions may make voyager more comfortable. Turn off anything you would rather not apply.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 24),
          if (entries.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(colors.cardRadius),
                border: Border.all(color: colors.hairline),
              ),
              child: Row(
                children: [
                  VoyagerMark(size: 22, color: colors.ink),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'The default monochrome theme already meets contrast guidance.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final entry in entries) ...[
              _RecommendationTile(
                info: entry,
                enabled: applyKeys.contains(entry.key),
                onChanged: () => onToggle(entry.key),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 12),
          Text(
            'You can revisit every option in Settings. Nothing here is permanent.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _RecommendationTile extends StatelessWidget {
  const _RecommendationTile({
    required this.info,
    required this.enabled,
    required this.onChanged,
  });

  final RecommendationInfo info;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return Semantics(
      toggled: enabled,
      label: info.title,
      hint: info.description,
      child: InkWell(
        onTap: onChanged,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(colors.cardRadius),
            border: Border.all(
              color: enabled ? colors.ink : colors.hairline,
              width: enabled ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.soft,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(info.icon, size: 19, color: colors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 3),
                    Text(info.description, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: enabled,
                onChanged: (_) => onChanged(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

