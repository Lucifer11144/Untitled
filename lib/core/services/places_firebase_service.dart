import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

class PlaceAggregate {
  const PlaceAggregate({this.avgRating, this.reviewCount = 0});

  final double? avgRating;
  final int reviewCount;
}

/// Read-only Firestore ratings for search results, keyed by OSM id
/// (`places/{node_123}` with `avgRating` / `reviewCount`).
/// Gracefully empty when Firebase is not configured (web/local mode).
class PlacesFirebaseService {
  const PlacesFirebaseService();

  bool get available => Firebase.apps.isNotEmpty;

  Future<Map<String, PlaceAggregate>> fetchAggregates(
    List<String> placeIds,
  ) async {
    if (!available || placeIds.isEmpty) return const {};
    final result = <String, PlaceAggregate>{};
    for (var start = 0; start < placeIds.length; start += 30) {
      final end = start + 30 > placeIds.length ? placeIds.length : start + 30;
      final chunk = placeIds.sublist(start, end);
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('places')
            .where(FieldPath.documentId, whereIn: chunk)
            .get();
        for (final doc in snapshot.docs) {
          final data = doc.data();
          result[doc.id] = PlaceAggregate(
            avgRating: (data['avgRating'] as num?)?.toDouble(),
            reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
          );
        }
      } catch (_) {
        // Partial data is fine — unrated places simply show no rating.
      }
    }
    return result;
  }
}
