import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:provider/provider.dart';
import '../../../../core/network/api_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../verification/services/face_scan_service.dart';
import '../providers/auth_provider.dart';
import 'login_screen.dart';
import '../../../shared/widgets/custom_loader.dart';

class TeacherRegisterDetailsScreen extends StatefulWidget {
  const TeacherRegisterDetailsScreen({super.key});

  @override
  State<TeacherRegisterDetailsScreen> createState() => _TeacherRegisterDetailsScreenState();
}

class _TeacherRegisterDetailsScreenState extends State<TeacherRegisterDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  String? _selectedDepartment;
  String? _selectedRole;
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorText;

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraReady = false;
  String? _capturedImageBase64;

  // Real-time biometric quality validation
  final FaceScanService _faceService = FaceScanService();
  FaceScanStatus _scanStatus = const FaceScanStatus();
  Timer? _analysisTimer;
  bool _isAnalyzing = false;
  bool _isAuditing = false;
  String? _auditWarning;

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        if (_nameController.text.isEmpty) _nameController.text = user.fullName;
        if (_emailController.text.isEmpty) _emailController.text = user.email;
        if (_phoneController.text.isEmpty && user.phoneNo != null && user.phoneNo!.isNotEmpty) {
          _phoneController.text = user.phoneNo!;
        }
        _selectedDepartment = user.department;
        _selectedRole = user.role;
      }
    }
  }

  Future<void> _startCamera() async {
    setState(() {
      _isLoading = true;
      _auditWarning = null;
      _capturedImageBase64 = null;
    });
    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        final frontCamera = _cameras!.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => _cameras!.first,
        );
        _cameraController = CameraController(
          frontCamera,
          ResolutionPreset.medium,
          enableAudio: false,
        );
        await _cameraController!.initialize();
        if (mounted) {
          _faceService.init();
          setState(() {
            _isCameraReady = true;
            _scanStatus = const FaceScanStatus();
          });
          _startLiveQualityStream();
        }
      }
    } catch (e) {
      debugPrint("Camera init error: $e");
      if (mounted) setState(() => _errorText = "Failed to open camera: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startLiveQualityStream() {
    _analysisTimer?.cancel();
    _analysisTimer = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      if (!mounted || !_isCameraReady || _isAuditing || _cameraController == null || !_cameraController!.value.isInitialized) {
        return;
      }
      if (_isAnalyzing) return;
      _isAnalyzing = true;

      try {
        if (kIsWeb) {
          final xFile = await _cameraController!.takePicture();
          if (!mounted || !_isCameraReady || _isAuditing) return;
          final bytes = await xFile.readAsBytes();
          final b64 = base64Encode(bytes);
          final status = await _faceService.analyzeWebBase64(b64);
          if (mounted && _isCameraReady && !_isAuditing) {
            setState(() => _scanStatus = status);
          }
        }
      } catch (_) {
      } finally {
        _isAnalyzing = false;
      }
    });
  }

  void _stopCamera() {
    _analysisTimer?.cancel();
    _analysisTimer = null;
    _isAnalyzing = false;
    _cameraController?.dispose();
    _cameraController = null;
    if (mounted) {
      setState(() {
        _isCameraReady = false;
      });
    }
  }

  @override
  void dispose() {
    _analysisTimer?.cancel();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || _isAuditing) return;

    setState(() {
      _isAuditing = true;
      _auditWarning = null;
    });

    try {
      final image = await _cameraController!.takePicture();
      final bytes = await image.readAsBytes();
      final b64 = base64Encode(bytes);

      // Audit with backend preCheckFace
      final preCheckRes = await ApiService.instance.preCheckFace(b64);
      if (preCheckRes.success && preCheckRes.data != null) {
        final data = preCheckRes.data!;
        final bool allGood = data['all_good'] == true;
        final bool goodLighting = data['good_lighting'] == true;
        final bool faceDetected = data['face_detected'] == true;
        final String hint = data['hint'] ?? 'Biometric quality check failed. Please adjust lighting and face position.';

        if (!allGood || !goodLighting || !faceDetected) {
          if (mounted) {
            setState(() {
              _isAuditing = false;
              _auditWarning = hint;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hint,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                backgroundColor: const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                duration: const Duration(seconds: 4),
              ),
            );
          }
          return;
        }
      }

      // Quality gate passed!
      _stopCamera();

      if (mounted) {
        setState(() {
          _capturedImageBase64 = b64;
          _isAuditing = false;
          _auditWarning = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isAuditing = false;
          _auditWarning = 'Failed to capture photo: $e';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    
    if (user != null && !user.hasFaceEncoding) {
      if (_capturedImageBase64 == null) {
        setState(() => _errorText = 'Please capture and verify your profile photo before submitting.');
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final success = await auth.completeSetup(
        fullName: _nameController.text.trim(),
        email: _emailController.text.trim(),
        department: _selectedDepartment ?? '',
        role: _selectedRole ?? '',
        phoneNo: _phoneController.text.trim(),
        newPassword: _passwordController.text,
        profilePicBase64: _capturedImageBase64,
      );

      if (success && mounted) {
        // Registration complete! Log them out so they can log back in with new credentials
        await auth.logout();
        
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Registration complete! Please log in with your new password.'),
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 4),
          ),
        );
        
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } else {
        final err = auth.errorMessage ?? 'Registration failed';
        setState(() => _errorText = err);
        if (err.toLowerCase().contains('face') || err.toLowerCase().contains('photo') || err.toLowerCase().contains('blurry') || err.toLowerCase().contains('lighting')) {
          setState(() => _capturedImageBase64 = null);
        }
      }
    } catch (e) {
      setState(() => _errorText = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildMiniCheck(String label, bool passed) {
    final color = passed ? const Color(0xFF10B981) : const Color(0xFF94A3B8);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          passed ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: color,
          size: 13,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: passed ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildCameraWidget() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_capturedImageBase64 != null) {
      return Column(
        children: [
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF10B981), width: 3.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
              image: DecorationImage(
                image: MemoryImage(base64Decode(_capturedImageBase64!)),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 15),
                SizedBox(width: 6),
                Text(
                  'Biometrics Verified (ISO Compliant)',
                  style: TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () {
              setState(() => _capturedImageBase64 = null);
              _startCamera();
            },
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retake Photo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
          ),
        ],
      );
    }

    if (_isCameraReady && _cameraController != null) {
      final statusColor = _scanStatus.allGood
          ? const Color(0xFF10B981)
          : (!_scanStatus.goodLighting || !_scanStatus.faceDetected)
              ? const Color(0xFFF59E0B)
              : const Color(0xFF38BDF8);

      final statusText = _scanStatus.allGood
          ? 'Good lighting & clarity ✓ Ready to capture'
          : (_scanStatus.hint ?? 'Position face inside frame');

      return Column(
        children: [
          Container(
            width: 200,
            height: 200,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: statusColor, width: 3),
              boxShadow: [
                BoxShadow(
                  color: statusColor.withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Builder(
              builder: (ctx) {
                double ratio = _cameraController!.value.aspectRatio;
                if (MediaQuery.of(ctx).size.height > MediaQuery.of(ctx).size.width && ratio > 1.0) {
                  ratio = 1.0 / ratio;
                }
                return SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: 100 * ratio,
                      height: 100,
                      child: CameraPreview(_cameraController!),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // Real-time quality status pill
          Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: statusColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    statusText,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 3-point micro checklist
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildMiniCheck('Face detected', _scanStatus.faceDetected),
              const SizedBox(width: 12),
              _buildMiniCheck('Lighting', _scanStatus.goodLighting),
              const SizedBox(width: 12),
              _buildMiniCheck('Centered', _scanStatus.faceCentered),
            ],
          ),

          if (_auditWarning != null) ...[
            const SizedBox(height: 8),
            Text(
              _auditWarning!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFEF4444),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _isAuditing ? null : _capturePhoto,
                icon: _isAuditing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.camera_alt_rounded, size: 16),
                label: Text(
                  _isAuditing ? 'Auditing Quality...' : 'Capture Face',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  minimumSize: Size.zero,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _stopCamera,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
                label: Text(
                  'Stop',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                  side: BorderSide(
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  minimumSize: Size.zero,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      children: [
        GestureDetector(
          onTap: _startCamera,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFCBD5E1),
                width: 2,
                style: BorderStyle.solid,
              ),
            ),
            child: Center(
              child: Icon(
                Icons.camera_alt_outlined,
                color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
                size: 32,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _startCamera,
          icon: const Icon(Icons.videocam_rounded, size: 18, color: Colors.white),
          label: const Text('Open Camera', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF7C3AED),
            foregroundColor: Colors.white,
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    final regNo = (user?.regNo?.isNotEmpty == true) ? user!.regNo! : 'N/A';
    final dept = (_selectedDepartment?.isNotEmpty == true)
        ? _selectedDepartment!
        : ((user?.department?.isNotEmpty == true) ? user!.department! : 'Not Assigned');
    final role = (_selectedRole?.isNotEmpty == true)
        ? _selectedRole!
        : ((user?.role?.isNotEmpty == true) ? user!.role! : 'Not Assigned');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final labelColor = isDark ? Colors.white : const Color(0xFF334155);
    final disabledTextColor = isDark ? Colors.white.withValues(alpha: 0.6) : const Color(0xFF475569);
    final fieldFillColor = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white;
    final disabledFillColor = isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC);
    final borderSide = isDark
        ? const BorderSide(color: Colors.white12, width: 1.0)
        : const BorderSide(color: Color(0xFFCBD5E1), width: 1.2);

    return Scaffold(
      backgroundColor: isDark ? AppTheme.slate : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Complete Profile',
          style: TextStyle(
            color: textColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: textColor),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                
                if (_errorText != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorText!,
                            style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                if (auth.currentUser?.hasFaceEncoding != true) ...[
                  Center(child: _buildCameraWidget()),
                  const SizedBox(height: 32),
                ],

                // Reg No (Disabled)
                Text('Registration Number', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey(regNo),
                  initialValue: regNo,
                  enabled: false,
                  style: TextStyle(color: disabledTextColor, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: disabledFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
                const SizedBox(height: 20),

                // Department Dropdown (positioned right after Reg No)
                Text('Department', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey(dept),
                  initialValue: dept,
                  enabled: false,
                  style: TextStyle(color: disabledTextColor, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: disabledFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
                const SizedBox(height: 20),

                // Role Dropdown
                Text('Role', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey(role),
                  initialValue: role,
                  enabled: false,
                  style: TextStyle(color: disabledTextColor, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: disabledFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
                const SizedBox(height: 20),

                // Phone Number
                Text('Phone Number', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(
                    hintText: '+1234567890',
                    hintStyle: TextStyle(color: isDark ? Colors.white.withValues(alpha: 0.3) : const Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: fieldFillColor,
                    prefixIcon: Icon(Icons.phone_outlined, color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B), size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (v.trim().length < 7) return 'Enter a valid phone number';
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                Text('Full Name', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(
                    hintText: 'e.g. Dr. John Smith',
                    hintStyle: TextStyle(color: isDark ? Colors.white.withValues(alpha: 0.3) : const Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: fieldFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 20),

                // Email
                Text('Email Address', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailController,
                  enabled: false,
                  style: TextStyle(color: disabledTextColor, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: disabledFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
                const SizedBox(height: 20),

                // Password
                Text('New Password', style: TextStyle(color: labelColor, fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: TextStyle(color: textColor),
                  decoration: InputDecoration(
                    hintText: 'Min 8 Characters',
                    hintStyle: TextStyle(color: isDark ? Colors.white.withValues(alpha: 0.3) : const Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: fieldFillColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: borderSide,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
                        size: 20,
                      ),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (v.length < 8) return 'Minimum 8 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 40),

                ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(height: 20, child: CustomLoader(color: Colors.white))
                      : const Text('Complete Registration', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}



