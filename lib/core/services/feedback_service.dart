import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class FeedbackService {
  const FeedbackService();

  Future<bool> submit({
    required String category,
    required String message,
    required String email,
  }) async {
    try {
      if (Firebase.apps.isEmpty) return false;
      await FirebaseFirestore.instance.collection('untitled_feedback').add({
        'category': category,
        'message': message,
        'email': email,
        'platform': defaultTargetPlatform.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (_) {
      return false;
    }
  }
}

