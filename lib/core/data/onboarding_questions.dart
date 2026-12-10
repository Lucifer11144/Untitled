import 'package:material_ui/material_ui.dart';

class OnboardingOption {
  const OnboardingOption({
    required this.id,
    required this.label,
    this.description,
    this.icon,
    this.recommends = const {},
  });

  final String id;
  final String label;
  final String? description;
  final IconData? icon;
  final Set<String> recommends;
}

class OnboardingQuestion {
  const OnboardingQuestion({
    required this.id,
    required this.eyebrow,
    required this.title,
    required this.helper,
    required this.options,
    this.multi = false,
  });

  final String id;
  final String eyebrow;
  final String title;
  final String helper;
  final List<OnboardingOption> options;
  final bool multi;
}

const onboardingQuestions = <OnboardingQuestion>[
  OnboardingQuestion(
    id: 'text',
    eyebrow: 'Reading',
    title: 'How would you like text to appear?',
    helper: 'You can change this anytime in Accessibility.',
    options: [
      OnboardingOption(
        id: 'default',
        label: 'System default',
        description: 'Keep the app’s balanced size.',
        icon: Icons.text_fields_rounded,
      ),
      OnboardingOption(
        id: 'large',
        label: 'Larger',
        description: 'A little more room for every word.',
        icon: Icons.format_size_rounded,
        recommends: {'largeText'},
      ),
      OnboardingOption(
        id: 'largest',
        label: 'Largest',
        description: 'Prioritise legibility over density.',
        icon: Icons.zoom_in_rounded,
        recommends: {'extraLargeText', 'largeTargets'},
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'screen_reader',
    eyebrow: 'Senses',
    title: 'Do you use a screen reader?',
    helper: 'TalkBack, VoiceOver, or another spoken interface.',
    options: [
      OnboardingOption(
        id: 'always',
        label: 'Yes, always',
        description: 'Add richer spoken hints and map descriptions.',
        icon: Icons.record_voice_over_rounded,
        recommends: {'screenReaderHints', 'voiceGuidance'},
      ),
      OnboardingOption(
        id: 'sometimes',
        label: 'Sometimes',
        description: 'Keep hints available without extra chatter.',
        icon: Icons.volume_up_rounded,
        recommends: {'screenReaderHints'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Standard labels are enough.',
        icon: Icons.volume_off_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'contrast',
    eyebrow: 'Vision',
    title: 'How is the contrast for you?',
    helper: 'High contrast strengthens text, borders, and focus rings.',
    options: [
      OnboardingOption(
        id: 'standard',
        label: 'Standard is fine',
        description: 'Soft ink on paper.',
        icon: Icons.contrast_rounded,
      ),
      OnboardingOption(
        id: 'more',
        label: 'I need more contrast',
        description: 'Use the strongest monochrome pairing.',
        icon: Icons.brightness_high_rounded,
        recommends: {'highContrast'},
      ),
      OnboardingOption(
        id: 'unsure',
        label: 'Not sure',
        description: 'Show me the option later.',
        icon: Icons.help_outline_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'light',
    eyebrow: 'Comfort',
    title: 'Are you sensitive to bright light or flashing?',
    helper: 'We can calm motion and switch to a darker surface.',
    options: [
      OnboardingOption(
        id: 'yes',
        label: 'Yes',
        description: 'Use a dark, still interface.',
        icon: Icons.dark_mode_rounded,
        recommends: {'darkMode', 'reduceMotion'},
      ),
      OnboardingOption(
        id: 'sometimes',
        label: 'Sometimes',
        description: 'Reduce motion and avoid flashes.',
        icon: Icons.nightlight_round,
        recommends: {'reduceMotion'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Keep the standard motion.',
        icon: Icons.light_mode_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'hearing',
    eyebrow: 'Hearing',
    title: 'Do you have difficulty hearing alerts?',
    helper: 'Visual and haptic alerts can replace sound.',
    options: [
      OnboardingOption(
        id: 'yes',
        label: 'Yes',
        description: 'Use visual alerts and haptics.',
        icon: Icons.vibration_rounded,
        recommends: {'visualAlerts', 'captions', 'haptics'},
      ),
      OnboardingOption(
        id: 'some',
        label: 'Some difficulty',
        description: 'Add captions and a stronger cue.',
        icon: Icons.closed_caption_rounded,
        recommends: {'captions'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Sound alerts are fine.',
        icon: Icons.hearing_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'spoken',
    eyebrow: 'Guidance',
    title: 'Would you like spoken guidance?',
    helper: 'Useful for navigation and for reading alerts aloud.',
    options: [
      OnboardingOption(
        id: 'always',
        label: 'Yes, always',
        description: 'Speak route and app guidance.',
        icon: Icons.spatial_audio_off_rounded,
        recommends: {'voiceGuidance'},
      ),
      OnboardingOption(
        id: 'navigation',
        label: 'Only during navigation',
        description: 'Keep the rest of the app quiet.',
        icon: Icons.navigation_rounded,
        recommends: {'voiceGuidance'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Keep spoken guidance off.',
        icon: Icons.volume_mute_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'interaction',
    eyebrow: 'Control',
    title: 'How do you usually interact with your phone?',
    helper: 'We will suggest the most comfortable controls.',
    options: [
      OnboardingOption(
        id: 'touch',
        label: 'Touch',
        description: 'Tap, swipe, and pinch.',
        icon: Icons.touch_app_rounded,
      ),
      OnboardingOption(
        id: 'voice',
        label: 'Voice',
        description: 'Prefer spoken commands.',
        icon: Icons.mic_none_rounded,
        recommends: {'voiceGuidance'},
      ),
      OnboardingOption(
        id: 'keyboard',
        label: 'Keyboard or switch',
        description: 'Move focus with keys or a switch.',
        icon: Icons.keyboard_rounded,
        recommends: {'largeTargets'},
      ),
      OnboardingOption(
        id: 'gestures',
        label: 'Gestures',
        description: 'Use alternative gesture controls.',
        icon: Icons.gesture_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'dexterity',
    eyebrow: 'Dexterity',
    title: 'Is precise tapping or reaching difficult?',
    helper: 'Larger targets and one-handed controls can help.',
    options: [
      OnboardingOption(
        id: 'yes',
        label: 'Yes',
        description: 'Use larger targets and one-handed layout.',
        icon: Icons.accessibility_new_rounded,
        recommends: {'largeTargets', 'oneHanded', 'haptics'},
      ),
      OnboardingOption(
        id: 'sometimes',
        label: 'Sometimes',
        description: 'Add a little more room around controls.',
        icon: Icons.open_in_full_rounded,
        recommends: {'largeTargets'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Standard touch targets are fine.',
        icon: Icons.touch_app_outlined,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'simplicity',
    eyebrow: 'Focus',
    title: 'Would fewer choices help?',
    helper: 'Simplified mode hides advanced options until you ask.',
    options: [
      OnboardingOption(
        id: 'yes',
        label: 'Yes',
        description: 'Show the essentials first.',
        icon: Icons.filter_list_rounded,
        recommends: {'simplifiedMode'},
      ),
      OnboardingOption(
        id: 'sometimes',
        label: 'Sometimes',
        description: 'Keep advanced options one step away.',
        icon: Icons.unfold_less_rounded,
        recommends: {'simplifiedMode'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Show the full interface.',
        icon: Icons.view_agenda_outlined,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'routes',
    eyebrow: 'Routes',
    title: 'Which route features matter most?',
    helper: 'Choose as many as you like. These become your defaults.',
    multi: true,
    options: [
      OnboardingOption(
        id: 'step_free',
        label: 'Step-free',
        description: 'Prefer routes without stairs.',
        icon: Icons.accessibility_rounded,
        recommends: {'accessibleRouting'},
      ),
      OnboardingOption(
        id: 'avoid_stairs',
        label: 'Avoid stairs',
        icon: Icons.stairs_rounded,
        recommends: {'accessibleRouting'},
      ),
      OnboardingOption(
        id: 'avoid_hills',
        label: 'Avoid steep hills',
        icon: Icons.terrain_rounded,
        recommends: {'accessibleRouting'},
      ),
      OnboardingOption(
        id: 'well_lit',
        label: 'Well-lit streets',
        icon: Icons.lightbulb_outline_rounded,
      ),
      OnboardingOption(
        id: 'quiet',
        label: 'Quiet streets',
        icon: Icons.volume_down_rounded,
      ),
      OnboardingOption(
        id: 'shortest',
        label: 'Shortest time',
        icon: Icons.timer_outlined,
      ),
      OnboardingOption(
        id: 'fewest_transfers',
        label: 'Fewest transfers',
        icon: Icons.swap_horiz_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'travel',
    eyebrow: 'Travel',
    title: 'Which ways do you usually travel?',
    helper: 'This sets your default profile and map layers.',
    multi: true,
    options: [
      OnboardingOption(
        id: 'walk',
        label: 'Walk',
        icon: Icons.directions_walk_rounded,
      ),
      OnboardingOption(
        id: 'wheelchair',
        label: 'Wheelchair or mobility aid',
        icon: Icons.accessible_rounded,
        recommends: {'accessibleRouting', 'largeTargets'},
      ),
      OnboardingOption(
        id: 'transit',
        label: 'Public transit',
        icon: Icons.directions_transit_rounded,
      ),
      OnboardingOption(
        id: 'cycle',
        label: 'Cycle',
        icon: Icons.directions_bike_rounded,
      ),
      OnboardingOption(
        id: 'drive',
        label: 'Drive',
        icon: Icons.directions_car_rounded,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'offline',
    eyebrow: 'Offline',
    title: 'Would you like maps available offline?',
    helper: 'Download a region before you lose signal.',
    options: [
      OnboardingOption(
        id: 'auto',
        label: 'Yes, download automatically',
        description: 'Suggest nearby regions on Wi-Fi.',
        icon: Icons.download_for_offline_rounded,
        recommends: {'offlineMaps'},
      ),
      OnboardingOption(
        id: 'choose',
        label: 'Yes, let me choose',
        description: 'Ask me before downloading.',
        icon: Icons.download_rounded,
        recommends: {'offlineMaps'},
      ),
      OnboardingOption(
        id: 'no',
        label: 'No',
        description: 'Stay online for map data.',
        icon: Icons.cloud_outlined,
      ),
    ],
  ),
  OnboardingQuestion(
    id: 'notifications',
    eyebrow: 'Updates',
    title: 'How should we notify you?',
    helper: 'Version updates, nearby features, and accessibility notes.',
    options: [
      OnboardingOption(
        id: 'all',
        label: 'Everything',
        description: 'Updates, features, and nearby suggestions.',
        icon: Icons.notifications_active_rounded,
        recommends: {'notificationsEnabled'},
      ),
      OnboardingOption(
        id: 'important',
        label: 'Important only',
        description: 'Only meaningful changes.',
        icon: Icons.notifications_none_rounded,
        recommends: {'notificationsEnabled'},
      ),
      OnboardingOption(
        id: 'in_app',
        label: 'In-app only',
        description: 'No sounds or badges.',
        icon: Icons.mark_email_unread_outlined,
        recommends: {'notificationsEnabled'},
      ),
      OnboardingOption(
        id: 'none',
        label: 'None',
        description: 'Keep everything quiet.',
        icon: Icons.do_not_disturb_on_outlined,
      ),
    ],
  ),
];

class RecommendationInfo {
  const RecommendationInfo({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String key;
  final String title;
  final String description;
  final IconData icon;
}

const recommendationCatalog = <String, RecommendationInfo>{
  'largeText': RecommendationInfo(
    key: 'largeText',
    title: 'Larger text',
    description: 'Increase the app’s text scale for easier reading.',
    icon: Icons.format_size_rounded,
  ),
  'extraLargeText': RecommendationInfo(
    key: 'extraLargeText',
    title: 'Largest text',
    description: 'Use the largest text scale with roomier controls.',
    icon: Icons.zoom_in_rounded,
  ),
  'highContrast': RecommendationInfo(
    key: 'highContrast',
    title: 'High contrast',
    description: 'Stronger text, borders, and focus rings.',
    icon: Icons.contrast_rounded,
  ),
  'darkMode': RecommendationInfo(
    key: 'darkMode',
    title: 'Dark surface',
    description: 'A calmer, darker interface for light sensitivity.',
    icon: Icons.dark_mode_rounded,
  ),
  'reduceMotion': RecommendationInfo(
    key: 'reduceMotion',
    title: 'Reduce motion',
    description: 'Minimise transitions and animated movement.',
    icon: Icons.motion_photos_off_rounded,
  ),
  'screenReaderHints': RecommendationInfo(
    key: 'screenReaderHints',
    title: 'Screen reader hints',
    description: 'More descriptive labels and spoken context.',
    icon: Icons.record_voice_over_rounded,
  ),
  'visualAlerts': RecommendationInfo(
    key: 'visualAlerts',
    title: 'Visual alerts',
    description: 'Show a clear visual cue for important alerts.',
    icon: Icons.notifications_paused_rounded,
  ),
  'captions': RecommendationInfo(
    key: 'captions',
    title: 'Captions and transcripts',
    description: 'Prefer text over sound where possible.',
    icon: Icons.closed_caption_rounded,
  ),
  'voiceGuidance': RecommendationInfo(
    key: 'voiceGuidance',
    title: 'Spoken guidance',
    description: 'Read route and app guidance aloud.',
    icon: Icons.spatial_audio_off_rounded,
  ),
  'largeTargets': RecommendationInfo(
    key: 'largeTargets',
    title: 'Larger touch targets',
    description: 'Give every control more room to tap.',
    icon: Icons.open_in_full_rounded,
  ),
  'oneHanded': RecommendationInfo(
    key: 'oneHanded',
    title: 'One-handed layout',
    description: 'Bring primary controls within easy reach.',
    icon: Icons.phone_android_rounded,
  ),
  'haptics': RecommendationInfo(
    key: 'haptics',
    title: 'Haptic feedback',
    description: 'Use a gentle vibration for confirmations.',
    icon: Icons.vibration_rounded,
  ),
  'simplifiedMode': RecommendationInfo(
    key: 'simplifiedMode',
    title: 'Simplified mode',
    description: 'Show essentials first and tuck away advanced options.',
    icon: Icons.filter_list_rounded,
  ),
  'accessibleRouting': RecommendationInfo(
    key: 'accessibleRouting',
    title: 'Accessible routing',
    description: 'Prefer step-free, stair-free routes when available.',
    icon: Icons.accessible_rounded,
  ),
  'offlineMaps': RecommendationInfo(
    key: 'offlineMaps',
    title: 'Offline map suggestions',
    description: 'Offer nearby regions to download.',
    icon: Icons.download_for_offline_rounded,
  ),
  'notificationsEnabled': RecommendationInfo(
    key: 'notificationsEnabled',
    title: 'Updates and features',
    description: 'Keep version updates and new features visible.',
    icon: Icons.notifications_active_rounded,
  ),
};
