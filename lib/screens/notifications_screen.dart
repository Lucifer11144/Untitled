import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/data/notifications.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final unread = appNotifications
        .where((item) => !settings.readNotificationIds.contains(item.id))
        .length;

    return AppPage(
      title: 'Notifications',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      actions: [
        if (unread > 0)
          TextButton(
            onPressed: () {
              settingsProvider.update((value) {
                value.readNotificationIds =
                    appNotifications.map((item) => item.id).toList();
              });
            },
            child: const Text('Mark all read'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Text(
            unread == 0
                ? 'You are all caught up.'
                : '$unread ${unread == 1 ? 'update' : 'updates'} waiting quietly.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 18),
          for (final item in appNotifications) ...[
            _NotificationTile(
              item: item,
              unread: !settings.readNotificationIds.contains(item.id),
              onTap: () {
                if (settings.readNotificationIds.contains(item.id)) return;
                settingsProvider.update((value) {
                  value.readNotificationIds = [
                    ...value.readNotificationIds,
                    item.id,
                  ];
                });
              },
            ),
            const SizedBox(height: 10),
          ],
          const SectionLabel('Preferences'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.notifications_active_outlined,
                title: 'Allow notifications',
                subtitle: 'Version updates, features, and accessibility notes.',
                trailing: Switch(
                  value: settings.notificationsEnabled,
                  onChanged: (value) =>
                      settingsProvider.setBool('notificationsEnabled', value),
                ),
              ),
              SettingsRow(
                icon: Icons.visibility_outlined,
                title: 'Visual alerts',
                subtitle: 'Show a clear cue for important alerts.',
                trailing: Switch(
                  value: settings.visualAlerts,
                  onChanged: (value) =>
                      settingsProvider.setBool('visualAlerts', value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'voyager does not send marketing notifications. Badges in the app are '
            'cleared when you mark them read.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.unread,
    required this.onTap,
  });

  final AppNotification item;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          border: Border.all(
            color: unread ? colors.accent : colors.hairline,
            width: unread ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: unread ? colors.accent : colors.soft,
                shape: BoxShape.circle,
                border: Border.all(
                  color: unread ? colors.accent : colors.hairline,
                ),
              ),
              child: Icon(
                item.icon,
                size: 18,
                color: unread ? colors.onAccent : colors.ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (unread)
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(item.body, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Text(
                    item.time,
                    style: theme.textTheme.labelSmall,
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

