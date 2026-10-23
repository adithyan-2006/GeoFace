// GeoFace Faculty Authentication System - API Constants

import 'package:flutter/foundation.dart';
import '../services/remote_config_service.dart';

class ApiConstants {
  ApiConstants._();

  // ── Base URL ──────────────────────────────────────────────────────────────
  // Intelligent origin resolution:
  // - On localhost/local network web tests, routes to the local Nginx proxy directly at /api
  // - In production / mobile apps, routes to the institutional Cloudflare gateway
  static String get baseUrl {
    if (kIsWeb) {
      final host = Uri.base.host;
      if (host == 'localhost' || host == '127.0.0.1' || host.isEmpty) {
        return 'http://localhost/api';
      }
      if (host.startsWith('192.168.') || host.startsWith('10.')) {
        return 'http://$host/api';
      }
    }
    final remoteUrl = RemoteConfigService.baseUrl;
    if (remoteUrl.isNotEmpty && !remoteUrl.contains('localhost')) {
      return remoteUrl;
    }
    return 'https://api.praxistrade.website/api';
  }

  // ── Endpoints ──────────────────────────────────────────────────────────────
  static const String login = '/login';
  static const String verify = '/verify';
  static const String health = '/health';
  static const String attendance = '/attendance';

  // ── Timeouts ──────────────────────────────────────────────────────────────
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration verifyTimeout = Duration(seconds: 90); // AI pipeline

  // ── Secure Storage Keys ───────────────────────────────────────────────────
  static const String tokenKey = 'auth_token';
  static const String teacherKey = 'teacher_data';

  // ── Verification Settings ─────────────────────────────────────────────────
  static const int recordDurationSeconds = 3;
  static const int targetFPS = 4;
  static const int maxFrames = 12;
  static const int jpegQuality = 75; // JPEG compression quality (0-100)
}
