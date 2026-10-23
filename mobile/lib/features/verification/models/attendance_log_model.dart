/// Model for verification history logs
class AttendanceLogModel {
  final String id;
  final String teacherId;
  final String? teacherName;
  final DateTime timestamp;
  final double? latitude;
  final double? longitude;
  final String status;
  final String statusDisplay; // Added
  final String reason;
  final int? framesCount;
  final String? failureStage;
  final String? actionType;
  final String attendanceMark;

  const AttendanceLogModel({
    required this.id,
    required this.teacherId,
    this.teacherName,
    required this.timestamp,
    this.latitude,
    this.longitude,
    required this.status,
    required this.statusDisplay, // Added
    required this.reason,
    this.framesCount,
    this.failureStage,
    this.actionType,
    this.attendanceMark = 'present',
  });

  bool get isSuccess => status.toLowerCase() == 'success';
  bool get isFailure => !isSuccess;

  bool get isAbsent =>
      attendanceMark.toLowerCase() == 'absent' ||
      statusDisplay.toUpperCase() == 'ABSENT' ||
      failureStage == 'auto_absent';

  bool get isAutoAbsent =>
      isAbsent &&
      (failureStage == 'auto_absent' ||
          reason.toLowerCase().contains('auto-marked') ||
          reason.toLowerCase().contains('auto'));

  bool get isLeave =>
      attendanceMark.toLowerCase() == 'leave' ||
      statusDisplay.toUpperCase() == 'LEAVE';

  bool get isHalfDay =>
      attendanceMark.toLowerCase() == 'half_day' ||
      statusDisplay.toUpperCase() == 'HALF DAY';

  bool get isCheckOut => actionType == 'check_out';
  bool get isCheckIn => !isCheckOut;

  factory AttendanceLogModel.fromJson(Map<String, dynamic> json) {
    return AttendanceLogModel(
      id: json['id'] as String? ?? '',
      teacherId: json['teacher_id'] as String? ?? '',
      teacherName: json['teacher_name'] as String?,
      timestamp: DateTime.parse((json['timestamp'] as String? ?? DateTime.now().toIso8601String()).replaceAll('+00:00Z', 'Z')).toLocal(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      status: json['status'] as String? ?? 'failure',
      statusDisplay: json['status_display'] as String? ?? (json['status']?.toString().toUpperCase() ?? 'FAILURE'),
      reason: json['reason'] as String? ?? 'Unknown error',
      framesCount: json['frames_count'] as int?,
      failureStage: json['failure_stage'] as String?,
      actionType: json['action_type'] as String?,
      attendanceMark: json['attendance_mark'] as String? ?? 'present',
    );
  }
}
