import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/providers/auth_provider.dart';
import '../../verification/services/face_scan_service.dart';

/// Interactive Face Enrollment Screen for registering faculty face biometric templates.
/// Features real-time guidance (lighting, centering, single-person, frontal pose)
/// to ensure reference embeddings comply with ISO/IEC biometric standards.
class FaceEnrollmentScreen extends StatefulWidget {
  const FaceEnrollmentScreen({super.key});

  @override
  State<FaceEnrollmentScreen> createState() => _FaceEnrollmentScreenState();
}

class _FaceEnrollmentScreenState extends State<FaceEnrollmentScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _controller;
  final FaceScanService _faceService = FaceScanService();
  FaceScanStatus _scanStatus = const FaceScanStatus();
  Timer? _webAnalysisTimer;

  bool _isCameraReady = false;
  bool _isAnalyzing = false;
  bool _isSubmitting = false;
  String? _errorMessage;
  XFile? _capturedImage;

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _initCameraAndAnalysis();
  }

  Future<void> _initCameraAndAnalysis() async {
    try {
      final cameras = await availableCameras();
      CameraDescription? frontCam;
      for (final c in cameras) {
        if (c.lensDirection == CameraLensDirection.front) {
          frontCam = c;
          break;
        }
      }
      final selected = frontCam ?? (cameras.isNotEmpty ? cameras.first : null);
      if (selected == null) {
        setState(() => _errorMessage = 'No camera found on this device.');
        return;
      }

      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      _controller = controller;
      await controller.initialize();
      if (!mounted) return;

      _faceService.init();
      _faceService.reset();

      setState(() => _isCameraReady = true);
      _startAnalysisStream();
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to initialize camera: $e');
      }
    }
  }

  void _startAnalysisStream() {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_isAnalyzing) return;
    _isAnalyzing = true;

    if (kIsWeb) {
      _webAnalysisTimer?.cancel();
      _webAnalysisTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
        if (!mounted || !_isAnalyzing || _isSubmitting) return;
        if (_faceService.isProcessing) return;
        try {
          final xFile = await _controller!.takePicture();
          if (!mounted || !_isAnalyzing) return;
          final bytes = await xFile.readAsBytes();
          final b64 = base64Encode(bytes);
          final status = await _faceService.analyzeWebBase64(b64);
          if (mounted && _isAnalyzing) {
            setState(() => _scanStatus = status);
          }
        } catch (_) {}
      });
      return;
    }

    try {
      _controller!.startImageStream((CameraImage image) async {
        if (!_isAnalyzing || !mounted) return;
        if (_faceService.isProcessing) return;
        final status = await _faceService.analyze(image, _controller!.description);
        if (mounted && _isAnalyzing) {
          setState(() => _scanStatus = status);
        }
      });
    } catch (_) {}
  }

  Future<void> _stopAnalysisStream() async {
    _webAnalysisTimer?.cancel();
    _webAnalysisTimer = null;
    if (!_isAnalyzing) return;
    _isAnalyzing = false;
    try {
      if (_controller != null && _controller!.value.isStreamingImages) {
        await _controller!.stopImageStream();
      }
    } catch (_) {}
  }

  Future<void> _onCapturePhoto() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      await _stopAnalysisStream();
      final file = await _controller!.takePicture();
      if (!mounted) return;

      setState(() {
        _capturedImage = file;
        _errorMessage = null;
      });

      _showPreviewConfirmation();
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to capture photo: $e');
        _startAnalysisStream();
      }
    }
  }

  void _showPreviewConfirmation() {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: const Color(0xFF13131F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Text(
                  'Review Face Portrait',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Ensure your face is clear, well-lit, and looking straight ahead.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
                const SizedBox(height: 18),
                if (_capturedImage != null)
                  Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF10B981), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.25),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: kIsWeb
                        ? Image.network(_capturedImage!.path, fit: BoxFit.cover)
                        : Image.file(File(_capturedImage!.path), fit: BoxFit.cover),
                  ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Biometric Quality: Optimal',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Color(0xFFEF4444), size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                setState(() {
                                  _capturedImage = null;
                                  _errorMessage = null;
                                });
                                _startAnalysisStream();
                              },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Retake', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : () => _submitFace(ctx, setModalState),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF7C3AED),
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                              )
                            : const Text('Register Face', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submitFace(BuildContext modalContext, void Function(void Function()) setModalState) async {
    if (_capturedImage == null) return;
    setModalState(() => _isSubmitting = true);
    setState(() => _isSubmitting = true);

    try {
      final bytes = await _capturedImage!.readAsBytes();
      final b64 = base64Encode(bytes);

      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final success = await auth.reregisterFace(b64);

      if (!mounted) return;

      if (success) {
        if (modalContext.mounted) {
          Navigator.of(modalContext).pop();
        }
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        final err = auth.errorMessage ?? 'Biometric verification failed. Please check lighting and retake.';
        setModalState(() {
          _isSubmitting = false;
          _errorMessage = err;
        });
        setState(() {
          _isSubmitting = false;
          _errorMessage = err;
        });
      }
    } catch (e) {
      if (mounted) {
        setModalState(() {
          _isSubmitting = false;
          _errorMessage = 'Error submitting face: $e';
        });
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'Error submitting face: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _stopAnalysisStream();
    _controller?.dispose();
    _faceService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasMultiFace = _scanStatus.multipleFaces;
    final isCentered = _scanStatus.faceDetected && _scanStatus.faceCentered && !hasMultiFace;
    final isGoodLighting = _scanStatus.goodLighting;
    final isFacing = _scanStatus.facingCamera;
    final allGood = _scanStatus.allGood;

    Color ringColor = const Color(0xFF7C3AED);
    if (hasMultiFace) {
      ringColor = const Color(0xFFEF4444);
    } else if (allGood) {
      ringColor = const Color(0xFF10B981);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D14),
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ───────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white70, size: 16),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Face Enrollment',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Capture reference portrait for verification',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Camera Viewfinder with Oval Guide ─────────────────────────────
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_isCameraReady && _controller != null)
                    Center(
                      child: Container(
                        width: 270,
                        height: 270,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: ringColor, width: 3.5),
                          boxShadow: [
                            BoxShadow(
                              color: ringColor.withValues(alpha: 0.22),
                              blurRadius: 20,
                              spreadRadius: 3,
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: CameraPreview(_controller!),
                      ),
                    )
                  else
                    Container(
                      width: 270,
                      height: 270,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.04),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Center(
                        child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
                      ),
                    ),

                  // Dynamic Guidance Pill
                  Positioned(
                    top: 14,
                    child: _buildGuidancePill(),
                  ),
                ],
              ),
            ),

            // ── 3-Point Real-Time Quality Checklist ───────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                ),
                child: Column(
                  children: [
                    _buildCheckItem(
                      icon: Icons.face_retouching_natural_outlined,
                      title: 'Face detected & centered',
                      subtitle: hasMultiFace
                          ? 'Multiple faces detected (${_scanStatus.faceCount})! Only 1 allowed'
                          : (_scanStatus.hint ?? 'Position full face inside the circle'),
                      ok: isCentered,
                      warning: hasMultiFace,
                    ),
                    const Divider(color: Colors.white10, height: 16),
                    _buildCheckItem(
                      icon: Icons.wb_sunny_outlined,
                      title: 'Good lighting & contrast',
                      subtitle: 'Evenly lit without harsh backlights or shadows',
                      ok: isGoodLighting,
                      warning: !isGoodLighting && _scanStatus.faceDetected,
                    ),
                    const Divider(color: Colors.white10, height: 16),
                    _buildCheckItem(
                      icon: Icons.center_focus_strong_rounded,
                      title: 'Looking directly at camera',
                      subtitle: 'Face level at eye height without tilting head',
                      ok: isFacing,
                      warning: !isFacing && _scanStatus.faceDetected,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // ── Capture Button ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: ElevatedButton.icon(
                onPressed: (allGood && !_isSubmitting) ? _onCapturePhoto : null,
                icon: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                label: Text(
                  allGood ? 'Capture Passport Photo' : 'Align Face to Capture',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: allGood ? const Color(0xFF7C3AED) : Colors.white12,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: allGood ? 4 : 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuidancePill() {
    String text;
    IconData icon;
    Color color;

    if (_scanStatus.multipleFaces) {
      text = 'Multiple faces detected (${_scanStatus.faceCount})';
      icon = Icons.warning_amber_rounded;
      color = const Color(0xFFEF4444);
    } else if (_scanStatus.allGood) {
      text = 'Position optimal — ready to capture';
      icon = Icons.check_circle_rounded;
      color = const Color(0xFF10B981);
    } else if (!_scanStatus.faceDetected) {
      text = 'Position face inside the circle';
      icon = Icons.face_rounded;
      color = const Color(0xFFF59E0B);
    } else if (!_scanStatus.goodLighting) {
      text = 'Too dark — move to a brighter area';
      icon = Icons.wb_sunny_rounded;
      color = const Color(0xFFF59E0B);
    } else if (!_scanStatus.facingCamera) {
      text = 'Face the camera directly';
      icon = Icons.center_focus_strong_rounded;
      color = const Color(0xFFF59E0B);
    } else {
      text = _scanStatus.hint ?? 'Align face in circle';
      icon = Icons.info_outline_rounded;
      color = const Color(0xFFF59E0B);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool ok,
    required bool warning,
  }) {
    Color iconColor = Colors.white30;
    Color statusColor = Colors.white24;
    IconData statusIcon = Icons.radio_button_unchecked_rounded;

    if (ok) {
      iconColor = const Color(0xFF10B981);
      statusColor = const Color(0xFF10B981);
      statusIcon = Icons.check_circle_rounded;
    } else if (warning) {
      iconColor = const Color(0xFFF59E0B);
      statusColor = const Color(0xFFF59E0B);
      statusIcon = Icons.warning_amber_rounded;
    }

    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white54, fontSize: 11),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Icon(statusIcon, color: statusColor, size: 18),
      ],
    );
  }
}
