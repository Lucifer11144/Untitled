import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';

/// Snapshot of installed extensions that back route-mode entries.
class ExtensionRouteModes {
  const ExtensionRouteModes({this.railRadar, this.reclaimBuses});

  final ExtensionInfo? railRadar;
  final ExtensionInfo? reclaimBuses;

  bool get hasRailRadar => railRadar != null;
  bool get hasReclaimBuses => reclaimBuses != null;

  factory ExtensionRouteModes.fromState(ExtensionState state) {
    ExtensionInfo? installed(String id) {
      for (final item in state.installed) {
        if (item.id == id) return item;
      }
      return null;
    }

    return ExtensionRouteModes(
      railRadar: installed('railradar'),
      reclaimBuses: installed('reclaim-buses'),
    );
  }

  static Future<ExtensionRouteModes> load() async {
    try {
      return ExtensionRouteModes.fromState(await ExtensionBridge.getState());
    } catch (_) {
      return const ExtensionRouteModes();
    }
  }

  /// Base modes with extension integration:
  /// - `RailRadar` installed adds a `Train` mode.
  /// - `Reclaim Buses` installed replaces the default `Bus` mode.
  List<RouteMode> get modes {
    final result = <RouteMode>[];
    for (final mode in RouteMode.all) {
      if (mode.id == 'bus') {
        result.add(hasReclaimBuses ? RouteMode.reclaimBuses : mode);
        if (hasRailRadar) result.add(RouteMode.train);
      } else {
        result.add(mode);
      }
    }
    if (hasRailRadar && !result.any((mode) => mode.id == 'train')) {
      result.add(RouteMode.train);
    }
    return result;
  }

  /// Returns the installed extension that should open for [mode], or null for
  /// a normal inbuilt routing mode (including the fallback Bus mode).
  ExtensionInfo? extensionFor(RouteMode mode) {
    if (mode.id == 'train' && hasRailRadar) return railRadar;
    if (mode.id == 'bus' && hasReclaimBuses) return reclaimBuses;
    return null;
  }

  /// Falls back cleanly when an extension-backed mode is no longer available:
  /// Train is hidden and falls back to the default walk mode; Bus restores the
  /// built-in offline Bus mode.
  RouteMode fallbackFor(RouteMode mode) {
    if (mode.id == 'train' && !hasRailRadar) return RouteMode.defaultMode;
    if (mode.id == 'bus' && !hasReclaimBuses) return RouteMode.fromId('bus');
    return mode;
  }
}
