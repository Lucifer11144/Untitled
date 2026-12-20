import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Describes a downloadable voice pack (e.g. DhVaani-0.5 for Indian languages,
/// or Gradium Phonon for English).
class VoicePack {
  const VoicePack({
    required this.id,
    required this.name,
    required this.languages, // BCP-47 codes this pack supports
    required this.sizeMb,
    required this.installed,
    required this.downloadable,
  });

  final String id;
  final String name;
  final List<String> languages;
  final double sizeMb;
  final bool installed;
  final bool downloadable;
}

/// Manages voice pack installation, selection, and persistence.
///
/// Packs are downloaded via the same storage UX as ModelManager (background
/// download + delete). This class does not perform the actual download — it
/// tracks state and persists the selected pack id.
class VoicePackManager extends ChangeNotifier {
  VoicePackManager(this._prefs);

  final SharedPreferences _prefs;

  static const _storageKey = 'untitled.tts.voice_pack';
  static const _installedKey = 'untitled.tts.installed_packs';

  static const _availablePacks = <VoicePack>[
    VoicePack(
      id: 'system',
      name: 'System TTS',
      languages: ['en', 'ta-IN', 'hi-IN', 'te-IN', 'kn-IN', 'ml-IN'],
      sizeMb: 0,
      installed: true,
      downloadable: false,
    ),
    // DhVaani-0.5 — Indian language voice pack. Placeholder until a
    // mobile-ready ONNX export is confirmed.
    VoicePack(
      id: 'dhvaani-0.5',
      name: 'DhVaani-0.5',
      languages: ['ta-IN', 'hi-IN', 'te-IN', 'kn-IN', 'ml-IN', 'en-IN'],
      sizeMb: 45.0,
      installed: false,
      downloadable: true,
    ),
    // Gradium Phonon — English voice pack. Placeholder until an on-device
    // build is confirmed.
    VoicePack(
      id: 'phonon-en',
      name: 'Gradium Phonon (English)',
      languages: ['en'],
      sizeMb: 30.0,
      installed: false,
      downloadable: true,
    ),
  ];

  List<VoicePack> get packs => _availablePacks;

  VoicePack? get selected {
    final id = _prefs.getString(_storageKey);
    if (id == null) return null;
    return _availablePacks.firstWhere(
      (p) => p.id == id,
      orElse: () => _availablePacks.first,
    );
  }

  Set<String> get installedPacks {
    final raw = _prefs.getStringList(_installedKey) ?? [];
    return raw.toSet();
  }

  /// Select a voice pack by id. Only installed packs can be selected.
  Future<void> select(String packId) async {
    final pack = _availablePacks.firstWhere(
      (p) => p.id == packId,
      orElse: () => _availablePacks.first,
    );
    if (!pack.installed && packId != 'system') {
      return; // cannot select an uninstalled pack
    }
    await _prefs.setString(_storageKey, packId);
    notifyListeners();
  }

  /// Mark a pack as installed (called after download completes).
  Future<void> markInstalled(String packId) async {
    final current = installedPacks.toSet()..add(packId);
    await _prefs.setStringList(_installedKey, current.toList());
    notifyListeners();
  }

  /// Mark a pack as uninstalled (called after deletion).
  Future<void> markUninstalled(String packId) async {
    if (packId == 'system') return; // system cannot be uninstalled
    final current = installedPacks.toSet()..remove(packId);
    await _prefs.setStringList(_installedKey, current.toList());
    // Auto-select system if we uninstalled the active pack.
    if (selected?.id == packId) {
      await select('system');
    }
    notifyListeners();
  }

  /// Whether [packId] is installed.
  bool isInstalled(String packId) => installedPacks.contains(packId);
}
