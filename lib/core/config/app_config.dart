/// Compile-time configuration.
///
/// Social sign-in and provider keys are intentionally empty by default. Pass
/// them at build time without touching the UI flow:
///
///   flutter run \
///     --dart-define=ORS_API_KEY=... \
///     --dart-define=GOOGLE_WEB_CLIENT_ID=... \
///     --dart-define=GITHUB_AUTH_ENABLED=true
///
/// User-entered keys are stored in secure storage and take precedence over
/// these values at runtime.
class AppConfig {
  const AppConfig._();

  // Display identity (package ID `com.jigyasa.app` is intentionally unchanged
  // so the existing Firebase Android/iOS registrations stay valid).
  static const String appName = 'Voyager';
  static const bool isBeta = true;
  static const String appVersionLabel = 'v0.1.0-beta';
  static const String repositoryUrl =
      'https://github.com/Lucifer11144/Untitled';
  static const String issuesUrl = '$repositoryUrl/issues';
  static const String packageId = 'com.jigyasa.app';

  static const String orsApiKey = String.fromEnvironment(
    'ORS_API_KEY',
    defaultValue: '',
  );

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '',
  );

  static const bool githubAuthEnabled = bool.fromEnvironment(
    'GITHUB_AUTH_ENABLED',
    defaultValue: false,
  );

  static const String tomtomApiKey = String.fromEnvironment(
    'TOMTOM_API_KEY',
    defaultValue: '',
  );

  static bool get googleConfigured =>
      googleWebClientId.isNotEmpty || googleIosClientId.isNotEmpty;

  static bool get githubConfigured => githubAuthEnabled;

  // Map data
  static const String esriAttribution =
      'Esri, HERE, Garmin, © OpenStreetMap contributors';
  static const String sentinelTiles =
      'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2025_3857/default/g/{z}/{y}/{x}.jpg';
  static const String sentinelAttribution =
      'EOxCloudless by EOX IT Services GmbH (Contains modified Copernicus Sentinel data 2025)';
  static const String openTopoTiles =
      'https://tile.opentopomap.org/{z}/{x}/{y}.png';

  // Routing
  static const String orsBaseUrl = 'https://api.openrouteservice.org/v2';
  static const String tomtomBaseUrl = 'https://api.tomtom.com';

  // Local assistant
  static const String modelName = 'Qwen2.5-0.5B-Instruct · Q4';
  static const String modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_0.gguf';
  static const int modelSizeMb = 430;

  // Voice assistant (speech-to-text). Change _defaultModelId here to swap the
  // built-in STT model, e.g. 'openai/whisper-base.en' or a self-hosted ID.
  // Users can override this plus a custom endpoint/key in Settings → AI
  // Assistant → Voice.
  static const String voiceModelId = 'openai/whisper-tiny.en';
  static const String voiceEndpointBase =
      'https://api-inference.huggingface.co/models';

  static const List<String> appAttributions = [
    'OpenStreetMap contributors (ODbL 1.0)',
    'GeoNames (CC BY 4.0) — Tamil Nadu place dataset',
    'Esri canvas basemaps',
    'flutter_map · MapLibre-compatible tooling',
    'EOxCloudless / Copernicus Sentinel',
    'OpenTopoMap (CC-BY-SA)',
    'OpenRouteService',
    'TomTom (when configured)',
  ];
}

