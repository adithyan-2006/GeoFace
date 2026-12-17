import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/api_constants.dart';

/// Centralized HTTP client that automatically injects the JWT Authorization
/// header and parses JSON responses.
class ApiService {
  ApiService._();
  static final ApiService _instance = ApiService._();
  static ApiService get instance => _instance;

  final _storage = const FlutterSecureStorage();

  Future<String?> _getToken() => _storage.read(key: ApiConstants.tokenKey);

  Map<String, String> _baseHeaders({bool auth = false, String? token}) {
    final headers = {'Content-Type': 'application/json'};
    if (auth && token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// POST /login
  Future<ApiResponse> login(String regNo, String password, String deviceId) async {
    try {
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.login}'),
            headers: _baseHeaders(),
            body: jsonEncode({'reg_no': regNo, 'password': password, 'device_id': deviceId}),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// POST /logout
  Future<void> logout() async {
    try {
      final token = await _getToken();
      if (token == null) return;
      await http.post(
        Uri.parse('${ApiConstants.baseUrl}/logout'),
        headers: _baseHeaders(auth: true, token: token),
      ).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Ignore errors during logout (e.g. no connection)
    }
  }

  /// POST /reset-password
  Future<ApiResponse> resetPassword(String regNo, String totp, String newPassword) async {
    try {
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/reset-password'),
            headers: _baseHeaders(),
            body: jsonEncode({
              'reg_no': regNo,
              'totp': totp,
              'new_password': newPassword,
            }),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// POST /verify
  Future<ApiResponse> verify({
    required List<String> frames,
    required double latitude,
    required double longitude,
    required double timestamp,
    double? demoLat,
    double? demoLng,
    double? demoRadius,
    bool bypassLimits = false,
    String? checkpointId,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final body = {
        'frames': frames,
        'latitude': latitude,
        'longitude': longitude,
        'timestamp': timestamp,
      };

      if (demoLat != null) body['demo_lat'] = demoLat;
      if (demoLng != null) body['demo_lng'] = demoLng;
      if (demoRadius != null) body['demo_radius'] = demoRadius;
      if (bypassLimits) {
        body['bypass_limits'] = true;
        body['is_demo'] = true;
        body['demo_mode'] = true;
      }
      if (checkpointId != null) body['checkpoint_id'] = checkpointId;

      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.verify}'),
            headers: _baseHeaders(auth: true, token: token),
            body: jsonEncode(body),
          )
          .timeout(ApiConstants.verifyTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Verification timed out. Please retry.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// POST /verify/pre-check
  /// Fast real-time quality check: lighting, single face detection, centering, and frontal pose.
  Future<ApiResponse> preCheckFace(String base64Image) async {
    try {
      final token = await _getToken();
      final body = {'frame': base64Image};
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/verify/pre-check'),
            headers: _baseHeaders(auth: token != null, token: token),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 4));

      return _parse(response);
    } catch (e) {
      return ApiResponse.error('Pre-check error: $e');
    }
  }

  /// PATCH /complete_setup
  Future<ApiResponse> completeSetup({
    required String fullName,
    required String email,
    required String department,
    required String role,
    required String phoneNo,
    required String newPassword,
    String? profilePicBase64,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final body = {
        'full_name': fullName,
        'email': email,
        'department': department,
        'role': role,
        'phone_no': phoneNo,
        'new_password': newPassword,
      };
      if (profilePicBase64 != null) {
        body['profile_pic'] = profilePicBase64;
      }

      final response = await http
          .patch(
            Uri.parse('${ApiConstants.baseUrl}/complete_setup'),
            headers: _baseHeaders(auth: true, token: token),
            body: jsonEncode(body),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// PATCH /profile/update
  Future<ApiResponse> updateProfile({
    String? email,
    String? phoneNo,
    String? password,
    String? profilePicBase64,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final body = <String, dynamic>{};
      if (email != null) body['email'] = email;
      if (phoneNo != null) body['phone_no'] = phoneNo;
      if (password != null) body['password'] = password;
      if (profilePicBase64 != null) body['profile_pic'] = profilePicBase64;

      final response = await http
          .patch(
            Uri.parse('${ApiConstants.baseUrl}/profile/update'),
            headers: _baseHeaders(auth: true, token: token),
            body: jsonEncode(body),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// GET /attendance
  Future<ApiResponse> getAttendance() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.attendance}'),
            headers: _baseHeaders(auth: true, token: token),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// GET /attendance/stats
  Future<ApiResponse> getAttendanceStats() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/attendance/stats'),
            headers: _baseHeaders(auth: true, token: token),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// GET /checkpoints/mine
  Future<ApiResponse> getMyCheckpoints() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/checkpoints/mine'),
            headers: _baseHeaders(auth: true, token: token),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// GET /holidays
  Future<ApiResponse> getUpcomingHolidays() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/holidays'),
            headers: _baseHeaders(auth: true, token: token),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// GET /me — fetches the current teacher's latest profile from the server
  Future<ApiResponse> fetchMe() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');
      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/me'),
            headers: _baseHeaders(auth: true, token: token),
          )
          .timeout(ApiConstants.connectTimeout);
      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  /// POST /reregister-face — submit new face scan when admin has granted permission
  Future<ApiResponse> reregisterFace(String imageBase64) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse.error('Not authenticated');

      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}/reregister-face'),
            headers: _baseHeaders(auth: true, token: token),
            body: jsonEncode({'image': imageBase64}),
          )
          .timeout(const Duration(seconds: 90)); // InsightFace can be slow

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  Future<ApiResponse> getSettings() async {
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}/settings'),
            headers: _baseHeaders(),
          )
          .timeout(ApiConstants.connectTimeout);

      return _parse(response);
    } on SocketException {
      return ApiResponse.error('No internet connection');
    } on TimeoutException {
      return ApiResponse.error('Server timeout. Please try again.');
    } catch (e) {
      return ApiResponse.error('Unexpected error: $e');
    }
  }

  ApiResponse _parse(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse.success(body);
      } else {
        final error = body['error'] ?? body['reason'] ?? 'Server error ${response.statusCode}';
        return ApiResponse.error(error.toString());
      }
    } catch (_) {
      // If parsing fails, it's likely an HTML error page or tunnel error (e.g. 530/502/404)
      if (response.statusCode == 530 || response.body.contains('1033')) {
        return ApiResponse.error(
          'Tunnel offline (530/1033). Tap the server icon (top-right) to switch to your local server URL.',
        );
      }
      final preview = response.body.length > 100 ? response.body.substring(0, 100) : response.body;
      return ApiResponse.error('Invalid server response (${response.statusCode}): $preview');
    }
  }

Future<ApiResponse> applyLeave({
    required String startDate,
    required String endDate,
    required bool isHalfDay,
    required String leaveType,
    String? reason,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse._(success: false, errorMessage: 'No token');

      final response = await http.post(
        Uri.parse('${ApiConstants.baseUrl}/leaves'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'start_date': startDate,
          'end_date': endDate,
          'is_half_day': isHalfDay,
          'leave_type': leaveType,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        }),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 201 || response.statusCode == 200) {
        return ApiResponse._(success: true, errorMessage: data['message'] ?? 'Leave applied successfully', data: data);
      } else {
        return ApiResponse._(success: false, errorMessage: data['error'] ?? 'Failed to apply leave');
      }
    } catch (e) {
      return ApiResponse._(success: false, errorMessage: 'Network error: $e');
    }
  }

  Future<ApiResponse> getMyLeaves() async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse._(success: false, errorMessage: 'No token');

      final response = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/leaves'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return ApiResponse._(success: true, data: data);
      } else {
        return ApiResponse._(success: false, errorMessage: 'Failed to load leaves');
      }
    } catch (e) {
      return ApiResponse._(success: false, errorMessage: 'Network error: $e');
    }
  }

  Future<ApiResponse> deleteLeaveRequest(String id) async {
    try {
      final token = await _getToken();
      if (token == null) return ApiResponse._(success: false, errorMessage: 'No token');

      final response = await http.delete(
        Uri.parse('${ApiConstants.baseUrl}/leaves/$id'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        return ApiResponse._(success: true, errorMessage: data['message'] ?? 'Deleted', data: data);
      } else {
        return ApiResponse._(success: false, errorMessage: data['reason'] ?? data['error'] ?? 'Failed to delete');
      }
    } catch (e) {
      return ApiResponse._(success: false, errorMessage: 'Network error: $e');
    }
  }

}

class ApiResponse {
  final bool success;
  final Map<String, dynamic>? data;
  final String? errorMessage;

  const ApiResponse._({required this.success, this.data, this.errorMessage});

  factory ApiResponse.success(Map<String, dynamic> data) =>
      ApiResponse._(success: true, data: data);

  factory ApiResponse.error(String message) =>
      ApiResponse._(success: false, errorMessage: message);
}
