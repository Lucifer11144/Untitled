import 'dart:ui';

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/state/map_view_provider.dart';

/// A raster tile source plus the presentation tweaks the map applies on top.
///
/// Kept outside the widget so the Layers sheet, the map and the tests all read
/// the same definition. Every base here is keyless: OpenStreetMap for real
/// streets, Esri's canvas basemaps for the light/dark canvases (CARTO's hosted
/// styles now watermark without an API key).
class MapTileStyle {
  const MapTileStyle({
    required this.layout,
    required this.url,
    required this.attribution,
    required this.maxZoom,
    this.maxNativeZoom,
    required this.isDark,
    required this.swatch,
    this.filter,
  });

  /// The concrete layout this style resolves to (never [MapLayout.auto]).
  final MapLayout layout;
  final String url;
  final String attribution;
  final double maxZoom;

  /// Highest integer zoom level for which native tiles exist. Above this,
  /// tiles are upscaled from the maxNativeZoom level. Null means no limit.
  final double? maxNativeZoom;

  /// True when the tiles are already dark, so the dark-mode scrim is skipped.
  final bool isDark;

  /// Two-to-three tone preview used by the Layers sheet swatch.
  final List<Color> swatch;

  /// Null keeps the provider's own colours; Blueprint overrides them.
  final ColorFilter? filter;

  /// Resolves [layout] for the active [brightness]. Auto, transit and traffic
  /// all sit on a street base that follows the light/dark appearance, so the
  /// overlays stay legible in both modes.
  static MapTileStyle forLayout(MapLayout layout, Brightness brightness) {
    final followsMode =
        layout == MapLayout.auto ||
        layout == MapLayout.transit ||
        layout == MapLayout.traffic;
    final resolved = followsMode
        ? (brightness == Brightness.dark ? MapLayout.midnight : MapLayout.paper)
        : layout;
    return _styles[resolved]!;
  }

  static const List<double> _grayscale = <double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  /// Luminance remapped onto navy → cobalt → cyan, for the blueprint look.
  static const List<double> _blueprint = <double>[
    0.0532, 0.1788, 0.0181, 0, 4, //
    0.1169, 0.3934, 0.0397, 0, 12, //
    0.2020, 0.6794, 0.0686, 0, 55, //
    0, 0, 0, 1, 0,
  ];

  static const Map<MapLayout, MapTileStyle> _styles = {
    MapLayout.ink: MapTileStyle(
      layout: MapLayout.ink,
      url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      attribution: '© OpenStreetMap contributors',
      maxZoom: 19,
      isDark: false,
      filter: ColorFilter.matrix(_grayscale),
      swatch: [Color(0xFFF2F2F0), Color(0xFF9A9A98), Color(0xFF2B2B2A)],
    ),
    MapLayout.blueprint: MapTileStyle(
      layout: MapLayout.blueprint,
      url:
          'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/'
          'World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
      attribution: AppConfig.esriAttribution,
      maxZoom: 16.5,
      maxNativeZoom: 16,
      isDark: true,
      filter: ColorFilter.matrix(_blueprint),
      swatch: [Color(0xFF0A1633), Color(0xFF1B4A8A), Color(0xFF7FDBFF)],
    ),
    MapLayout.paper: MapTileStyle(
      layout: MapLayout.paper,
      url:
          'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/'
          'World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}',
      attribution: AppConfig.esriAttribution,
      maxZoom: 16.5,
      maxNativeZoom: 16,
      isDark: false,
      swatch: [Color(0xFFF5F5F4), Color(0xFFD9D9D6), Color(0xFF8A8F94)],
    ),
    MapLayout.midnight: MapTileStyle(
      layout: MapLayout.midnight,
      url:
          'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/'
          'World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
      attribution: AppConfig.esriAttribution,
      maxZoom: 16.5,
      maxNativeZoom: 16,
      isDark: true,
      swatch: [Color(0xFF141414), Color(0xFF3A3A3A), Color(0xFFB4B4B4)],
    ),
    MapLayout.streets: MapTileStyle(
      layout: MapLayout.streets,
      url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      attribution: '© OpenStreetMap contributors',
      maxZoom: 19,
      isDark: false,
      swatch: [Color(0xFFF2EFE9), Color(0xFFA9CFA3), Color(0xFF8FB8D8)],
    ),
    MapLayout.satellite: MapTileStyle(
      layout: MapLayout.satellite,
      url: AppConfig.sentinelTiles,
      attribution: AppConfig.sentinelAttribution,
      maxZoom: 16,
      isDark: false,
      swatch: [Color(0xFF3B4A32), Color(0xFF6E7A4F), Color(0xFFB7A98A)],
    ),
    MapLayout.terrain: MapTileStyle(
      layout: MapLayout.terrain,
      url: AppConfig.openTopoTiles,
      attribution: '© OpenTopoMap (CC-BY-SA) · © OpenStreetMap contributors',
      maxZoom: 17,
      isDark: false,
      swatch: [Color(0xFFE8E4D8), Color(0xFFB8B08C), Color(0xFF6E7A55)],
    ),
  };
}
