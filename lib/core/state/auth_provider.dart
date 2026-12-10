import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'photoUrl': photoUrl,
      };

  static AppUser fromJson(Map<String, dynamic> json) => AppUser(
        uid: json['uid'] as String? ?? '',
        email: json['email'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        photoUrl: json['photoUrl'] as String?,
      );
}

class AuthResult {
  const AuthResult._({
    required this.success,
    this.message,
    this.notConfigured = false,
  });

  factory AuthResult.success() => const AuthResult._(success: true);

  factory AuthResult.failure(String message) =>
      AuthResult._(success: false, message: message);

  factory AuthResult.notConfigured(String provider) => AuthResult._(
        success: false,
        notConfigured: true,
        message: '$provider sign-in isn’t configured yet.',
      );

  final bool success;
  final String? message;
  final bool notConfigured;
}

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._prefs);

  static const _sessionKey = 'untitled.session.v1';

  final SharedPreferences _prefs;
  AppUser? _user;
  bool _firebaseReady = false;
  StreamSubscription<fb.User?>? _authSub;

  AppUser? get user => _user;
  bool get firebaseReady => _firebaseReady;
  bool get isSignedIn => _user != null;

  Future<void> init() async {
    final local = _prefs.getString(_sessionKey);
    if (local != null) {
      try {
        _user = AppUser.fromJson(
          Map<String, dynamic>.from(jsonDecode(local) as Map),
        );
      } catch (_) {
        _user = null;
      }
    }

    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      notifyListeners();
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseReady = true;
      _authSub = fb.FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user == null) return;
        _user = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName ?? _nameFromEmail(user.email ?? ''),
          photoUrl: user.photoURL,
        );
        _persistLocal();
        notifyListeners();
      });
    } catch (error) {
      _firebaseReady = false;
      debugPrint('Firebase not configured; using local session. $error');
    }
    notifyListeners();
  }

  String _nameFromEmail(String email) {
    if (email.isEmpty) return 'Traveller';
    final name = email.split('@').first.replaceAll(RegExp(r'[._-]+'), ' ');
    return name
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  void _persistLocal() {
    final user = _user;
    if (user == null) {
      _prefs.remove(_sessionKey);
    } else {
      _prefs.setString(_sessionKey, jsonEncode(user.toJson()));
    }
  }

  Future<AuthResult> signInWithEmail(String email, String password) async {
    final validation = _validate(email, password);
    if (validation != null) return AuthResult.failure(validation);

    if (_firebaseReady) {
      try {
        final credential = await fb.FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email.trim(), password: password);
        final user = credential.user;
        if (user != null) {
          _user = AppUser(
            uid: user.uid,
            email: user.email ?? email,
            displayName:
                user.displayName ?? _nameFromEmail(user.email ?? email),
            photoUrl: user.photoURL,
          );
          _persistLocal();
          notifyListeners();
        }
        return AuthResult.success();
      } on fb.FirebaseAuthException catch (error) {
        return AuthResult.failure(_firebaseMessage(error));
      } catch (_) {
        return AuthResult.failure('Could not sign in. Please try again.');
      }
    }

    _user = AppUser(
      uid: 'local-${email.trim().toLowerCase()}',
      email: email.trim(),
      displayName: _nameFromEmail(email),
    );
    _persistLocal();
    notifyListeners();
    return AuthResult.success();
  }

  Future<AuthResult> createAccount(
    String email,
    String password,
    String confirmation,
  ) async {
    final validation = _validate(email, password);
    if (validation != null) return AuthResult.failure(validation);
    if (password != confirmation) {
      return AuthResult.failure('Passwords do not match.');
    }

    if (_firebaseReady) {
      try {
        final credential = await fb.FirebaseAuth.instance
            .createUserWithEmailAndPassword(
                email: email.trim(), password: password);
        final user = credential.user;
        if (user != null) {
          final name = _nameFromEmail(user.email ?? email);
          await user.updateDisplayName(name);
          _user = AppUser(
            uid: user.uid,
            email: user.email ?? email,
            displayName: name,
          );
          _persistLocal();
          notifyListeners();
        }
        return AuthResult.success();
      } on fb.FirebaseAuthException catch (error) {
        return AuthResult.failure(_firebaseMessage(error));
      } catch (_) {
        return AuthResult.failure('Could not create your account.');
      }
    }

    _user = AppUser(
      uid: 'local-${email.trim().toLowerCase()}',
      email: email.trim(),
      displayName: _nameFromEmail(email),
    );
    _persistLocal();
    notifyListeners();
    return AuthResult.success();
  }

  Future<AuthResult> signInWithGoogle() async {
    if (!AppConfig.googleConfigured) {
      return AuthResult.notConfigured('Google');
    }
    if (!_firebaseReady) {
      return AuthResult.notConfigured('Google');
    }
    try {
      final credential = await fb.FirebaseAuth.instance
          .signInWithProvider(fb.GoogleAuthProvider());
      final user = credential.user;
      if (user != null) {
        _user = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName:
              user.displayName ?? _nameFromEmail(user.email ?? ''),
          photoUrl: user.photoURL,
        );
        _persistLocal();
        notifyListeners();
      }
      return AuthResult.success();
    } on fb.FirebaseAuthException catch (error) {
      return AuthResult.failure(_firebaseMessage(error));
    } catch (_) {
      return AuthResult.failure('Google sign-in could not be completed.');
    }
  }

  Future<AuthResult> signInWithGithub() async {
    if (!AppConfig.githubConfigured) {
      return AuthResult.notConfigured('GitHub');
    }
    if (!_firebaseReady) {
      return AuthResult.notConfigured('GitHub');
    }
    try {
      final credential = await fb.FirebaseAuth.instance
          .signInWithProvider(fb.GithubAuthProvider());
      final user = credential.user;
      if (user != null) {
        _user = AppUser(
          uid: user.uid,
          email: user.email ?? '',
          displayName:
              user.displayName ?? _nameFromEmail(user.email ?? ''),
          photoUrl: user.photoURL,
        );
        _persistLocal();
        notifyListeners();
      }
      return AuthResult.success();
    } on fb.FirebaseAuthException catch (error) {
      return AuthResult.failure(_firebaseMessage(error));
    } catch (_) {
      return AuthResult.failure('GitHub sign-in could not be completed.');
    }
  }

  Future<void> signOut() async {
    if (_firebaseReady) {
      try {
        await fb.FirebaseAuth.instance.signOut();
      } catch (_) {
        // Ignore.
      }
    }
    _user = null;
    _persistLocal();
    notifyListeners();
  }

  String? _validate(String email, String password) {
    if (!email.contains('@') || !email.contains('.')) {
      return 'Enter a valid email address.';
    }
    if (password.length < 6) {
      return 'Use at least 6 characters for your password.';
    }
    return null;
  }

  String _firebaseMessage(fb.FirebaseAuthException error) {
    switch (error.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'That email and password don’t match.';
      case 'email-already-in-use':
        return 'An account with that email already exists.';
      case 'weak-password':
        return 'Choose a stronger password.';
      case 'network-request-failed':
        return 'Check your connection and try again.';
      case 'operation-not-allowed':
        return 'That sign-in method isn’t enabled yet.';
      default:
        return error.message ?? 'Authentication failed.';
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
