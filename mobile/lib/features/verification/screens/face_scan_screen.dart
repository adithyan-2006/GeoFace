import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

import '../providers/verification_provider.dart';
import '../services/face_scan_service.dart';

class FaceScanScreen extends StatefulWidget {
  const FaceScanScreen({super.key});

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen>
    with TickerProviderStateMixin {
  late AnimationController _scanLineController;
  late AnimationController _pulseController;
  late AnimationController _checkController;

  final FaceScanService _faceService = FaceScanService();
  FaceScanStatus _scanStatus = const FaceScanStatus();
  Timer? _analysisTimer;

  bool _cameraReady = false;
  bool _hasShownResult = false;
  bool _isCapturing = false;
  bool _isFrameAnalyzing = false;

  @override
  void initState() {
    super.initState();
    _scanLineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        final provider = context.read<VerificationProvider>();
        provider.reset();
        if (provider.history.isEmpty) {
          await provider.fetchHistory();
        }
        if (!mounted) return;
        _checkController.forward();
        // Camera opens live viewfinder in circle immediately, and starts live quality check
        await provider.initCamera();
        if (mounted) {
          setState(() => _cameraReady = true);
          _startRealTimeAnalysis();
        }
      }
    });
  }

  @override
  void dispose() {
    _stopRealTimeAnalysis();
    _scanLineController.dispose();
    _pulseController.dispose();
    _checkController.dispose();
    _faceService.dispose();
    context.read<VerificationProvider>().disposeCamera();
    super.dispose();
  }

  void _startRealTimeAnalysis() {
    final provider = context.read<VerificationProvider>();
    final cam = provider.cameraController;
    if (cam == null || !cam.value.isInitialized) return;

    _faceService.init();
    _faceService.reset();

    _stopRealTimeAnalysis();
    _analysisTimer = Timer.periodic(const Duration(milliseconds: 600), (_) async {
      if (!mounted || provider.isBusy || _isCapturing) return;
      if (_isFrameAnalyzing) return;
      _isFrameAnalyzing = true;

      try {
        final currentCam = provider.cameraController;
        if (currentCam != null && currentCam.value.isInitialized && !_isCapturing) {
          if (kIsWeb) {
            final xFile = await currentCam.takePicture();
            if (!mounted || _isCapturing || provider.isBusy) return;
            final bytes = await xFile.readAsBytes();
            final b64 = base64Encode(bytes);
            final status = await _faceService.analyzeWebBase64(b64);
            if (mounted && !_isCapturing) {
              setState(() => _scanStatus = status);
            }
          } else {
            if (!currentCam.value.isStreamingImages) {
              await currentCam.startImageStream((image) async {
                await currentCam.stopImageStream();
                if (!mounted || _isCapturing) return;
                final desc = provider.cameraDescription;
                if (desc == null) return;
                final status = await _faceService.analyze(image, desc);
                if (mounted && !_isCapturing) {
                  setState(() => _scanStatus = status);
                }
              });
            }
          }
        }
      } catch (e) {
        debugPrint('[LiveFaceAnalysis] $e');
      } finally {
        _isFrameAnalyzing = false;
      }
    });
  }

  void _stopRealTimeAnalysis() {
    _analysisTimer?.cancel();
    _analysisTimer = null;
    final cam = context.read<VerificationProvider>().cameraController;
    try {
      if (cam != null && cam.value.isStreamingImages) {
        cam.stopImageStream();
      }
    } catch (_) {}
    if (mounted) setState(() => _scanStatus = const FaceScanStatus());
  }

  Future<void> _onStartScan() async {
    if (_hasShownResult || _isCapturing) return;
    final provider = context.read<VerificationProvider>();

    final isDemo = provider.isDemoMode || provider.bypassLimits;
    final isAbsentToday = provider.isAbsentToday || provider.nextAction == 'absent';
    final isAbsentLocked = !isDemo &&
        (isAbsentToday ||
            (provider.isTooLate() &&
                provider.nextAction != 'check_out' &&
                provider.nextAction != 'completed'));
    final isEarlyLocked = !isDemo &&
        !isAbsentToday &&
        provider.isTooEarly() &&
        provider.nextAction != 'check_out' &&
        provider.nextAction != 'completed';
    final isCompleted = !isDemo &&
        (provider.isCompletedToday || provider.nextAction == 'completed' || isAbsentToday);

    if (!isDemo) {
      if (isAbsentLocked || isCompleted) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            isAbsentLocked
                ? "Shift Closed — You are marked Absent for today."
                : "Shift Completed for today.",
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          duration: const Duration(seconds: 3),
        ));
        return;
      }

      if (isEarlyLocked) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text(
            "Too early to check in. Please wait until 20 mins before class.",
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          duration: const Duration(seconds: 3),
        ));
        return;
      }
    }

    // Safety gate: Check if face is detected in camera view
    if (!_scanStatus.faceDetected) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Row(
          children: [
            Icon(Icons.face_retouching_natural_outlined, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                "No face detected in camera view. Please align your face inside the circle.",
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFF59E0B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        duration: const Duration(seconds: 3),
      ));
      return;
    }

    setState(() => _isCapturing = true);
    _stopRealTimeAnalysis();
    _analysisTimer = null;

    _beginCapture(provider);
  }

  Future<void> _beginCapture(VerificationProvider provider) async {
    _scanLineController.repeat(reverse: true);
    _pulseController.repeat(reverse: true);

    try {
      await provider.startVerification();
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }

    if (!mounted) return;

    _scanLineController.stop();
    _pulseController.stop();

    if (provider.result?.contactSupport != null) {
      _hasShownResult = true;
      if (!mounted) return;
      _showSupportDialog(provider.result!.contactSupport!,
          message: 'You have exceeded the maximum attempts. Please reach out to our team:');
    } else {
      final isSuccess = provider.status == VerificationStatus.success;
      final msg = provider.statusMessage.isNotEmpty
          ? provider.statusMessage
          : (isSuccess ? "Verification successful!" : "Verification failed.");

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              isSuccess ? Icons.check_circle_rounded : Icons.cancel_outlined,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.0,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: isSuccess ? const Color(0xFF10B981) : const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        duration: const Duration(seconds: 4),
      ));

      if (isSuccess && mounted) {
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.pop(context);
      } else if (!isSuccess && mounted) {
        // Resume live camera and quality stream
        await provider.initCamera();
        if (mounted) {
          setState(() => _cameraReady = true);
          _startRealTimeAnalysis();
        }
      }
    }
  }

  void _showSupportDialog(Map<String, dynamic> contact, {String? message}) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF121212),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        title: const Row(children: [
          Icon(Icons.contact_support_outlined, color: Color(0xFF7C3AED)),
          SizedBox(width: 10),
          Text('Contact Support',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message ?? 'Please reach out to our team for assistance:',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7))),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.phone, color: Color(0xFF7C3AED)),
                  title: Text(contact['phone'] ?? '8089602280',
                      style: const TextStyle(color: Colors.white)),
                  dense: true,
                  onTap: () {
                    final phone = contact['phone'] ?? '8089602280';
                    launchUrl(Uri.parse('tel:$phone'));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.email, color: Color(0xFF7C3AED)),
                  title: Text(contact['email'] ?? 'shanifshaz546@gmail.com',
                      style: const TextStyle(color: Colors.white)),
                  dense: true,
                  onTap: () {
                    final email = contact['email'] ?? 'shanifshaz546@gmail.com';
                    launchUrl(Uri.parse('mailto:$email'));
                  },
                ),
              ]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close', style: TextStyle(color: Color(0xFF7C3AED))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VerificationProvider>();
    final isRecording = provider.status == VerificationStatus.recording;
    final isUploading = provider.status == VerificationStatus.uploading;
    final isSuccess = provider.status == VerificationStatus.success;
    final isDemo = provider.isDemoMode || provider.bypassLimits;
    final isAbsentToday = provider.isAbsentToday || provider.nextAction == 'absent';
    final isAbsentLocked = !isDemo &&
        (isAbsentToday ||
            (provider.isTooLate() &&
                provider.nextAction != 'check_out' &&
                provider.nextAction != 'completed'));
    final isEarlyLocked = !isDemo &&
        !isAbsentToday &&
        provider.isTooEarly() &&
        provider.nextAction != 'check_out' &&
        provider.nextAction != 'completed';
    final isCompleted = !isDemo &&
        (provider.isCompletedToday || provider.nextAction == 'completed' || isAbsentToday);

    final modeLabel = (provider.isDemoMode || provider.bypassLimits)
        ? 'Demo Scan'
        : (isAbsentLocked
            ? 'Shift Closed (Absent)'
            : isCompleted
                ? 'Completed Today'
                : isEarlyLocked 
                    ? 'Check In Locked' 
                    : (provider.nextAction == 'check_in' ? 'Check In Mode' : 'Check Out Mode'));
    final modeColor = (provider.isDemoMode || provider.bypassLimits)
        ? const Color(0xFF8B5CF6)
        : (isAbsentLocked
            ? const Color(0xFFEF4444)
            : isCompleted
                ? const Color(0xFF10B981)
                : isEarlyLocked
                    ? const Color(0xFF9CA3AF)
                    : (provider.nextAction == 'check_in'
                        ? const Color(0xFF7C3AED)
                        : const Color(0xFFEF4444)));

    final lastScan = provider.history.isNotEmpty
        ? 'Today, ${DateFormat('hh:mm a').format(provider.history.first.timestamp.toLocal())}'
        : 'No scans today';

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D14),
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white70, size: 16),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: modeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: modeColor.withValues(alpha: 0.4), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isCompleted) Icon(Icons.check_circle, color: modeColor, size: 14),
                        if (isCompleted) const SizedBox(width: 6),
                        Text(modeLabel,
                            style: TextStyle(
                                color: modeColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            Expanded(
              child: Column(
                children: [
                  _buildScannerCircle(provider, isRecording, isSuccess, isAbsentLocked, isCompleted),
                  const SizedBox(height: 18),
                  _buildStatusPill(provider, isRecording, isUploading, isSuccess, isAbsentLocked, isEarlyLocked, isCompleted),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildChecklist(_cameraReady),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildScanButton(
                        provider, isRecording, isUploading, isAbsentLocked, isEarlyLocked, isCompleted),
                  ),
                  const SizedBox(height: 14),
                  _buildFooter(lastScan),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Scanner Circle (280px) ────────────────────────────────────────────────
  Widget _buildScannerCircle(VerificationProvider provider,
      bool isRecording, bool isSuccess, bool isAbsentLocked, bool isCompleted) {
    final isFailure = provider.status == VerificationStatus.failure;
    final circleBorderColor = isSuccess
        ? const Color(0xFF10B981)
        : isFailure
            ? const Color(0xFFEF4444)
            : isAbsentLocked
                ? const Color(0xFFEF4444)
                : isCompleted
                    ? const Color(0xFF10B981)
                    : const Color(0xFF7C3AED);

    return SizedBox(
      width: 280, height: 280,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isRecording)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (ctx, _) => Container(
                width: 280, height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED)
                          .withValues(alpha: 0.25 * _pulseController.value),
                      blurRadius: 35 + 15 * _pulseController.value,
                      spreadRadius: 5 + 4 * _pulseController.value,
                    ),
                  ],
                ),
              ),
            ),
          Container(
                width: 260, height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: circleBorderColor,
                    width: 3,
                  ),
                ),
                child: ClipOval(
                  child: Stack(
                    children: [
                      if (_cameraReady &&
                          provider.cameraController != null &&
                          provider.cameraController!.value.isInitialized)
                        Builder(builder: (ctx) {
                          double ratio = provider.cameraController!.value.aspectRatio;
                          if (MediaQuery.of(ctx).size.height >
                                  MediaQuery.of(ctx).size.width && ratio > 1.0) {
                            ratio = 1.0 / ratio;
                          }
                          return SizedBox.expand(
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: 100 * ratio, height: 100,
                                child: CameraPreview(provider.cameraController!),
                              ),
                            ),
                          );
                        })
                      else if (isSuccess)
                        const ColoredBox(color: Color(0xFF0D2818),
                          child: Center(child: Icon(Icons.check_circle,
                              color: Color(0xFF10B981), size: 100)))
                      else if (isFailure)
                        const ColoredBox(color: Color(0xFF2D0D0D),
                          child: Center(child: Icon(Icons.cancel,
                              color: Color(0xFFEF4444), size: 100)))
                      else if (isAbsentLocked)
                        ColoredBox(
                          color: const Color(0xFF1F1115),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.event_busy_rounded,
                                    color: Color(0xFFEF4444), size: 68),
                                const SizedBox(height: 12),
                                const Text(
                                  'Shift Closed',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Marked Absent Today',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (isCompleted)
                        ColoredBox(
                          color: const Color(0xFF0D1F17),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.check_circle_rounded,
                                    color: Color(0xFF10B981), size: 68),
                                const SizedBox(height: 12),
                                const Text(
                                  'Completed Today',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Shift Finished',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ColoredBox(
                          color: Colors.black,
                          child: SizedBox.expand(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Image.asset(
                                  'assets/images/geoface_logo.png',
                                  width: 140,
                                  height: 140,
                                  fit: BoxFit.contain,
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                                  ),
                                  child: Text(
                                    'Attempt ${provider.currentAttempts}/${provider.maxAttempts}',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.6),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      ..._buildCorners(),

                      if (isRecording && _cameraReady)
                        AnimatedBuilder(
                          animation: _scanLineController,
                          builder: (ctx, _) => Positioned(
                            top: _scanLineController.value * 255,
                            left: 0, right: 0,
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [
                                  const Color(0xFF7C3AED).withValues(alpha: 0.0),
                                  const Color(0xFF7C3AED),
                                  const Color(0xFFA855F7),
                                  const Color(0xFF7C3AED),
                                  const Color(0xFF7C3AED).withValues(alpha: 0.0),
                                ]),
                                boxShadow: [BoxShadow(
                                  color: const Color(0xFF7C3AED).withValues(alpha: 0.8),
                                  blurRadius: 10, spreadRadius: 1,
                                )],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
  }

  List<Widget> _buildCorners() {
    const color = Color(0xFF7C3AED);
    const sz = 28.0, st = 3.0, off = 20.0;
    return [
      Positioned(top: off, left: off,
          child: CustomPaint(painter: _CornerPainter(color, sz, st, CornerPos.topLeft))),
      Positioned(top: off, right: off,
          child: CustomPaint(painter: _CornerPainter(color, sz, st, CornerPos.topRight))),
      Positioned(bottom: off, left: off,
          child: CustomPaint(painter: _CornerPainter(color, sz, st, CornerPos.bottomLeft))),
      Positioned(bottom: off, right: off,
          child: CustomPaint(painter: _CornerPainter(color, sz, st, CornerPos.bottomRight))),
    ];
  }

  // ── Status Pill ───────────────────────────────────────────────────────────
  Widget _buildStatusPill(
      VerificationProvider provider,
      bool isRecording,
      bool isUploading,
      bool isSuccess,
      bool isAbsentLocked,
      bool isEarlyLocked,
      bool isCompleted) {
    String text;
    IconData icon;
    Color color;

    if (isAbsentLocked) {
      text = 'Shift Closed — Marked Absent';
      icon = Icons.block_rounded;
      color = const Color(0xFFEF4444);
    } else if (isCompleted) {
      text = 'Shift Completed for Today';
      icon = Icons.check_circle_rounded;
      color = const Color(0xFF10B981);
    } else if (isEarlyLocked) {
      text = 'Too Early to Check In';
      icon = Icons.lock_clock_rounded;
      color = const Color(0xFF9CA3AF);
    } else if (isSuccess) {
      text = 'Attendance Verified ✓';
      icon = Icons.check_circle_rounded;
      color = const Color(0xFF10B981);
    } else if (isUploading) {
      text = 'Verifying with server…';
      icon = Icons.cloud_upload_outlined;
      color = const Color(0xFF8B5CF6);
    } else if (isRecording || _isCapturing) {
      text = 'Capturing facial frames…';
      icon = Icons.camera_alt_outlined;
      color = const Color(0xFF7C3AED);
    } else if (_scanStatus.allGood) {
      final isDemo = provider.isDemoMode || provider.bypassLimits;
      text = isDemo ? 'Face aligned ✓ Ready for Demo Scan' : 'Face aligned ✓ Ready to Scan';
      icon = Icons.check_circle_outline_rounded;
      color = const Color(0xFF10B981);
    } else if (!_scanStatus.faceDetected) {
      text = 'Position face inside the circle';
      icon = Icons.face_retouching_natural;
      color = const Color(0xFFF59E0B);
    } else if (!_scanStatus.goodLighting) {
      text = 'Too dark — move to brighter area';
      icon = Icons.wb_sunny_rounded;
      color = const Color(0xFFF59E0B);
    } else if (!_scanStatus.faceCentered) {
      text = 'Center face in circle';
      icon = Icons.center_focus_strong_rounded;
      color = const Color(0xFFF59E0B);
    } else {
      final isDemo = provider.isDemoMode || provider.bypassLimits;
      text = _scanStatus.hint ?? (isDemo ? 'Ready · Tap Demo Scan below' : 'Ready · Tap to Scan');
      icon = Icons.camera_alt_rounded;
      color = const Color(0xFF8B5CF6);
    }

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final p = (isRecording || _isCapturing || (_cameraReady && _scanStatus.allGood))
            ? _pulseController.value
            : 0.0;
        return Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12 + 0.06 * p),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35 + 0.2 * p)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Checklist (real-time status) ──────────────────────────────────────────
  Widget _buildChecklist(bool isScanning) {
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Column(
            children: [
              _buildCheckRow(
                icon: Icons.face_retouching_natural_outlined,
                label: 'Face detected',
                sublabel: _scanStatus.hint ?? 'Position your full face in the circle',
                ok: _cameraReady ? _scanStatus.faceDetected : null,
                index: 0,
                isLast: false,
              ),
              _buildCheckRow(
                icon: Icons.wb_sunny_outlined,
                label: 'Good lighting',
                sublabel: 'Move to a brighter, evenly-lit area',
                ok: _cameraReady ? _scanStatus.goodLighting : null,
                index: 1,
                isLast: false,
              ),
              _buildCheckRow(
                icon: Icons.person_outline_rounded,
                label: 'Face centered',
                sublabel: 'Keep your face centred in circle',
                ok: _cameraReady ? _scanStatus.faceCentered : null,
                index: 2,
                isLast: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCheckRow({
    required IconData icon,
    required String label,
    required String sublabel,
    required bool? ok, // null = idle, true = good, false = warning
    required int index,
    required bool isLast,
  }) {
    Color iconBg, iconColor, statusColor;
    IconData statusIcon;

    if (ok == null) {
      // Idle state
      iconBg = const Color(0xFF7C3AED).withValues(alpha: 0.12);
      iconColor = const Color(0xFF7C3AED).withValues(alpha: 0.6);
      statusColor = Colors.white24;
      statusIcon = Icons.radio_button_unchecked_rounded;
    } else if (ok) {
      iconBg = const Color(0xFF10B981).withValues(alpha: 0.14);
      iconColor = const Color(0xFF10B981);
      statusColor = const Color(0xFF10B981);
      statusIcon = Icons.check_circle_rounded;
    } else {
      iconBg = const Color(0xFFF59E0B).withValues(alpha: 0.12);
      iconColor = const Color(0xFFF59E0B);
      statusColor = const Color(0xFFF59E0B);
      statusIcon = Icons.warning_amber_rounded;
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Icon box
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              // Labels
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600,
                            color: Colors.white)),
                    if (ok == false)
                      Text(sublabel,
                          style: TextStyle(fontSize: 11,
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.8))),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Status indicator
              if (ok != null)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    key: ValueKey(ok),
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: statusColor.withValues(alpha: 0.3)),
                    ),
                    child: Icon(statusIcon, color: statusColor, size: 18),
                  ),
                ),
            ],
          ),
        ),
        if (!isLast)
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.05),
              indent: 14, endIndent: 14),
      ],
    );
  }

  // ── Scan Button ───────────────────────────────────────────────────────────
  Widget _buildScanButton(VerificationProvider provider, bool isRecording,
      bool isUploading, bool isAbsentLocked, bool isEarlyLocked, bool isCompleted) {
    final isScanning = _isCapturing || isRecording || isUploading;
    final isDemo = provider.isDemoMode || provider.bypassLimits;
    final canTap = isDemo ? !isScanning : (!isRecording && !isUploading && !isAbsentLocked && !isEarlyLocked && !isCompleted && !_isCapturing);
    Color btnColor; String btnText; IconData btnIcon;

    if (isDemo) {
      btnColor = const Color(0xFF7C3AED);
      btnText = isScanning ? 'Scanning...' : 'Demo Scan';
      btnIcon = isScanning ? Icons.hourglass_top_rounded : Icons.camera_alt_rounded;
    } else if (isAbsentLocked) {
      btnColor = const Color(0xFFEF4444);
      btnText = 'Absent — Shift Closed for Today';
      btnIcon = Icons.block_rounded;
    } else if (isEarlyLocked) {
      btnColor = const Color(0xFF6B7280);
      btnText = 'Too Early to Scan';
      btnIcon = Icons.lock_clock;
    } else if (isCompleted) {
      btnColor = const Color(0xFF10B981);
      btnText = 'Completed for Today';
      btnIcon = Icons.check_circle_outline_rounded;
    } else if (_isCapturing || isRecording || isUploading) {
      btnColor = const Color(0xFFF59E0B);
      btnText = 'Position your face...';
      btnIcon = Icons.face_retouching_natural;
    } else if (isRecording || isUploading) {
      btnColor = const Color(0xFF7C3AED);
      btnText = isRecording ? 'Capturing...' : 'Processing...';
      btnIcon = Icons.hourglass_top_rounded;
    } else {
      btnColor = const Color(0xFF7C3AED);
      btnText = provider.nextAction == 'check_in' ? 'Start Check-In Scan' : 'Start Check-Out Scan';
      btnIcon = Icons.camera_alt_rounded;
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canTap ? _onStartScan : null,
        icon: Icon(btnIcon, color: Colors.white, size: 20),
        label: Text(btnText,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                color: Colors.white)),
        style: ElevatedButton.styleFrom(
          backgroundColor: canTap ? btnColor : btnColor.withValues(alpha: 0.4),
          disabledBackgroundColor: btnColor.withValues(alpha: 0.3),
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: canTap ? 6 : 0,
          shadowColor: const Color(0xFF7C3AED).withValues(alpha: 0.5),
        ),
      ),
    );
  }

  // ── Footer ────────────────────────────────────────────────────────────────
  Widget _buildFooter(String lastScan) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        Expanded(child: _footerTile(
          Icons.shield_outlined, const Color(0xFF7C3AED),
          'Secure & Encrypted', 'Your data is protected',
        )),
        const SizedBox(width: 10),
        Expanded(child: _footerTile(
          Icons.access_time_rounded, const Color(0xFF7C3AED),
          'Last Scan', lastScan,
        )),
      ]),
    );
  }

  Widget _footerTile(IconData icon, Color color, String title, String sub) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(children: [
        Icon(icon, color: color.withValues(alpha: 0.7), size: 16),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 11,
              fontWeight: FontWeight.w600, color: Colors.white70)),
          Text(sub, style: TextStyle(fontSize: 10,
              color: Colors.white.withValues(alpha: 0.4))),
        ]),
      ]),
    );
  }
}

// ─── Painters ─────────────────────────────────────────────────────────────────
enum CornerPos { topLeft, topRight, bottomLeft, bottomRight }

class _CornerPainter extends CustomPainter {
  final Color color; final double size, stroke; final CornerPos pos;
  _CornerPainter(this.color, this.size, this.stroke, this.pos);

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final paint = Paint()
      ..color = color ..strokeWidth = stroke
      ..style = PaintingStyle.stroke ..strokeCap = StrokeCap.round;
    final path = Path();
    switch (pos) {
      case CornerPos.topLeft:
        path.moveTo(size, 0); path.lineTo(0, 0); path.lineTo(0, size);
        break;
      case CornerPos.topRight:
        path.moveTo(0, 0); path.lineTo(size, 0); path.lineTo(size, size);
        break;
      case CornerPos.bottomLeft:
        path.moveTo(0, 0); path.lineTo(0, size); path.lineTo(size, size);
        break;
      case CornerPos.bottomRight:
        path.moveTo(0, size); path.lineTo(size, size); path.lineTo(size, 0);
        break;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
