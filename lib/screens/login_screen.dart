import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/state/auth_provider.dart';
import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';
import 'main_shell.dart';
import 'onboarding_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final settings = context.read<SettingsProvider>();
    final destination = settings.settings.onboarded
        ? const MainShell()
        : const OnboardingScreen();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => destination),
    );
  }

  Future<void> _signIn() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final result = await context
        .read<AuthProvider>()
        .signInWithEmail(_email.text, _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.success) {
      await _continue();
    } else if (result.message != null) {
      showAppToast(context, result.message!);
    }
  }

  Future<void> _social(Future<AuthResult> Function() action) async {
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.success) {
      await _continue();
    } else if (result.message != null) {
      showAppToast(context, result.message!);
    }
  }

  Future<void> _skip() async {
    final settings = context.read<SettingsProvider>();
    final destination = settings.settings.onboarded
        ? const MainShell()
        : const OnboardingScreen();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => destination),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ContourPainter(colors: colors),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 860;
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 36),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 44,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 48),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _busy ? null : _skip,
                              icon: const Icon(Icons.arrow_forward_rounded,
                                  size: 18),
                              label: const Text('Skip'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        wide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: _BrandPanel(colors: colors),
                                  ),
                                  const SizedBox(width: 44),
                                  Expanded(
                                    flex: 4,
                                    child: _FormPanel(
                                      formKey: _formKey,
                                      email: _email,
                                      password: _password,
                                      obscure: _obscure,
                                      busy: _busy,
                                      onToggleObscure: () => setState(
                                          () => _obscure = !_obscure),
                                      onSubmit: _signIn,
                                      onGoogle: () => _social(context
                                          .read<AuthProvider>()
                                          .signInWithGoogle),
                                      onGithub: () => _social(context
                                          .read<AuthProvider>()
                                          .signInWithGithub),
                                      onCreateAccount: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const CreateAccountScreen(),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  _BrandPanel(colors: colors, compact: true),
                                  const SizedBox(height: 28),
                                  _FormPanel(
                                    formKey: _formKey,
                                    email: _email,
                                    password: _password,
                                    obscure: _obscure,
                                    busy: _busy,
                                    onToggleObscure: () => setState(
                                        () => _obscure = !_obscure),
                                    onSubmit: _signIn,
                                    onGoogle: () => _social(
                                        context.read<AuthProvider>().signInWithGoogle),
                                    onGithub: () => _social(
                                        context.read<AuthProvider>().signInWithGithub),
                                    onCreateAccount: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const CreateAccountScreen(),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                        const SizedBox(height: 24),
                        Text(
                          'A map for everyone.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.colors, this.compact = false});

  final AppColors colors;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 8 : 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: compact ? 82 : 112,
            height: compact ? 82 : 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.ink, width: 1.2),
            ),
          ),
          SizedBox(height: compact ? 18 : 28),
          // The name field is intentionally empty in the initial design.
          Container(
            width: compact ? 132 : 178,
            height: 2,
            color: colors.hairline,
          ),
          SizedBox(height: compact ? 12 : 18),
          Text(
            'A quiet map for a loud world.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.muted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _FormPanel extends StatelessWidget {
  const _FormPanel({
    required this.formKey,
    required this.email,
    required this.password,
    required this.obscure,
    required this.busy,
    required this.onToggleObscure,
    required this.onSubmit,
    required this.onGoogle,
    required this.onGithub,
    required this.onCreateAccount,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController email;
  final TextEditingController password;
  final bool obscure;
  final bool busy;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;
  final VoidCallback onGoogle;
  final VoidCallback onGithub;
  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(color: colors.hairline),
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Welcome back', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 6),
            Text(
              'Sign in to sync your places and preferences.',
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email address',
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter your email address.';
                }
                if (!value.contains('@') || !value.contains('.')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: password,
              obscureText: obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'At least 6 characters',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  tooltip: obscure ? 'Show password' : 'Hide password',
                  onPressed: onToggleObscure,
                  icon: Icon(
                    obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) return 'Enter a password.';
                if (value.length < 6) return 'Use at least 6 characters.';
                return null;
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: busy ? null : onSubmit,
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Sign in'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: busy ? null : onCreateAccount,
              child: const Text('Create an account'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: Divider(color: colors.hairline)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR CONTINUE WITH',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
                Expanded(child: Divider(color: colors.hairline)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onGoogle,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 22),
                    label: const Text('Google'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onGithub,
                    icon: const Icon(Icons.code_rounded, size: 18),
                    label: const Text('GitHub'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Google and GitHub show “Not configured” until you add OAuth credentials. '
              'Email sign-in works now.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final result = await context
        .read<AuthProvider>()
        .createAccount(_email.text, _password.text, _confirm.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.success) {
      final settings = context.read<SettingsProvider>();
      final destination = settings.settings.onboarded
          ? const MainShell()
          : const OnboardingScreen();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => destination),
        (_) => false,
      );
    } else if (result.message != null) {
      showAppToast(context, result.message!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return AppPage(
      title: 'Create account',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'A quieter way to move.',
              style: theme.textTheme.displayMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Your account syncs places, settings, and extensions across devices.',
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 28),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email address',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
              ),
              validator: (value) {
                if (value == null ||
                    !value.contains('@') ||
                    !value.contains('.')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.length < 6) {
                  return 'Use at least 6 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: _obscure,
              decoration: const InputDecoration(
                labelText: 'Confirm password',
              ),
              validator: (value) {
                if (value != _password.text) return 'Passwords do not match.';
                return null;
              },
            ),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _busy ? null : _create,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Create account'),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('I already have an account'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter({required this.colors});

  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colors.hairline.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path();
    for (var line = 0; line < 12; line++) {
      final y = size.height * (0.12 + line * 0.075);
      path.moveTo(-20, y);
      for (var x = 0.0; x <= size.width + 40; x += 40) {
        final wave = math.sin((x / size.width) * math.pi * 2 + line) * 18;
        path.lineTo(x, y + wave);
      }
    }
    canvas.drawPath(path, paint);

    final dotPaint = Paint()..color = colors.hairline.withValues(alpha: 0.6);
    for (var i = 0; i < 18; i++) {
      final x = (i * 83.0) % size.width;
      final y = (i * 137.0) % size.height;
      canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
