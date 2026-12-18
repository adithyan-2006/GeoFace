// GeoFace Faculty Authentication System - Remote Config Service
// Resolves the live server URL:
//   1. User-saved custom server URL (editable in Login -> Server Settings)
//   2. Remote config JSON from adithyan-2006/GeoFace (when reachable & non-legacy)
//   3. Auto-probed local server (PC LAN IP / Android emulator)

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RemoteConfigService {
  RemoteConfigService._();

  // Public raw URL to config/app_config.json in adithyan-2006/GeoFace
  static String get _configUrl =>
      'https://raw.githubusercontent.com/adithyan-2006/GeoFace/main/config/app_config.json?v=${DateTime.now().millisecondsSinceEpoch}';

  // Default local backend URL (PC Wi-Fi LAN IP -> Nginx port 80)
  static const String defaultLocalUrl = 'http://172.22.44.226/api';
  static const String emulatorLocalUrl = 'http://10.0.2.2/api';

  static const String _cacheKey = 'cached_base_url';
  static const String _customKey = 'custom_base_url';
  static const _storage = FlutterSecureStorage();

  static String _baseUrl = defaultLocalUrl;
  static bool _isCustom = false;

  static String normalizeUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.endsWith('/api')) {
      trimmed = '$trimmed/api';
    }
    return trimmed;
  }

  static bool _isLegacyUrl(String url) => url.contains('praxistrade.website');

  static Future<(bool, String)> checkServerHealth(
    String baseUrl, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final clean = normalizeUrl(baseUrl);
      if (clean.isEmpty) return (false, 'Empty URL');
      final res = await http.get(Uri.parse('$clean/health')).timeout(timeout);
      if (res.statusCode == 200) {
        return (true, 'HTTP 200 OK');
      }
      return (false, 'HTTP ${res.statusCode}');
    } catch (e) {
      return (false, e.toString());
    }
  }

  static Future<bool> isServerHealthy(
    String baseUrl, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final (ok, _) = await checkServerHealth(baseUrl, timeout: timeout);
    return ok;
  }

  /// Call once in main() before runApp().
  static Future<void> initialize() async {
    try {
      final custom = await _storage.read(key: _customKey);
      if (custom != null && custom.isNotEmpty && !_isLegacyUrl(custom)) {
        _baseUrl = normalizeUrl(custom);
        _isCustom = true;
        return;
      }
    } catch (_) {}

    try {
      final cached = await _storage.read(key: _cacheKey);
      if (cached != null &&
          cached.isNotEmpty &&
          !cached.contains('localhost') &&
          !_isLegacyUrl(cached)) {
        _baseUrl = normalizeUrl(cached);
      }
    } catch (_) {}

    try {
      final response = await http
          .get(Uri.parse(_configUrl))
          .timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        var body = response.body;
        if (body.startsWith('\ufeff')) {
          body = body.substring(1);
        }
        final json = jsonDecode(body) as Map<String, dynamic>;
        final rawUrl = json['base_url'] as String?;
        if (rawUrl != null && rawUrl.isNotEmpty && !_isLegacyUrl(rawUrl)) {
          final normalized = normalizeUrl(rawUrl);
          if (await isServerHealthy(normalized, timeout: const Duration(seconds: 4))) {
            _baseUrl = normalized;
            try {
              await _storage.write(key: _cacheKey, value: normalized);
            } catch (_) {}
            return;
          }
        }
      }
    } catch (_) {}

    // Auto-probe local server endpoints if remote config isn't reachable
    for (final candidate in [defaultLocalUrl, emulatorLocalUrl]) {
      if (await isServerHealthy(candidate, timeout: const Duration(seconds: 3))) {
        _baseUrl = candidate;
        return;
      }
    }
  }

  /// Persist or clear a user-specified server URL from the Login screen.
  static Future<void> setCustomBaseUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      _isCustom = false;
      _baseUrl = defaultLocalUrl;
      try {
        await _storage.delete(key: _customKey);
        await _storage.delete(key: _cacheKey);
      } catch (_) {}
      await initialize();
      return;
    }

    final normalized = normalizeUrl(rawUrl);
    _isCustom = true;
    _baseUrl = normalized;
    try {
      await _storage.write(key: _customKey, value: normalized);
      await _storage.write(key: _cacheKey, value: normalized);
    } catch (_) {}
  }

  static bool get isCustom => _isCustom;

  /// The live base URL to use for all API calls.
  static String get baseUrl => _baseUrl;
}
