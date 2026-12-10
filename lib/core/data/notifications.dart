import 'package:material_ui/material_ui.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.time,
    required this.icon,
  });

  final String id;
  final String title;
  final String body;
  final String time;
  final IconData icon;
}

const appNotifications = <AppNotification>[
  AppNotification(
    id: 'welcome',
    title: 'Welcome to untitled',
    body:
        'Your map is ready. Open Settings to tune text, contrast, motion, and guidance whenever you like.',
    time: 'Just now',
    icon: Icons.spa_rounded,
  ),
  AppNotification(
    id: 'traffic',
    title: 'Traffic needs a key',
    body:
        'Live flow and incidents stay hidden until you add a TomTom API key in Settings → Map data.',
    time: 'Today',
    icon: Icons.traffic_outlined,
  ),
  AppNotification(
    id: 'model',
    title: 'Local assistant is optional',
    body:
        'The default Qwen2.5-0.5B model is about 430 MB. Download it now or skip; you can add it later in Settings → AI Assistant.',
    time: 'Today',
    icon: Icons.memory_rounded,
  ),
  AppNotification(
    id: 'privacy',
    title: 'On-device by default',
    body:
        'Routes, chats, and settings stay on this device unless you choose a cloud provider.',
    time: 'Earlier',
    icon: Icons.lock_outline_rounded,
  ),
];
