class ExtensionRepositoryInfo {
  const ExtensionRepositoryInfo({
    required this.url,
    required this.signerSha256,
    required this.bundled,
  });

  factory ExtensionRepositoryInfo.fromMap(Map<dynamic, dynamic> map) =>
      ExtensionRepositoryInfo(
        url: map['url']?.toString() ?? '',
        signerSha256: map['signerSha256']?.toString() ?? '',
        bundled: map['bundled'] == true,
      );

  final String url;
  final String signerSha256;
  final bool bundled;
}

class ExtensionInfo {
  const ExtensionInfo({
    required this.id,
    required this.name,
    required this.packageName,
    required this.version,
    required this.versionCode,
    required this.repositoryUrl,
    this.provider = '',
    this.description = '',
    this.homepage = '',
    this.apiBaseUrl = '',
    this.installedVersionCode,
    this.loaded = false,
    this.loadError,
    this.downloadProgress,
    this.error,
  });

  factory ExtensionInfo.fromMap(Map<dynamic, dynamic> map) => ExtensionInfo(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        packageName: map['pkg']?.toString() ?? map['packageName']?.toString() ?? '',
        version: map['version']?.toString() ?? '',
        versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
        repositoryUrl: map['repositoryUrl']?.toString() ?? '',
        provider: map['provider']?.toString() ?? '',
        description: map['description']?.toString() ?? '',
        homepage: map['homepage']?.toString() ?? '',
        apiBaseUrl: map['apiBaseUrl']?.toString() ?? '',
        installedVersionCode: (map['installedVersionCode'] as num?)?.toInt(),
        loaded: map['loaded'] == true,
        loadError: map['loadError']?.toString(),
        downloadProgress: (map['downloadProgress'] as num?)?.toInt(),
        error: map['error']?.toString(),
      );

  final String id;
  final String name;
  final String packageName;
  final String version;
  final int versionCode;
  final String repositoryUrl;
  final String provider;
  final String description;
  final String homepage;
  final String apiBaseUrl;
  final int? installedVersionCode;
  final bool loaded;
  final String? loadError;
  final int? downloadProgress;
  final String? error;

  bool get updateAvailable =>
      installedVersionCode != null && versionCode > installedVersionCode!;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'pkg': packageName,
        'version': version,
        'versionCode': versionCode,
        'repositoryUrl': repositoryUrl,
        'provider': provider,
        'description': description,
        'homepage': homepage,
        'apiBaseUrl': apiBaseUrl,
        'installedVersionCode': installedVersionCode,
        'loaded': loaded,
        'loadError': loadError,
        'downloadProgress': downloadProgress,
        'error': error,
      };
}

class TransitRecord {
  const TransitRecord({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.latitude,
    this.longitude,
    this.attributes = const {},
    this.payloadJson,
  });

  factory TransitRecord.fromMap(Map<dynamic, dynamic> map) {
    final attributes = <String, dynamic>{};
    final rawAttributes = map['attributes'];
    if (rawAttributes is Map) {
      for (final entry in rawAttributes.entries) {
        attributes[entry.key.toString()] = entry.value;
      }
    }
    return TransitRecord(
      id: map['id']?.toString() ?? '',
      kind: map['kind']?.toString() ?? '',
      title: map['title']?.toString() ?? map['name']?.toString() ?? '',
      subtitle: map['subtitle']?.toString(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      attributes: attributes,
      payloadJson: map['payloadJson']?.toString() ?? map['payload']?.toString(),
    );
  }

  final String id;
  final String kind;
  final String title;
  final String? subtitle;
  final double? latitude;
  final double? longitude;
  final Map<String, dynamic> attributes;
  final String? payloadJson;
}

class ExtensionState {
  const ExtensionState({
    this.repositories = const [],
    this.installed = const [],
    this.available = const [],
    this.downloading,
    this.downloadProgress,
    this.error,
  });

  factory ExtensionState.fromMap(Map<dynamic, dynamic> map) => ExtensionState(
        repositories: _objects(map['repositories'])
            .map(ExtensionRepositoryInfo.fromMap)
            .toList(growable: false),
        installed: _objects(map['installed'])
            .map(ExtensionInfo.fromMap)
            .toList(growable: false),
        available: _objects(map['available'])
            .map(ExtensionInfo.fromMap)
            .toList(growable: false),
        downloading: map['downloading']?.toString(),
        downloadProgress: (map['downloadProgress'] as num?)?.toInt(),
        error: map['error']?.toString(),
      );

  final List<ExtensionRepositoryInfo> repositories;
  final List<ExtensionInfo> installed;
  final List<ExtensionInfo> available;
  final String? downloading;
  final int? downloadProgress;
  final String? error;

  static List<Map<dynamic, dynamic>> _objects(Object? value) {
    if (value is! List) return const [];
    return value.whereType<Map>().map((item) => item.cast<dynamic, dynamic>()).toList();
  }
}
