import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../auth/providers/auth_provider.dart';
import '../../auth/models/user_model.dart';
import '../../auth/widgets/demo_setup_dialog.dart';
import '../../profile/screens/profile_screen.dart';
import '../../../core/constants/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../providers/verification_provider.dart';
import '../widgets/dynamic_qr_widget.dart';
import 'attendance_stats_screen.dart';
import 'apply_leave_screen.dart';
import 'event_checkpoints_screen.dart';
import 'face_scan_screen.dart';

class HomeScreen extends StatefulWidget {
  final int initialTab;
  const HomeScreen({super.key, this.initialTab = 0});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late final VerificationProvider _provider;
  int _currentNavIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentNavIndex = widget.initialTab;
    _provider = context.read<VerificationProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _provider.reset();
      await _provider.fetchSettings();
      await _provider.fetchHistory();
      await _provider.fetchHolidays();
      _provider.fetchStats();
      _provider.startPolling();
    });
  }

  @override
  void dispose() {
    _provider.stopPolling();
    super.dispose();
  }

  void _onStartPressed() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FaceScanScreen()),
    ).then((_) {
      if (mounted) {
        final provider = context.read<VerificationProvider>();
        provider.fetchHistory();
        provider.fetchStats();
      }
    });
  }

  void _switchTab(int index) {
    if (_currentNavIndex == index) return;
    setState(() => _currentNavIndex = index);
  }


  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final verificationProvider = context.watch<VerificationProvider>();
    final user = auth.currentUser;
    final colors = AppTheme.colors(context);

    return PopScope(
      canPop: _currentNavIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentNavIndex != 0) {
          setState(() => _currentNavIndex = 0);
        }
      },
      child: Scaffold(
        backgroundColor: colors.bg,
        body: IndexedStack(
          index: _currentNavIndex,
          children: [
            // Tab 0: Executive Faculty Pass Command Center
            _buildFacultyPassDashboard(auth, verificationProvider, user),
            // Tab 1: Attendance Ledger
            AttendanceStatsScreen(onBackToHome: () => _switchTab(0)),
            // Tab 2: Campus Radar / Checkpoints
            EventCheckpointsScreen(onBackToHome: () => _switchTab(0)),
            // Tab 3: Leave Desk
            ApplyLeaveScreen(onBackToHome: () => _switchTab(0)),
            // Tab 4: Faculty Profile & Security
            ProfileScreen(onBackToHome: () => _switchTab(0)),
          ],
        ),
        bottomNavigationBar: _buildInstitutionalBottomNav(),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Tab 0: Faculty Pass Dashboard View
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildFacultyPassDashboard(
    AuthProvider auth,
    VerificationProvider provider,
    UserModel? user,
  ) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 1. Institutional Top Bar ─────────────────────────────────────
            _buildInstitutionalHeader(auth),
            const SizedBox(height: 16),

            // ── 2. Digital Faculty Smart Pass (3D Flippable) ─────────────────
            _FacultyPassCard(user: user, auth: auth),
            const SizedBox(height: 16),

            // ── 3. Shift Telemetry & Geofence Status ─────────────────────────
            _buildShiftTelemetryBanner(provider),
            const SizedBox(height: 14),

            // ── 4. Primary Biometric Scan Button ─────────────────────────────
            _buildScanButton(provider),
            const SizedBox(height: 18),

            // ── 5. Executive Live Insights Hub (Single-Row Metrics) ─────────
            _buildLiveInsightsHub(provider),
            const SizedBox(height: 18),

            // ── 6. Today's Punch Ledger & Real-Time Feed ─────────────────────
            _buildTodayActivityLedger(provider),
            const SizedBox(height: 14),

            // ── 7. Upcoming Academic Breaks Banner ───────────────────────────
            _buildAcademicCalendarSnippet(provider),
          ],
        ),
      ),
    );
  }

  // ── Header Widget ────────────────────────────────────────────────────────
  Widget _buildInstitutionalHeader(AuthProvider auth) {
    final colors = AppTheme.colors(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Clean Logo - slightly larger & optically aligned with title + subtitle
        Image.asset(
          'assets/images/logo_tight.png',
          width: 36,
          height: 42,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Image.asset(
            'assets/images/logo.png',
            width: 44,
            height: 44,
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(width: 10),
        // Branding & Subtitle
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  RichText(
                    text: TextSpan(
                      text: 'Geo',
                      style: GoogleFonts.inter(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                        letterSpacing: -0.5,
                        height: 1.15,
                      ),
                      children: const [
                        TextSpan(
                          text: 'Face',
                          style: TextStyle(
                            color: Color(0xFFA78BFA),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (kDemoEnabled) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => showDialog(
                        context: context,
                        builder: (_) => const DemoSetupDialog(),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4)),
                        ),
                        child: const Text(
                          'DEMO',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFA78BFA),
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'LPU PUNJAB',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: colors.textMuted,
                  letterSpacing: 0.8,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Clean unboxed Theme Toggle (Purple icon matching UI theme)
        Consumer<ThemeProvider>(
          builder: (context, themeProv, _) {
            final isDark = themeProv.isDarkMode;
            return Tooltip(
              message: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
              child: IconButton(
                icon: Icon(
                  isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                  color: isDark ? const Color(0xFFA78BFA) : colors.primary,
                  size: 22,
                ),
                onPressed: () => themeProv.toggleTheme(),
                splashRadius: 20,
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
              ),
            );
          },
        ),
      ],
    );
  }

  // ── Shift Telemetry Banner ───────────────────────────────────────────────
  Widget _buildShiftTelemetryBanner(VerificationProvider provider) {
    final rules = provider.settings['attendance_rules'] as Map<String, dynamic>?;
    String fmt(String? t, String fallback) {
      if (t == null || t.isEmpty) return fallback;
      try {
        final p = t.split(':');
        int h = int.parse(p[0]);
        final m = p[1];
        final period = h >= 12 ? 'PM' : 'AM';
        if (h > 12) h -= 12;
        if (h == 0) h = 12;
        return '${h.toString().padLeft(2, '0')}:$m $period';
      } catch (_) {
        return t;
      }
    }

    final start = fmt(rules?['class_start'] as String?, '08:30 AM');
    final end = fmt(rules?['class_end'] as String?, '05:00 PM');

    final colors = AppTheme.colors(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border, width: 1.0),
        boxShadow: colors.cardShadow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFFA78BFA).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.access_time_filled_rounded, color: Color(0xFFA78BFA), size: 15),
          ),
          const SizedBox(width: 9),
          Text(
            'SHIFT: $start – $end',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  // ── Primary Scan Action Button ───────────────────────────────────────────
  Widget _buildScanButton(VerificationProvider provider) {
    final isDemo = provider.isDemoMode || provider.bypassLimits;
    final isAbsentLocked = !isDemo &&
        provider.isTooLate() &&
        provider.nextAction != 'check_out' &&
        provider.nextAction != 'completed';
    final isEarlyLocked = !isDemo &&
        provider.isTooEarly() &&
        provider.nextAction != 'check_out' &&
        provider.nextAction != 'completed';
    final isCompleted = !isDemo && provider.nextAction == 'completed';

    final isLocked = !isDemo && (isAbsentLocked || isEarlyLocked || isCompleted);

    List<Color> gradientColors;
    String btnText;
    IconData btnIcon;

    if (isDemo) {
      gradientColors = [const Color(0xFF7C3AED), const Color(0xFF4F46E5)];
      btnText = 'Demo Scan';
      btnIcon = Icons.camera_alt_rounded;
    } else if (isAbsentLocked) {
      gradientColors = [const Color(0xFF2C1919), const Color(0xFF1E1313)];
      btnText = 'Absent — Scan Limit Passed';
      btnIcon = Icons.block_rounded;
    } else if (isEarlyLocked) {
      gradientColors = [const Color(0xFF232634), const Color(0xFF1A1C26)];
      btnText = 'Too Early to Scan';
      btnIcon = Icons.lock_clock_rounded;
    } else if (isCompleted) {
      gradientColors = [const Color(0xFF065F46), const Color(0xFF047857)];
      btnText = 'Attendance Recorded for Today';
      btnIcon = Icons.check_circle_outline_rounded;
    } else {
      if (provider.nextAction == 'check_in') {
        gradientColors = [const Color(0xFF7C3AED), const Color(0xFF4F46E5)];
        btnText = 'Start Facial Scan (Check In)';
        btnIcon = Icons.face_retouching_natural_rounded;
      } else {
        gradientColors = [const Color(0xFF8B5CF6), const Color(0xFF7C3AED)];
        btnText = 'Start Facial Scan (Check Out)';
        btnIcon = Icons.logout_rounded;
      }
    }

    return Container(
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isLocked ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
        boxShadow: isLocked
            ? []
            : [
                BoxShadow(
                  color: gradientColors.first.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isLocked ? null : _onStartPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(btnIcon, color: isLocked ? Colors.white54 : Colors.white, size: 21),
              const SizedBox(width: 10),
              Text(
                btnText,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isLocked ? Colors.white54 : Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Executive Live Insights Hub (Single-Row Metrics) ──────────────────────
  Widget _buildLiveInsightsHub(VerificationProvider provider) {
    final colors = AppTheme.colors(context);
    final monthly = provider.stats?['monthly'] as Map<String, dynamic>?;
    final double attended = (monthly?['attended'] ?? 0).toDouble();
    final double approvedLeaves = ((monthly?['approved_full_leaves'] ?? 0) + (monthly?['approved_half_leaves'] ?? 0) * 0.5).toDouble();
    final double unapproved = ((monthly?['unapproved_absences'] ?? 0) + (monthly?['unapproved_half_days'] ?? 0) * 0.5).toDouble();
    final double total = attended + approvedLeaves + unapproved;
    final String attendanceRate = total > 0 
        ? '${((attended + approvedLeaves) / total * 100).round()}%' 
        : (provider.stats != null ? '100%' : '--');

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final allHolidays = provider.holidays;

    // Filter upcoming (today or future)
    final upcomingHolidays = allHolidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && !d.isBefore(today);
    }).toList();

    // Upcoming in current month
    final thisMonthUpcoming = upcomingHolidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();

    // Total in current month (including completed ones)
    final thisMonthTotal = allHolidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();

    final currentMonthName = DateFormat('MMMM').format(now);
    final String leaveCountDisplay = thisMonthUpcoming.isNotEmpty
        ? '${thisMonthUpcoming.length} This Month'
        : (upcomingHolidays.isNotEmpty ? '${upcomingHolidays.length} Upcoming' : '0 Scheduled');

    final String leaveSubtitle = thisMonthTotal.isNotEmpty
        ? '$currentMonthName: ${thisMonthTotal.length} Total'
        : (upcomingHolidays.isNotEmpty ? '${upcomingHolidays.length} in Academic Year' : 'Institutional Calendar');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LIVE STATUS & INSIGHTS',
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textMuted,
                  letterSpacing: 1.2,
                ),
              ),
              InkWell(
                onTap: () => _showScheduleModal(context, provider),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule_rounded, color: Color(0xFFFBBF24), size: 12),
                      const SizedBox(width: 4),
                      Text(
                        'Shift Policy',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFFBBF24),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            // Tile 1: Attendance Rate
            Expanded(
              child: _buildInsightMetricCard(
                icon: Icons.donut_large_rounded,
                iconColor: const Color(0xFFA78BFA),
                badgeText: 'RATE',
                badgeColor: const Color(0xFFA78BFA),
                value: attendanceRate,
                title: 'Attendance',
                subtitle: 'Monthly Stats',
                onTap: () => _switchTab(1),
              ),
            ),
            const SizedBox(width: 12),

            // Tile 2: Academic Leaves & Calendar
            Expanded(
              child: _buildInsightMetricCard(
                icon: Icons.calendar_month_rounded,
                iconColor: const Color(0xFF10B981),
                badgeText: 'CALENDAR',
                badgeColor: const Color(0xFF10B981),
                value: leaveCountDisplay,
                title: 'Academic Leaves',
                subtitle: leaveSubtitle,
                onTap: () => _showAcademicLeavesModal(context, provider),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInsightMetricCard({
    required IconData icon,
    required Color iconColor,
    required String badgeText,
    required Color badgeColor,
    required String value,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = AppTheme.colors(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border, width: 1.0),
        boxShadow: colors.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6.5),
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, color: iconColor, size: 15),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: badgeColor.withValues(alpha: 0.28)),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Today Activity Ledger ────────────────────────────────────────────────
  Widget _buildTodayActivityLedger(VerificationProvider provider) {
    final colors = AppTheme.colors(context);
    final history = provider.history;
    final now = DateTime.now();
    final todayLogs = history.where((log) {
      final t = log.timestamp.toLocal();
      return t.year == now.year && t.month == now.month && t.day == now.day;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border, width: 1.0),
        boxShadow: colors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_rounded, color: Color(0xFFA78BFA), size: 16),
                  const SizedBox(width: 8),
                  Text(
                    "TODAY'S ACTIVITY LOG",
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Text(
                DateFormat('EEE, d MMM').format(now),
                style: TextStyle(
                  fontSize: 11,
                  color: colors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (todayLogs.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFA78BFA),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Awaiting First Scan',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Check-in session is active. Tap the button above to verify.',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            ...todayLogs.map((log) {
              final isCheckIn = log.isCheckIn;
              final accentColor = isCheckIn ? const Color(0xFF10B981) : const Color(0xFF38BDF8);
              final timeStr = DateFormat('hh:mm a').format(log.timestamp.toLocal());
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isCheckIn ? Icons.login_rounded : Icons.logout_rounded,
                        color: accentColor,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isCheckIn ? 'Check-In Recorded' : 'Check-Out Recorded',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Facial biometric match verified via gateway',
                            style: TextStyle(
                              fontSize: 10,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          timeStr,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            log.statusDisplay.toUpperCase(),
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ── Upcoming Academic Breaks Banner ───────────────────────────────────────
  Widget _buildAcademicCalendarSnippet(VerificationProvider provider) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final upcoming = provider.holidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && !d.isBefore(today);
    }).toList();

    if (upcoming.isEmpty) return const SizedBox.shrink();

    final nextHoliday = upcoming.first;
    String dateStr = '';
    try {
      dateStr = DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(nextHoliday['date'] as String));
    } catch (_) {
      dateStr = nextHoliday['date']?.toString() ?? '';
    }

    final colors = AppTheme.colors(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
        boxShadow: colors.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showAcademicLeavesModal(context, provider),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.celebration_rounded, color: Color(0xFF10B981), size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upcoming Break: ${nextHoliday['name'] ?? 'Holiday'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        dateStr,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Calendar',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF10B981),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFF10B981), size: 16),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Executive Shift Rules Bottom Sheet ────────────────────────────────────
  void _showScheduleModal(BuildContext context, VerificationProvider provider) {
    final rules = provider.settings['attendance_rules'] as Map<String, dynamic>?;
    String fmt(String? t) {
      if (t == null || t.isEmpty) return '--';
      try {
        final p = t.split(':');
        int h = int.parse(p[0]);
        final m = p[1];
        final period = h >= 12 ? 'PM' : 'AM';
        if (h > 12) h -= 12;
        if (h == 0) h = 12;
        return '$h:$m $period';
      } catch (_) {
        return t;
      }
    }

    final halfDay = fmt(rules?['half_day_limit'] as String?);
    final absentLimit = fmt(rules?['absent_limit'] as String?);
    final halfCheckout = fmt(rules?['half_day_checkout_limit'] as String?);
    final anytime = rules?['anytime_checkout_full_day'] == true;

    final colors = AppTheme.colors(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.policy_rounded, color: Color(0xFFFBBF24), size: 20),
                const SizedBox(width: 10),
                Text(
                  'Academic Shift Policy',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Official attendance parameters enforced by institutional gateway.',
              style: TextStyle(
                fontSize: 12,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            _buildPolicyTile(
              context,
              icon: Icons.hourglass_top_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: 'Half-Day Check-In Cutoff',
              desc: 'Scan after $halfDay marks morning half-day penalty.',
            ),
            const SizedBox(height: 10),
            _buildPolicyTile(
              context,
              icon: Icons.cancel_outlined,
              iconColor: const Color(0xFFEF4444),
              title: 'Strict Absent Cutoff',
              desc: 'Arrivals past $absentLimit marked completely absent.',
            ),
            const SizedBox(height: 10),
            _buildPolicyTile(
              context,
              icon: Icons.logout_rounded,
              iconColor: const Color(0xFF38BDF8),
              title: 'Departure Policy',
              desc: anytime 
                  ? 'Early departure allowed anytime with verified check-in.' 
                  : 'Checkout before $halfCheckout marks half-day early departure.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPolicyTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
  }) {
    final colors = AppTheme.colors(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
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
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // ── Academic Leaves & Institutional Calendar Modal ───────────────────────
  void _showAcademicLeavesModal(BuildContext context, VerificationProvider provider) {
    final colors = AppTheme.colors(context);
    final allHolidays = provider.holidays;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Group holidays by Year-Month key, e.g. "2026-10"
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final raw in allHolidays) {
      if (raw is! Map<String, dynamic>) continue;
      final dateStr = raw['date']?.toString() ?? '';
      final parsed = DateTime.tryParse(dateStr);
      if (parsed == null) continue;
      final key = DateFormat('yyyy-MM').format(parsed);
      grouped.putIfAbsent(key, () => []).add(raw);
    }

    final sortedKeys = grouped.keys.toList()..sort();

    final int totalCount = allHolidays.length;
    final int upcomingCount = allHolidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && !d.isBefore(today);
    }).length;
    final int thisMonthCount = allHolidays.where((h) {
      final d = DateTime.tryParse(h['date']?.toString() ?? '');
      return d != null && d.year == now.year && d.month == now.month;
    }).length;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          expand: false,
          builder: (ctx, scrollController) {
            return Column(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.calendar_month_rounded, color: Color(0xFF10B981), size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Academic Calendar & Leaves',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Official institutional schedule and leaves',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 20),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Row(
                    children: [
                      _buildModalSummaryPill(
                        label: 'Total Scheduled',
                        value: '$totalCount Days',
                        color: const Color(0xFF38BDF8),
                        colors: colors,
                      ),
                      const SizedBox(width: 8),
                      _buildModalSummaryPill(
                        label: '${DateFormat('MMM').format(now)} Breaks',
                        value: '$thisMonthCount Days',
                        color: const Color(0xFF10B981),
                        colors: colors,
                      ),
                      const SizedBox(width: 8),
                      _buildModalSummaryPill(
                        label: 'Upcoming',
                        value: '$upcomingCount Ahead',
                        color: const Color(0xFFA78BFA),
                        colors: colors,
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: colors.border.withValues(alpha: 0.6)),
                Expanded(
                  child: sortedKeys.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.event_busy_rounded, size: 48, color: colors.textMuted),
                              const SizedBox(height: 12),
                              Text(
                                'No scheduled academic breaks found',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colors.textPrimary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Institutional calendar updates will appear here',
                                style: TextStyle(fontSize: 12, color: colors.textMuted),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                          itemCount: sortedKeys.length,
                          itemBuilder: (ctx, groupIdx) {
                            final key = sortedKeys[groupIdx];
                            final groupHolidays = grouped[key]!;
                            final groupDate = DateTime.tryParse('$key-01');
                            final monthLabel = groupDate != null 
                                ? DateFormat('MMMM yyyy').format(groupDate) 
                                : key;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.only(top: groupIdx == 0 ? 0 : 16, bottom: 10),
                                  child: Row(
                                    children: [
                                      Text(
                                        monthLabel,
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: colors.surfaceElevated,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: colors.border),
                                        ),
                                        child: Text(
                                          '${groupHolidays.length} ${groupHolidays.length == 1 ? 'day' : 'days'}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ...groupHolidays.map((h) => _buildHolidayCardItem(h, today, colors)),
                              ],
                            );
                          },
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(modalCtx);
                              _switchTab(3);
                            },
                            icon: const Icon(Icons.add_task_rounded, size: 16),
                            label: const Text('Apply for Leave', style: TextStyle(fontWeight: FontWeight.w700)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF10B981),
                              side: const BorderSide(color: Color(0xFF10B981)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildHolidayCardItem(Map<String, dynamic> holiday, DateTime today, dynamic colors) {
    final dateStr = holiday['date']?.toString() ?? '';
    final parsed = DateTime.tryParse(dateStr);
    final isPast = parsed != null && parsed.isBefore(today);
    final isToday = parsed != null && parsed.year == today.year && parsed.month == today.month && parsed.day == today.day;
    final diff = parsed != null ? parsed.difference(today).inDays : -1;
    final isPersonal = holiday['is_personal_leave'] == true;
    final isFullDay = holiday['is_full_day'] != false;
    final name = holiday['name']?.toString() ?? 'Academic Holiday';

    Color statusColor;
    String statusText;
    if (isToday) {
      statusColor = const Color(0xFFF59E0B);
      statusText = 'TODAY';
    } else if (diff == 1) {
      statusColor = const Color(0xFF10B981);
      statusText = 'TOMORROW';
    } else if (diff > 1 && diff <= 7) {
      statusColor = const Color(0xFF10B981);
      statusText = 'IN $diff DAYS';
    } else if (!isPast) {
      statusColor = const Color(0xFF0EA5E9);
      statusText = 'UPCOMING';
    } else {
      statusColor = colors.textMuted;
      statusText = 'COMPLETED';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isToday ? const Color(0xFFF59E0B).withValues(alpha: 0.5) : colors.border,
          width: isToday ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: isPast 
                  ? colors.surface 
                  : (isPersonal ? const Color(0xFF6366F1) : const Color(0xFF10B981)).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isPast 
                    ? colors.border 
                    : (isPersonal ? const Color(0xFF6366F1) : const Color(0xFF10B981)).withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  parsed != null ? DateFormat('MMM').format(parsed).toUpperCase() : 'CAL',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: isPast ? colors.textMuted : (isPersonal ? const Color(0xFF6366F1) : const Color(0xFF10B981)),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  parsed != null ? parsed.day.toString().padLeft(2, '0') : '--',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isPast ? colors.textMuted : colors.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isPast ? colors.textSecondary : colors.textPrimary,
                    decoration: isPast ? TextDecoration.lineThrough : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      parsed != null ? DateFormat('EEEE').format(parsed) : '',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                        color: colors.textMuted.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isPersonal ? 'Faculty Leave' : (isFullDay ? 'Official Break' : 'Half Day'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isPersonal ? const Color(0xFF818CF8) : const Color(0xFF34D399),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              statusText,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: statusColor,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModalSummaryPill({
    required String label,
    required String value,
    required Color color,
    required dynamic colors,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Institutional Bottom Navigation Bar ──────────────────────────────────
  Widget _buildInstitutionalBottomNav() {
    final colors = AppTheme.colors(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border, width: 1.0)),
        boxShadow: colors.cardShadow,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, Icons.badge_rounded, Icons.badge_outlined, 'Pass'),
              _buildNavItem(1, Icons.pie_chart_rounded, Icons.pie_chart_outline_rounded, 'Ledger'),
              _buildNavItem(2, Icons.radar_rounded, Icons.radar_outlined, 'Radar'),
              _buildNavItem(3, Icons.event_available_rounded, Icons.event_available_outlined, 'Leaves'),
              _buildNavItem(4, Icons.person_rounded, Icons.person_outline_rounded, 'Profile'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData selectedIcon, IconData unselectedIcon, String label) {
    final colors = AppTheme.colors(context);
    final isSelected = _currentNavIndex == index;
    return InkWell(
      onTap: () => _switchTab(index),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? selectedIcon : unselectedIcon,
              color: isSelected ? colors.primary : colors.textMuted,
              size: 20,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? colors.primary : colors.textMuted,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _FacultyPassCard extends StatefulWidget {
  final UserModel? user;
  final AuthProvider auth;

  const _FacultyPassCard({required this.user, required this.auth});

  @override
  State<_FacultyPassCard> createState() => _FacultyPassCardState();
}

class _FacultyPassCardState extends State<_FacultyPassCard>
    with TickerProviderStateMixin {
  late AnimationController _flipController;
  late Animation<double> _flipAnimation;
  bool _isFlipped = false;

  // Smooth countdown — runs continuously at 60fps, no 1s jumps
  late AnimationController _countdownController;

  // Cached decoded image bytes — decoded once to prevent blink on setState
  Uint8List? _cachedImageBytes;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _flipAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _flipController, curve: Curves.easeInOutBack),
    );

    // Sync countdown to the current 10s epoch window for continuity
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final elapsedInCycle = (nowMs % 10000) / 10000.0; // 0.0..1.0 elapsed
    _countdownController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
      value: elapsedInCycle, // start mid-cycle so it's already in sync
    )..repeat();

    _decodeProfileImage(widget.user?.profilePic);
  }

  @override
  void didUpdateWidget(_FacultyPassCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?.profilePic != widget.user?.profilePic) {
      _decodeProfileImage(widget.user?.profilePic);
    }
  }

  void _decodeProfileImage(String? profilePic) {
    if (profilePic == null || profilePic.isEmpty) {
      _cachedImageBytes = null;
      return;
    }
    try {
      final clean = profilePic.trim().replaceAll(RegExp(r'\s+'), '');
      final isBase64 = clean.startsWith('data:image') ||
          (clean.length > 100 && !clean.startsWith('http'));
      if (isBase64) {
        final b64 = clean.contains(',') ? clean.split(',').last : clean;
        _cachedImageBytes = base64Decode(b64);
      } else {
        _cachedImageBytes = null;
      }
    } catch (_) {
      _cachedImageBytes = null;
    }
  }


  void _toggleFlip() {
    if (_isFlipped) {
      _flipController.reverse();
    } else {
      _flipController.forward();
    }
    setState(() => _isFlipped = !_isFlipped);
  }

  @override
  void dispose() {
    _flipController.dispose();
    _countdownController.dispose();
    super.dispose();
  }

  String get _passId {
    final id = widget.user?.teacherId ?? '00000000';
    final clean = id.replaceAll('-', '').toUpperCase();
    final maxLen = clean.length > 8 ? 8 : clean.length;
    return 'GF-${clean.substring(0, maxLen)}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _flipAnimation,
      builder: (context, _) {
        final value = _flipAnimation.value;
        final angle = value * pi;
        final isFront = value < 0.5;

        return Transform(
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle),
          alignment: Alignment.center,
          child: isFront
              ? _buildFront()
              : Transform(
                  transform: Matrix4.identity()..rotateY(pi),
                  alignment: Alignment.center,
                  child: _buildBack(),
                ),
        );
      },
    );
  }

  // ── Front of the Card ──────────────────────────────────────────────────
  Widget _buildFront() {
    final user = widget.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AspectRatio(
      aspectRatio: 1.50,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? const [Color(0xFF1F2444), Color(0xFF0C0D11)]
                : const [Color(0xFFFFFFFF), Color(0xFFF5F3FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : const Color(0xFF8B5CF6).withValues(alpha: 0.28),
            width: isDark ? 1.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.18 : 0.12),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.5) : Colors.black.withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            // ── Main body (landscape row layout) ──────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left: badge, photo
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.transparent : const Color(0xFF7C3AED).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF7C3AED),
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              'FACULTY PASS',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF7C3AED),
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          const Spacer(flex: 1),
                          Expanded(
                            flex: 12,
                            child: _buildPassportPhoto(user, isDark),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Right: name, info rows
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Spacer(flex: 1),
                          Text(
                            user?.fullName.toUpperCase() ?? 'FACULTY MEMBER',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              letterSpacing: 0.3,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const Spacer(flex: 2),
                          _buildInfoRow(Icons.badge_outlined, 'REG NO', user?.regNo ?? '-', isDark),
                          const SizedBox(height: 3),
                          _buildInfoRow(Icons.apartment_outlined, 'DEPT', _formatDept(user?.department), isDark),
                          const SizedBox(height: 3),
                          _buildInfoRow(Icons.person_outline_rounded, 'ROLE', _formatRole(user?.role), isDark),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // ── Dashed separator ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: CustomPaint(
                painter: _DashedLinePainter(
                  color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFCBD5E1),
                ),
                size: const Size(double.infinity, 1),
              ),
            ),
            // ── Bottom stub ───────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _toggleFlip,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0A0C14) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: isDark ? const Color(0xFF23253A) : const Color(0xFFE2E8F0)),
                      ),
                      child: Icon(
                        Icons.qr_code_scanner_rounded,
                        color: isDark ? const Color(0xFF6D64BA) : const Color(0xFF7C3AED),
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'PASS ID',
                        style: TextStyle(
                          fontSize: 7,
                          color: isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF64748B),
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _passId,
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: isDark ? const Color(0xFFB89DF8) : const Color(0xFF7C3AED),
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () async {
                      await widget.auth.logout();
                      if (context.mounted) {
                        Navigator.pushReplacementNamed(context, '/login');
                      }
                    },
                    icon: Icon(
                      Icons.logout_rounded,
                      color: isDark ? const Color(0xFFE05B5B) : const Color(0xFFE11D48),
                      size: 22,
                    ),
                    tooltip: 'Sign Out',
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Back of the Card (ATM landscape — QR right, info left) ────────────
  Widget _buildBack() {
    final user = widget.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AspectRatio(
      aspectRatio: 1.50,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? const [Color(0xFF1F2444), Color(0xFF0C0D11)]
                : const [Color(0xFFFFFFFF), Color(0xFFF5F3FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? const Color(0xFF7C3AED).withValues(alpha: 0.45)
                : const Color(0xFF7C3AED).withValues(alpha: 0.35),
            width: isDark ? 1.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.2 : 0.12),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.2 : 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.qr_code_rounded, color: Color(0xFF7C3AED), size: 13),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'FACULTY QR PASS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  letterSpacing: 1,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ]),
                          const Spacer(),
                          AnimatedBuilder(
                            animation: _countdownController,
                            builder: (context, _) {
                              final remaining = 1.0 - _countdownController.value;
                              final secsLeft = (remaining * 10).ceil().clamp(1, 10);
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 42,
                                    height: 42,
                                    child: CircularProgressIndicator(
                                      value: remaining,
                                      strokeWidth: 2.5,
                                      backgroundColor: const Color(0xFF7C3AED).withValues(alpha: 0.15),
                                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF7C3AED)),
                                    ),
                                  ),
                                  Text(
                                    '${secsLeft}s',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF7C3AED),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            user?.fullName.toUpperCase() ?? '',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF1E293B),
                              letterSpacing: 0.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _toggleFlip,
                            child: Row(children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.12 : 0.08),
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.25)),
                                ),
                                child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF7C3AED), size: 16),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Tap to flip back',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark ? Colors.white.withValues(alpha: 0.3) : const Color(0xFF64748B),
                                ),
                              ),
                            ]),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 6,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0C0C14) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF7C3AED).withValues(alpha: 0.2)
                                : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: isDark
                              ? null
                              : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)],
                        ),
                        child: Center(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final qrSize = constraints.maxWidth.clamp(80.0, 160.0);
                              return DynamicQrWidget(
                                facultyId: user?.teacherId ?? '00000000',
                                size: qrSize,
                                isDark: isDark,
                              );
                            },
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
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  Widget _buildInfoRow(IconData icon, String label, String value, bool isDark) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0A0C14) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: isDark ? const Color(0xFF23253A) : const Color(0xFFE2E8F0)),
          ),
          child: Icon(icon, color: isDark ? const Color(0xFF6D64BA) : const Color(0xFF7C3AED), size: 14),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: isDark ? Colors.white.withValues(alpha: 0.4) : const Color(0xFF64748B),
              letterSpacing: 1.0,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          ':',
          style: TextStyle(
              color: isDark ? Colors.white.withValues(alpha: 0.25) : const Color(0xFF94A3B8),
              fontSize: 10,
              fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
              letterSpacing: 0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildPassportPhoto(UserModel? user, bool isDark) {
    final hasPhoto = user?.profilePic != null && user!.profilePic!.isNotEmpty;
    return Align(
      alignment: Alignment.bottomLeft,
      child: AspectRatio(
        aspectRatio: 0.75,
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.5) : const Color(0xFF7C3AED).withValues(alpha: 0.45),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.5) : Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: hasPhoto
                ? _buildImageWidget(user.profilePic!, user)
                : _buildPlaceholderPhoto(user),
          ),
        ),
      ),
    );
  }

  Widget _buildImageWidget(String profilePic, UserModel user) {
    // Use cached bytes — never re-decode on timer setState
    if (_cachedImageBytes != null) {
      return Image.memory(
        _cachedImageBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _buildPlaceholderPhoto(user),
      );
    }
    // Fallback: network URL
    final clean = profilePic.trim().replaceAll(RegExp(r'\s+'), '');
    if (!clean.startsWith('http')) return _buildPlaceholderPhoto(user);
    return Image.network(
      profilePic,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => _buildPlaceholderPhoto(user),
    );
  }

  Widget _buildPlaceholderPhoto(UserModel? user) {
    return Container(
      color: const Color(0xFF7C3AED).withValues(alpha: 0.2),
      child: Center(
        child: Text(
          user?.initials ?? '?',
          style: const TextStyle(
              color: Color(0xFF7C3AED),
              fontWeight: FontWeight.w900,
              fontSize: 20),
        ),
      ),
    );
  }

  String _formatDept(String? dept) {
    if (dept == null || dept.isEmpty) return '-';
    final map = {
      'Computer Science': 'CSE',
      'Electronics': 'EEE/ECE',
      'Mittal School of Business': 'MSB',
      'School of Law': 'LAW',
      'Hotel Management': 'HM',
      'Architecture': 'ARCH',
      'Agriculture': 'AGRI',
      'Pharmacy': 'PHARMA',
      'Allied Medical': 'PHYSIO',
      'Computer Applications': 'IT',
      'Media': 'MEDIA',
      'Physical Education': 'PE',
      'Humanities': 'HSS',
      'Sciences': 'SCI',
    };
    for (final e in map.entries) {
      if (dept.contains(e.key)) return e.value;
    }
    final match = RegExp(r'\((.*?)\)').firstMatch(dept);
    if (match != null) return match.group(1)!;
    return dept.length > 8 ? '${dept.substring(0, 8)}…' : dept;
  }

  String _formatRole(String? role) {
    if (role == null || role.isEmpty) return 'FACULTY';
    
    final r = role.toLowerCase();
    if (r.contains('head of department') || r.contains('hod')) return 'HOD';
    if (r.contains('teaching assistant')) return 'TA';
    if (r.contains('assistant professor')) return 'ASST PROF';
    if (r.contains('associate professor')) return 'ASSOC PROF';
    if (r.contains('professor')) return 'PROF';
    if (r.contains('dean')) return 'DEAN';
    if (r.contains('director')) return 'DIR';
    if (r.contains('lab assistant')) return 'LAB ASST';

    if (role.contains('(')) return role.split('(')[0].trim().toUpperCase();
    
    // Fallback: truncate if still too long (e.g., > 12 chars)
    if (role.length > 12) return '${role.substring(0, 10).toUpperCase()}...';
    
    return role.toUpperCase();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Painters
// ═══════════════════════════════════════════════════════════════════════════

class _DashedLinePainter extends CustomPainter {
  final Color color;
  const _DashedLinePainter({this.color = const Color(0x1FFFFFFF)});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const dashW = 8.0;
    const dashSpace = 6.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashW, 0), paint);
      x += dashW + dashSpace;
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter oldDelegate) => oldDelegate.color != color;
}
