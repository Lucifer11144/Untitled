import 'dart:io';

import 'package:disk_space_plus/disk_space_plus.dart';
import 'package:path_provider/path_provider.dart';

class StorageSummary {
  const StorageSummary({
    required this.appMb,
    required this.cacheMb,
    required this.freeGb,
    required this.totalGb,
  });

  final double appMb;
  final double cacheMb;
  final double freeGb;
  final double totalGb;
}

class StorageService {
  const StorageService();

  Future<StorageSummary> summary() async {
    var appMb = 0.0;
    var cacheMb = 0.0;
    var freeGb = 0.0;
    var totalGb = 0.0;

    try {
      final documents = await getApplicationDocumentsDirectory();
      appMb = await _directorySizeMb(documents);
    } catch (_) {
      // Keep zero.
    }

    try {
      final cache = await getTemporaryDirectory();
      cacheMb = await _directorySizeMb(cache);
    } catch (_) {
      // Keep zero.
    }

    try {
      final disk = DiskSpacePlus();
      final free = await disk.getFreeDiskSpace;
      final total = await disk.getTotalDiskSpace;
      freeGb = (free ?? 0) / 1024;
      totalGb = (total ?? 0) / 1024;
    } catch (_) {
      // Keep zero.
    }

    return StorageSummary(
      appMb: appMb,
      cacheMb: cacheMb,
      freeGb: freeGb,
      totalGb: totalGb,
    );
  }

  Future<void> clearCache() async {
    try {
      final cache = await getTemporaryDirectory();
      if (!await cache.exists()) return;
      await for (final entity in cache.list()) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // Ignore individual entries that are in use.
        }
      }
    } catch (_) {
      // Ignore.
    }
  }

  Future<double> _directorySizeMb(Directory directory) async {
    if (!await directory.exists()) return 0;
    var bytes = 0;
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          bytes += await entity.length();
        } catch (_) {
          // Ignore.
        }
      }
    }
    return bytes / (1024 * 1024);
  }
}
