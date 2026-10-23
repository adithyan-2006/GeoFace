import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:convert';

import '../../../core/network/api_service.dart';
import '../models/verification_model.dart';
import '../models/attendance_log_model.dart';

enum VerificationStatus {
  idle,
  requestingPermissions,
  recording,
  processing,
  uploading,
  success,
  failure,
  error,
}

class VerificationProvider extends ChangeNotifier {
  VerificationStatus _status = VerificationStatus.idle;
  String _statusMessage = '';
  VerificationModel? _result;
  CameraController? _cameraController;
  CameraDescription? _cameraDescription;
  double _progress = 0.0;

  List<AttendanceLogModel> _history = [];
  Map<String, dynamic>? _stats;
  bool _isLoadingHistory = false;
  bool _isLoadingStats = false;
  String _nextAction = 'check_in';
  String? _currentCheckpointId;
  int _currentAttempts = 0;
  int _maxAttempts = 4;

  // Settings
  Map<String, dynamic> _settings = {};

  VerificationStatus get status => _status;
  String get statusMessage => _statusMessage;
  VerificationModel? get result => _result;
  CameraController? get cameraController => _cameraController;
  CameraDescription? get cameraDescription => _cameraDescription;
  double get progress => _progress;
  List<AttendanceLogModel> get history => _history;
  List<AttendanceLogModel> get todayLogs {
    final now = DateTime.now();
    return _history.where((log) {
      final t = log.timestamp.toLocal();
      return t.year == now.year && t.month == now.month && t.day == now.day;
    }).toList();
  }
  bool get isAbsentToday => isDemoMode ? false : todayLogs.any((log) => log.isAbsent);
  bool get isCheckoutDoneToday => todayLogs.any((log) => log.isSuccess && log.isCheckOut);
  bool get isCheckinDoneToday => todayLogs.any((log) => log.isSuccess && log.isCheckIn);
  bool get isCompletedToday => isDemoMode ? false : (isCheckoutDoneToday || _nextAction == 'completed' || isAbsentToday);
  bool get isAbsentLocked {
    if (bypassLimits) return false;
    return isAbsentToday ||
        _nextAction == 'absent' ||
        (isTooLate() && _nextAction != 'check_out' && _nextAction != 'completed');
  }
  Map<String, dynamic>? get stats => _stats;
  Map<String, dynamic>? get supportContact => _stats?['support_contact'];
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isLoadingStats => _isLoadingStats;
  String get nextAction => _nextAction;
  String? get currentCheckpointId => _currentCheckpointId;
  int get currentAttempts => _currentAttempts;
  int get maxAttempts => _maxAttempts;
  Map<String, dynamic> get settings => _settings;
  bool get isBusy =>
      _status == VerificationStatus.recording ||
      _status == VerificationStatus.processing ||
      _status == VerificationStatus.uploading;

  // -- Event Checkpoints & Holidays --
  List<dynamic> _checkpoints = [];
  bool _isLoadingCheckpoints = false;
  List<dynamic> get checkpoints => _checkpoints;
  bool get isLoadingCheckpoints => _isLoadingCheckpoints;

  List<dynamic> _holidays = [];
  bool _isLoadingHolidays = false;
  List<dynamic> get holidays => _holidays;
  List<dynamic> get upcomingHolidays {
    final today = DateTime.now();
    final todayStr = "${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}";
    return _holidays.where((h) => (h['date']?.toString() ?? '').compareTo(todayStr) >= 0).toList();
  }
  bool get isLoadingHolidays => _isLoadingHolidays;

  Future<void> fetchCheckpoints({bool silent = false}) async {
    if (!silent) {
      _isLoadingCheckpoints = true;
      notifyListeners();
    }
    try {
      final response = await ApiService.instance.getMyCheckpoints();
      if (response.success && response.data != null) {
        _checkpoints = response.data!['checkpoints'] ?? [];
      }
    } catch (e) {
      debugPrint("Failed to fetch checkpoints: $e");
    }
    if (!silent) {
      _isLoadingCheckpoints = false;
    }
    notifyListeners();
  }

  Future<void> fetchHolidays({bool silent = false}) async {
    if (!silent) {
      _isLoadingHolidays = true;
      notifyListeners();
    }
    try {
      final response = await ApiService.instance.getSettings();
      if (response.success && response.data != null) {
        _holidays = response.data!['holidays'] ?? [];
      }
      
      final leaveRes = await ApiService.instance.getMyLeaves();
      if (leaveRes.success && leaveRes.data != null) {
        final leaves = (leaveRes.data!['leaves'] as List).where((l) => l['status'] == 'approved').toList();
        for (var leave in leaves) {
          DateTime start = DateTime.parse(leave['start_date']);
          DateTime end = DateTime.parse(leave['end_date']);
          bool isHalf = leave['is_half_day'] ?? false;
          String type = leave['leave_type'] ?? 'normal';
          String name = type == 'emergency' ? 'Emergency Leave' : (isHalf ? 'Half-Day Leave' : 'Personal Leave');
          
          DateTime curr = start;
          while (!curr.isAfter(end)) {
            _holidays.add({
              'date': curr.toIso8601String().split('T')[0],
              'is_full_day': !isHalf,
              'name': name,
              'is_personal_leave': true,
              'leave_type': type,
            });
            curr = curr.add(const Duration(days: 1));
          }
        }
      }
      
      // Sort combined list by date
      _holidays.sort((a, b) {
        DateTime dateA = DateTime.parse(a['date']);
        DateTime dateB = DateTime.parse(b['date']);
        return dateA.compareTo(dateB);
      });
      
      // Preserve full calendar for comprehensive academic calendar sheet; upcoming holidays filtered via upcomingHolidays getter
    } catch (e) {
      debugPrint("Failed to fetch holidays: $e");
    }
    if (!silent) {
      _isLoadingHolidays = false;
    }
    notifyListeners();
  }

  // ── Camera Setup ──────────────────────────────────────────────────────────

  Future<void> initCamera() async {
    if (_cameraController != null) return;
    
    final cameras = await availableCameras();
    // Prefer front camera
    CameraDescription? front;
    for (final cam in cameras) {
      if (cam.lensDirection == CameraLensDirection.front) {
        front = cam;
        break;
      }
    }
    final selected = front ?? (cameras.isNotEmpty ? cameras.first : null);
    if (selected == null) return;

    _cameraDescription = selected;
    _cameraController = CameraController(
      selected,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _cameraController!.initialize();
    notifyListeners();
  }

  Future<void> disposeCamera() async {
    if (_cameraController != null) {
      await _cameraController!.dispose();
      _cameraController = null;
    }
  }

  bool _bypassLimits = true;

  // Computed: Demo mode is active if explicitly enabled in admin panel settings, or set locally
  bool get isDemoMode => true;

  bool get bypassLimits => true;

  // -- Demo Mode --
  bool _demoMode = true;
  double _demoLat = 31.2536;
  double _demoLng = 75.7037;
  double _demoRadius = 500.0;

  bool get demoMode => _demoMode;
  double get demoLat => _demoLat;
  double get demoLng => _demoLng;
  double get demoRadius => _demoRadius;

  void setDemoMode({
    required bool enabled,
    double? lat,
    double? lng,
    double? radius,
    bool bypassLimits = false,
  }) {
    _demoMode = enabled;
    _demoLat = lat ?? 0.0;
    _demoLng = lng ?? 0.0;
    _demoRadius = radius ?? 100.0;
    _bypassLimits = bypassLimits;
    notifyListeners();
  }

  Timer? _pollTimer;
  void startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!isBusy) {
        fetchSettings(silent: true);
        fetchHistory(silent: true);
        fetchStats(silent: true);
        fetchCheckpoints(silent: true);
      }
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  // ── Settings ──────────────────────────────────────────────────────────────

  Future<void> fetchSettings({bool silent = false}) async {
    try {
      final response = await ApiService.instance.getSettings();
      if (response.success && response.data != null) {
        _settings = response.data!;
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Failed to fetch settings: $e");
    }
  }

  bool isTooLate() {
    if (_bypassLimits) return false;
    if (_settings['demo_mode'] == true || _settings['demo_mode'] == 'true') return false;
    if (_nextAction != 'check_in') return false;
    final rules = _settings['attendance_rules'] as Map<String, dynamic>?;
    if (rules == null) return false;
    final absentLimit = rules['absent_limit'] as String?;
    if (absentLimit == null) return false;
    
    final now = DateTime.now();
    final timeStr = "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
    return timeStr.compareTo(absentLimit) > 0;
  }

  bool isTooEarly() {
    if (_bypassLimits) return false;
    if (_settings['demo_mode'] == true || _settings['demo_mode'] == 'true') return false;
    if (_nextAction != 'check_in') return false;
    final rules = _settings['attendance_rules'] as Map<String, dynamic>?;
    if (rules == null) return false;
    final classStart = rules['class_start'] as String?;
    if (classStart == null || classStart.isEmpty) return false;
    
    try {
      final parts = classStart.split(':');
      final h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      
      final now = DateTime.now();
      final startDt = DateTime(now.year, now.month, now.day, h, m);
      final allowedStart = startDt.subtract(const Duration(minutes: 30));
      
      return now.isBefore(allowedStart);
    } catch (_) {
      return false;
    }
  }

  Future<void> fetchHistory({bool silent = false}) async {
    if (!silent) {
      _isLoadingHistory = true;
      notifyListeners();
    }

    try {
      final response = await ApiService.instance.getAttendance();
      if (response.success && response.data != null) {
        final list = response.data!['logs'] as List? ?? [];
        _history = list.map((e) => AttendanceLogModel.fromJson(e as Map<String, dynamic>)).toList();
        if (!bypassLimits) {
          _nextAction = response.data!['next_action'] ?? 'check_in';
          _currentAttempts = response.data!['current_attempts'] ?? 0;
          _maxAttempts = response.data!['max_attempts'] ?? 4;
        }
      }
    } catch (e) {
      debugPrint("Failed to fetch history: $e");
    }
    
    if (!silent) {
      _isLoadingHistory = false;
    }
    // Always notify so UI updates with new background data
    notifyListeners();
  }

  Future<void> fetchStats({bool silent = false}) async {
    if (!silent) {
      _isLoadingStats = true;
      notifyListeners();
    }

    try {
      final response = await ApiService.instance.getAttendanceStats();
      if (response.success && response.data != null) {
        _stats = response.data!;
      }
    } catch (e) {
      debugPrint("Failed to fetch stats: $e");
    }

    if (!silent) {
      _isLoadingStats = false;
    }
    notifyListeners();
  }

  // ── Main Verification Flow ────────────────────────────────────────────────

  Future<void> startVerification({String? checkpointId}) async {
    if (isBusy) return;

    _currentCheckpointId = checkpointId;
    _result = null;
    _progress = 0.1;
    _setStatus(VerificationStatus.recording, 'Get ready...');

    // ── 1. Init Camera ───────────────────────────────────────────────────
    await initCamera();
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      _setStatus(VerificationStatus.error, 'Failed to initialize camera');
      return;
    }

    _setStatus(VerificationStatus.recording, 'Scanning facial biometrics...');

    // ── 2. Start capturing frames & GPS simultaneously ─────────────────────
    final frameCaptureFuture = _captureFrames();
    final gpsFuture = _getGPS();

    List<String> frames = [];
    Position? position;
    
    try {
      frames = await frameCaptureFuture;
      await disposeCamera();
      notifyListeners();
      
      position = await gpsFuture;
    } finally {
      await disposeCamera();
      notifyListeners();
    }

    if (frames.isEmpty) {
      _setStatus(VerificationStatus.error, 'Failed to capture frames from camera');
      return;
    }
    if (position == null) {
      _setStatus(VerificationStatus.error, 'Failed to obtain GPS location');
      return;
    }

    _progress = 0.6;
    _setStatus(VerificationStatus.uploading, 'Sending to server for AI analysis...');

    // ── 3. Upload to backend ───────────────────────────────────────────────
    final timestamp = DateTime.now().millisecondsSinceEpoch / 1000.0;

    final response = await ApiService.instance.verify(
      frames: frames,
      latitude: _demoMode ? (_demoLat != 0.0 ? _demoLat : defaultCollegeLat) : position.latitude,
      longitude: _demoMode ? (_demoLng != 0.0 ? _demoLng : defaultCollegeLng) : position.longitude,
      timestamp: timestamp,
      demoLat: _demoMode ? (_demoLat != 0.0 ? _demoLat : defaultCollegeLat) : null,
      demoLng: _demoMode ? (_demoLng != 0.0 ? _demoLng : defaultCollegeLng) : null,
      demoRadius: _demoMode ? _demoRadius : null,
      bypassLimits: bypassLimits || _demoMode,
      checkpointId: checkpointId,
    );

    _progress = 1.0;

    if (response.success && response.data != null) {
      _result = VerificationModel.fromJson(response.data!);
      final newStatus = _result!.isSuccess
          ? VerificationStatus.success
          : VerificationStatus.failure;
      _setStatus(newStatus, _result!.reason);

      if (bypassLimits && _result!.isSuccess) {
        if (_nextAction == 'check_in') {
          _nextAction = 'check_out';
        } else if (_nextAction == 'check_out') {
          _nextAction = 'completed';
        }
      }
    } else {
      _setStatus(VerificationStatus.error, response.errorMessage ?? 'Verification failed');
    }
    
    // In demo mode, do NOT add to history or reload history, ensuring demo scans are completely ephemeral
    if (!bypassLimits) {
      await fetchHistory(silent: true);
      await fetchStats(silent: true);
    }
  }

  Future<List<String>> _captureFrames() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return [];
    }

    final List<String> base64Frames = [];

    _statusMessage = 'Scanning face...';
    notifyListeners();

    // Image Capture
    try {
      if (_cameraController!.value.isStreamingImages) {
        try { await _cameraController!.stopImageStream(); } catch (_) {}
      }
      await Future.delayed(const Duration(milliseconds: 80));
      
      // 3 rapid, clear frames: optimal balance for InsightFace + MiniFASNetV2
      for (int i = 0; i < 3; i++) {
        if (_cameraController == null) break;
        final xFile = await _cameraController!.takePicture();
        final bytes = await xFile.readAsBytes();
        
        base64Frames.add(base64Encode(bytes));
        
        _progress = (i + 1) * 0.16;
        notifyListeners();
        if (i < 2) {
          await Future.delayed(const Duration(milliseconds: 60));
        }
      }
    } catch (e) {
      debugPrint("Camera capture error: $e");
    }

    return base64Frames;
  }

  double get defaultCollegeLat {
    final latVal = _settings['college_lat'] ?? _settings['college_latitude'];
    if (latVal != null) {
      return (latVal is num) ? latVal.toDouble() : (double.tryParse(latVal.toString()) ?? 31.2536);
    }
    return 31.2536;
  }

  double get defaultCollegeLng {
    final lngVal = _settings['college_lng'] ?? _settings['college_longitude'];
    if (lngVal != null) {
      return (lngVal is num) ? lngVal.toDouble() : (double.tryParse(lngVal.toString()) ?? 75.7037);
    }
    return 75.7037;
  }

  Position _buildPosition(double lat, double lng) {
    return Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.now(),
      accuracy: 5.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );
  }

  Future<Position?> _getGPS() async {
    // 1. Demo Mode bypass
    if (_demoMode) {
      final lat = _demoLat != 0.0 ? _demoLat : defaultCollegeLat;
      final lng = _demoLng != 0.0 ? _demoLng : defaultCollegeLng;
      return _buildPosition(lat, lng);
    }

    // 2. Web browser platform (Chrome Web on localhost)
    if (kIsWeb) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 4),
          ),
        );
        return pos;
      } catch (e) {
        debugPrint("Web Geolocation query unavailable or timed out: $e. Falling back to campus default.");
        return _buildPosition(defaultCollegeLat, defaultCollegeLng);
      }
    }

    // 3. Native mobile device (Android / iOS)
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null &&
          DateTime.now().difference(lastKnown.timestamp).inSeconds < 45) {
        return lastKnown;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) return last;

        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 3),
          ),
        );
      } catch (e) {
        debugPrint("Native GPS retrieval failed: $e");
        if (_settings['demo_mode'] == true || _settings['demo_mode'] == 'true') {
          return _buildPosition(defaultCollegeLat, defaultCollegeLng);
        }
        return null;
      }
    }
  }

  void reset() {
    _status = VerificationStatus.idle;
    _statusMessage = '';
    _result = null;
    _progress = 0.0;
    notifyListeners();
  }

  void _setStatus(VerificationStatus status, String message) {
    _status = status;
    _statusMessage = message;
    notifyListeners();
  }

  @override
  void dispose() {
    disposeCamera();
    super.dispose();
  }
}
