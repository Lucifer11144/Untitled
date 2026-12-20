import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/auth_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/screens/login_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final user = auth.user;
    final name = user?.displayName.isNotEmpty == true
        ? user!.displayName
        : (settings.displayName.isNotEmpty ? settings.displayName : 'Traveller');
    final email = user?.email ?? settings.email;

    return AppPage(
      title: 'Profile',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Column(
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _initials(name),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: colors.onAccent,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(name, style: theme.textTheme.headlineLarge),
                const SizedBox(height: 4),
                Text(
                  email.isEmpty ? 'Not signed in' : email,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                MonoPill(
                  label: auth.firebaseReady ? 'Synced with Firebase' : 'Local session',
                  icon: auth.firebaseReady
                      ? Icons.cloud_done_outlined
                      : Icons.phonelink_lock_outlined,
                ),
              ],
            ),
          ),
          const SectionLabel('Account'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.badge_outlined,
                title: 'Display name',
                subtitle: name,
              ),
              SettingsRow(
                icon: Icons.alternate_email_rounded,
                title: 'Email',
                subtitle: email.isEmpty ? 'Not provided' : email,
              ),
              SettingsRow(
                icon: Icons.verified_user_outlined,
                title: 'Sign-in method',
                subtitle: user == null
                    ? 'Guest access'
                    : (auth.firebaseReady ? 'Email and password' : 'On this device'),
              ),
              SettingsRow(
                icon: Icons.auto_awesome_rounded,
                title: 'Preferences synced',
                subtitle:
                    '${settings.onboardingAnswers.length} onboarding answers · local',
              ),
            ],
          ),
          const SectionLabel('Session'),
          Text(
            auth.isSignedIn
                ? 'Signing out keeps your local settings and map downloads on this device.'
                : 'You are using voyager without an account. Everything stays on this device.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 16),
          if (auth.isSignedIn)
            OutlinedButton.icon(
              onPressed: () async {
                await context.read<AuthProvider>().signOut();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign out'),
            )
          else
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text('Return to map'),
            ),
          const SizedBox(height: 28),
          Center(
            child: Text(
              'voyager · a quieter map',
              style: theme.textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'J';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

