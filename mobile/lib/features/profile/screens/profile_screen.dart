import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/custom_loader.dart';
import '../../auth/providers/auth_provider.dart';
import '../../verification/providers/verification_provider.dart';
import '../../verification/screens/apply_leave_screen.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;
  const ProfileScreen({super.key, this.onBackToHome});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isUploadingPic = false;
  bool _isChangingPassword = false;
  bool _isReregisteringFace = false;
  String? _reregisterError;
  String? _reregisterSuccess;
  final _oldPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String? _pwError;
  String? _pwSuccess;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthProvider>().refreshProfile();
      }
    });
  }

  @override
  void dispose() {
    _oldPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpdateProfilePic(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;

      setState(() => _isUploadingPic = true);
      final bytes = await picked.readAsBytes();
      final b64 = base64Encode(bytes);

      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final success = await auth.updateProfile(profilePicBase64: b64);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(success
              ? 'Profile picture updated successfully!'
              : auth.errorMessage ?? 'Update failed'),
          backgroundColor: success ? AppTheme.success : AppTheme.error,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: AppTheme.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _isUploadingPic = false);
    }
  }

  void _showImagePickerSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppTheme.slateLight : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Update Profile Picture',
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '⚠️ This updates your display picture only. Your face registration for attendance verification remains unchanged.',
                style: TextStyle(
                  color: isDark ? Colors.amber.shade300 : const Color(0xFFB45309),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 20),
              _PickerOption(
                icon: Icons.camera_alt_outlined,
                label: 'Take Photo',
                onTap: () {
                  Navigator.pop(context);
                  _pickAndUpdateProfilePic(ImageSource.camera);
                },
              ),
              const SizedBox(height: 12),
              _PickerOption(
                icon: Icons.photo_library_outlined,
                label: 'Choose from Gallery',
                onTap: () {
                  Navigator.pop(context);
                  _pickAndUpdateProfilePic(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _changePassword() async {
    final oldPw = _oldPasswordCtrl.text.trim();
    final newPw = _newPasswordCtrl.text.trim();
    final confirmPw = _confirmPasswordCtrl.text.trim();

    setState(() {
      _pwError = null;
      _pwSuccess = null;
    });

    if (oldPw.isEmpty || newPw.isEmpty || confirmPw.isEmpty) {
      setState(() => _pwError = 'Please fill in all password fields');
      return;
    }
    if (newPw.length < 6) {
      setState(() => _pwError = 'New password must be at least 6 characters');
      return;
    }
    if (newPw != confirmPw) {
      setState(() => _pwError = 'New passwords do not match');
      return;
    }

    setState(() => _isChangingPassword = true);
    final auth = context.read<AuthProvider>();
    final success = await auth.updateProfile(password: newPw);

    if (mounted) {
      setState(() {
        _isChangingPassword = false;
        if (success) {
          _pwSuccess = 'Password updated successfully!';
          _oldPasswordCtrl.clear();
          _newPasswordCtrl.clear();
          _confirmPasswordCtrl.clear();
        } else {
          _pwError = auth.errorMessage ?? 'Failed to update password';
        }
      });
    }
  }

  Future<void> _reregisterFaceFlow() async {
    setState(() {
      _reregisterError = null;
      _reregisterSuccess = null;
    });

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 640,
        maxHeight: 640,
        imageQuality: 90,
      );
      if (picked == null) return;

      setState(() => _isReregisteringFace = true);
      final bytes = await picked.readAsBytes();
      final b64 = base64Encode(bytes);

      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final ok = await auth.reregisterFace(b64);

      if (mounted) {
        setState(() {
          _isReregisteringFace = false;
          if (ok) {
            _reregisterSuccess = 'Face re-registered successfully! Verification signature updated.';
          } else {
            _reregisterError = auth.errorMessage ?? 'Re-registration failed';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isReregisteringFace = false;
          _reregisterError = 'Error: $e';
        });
      }
    }
  }

  ImageProvider? _getProfileImageProvider(String? profilePic) {
    if (profilePic == null || profilePic.trim().isEmpty) return null;
    try {
      final trimmed = profilePic.trim();
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return NetworkImage(trimmed);
      }
      final clean = trimmed.replaceAll(RegExp(r'\s+'), '');
      final b64 = clean.contains(',') ? clean.split(',').last : clean;
      final bytes = base64Decode(base64.normalize(b64));
      return MemoryImage(bytes);
    } catch (e) {
      debugPrint('Error creating ImageProvider for profilePic: ');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final supportContact = context.watch<VerificationProvider>().supportContact;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.slate : const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: widget.onBackToHome != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: widget.onBackToHome,
              )
            : null,
        title: Text(
          'My Profile',
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: isDark ? Colors.white : const Color(0xFF0F172A)),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      body: user == null
          ? const Center(child: CustomLoader(color: AppTheme.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Profile Picture ─────────────────────────────────────────
                  Center(
                    child: Stack(
                      children: [
                        _isUploadingPic
                            ? Container(
                                width: 110,
                                height: 110,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isDark ? AppTheme.slateLight : const Color(0xFFF1F5F9),
                                  border: Border.all(color: AppTheme.primary, width: 3),
                                ),
                                child: const Center(child: CustomLoader(color: AppTheme.primary)),
                              )
                            : GestureDetector(
                                onTap: _showImagePickerSheet,
                                child: Container(
                                  width: 110,
                                  height: 110,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: AppTheme.primary, width: 3),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.primary.withValues(alpha: isDark ? 0.3 : 0.2),
                                        blurRadius: 20,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                    image: _getProfileImageProvider(user.profilePic) != null
                                        ? DecorationImage(
                                            image: _getProfileImageProvider(user.profilePic)!,
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                    color: isDark ? AppTheme.slateLight : const Color(0xFFF1F5F9),
                                  ),
                                  child: _getProfileImageProvider(user.profilePic) == null
                                      ? Center(
                                          child: Text(
                                            user.initials,
                                            style: TextStyle(
                                              fontSize: 38,
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _showImagePickerSheet,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: AppTheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark ? AppTheme.slate : Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      user.fullName,
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (user.role != null && user.role!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: isDark ? AppTheme.primary.withValues(alpha: 0.15) : const Color(0xFFF3E8FF),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark ? AppTheme.primary.withValues(alpha: 0.5) : const Color(0xFFD8B4FE),
                          ),
                        ),
                        child: Text(
                          user.role!,
                          style: TextStyle(
                            color: isDark ? AppTheme.primaryLight : const Color(0xFF6B21A8),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),

                  // ── Details Card ─────────────────────────────────────────────
                  _SectionHeader(title: 'Personal Information', icon: Icons.person_outline),
                  const SizedBox(height: 12),
                  _InfoCard(
                    children: [
                      _InfoRow(icon: Icons.badge_outlined, label: 'Reg Number', value: user.regNo ?? 'N/A'),
                      _Divider(),
                      _InfoRow(icon: Icons.email_outlined, label: 'Email', value: user.email),
                      _Divider(),
                      _InfoRow(icon: Icons.phone_outlined, label: 'Phone', value: user.phoneNo?.isNotEmpty == true ? user.phoneNo! : 'Not set'),
                      _Divider(),
                      _InfoRow(icon: Icons.school_outlined, label: 'Department', value: user.department ?? 'N/A'),
                      _Divider(),
                      _InfoRow(icon: Icons.work_outline, label: 'Role', value: user.role?.isNotEmpty == true ? user.role! : 'N/A'),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Leave Management ──────────────────────────────────────────
                  _SectionHeader(title: 'Leave & Attendance', icon: Icons.calendar_month_outlined),
                  const SizedBox(height: 12),
                  _InfoCard(
                    children: [
                      GestureDetector(
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const ApplyLeaveScreen()));
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Icon(Icons.edit_calendar_outlined, color: AppTheme.primary, size: 22),
                              const SizedBox(width: 14),
                              Text(
                                'Apply for Leave',
                                style: TextStyle(
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                Icons.arrow_forward_ios,
                                color: isDark ? Colors.white.withOpacity(0.3) : const Color(0xFF94A3B8),
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Change Password ──────────────────────────────────────────
                  _SectionHeader(title: 'Change Password', icon: Icons.lock_outline),
                  const SizedBox(height: 12),
                  _InfoCard(
                    children: [
                      if (_pwError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _StatusBanner(message: _pwError!, isError: true),
                        ),
                      if (_pwSuccess != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _StatusBanner(message: _pwSuccess!, isError: false),
                        ),
                      _PasswordField(
                        controller: _oldPasswordCtrl,
                        label: 'Current Password',
                        obscure: _obscureOld,
                        onToggle: () => setState(() => _obscureOld = !_obscureOld),
                      ),
                      const SizedBox(height: 12),
                      _PasswordField(
                        controller: _newPasswordCtrl,
                        label: 'New Password',
                        obscure: _obscureNew,
                        onToggle: () => setState(() => _obscureNew = !_obscureNew),
                      ),
                      const SizedBox(height: 12),
                      _PasswordField(
                        controller: _confirmPasswordCtrl,
                        label: 'Confirm New Password',
                        obscure: _obscureConfirm,
                        onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isChangingPassword ? null : _changePassword,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: _isChangingPassword
                              ? const SizedBox(height: 20, child: CustomLoader(color: Colors.white))
                              : const Text('Update Password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Face Re-registration (dynamic) ───────────────────────────
                  if (user.faceReregisterAllowed) ...[
                    _SectionHeader(title: 'Face Re-registration', icon: Icons.face_retouching_natural),
                    const SizedBox(height: 12),
                    _InfoCard(
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withValues(alpha: isDark ? 0.15 : 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.face_unlock_outlined, color: AppTheme.primary, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Re-registration Unlocked',
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Admin has granted you a temporary window to update your face scan.',
                                    style: TextStyle(
                                      color: isDark ? Colors.white.withValues(alpha: 0.55) : const Color(0xFF64748B),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_reregisterError != null) ...[
                          const SizedBox(height: 16),
                          _StatusBanner(message: _reregisterError!, isError: true),
                        ],
                        if (_reregisterSuccess != null) ...[
                          const SizedBox(height: 16),
                          _StatusBanner(message: _reregisterSuccess!, isError: false),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _isReregisteringFace ? null : _reregisterFaceFlow,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: _isReregisteringFace
                                ? const SizedBox(width: 20, height: 20, child: CustomLoader(color: Colors.white))
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.camera_alt_outlined, size: 18),
                                      SizedBox(width: 8),
                                      Text('Scan New Face', style: TextStyle(fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    // Static security notice when no permission
                    _InfoCard(
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.shield_outlined, color: Colors.amber, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Face Recognition Security',
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Your registered face scan for attendance verification cannot be changed here. Contact your admin for face re-registration.',
                                    style: TextStyle(
                                      color: isDark ? Colors.white.withValues(alpha: 0.55) : const Color(0xFF64748B),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],

                  // ── Support ───────────────────────────────────────────────────
                  _SectionHeader(title: 'Support', icon: Icons.help_outline),
                  const SizedBox(height: 12),
                  _InfoCard(
                    children: [
                      _InfoRow(
                        icon: Icons.mail_outline,
                        label: 'Contact Email',
                        value: supportContact?['email']?.toString() ?? 'support@geoface.local',
                        onTap: () {
                          final email = supportContact?['email']?.toString() ?? 'support@geoface.local';
                          launchUrl(Uri.parse('mailto:$email'));
                        },
                      ),
                      _Divider(),
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Contact Phone',
                        value: supportContact?['phone']?.toString() ?? '—',
                        onTap: () {
                          final phone = supportContact?['phone']?.toString();
                          if (phone != null && phone != '—') {
                            launchUrl(Uri.parse('tel:$phone'));
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }
}

// ── Helper widgets (Theme-Adaptive) ──────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(icon, color: AppTheme.primary, size: 18),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.slateLight : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
        boxShadow: isDark
            ? []
            : [
                const BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  const _InfoRow({required this.icon, required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: content,
      );
    }
    return content;
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF1F5F9),
      height: 1,
    );
  }
}

class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool obscure;
  final VoidCallback onToggle;
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.obscure,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A)),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF64748B),
          fontSize: 13,
        ),
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: isDark ? BorderSide.none : const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: isDark ? BorderSide.none : const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: isDark ? Colors.white.withValues(alpha: 0.4) : const Color(0xFF94A3B8),
            size: 18,
          ),
          onPressed: onToggle,
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _StatusBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isError ? AppTheme.error : AppTheme.success;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primaryColor.withValues(alpha: isDark ? 0.35 : 0.25)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: primaryColor,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isDark ? primaryColor : (isError ? const Color(0xFF991B1B) : const Color(0xFF166534)),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _PickerOption({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primary, size: 22),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.arrow_forward_ios,
              color: isDark ? Colors.white.withValues(alpha: 0.3) : const Color(0xFF94A3B8),
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}
