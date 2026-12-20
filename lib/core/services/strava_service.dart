/// Strava OAuth2 + GPX upload service.
///
/// Implements the Strava OAuth 2.0 authorization code flow with PKCE for
/// secure token exchange. Tokens are stored in [SecretStore] (platform
/// keychain/keystore). Users can record a GPS track during a walk session
/// and upload it as a GPX activity (`activity_type=walk`) when the session
/// ends.
///
/// All token storage is local and on-device. Strava API calls require
/// network access but only send the user's own activity data.
///
/// Strava API docs: https://developers.strava.com/
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:http/http.dart' as http;

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/services/secret_store.dart';

/// A Strava access/refresh token pair.
class StravaToken {
  const StravaToken({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.athleteId,
    required this.athleteName,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final int athleteId;
  final String athleteName;

  bool get isExpired =>
      expiresAt.isBefore(DateTime.now().subtract(const Duration(minutes: 5)));

  StravaToken copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    int? athleteId,
    String? athleteName,
  }) {
    return StravaToken(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      athleteId: athleteId ?? this.athleteId,
      athleteName: athleteName ?? this.athleteName,
    );
  }
}

/// Result of a Strava OAuth authorization.
class StravaAuthResult {
  const StravaAuthResult({
    required this.token,
    required this.error,
  });

  final StravaToken? token;
  final String? error;

  bool get success => token != null && error == null;
}

/// A recorded GPS track point for Strava upload.
class GpxTrackPoint {
  const GpxTrackPoint({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.elevationMeters,
    this.heartRateBpm,
  });

  final double latitude;
  final double longitude;
  final DateTime timestamp;
  final double? elevationMeters;
  final int? heartRateBpm;
}

/// Strava service: OAuth2 PKCE, token refresh, GPX upload.
///
/// The OAuth flow uses [flutter_appauth] with a custom redirect scheme
/// (`voyager://oauth/callback`). Configure your Strava application's
/// "Authorization Callback Domain" to match.
///
/// Tokens are stored in [SecretStore] and refreshed automatically when
/// expired.
class StravaService {
  StravaService(this._secrets);

  final SecretStore _secrets;

  static const String _authBaseUrl = 'https://www.strava.com/oauth';
  static const String _tokenUrl = 'https://www.strava.com/oauth/token';
  static const String _apiBaseUrl = 'https://www.strava.com/api/v3';

  /// Strava application client ID. Set via Strava developer settings.
  static const String _defaultClientId = AppConfig.stravaClientId;

  /// Strava application client secret. Optional for PKCE but required for
  /// the standard auth code flow.
  static const String _defaultClientSecret = AppConfig.stravaClientSecret;

  /// Redirect URI registered with Strava.
  static const String _redirectUrl = 'voyager://oauth/callback';

  final FlutterAppAuth _appAuth = FlutterAppAuth();

  /// Whether a valid (non-expired) access token is stored.
  Future<bool> get isAuthenticated async {
    final token = await _loadToken();
    return token != null && !token.isExpired;
  }

  /// The stored athlete name, or null if not connected.
  Future<String?> get athleteName async {
    final token = await _loadToken();
    return token?.athleteName;
  }

  /// Starts the Strava OAuth authorization flow. Returns the token on
  /// success or an error message on failure.
  Future<StravaAuthResult> authorize() async {
    final clientId = await _getClientId();
    if (clientId.isEmpty) {
      return const StravaAuthResult(
        token: null,
        error: 'Strava Client ID not configured. Add it in Settings → Data Sources.',
      );
    }

    try {
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          clientId,
          _redirectUrl,
          clientSecret: _defaultClientSecret,
          scopes: ['activity:read', 'activity:read_all', 'activity:write'],
          issuer: _authBaseUrl,
          promptValues: ['login'],
        ),
      );

      if (result.accessToken == null) {
        return const StravaAuthResult(
          token: null,
          error: 'Authorization was cancelled.',
        );
      }

      final accessToken = result.accessToken!;
      final refreshToken = result.refreshToken ?? '';
      final expiresIn = result.accessTokenExpirationDateTime ??
          DateTime.now().add(const Duration(hours: 6));

      // Fetch athlete info to get the name and ID.
      final athlete = await _fetchAthlete(accessToken);

      final token = StravaToken(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: expiresIn,
        athleteId: athlete?['id'] ?? 0,
        athleteName:
            '${athlete?['firstname'] ?? ''} ${athlete?['lastname'] ?? ''}'.trim(),
      );

      await _saveToken(token);
      return StravaAuthResult(token: token, error: null);
    } catch (e) {
      return StravaAuthResult(
        token: null,
        error: 'Strava authorization error: $e',
      );
    }
  }

  /// Disconnects Strava by clearing the stored token.
  Future<void> disconnect() async {
    await _deleteToken();
  }

  /// Uploads a GPX track as a Strava activity. Returns true on success.
  ///
  /// Requires an authenticated session. The activity is created with
  /// `activity_type=walk` so office walks are recorded as exercise.
  Future<bool> uploadGpx(List<GpxTrackPoint> points,
      {String activityName = 'Voyager Walk',
      String activityType = 'walk'}) async {
    final token = await _loadToken();
    if (token == null || token.isExpired) {
      final refreshed = await _refreshToken();
      if (!refreshed) return false;
    }
    final currentToken = await _loadToken();
    if (currentToken == null) return false;

    final gpx = _buildGpx(points, activityName: activityName);

    try {
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/uploads'),
        headers: {
          'Authorization': 'Bearer ${currentToken.accessToken}',
          'Content-Type': 'application/xml',
        },
        body: {
          'file': gpx,
          'data_type': 'gpx',
          'activity_type': activityType,
          'name': activityName,
        },
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------
  // Internal helpers

  Future<String> _getClientId() async {
    final stored = await _secrets.read(SecretStore.stravaClientId);
    if (stored != null && stored.isNotEmpty) return stored;
    return _defaultClientId;
  }

  Future<StravaToken?> _loadToken() async {
    final raw = await _secrets.read(SecretStore.stravaToken);
    if (raw == null || raw.isEmpty) return null;
    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      return StravaToken(
        accessToken: payload['access_token'] as String? ?? '',
        refreshToken: payload['refresh_token'] as String? ?? '',
        expiresAt: DateTime.parse(payload['expires_at'] as String),
        athleteId: (payload['athlete_id'] as num).toInt(),
        athleteName: payload['athlete_name'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveToken(StravaToken token) async {
    await _secrets.write(
      SecretStore.stravaToken,
      jsonEncode({
        'access_token': token.accessToken,
        'refresh_token': token.refreshToken,
        'expires_at': token.expiresAt.toIso8601String(),
        'athlete_id': token.athleteId,
        'athlete_name': token.athleteName,
      }),
    );
  }

  Future<void> _deleteToken() async {
    await _secrets.delete(SecretStore.stravaToken);
  }

  Future<bool> _refreshToken() async {
    final token = await _loadToken();
    if (token == null || token.refreshToken.isEmpty) return false;

    final clientId = await _getClientId();

    try {
      final response = await http.post(
        Uri.parse(_tokenUrl),
        body: {
          'client_id': clientId,
          'client_secret': _defaultClientSecret,
          'grant_type': 'refresh_token',
          'refresh_token': token.refreshToken,
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) return false;

      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final newToken = StravaToken(
        accessToken: payload['access_token'] as String? ?? token.accessToken,
        refreshToken: payload['refresh_token'] as String? ?? token.refreshToken,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          (payload['expires_at'] as num).toInt() * 1000,
        ),
        athleteId: token.athleteId,
        athleteName: token.athleteName,
      );
      await _saveToken(newToken);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> _fetchAthlete(String accessToken) async {
    try {
      final response = await http.get(
        Uri.parse('$_apiBaseUrl/athlete'),
        headers: {
          'Authorization': 'Bearer $accessToken',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {
      // Ignore - athlete name is optional.
    }
    return null;
  }

  /// Builds a GPX 1.1 document from track points.
  String _buildGpx(List<GpxTrackPoint> points, {required String activityName}) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<gpx xmlns="http://www.topografix.com/GPX/1/1"');
    buffer.writeln('      xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"');
    buffer.writeln('      xsi:schemaLocation="http://www.topografix.com/GPX/1/1');
    buffer.writeln('                      http://www.topografix.com/GPX/1/1/gpx.xsd"');
    buffer.writeln('      version="1.1"');
    buffer.writeln('      creator="Voyager">');
    buffer.writeln('  <metadata>');
    buffer.writeln('    <name>$activityName</name>');
    buffer.writeln('    <time>${_iso8601(DateTime.now())}</time>');
    buffer.writeln('  </metadata>');
    buffer.writeln('  <trk>');
    buffer.writeln('    <name>$activityName</name>');
    buffer.writeln('    <trkseg>');
    for (final p in points) {
      buffer.writeln('      <trkpt lat="${p.latitude}" lon="${p.longitude}">');
      buffer.writeln('        <time>${_iso8601(p.timestamp)}</time>');
      if (p.elevationMeters != null) {
        buffer.writeln('        <ele>${p.elevationMeters}</ele>');
      }
      if (p.heartRateBpm != null) {
        buffer.writeln('        <hr>${p.heartRateBpm}</hr>');
      }
      buffer.writeln('      </trkpt>');
    }
    buffer.writeln('    </trkseg>');
    buffer.writeln('  </trk>');
    buffer.writeln('</gpx>');
    return buffer.toString();
  }

  String _iso8601(DateTime dt) {
    return dt.toUtc().toIso8601String();
  }
}
