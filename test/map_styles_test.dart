import 'dart:ui' show Brightness;

import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/map/map_styles.dart';
import 'package:untitled/core/state/map_view_provider.dart';

void main() {
  group('MapTileStyle', () {
    test('ink keeps the monochrome OSM base', () {
      final style = MapTileStyle.forLayout(MapLayout.ink, Brightness.dark);
      expect(style.url, contains('tile.openstreetmap.org'));
      expect(style.filter, isNotNull);
      expect(style.isDark, isFalse);
      expect(style.maxZoom, 19);
      expect(style.attribution, contains('OpenStreetMap'));
    });

    test('blueprint is a dark, blue-tinted canvas', () {
      final style = MapTileStyle.forLayout(
        MapLayout.blueprint,
        Brightness.light,
      );
      expect(style.url, contains('World_Dark_Gray_Base'));
      expect(style.filter, isNotNull);
      expect(style.isDark, isTrue);
      expect(style.attribution, contains('Esri'));
      expect(style.maxZoom, 16.5);
      expect(style.maxNativeZoom, 16);
    });

    test('paper and streets are true colour', () {
      final paper = MapTileStyle.forLayout(MapLayout.paper, Brightness.dark);
      expect(paper.url, contains('World_Light_Gray_Base'));
      expect(paper.filter, isNull);
      expect(paper.isDark, isFalse);
      expect(paper.maxZoom, 16.5);
      expect(paper.maxNativeZoom, 16);

      final streets = MapTileStyle.forLayout(
        MapLayout.streets,
        Brightness.light,
      );
      expect(streets.url, contains('tile.openstreetmap.org'));
      expect(streets.filter, isNull);
      expect(streets.isDark, isFalse);
    });

    test('midnight is the un-tinted dark canvas', () {
      final style = MapTileStyle.forLayout(
        MapLayout.midnight,
        Brightness.light,
      );
      expect(style.url, contains('World_Dark_Gray_Base'));
      expect(style.filter, isNull);
      expect(style.isDark, isTrue);
      expect(style.maxZoom, 16.5);
      expect(style.maxNativeZoom, 16);
    });

    test('auto follows the light/dark appearance', () {
      expect(
        MapTileStyle.forLayout(MapLayout.auto, Brightness.light).url,
        contains('World_Light_Gray_Base'),
      );
      expect(
        MapTileStyle.forLayout(MapLayout.auto, Brightness.dark).url,
        contains('World_Dark_Gray_Base'),
      );
    });

    test('transit and traffic ride on the mode-matched street base', () {
      final transit = MapTileStyle.forLayout(
        MapLayout.transit,
        Brightness.dark,
      );
      expect(transit.url, contains('World_Dark_Gray_Base'));
      expect(transit.maxZoom, 16.5);
      expect(transit.maxNativeZoom, 16);

      final traffic = MapTileStyle.forLayout(
        MapLayout.traffic,
        Brightness.light,
      );
      expect(traffic.url, contains('World_Light_Gray_Base'));
      expect(traffic.maxZoom, 16.5);
      expect(traffic.maxNativeZoom, 16);
    });

    test('imagery and terrain keep their own providers', () {
      expect(
        MapTileStyle.forLayout(MapLayout.satellite, Brightness.dark).url,
        contains('s2cloudless'),
      );
      expect(
        MapTileStyle.forLayout(MapLayout.terrain, Brightness.light).url,
        contains('opentopomap'),
      );
    });

    test('every layout resolves to a full style with a swatch', () {
      for (final layout in MapLayout.values) {
        final style = MapTileStyle.forLayout(layout, Brightness.light);
        expect(style.url, isNotEmpty, reason: layout.name);
        expect(style.attribution, isNotEmpty, reason: layout.name);
        expect(style.maxZoom, greaterThanOrEqualTo(16), reason: layout.name);
        expect(
          style.swatch.length,
          greaterThanOrEqualTo(2),
          reason: layout.name,
        );
      }
    });
  });

  group('MapLayout', () {
    test('known ids parse and unknown ids fall back to auto', () {
      expect(MapLayout.fromId('blueprint'), MapLayout.blueprint);
      expect(MapLayout.fromId('streets'), MapLayout.streets);
      expect(MapLayout.fromId('nonsense'), MapLayout.auto);
      expect(MapLayout.fromId(''), MapLayout.auto);
    });

    test('sheet sections cover every layout exactly once', () {
      final sections = [
        ...MapLayout.streetStyles,
        ...MapLayout.imagery,
        ...MapLayout.overlays,
      ];
      expect(sections.length, MapLayout.values.length);
      expect(sections.toSet().length, MapLayout.values.length);
    });

    test('street styles lead with ink and end with auto', () {
      expect(MapLayout.streetStyles.first, MapLayout.ink);
      expect(MapLayout.streetStyles.last, MapLayout.auto);
      expect(MapLayout.streetStyles, contains(MapLayout.blueprint));
    });
  });
}
