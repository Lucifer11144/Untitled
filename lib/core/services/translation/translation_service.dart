/// Interface for on-device text translation.
///
/// Implementations must run fully on-device and must not send text over the
/// network. Used to translate navigation cues and AR descriptions into the
/// user's selected language for non-literate users.
abstract class TranslationService {
  /// Whether a translation engine is loaded and ready.
  Future<bool> get isAvailable;

  /// Translate [text] from [source] (BCP-47) to [target] (BCP-47).
  ///
  /// Returns the translated text, or the original [text] if translation is
  /// unavailable or the language pair is unsupported.
  Future<String> translate(String text, {required String source, required String target});

  /// Supported target languages (BCP-47 codes).
  List<String> get supportedTargets;

  /// Human-readable engine name.
  String get engineName;
}

/// No-op translation: returns the original text unchanged. Used when no
/// on-device translation engine is available.
class NullTranslationService implements TranslationService {
  const NullTranslationService();

  @override
  Future<bool> get isAvailable async => false;

  @override
  Future<String> translate(String text,
      {required String source, required String target}) async => text;

  @override
  List<String> get supportedTargets => const [];

  @override
  String get engineName => 'None';
}
