import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

import '../providers/verification_provider.dart';
import '../models/attendance_log_model.dart';
import '../../../shared/widgets/custom_loader.dart';
import '../../../core/theme/app_theme.dart';

class AttendanceStatsScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;
  const AttendanceStatsScreen({super.key, this.onBackToHome});

  @override
  State<AttendanceStatsScreen> createState() => _AttendanceStatsScreenState();
}

class _AttendanceStatsScreenState extends State<AttendanceStatsScreen> {
  bool _isSemester = false; // false = monthly, true = semester

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<VerificationProvider>().fetchStats();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VerificationProvider>();
    final stats = provider.stats;
    final isLoading = provider.isLoadingStats;

    final currentData = _isSemester 
        ? (stats != null ? stats['semester'] as Map<String, dynamic>? : null) 
        : (stats != null ? stats['monthly'] as Map<String, dynamic>? : null);
    final double attended = (currentData?['attended'] ?? 0).toDouble();
    final double approvedFullLeaves = (currentData?['approved_full_leaves'] ?? 0).toDouble();
    final double approvedHalfLeaves = (currentData?['approved_half_leaves'] ?? 0).toDouble();
    final double unapprovedAbsences = (currentData?['unapproved_absences'] ?? 0).toDouble();
    final double unapprovedHalfDays = (currentData?['unapproved_half_days'] ?? 0).toDouble();
    final double deductionPct = (currentData?['deduction_pct'] ?? 0).toDouble();
    final double effectiveAttended = attended + approvedFullLeaves + (approvedHalfLeaves * 0.5);
    final double totalUnapproved = unapprovedAbsences + (unapprovedHalfDays * 0.5);
    final double total = effectiveAttended + totalUnapproved;
    
    final Map<String, dynamic>? eventsData = stats != null ? stats['events'] as Map<String, dynamic>? : null;
    
    final List<dynamic> rawLogs = currentData?['logs'] ?? [];
    
    // 1. Filter out intermediate failures (only show successes or final results)
    List<AttendanceLogModel> logs = rawLogs
        .map((e) => AttendanceLogModel.fromJson(e as Map<String, dynamic>))
        .where((log) {
          if (log.isSuccess) return true;
          if (log.attendanceMark == 'absent') return true;
          return false;
        }).toList();

    return Scaffold(
      backgroundColor: AppTheme.colors(context).bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.colors(context).surface,
              border: Border.all(color: AppTheme.colors(context).border),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded, color: AppTheme.colors(context).textPrimary, size: 14),
          ),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else if (widget.onBackToHome != null) {
              widget.onBackToHome!();
            }
          },
        ),
        title: Text(
          'Attendance Insights',
          style: GoogleFonts.inter(
            color: AppTheme.colors(context).textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: isLoading && stats == null
          ? const Center(child: CustomLoader(color: AppTheme.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Stats Card (Header)
                  _buildStatsHeader(attended, approvedFullLeaves, approvedHalfLeaves, totalUnapproved, deductionPct, effectiveAttended, total),
                  
                  if (!_isSemester && eventsData != null) ...[
                    const SizedBox(height: 16),
                    _buildEventsStats(eventsData),
                  ],
                  
                  const SizedBox(height: 24),

                  // 2. Range Toggle
                  _buildToggle(),
                  const SizedBox(height: 24),

                  // 3. Attendance Log Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'DETAILED ACTIVITY LOG',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: AppTheme.colors(context).textMuted,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.colors(context).surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.colors(context).border),
                        ),
                        child: Text(
                          '${logs.length} ${logs.length == 1 ? 'RECORD' : 'RECORDS'}',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.colors(context).textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  logs.isEmpty
                      ? _buildEmptyState()
                      : ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: logs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) => _buildLogItem(logs[index]),
                        ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildStatsHeader(double attended, double approvedFullLeaves, double approvedHalfLeaves, double totalUnapproved, double deductionPct, double effectiveAttended, double total) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.colors(context).surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.colors(context).border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Card Top Meta Row
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.pie_chart_rounded, size: 14, color: AppTheme.primaryLight),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'ATTENDANCE RATIO',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: AppTheme.colors(context).textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (deductionPct > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: AppTheme.errorBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.trending_down_rounded, size: 12, color: AppTheme.error),
                      const SizedBox(width: 4),
                      Text(
                        '-${deductionPct.toStringAsFixed(1)}% SALARY',
                        style: GoogleFonts.inter(
                          color: AppTheme.error,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),

          // Donut Chart
          SizedBox(
            height: 190,
            child: Stack(
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 4,
                    centerSpaceRadius: 62,
                    startDegreeOffset: -90,
                    sections: total == 0
                        ? [
                            PieChartSectionData(
                              color: AppTheme.colors(context).surfaceElevated,
                              value: 1,
                              title: '',
                              radius: 16,
                            ),
                          ]
                        : [
                            PieChartSectionData(
                              color: AppTheme.primary,
                              value: attended == 0 ? 0.01 : attended,
                              title: '',
                              radius: 16,
                            ),
                            PieChartSectionData(
                              color: const Color(0xFF06B6D4),
                              value: (approvedFullLeaves + approvedHalfLeaves * 0.5) == 0 ? 0.01 : (approvedFullLeaves + approvedHalfLeaves * 0.5),
                              title: '',
                              radius: 16,
                            ),
                            PieChartSectionData(
                              color: AppTheme.error,
                              value: totalUnapproved == 0 ? 0.01 : totalUnapproved,
                              title: '',
                              radius: 16,
                            ),
                          ],
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${effectiveAttended.toStringAsFixed(effectiveAttended == effectiveAttended.toInt() ? 0 : 1)} / ${total.toStringAsFixed(total == total.toInt() ? 0 : 1)}',
                        style: GoogleFonts.inter(
                          color: AppTheme.colors(context).textPrimary,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'ATTENDED DAYS',
                        style: GoogleFonts.inter(
                          color: AppTheme.colors(context).textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Divider
          Divider(height: 1, color: AppTheme.colors(context).border),
          const SizedBox(height: 16),

          // KPI 2x2 Grid
          Row(
            children: [
              _buildStatTile('Attended', attended.toStringAsFixed(attended == attended.toInt() ? 0 : 1), AppTheme.primaryLight),
              const SizedBox(width: 10),
              _buildStatTile('Absent', totalUnapproved.toStringAsFixed(totalUnapproved == totalUnapproved.toInt() ? 0 : 1), AppTheme.error),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildStatTile('Full Leave', approvedFullLeaves.toStringAsFixed(approvedFullLeaves == approvedFullLeaves.toInt() ? 0 : 1), const Color(0xFF06B6D4)),
              const SizedBox(width: 10),
              _buildStatTile('Half Leave', approvedHalfLeaves.toStringAsFixed(approvedHalfLeaves == approvedHalfLeaves.toInt() ? 0 : 1), AppTheme.warning),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: AppTheme.colors(context).surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.colors(context).border.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.colors(context).textSecondary,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.colors(context).textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventsStats(Map<String, dynamic> events) {
    final int total = events['total_mandatory'] ?? 0;
    if (total == 0) return const SizedBox();

    final int attended = events['attended'] ?? 0;
    final int missed = events['missed'] ?? 0;
    final double deduction = (events['deduction_pct'] ?? 0).toDouble();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.colors(context).surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.success.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.success.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.event_available_rounded, color: AppTheme.success, size: 16),
              ),
              const SizedBox(width: 10),
              Text(
                'Mandatory Events',
                style: GoogleFonts.inter(
                  color: AppTheme.colors(context).textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (deduction > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.errorBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    '-${deduction.toStringAsFixed(1)}% PENALTY',
                    style: GoogleFonts.inter(
                      color: AppTheme.error,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildStatInfo('Total', total.toString(), AppTheme.colors(context).textSecondary),
              const SizedBox(width: 8),
              _buildStatInfo('Attended', attended.toString(), AppTheme.success),
              const SizedBox(width: 8),
              _buildStatInfo('Missed', missed.toString(), AppTheme.error),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatInfo(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: AppTheme.colors(context).surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.colors(context).border.withValues(alpha: 0.6)),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.colors(context).textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.colors(context).textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToggle() {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.colors(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.colors(context).border),
      ),
      child: Row(
        children: [
          Expanded(child: _buildToggleButton('Monthly History', !_isSemester, () => setState(() => _isSemester = false))),
          Expanded(child: _buildToggleButton('Semester Summary', _isSemester, () => setState(() => _isSemester = true))),
        ],
      ),
    );
  }

  Widget _buildToggleButton(String label, bool isSelected, VoidCallback onTap) {
    final colors = AppTheme.colors(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? (isDark ? AppTheme.surfaceLight : colors.surfaceElevated) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected ? Border.all(color: colors.border) : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: isDark ? Colors.black.withValues(alpha: 0.25) : colors.cardShadow.first.color,
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            color: isSelected ? (isDark ? colors.textPrimary : colors.primary) : colors.textMuted,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildLogItem(AttendanceLogModel log) {
    final dateStr = DateFormat('dd MMM, yyyy').format(log.timestamp);
    final isSuccess = log.isSuccess;
    final isAbsent = log.isAbsent;
    final isHalfDay = log.isHalfDay;
    final isLeave = log.isLeave;
    
    String statusLabel = log.statusDisplay;
    Color statusColor = AppTheme.success;
    Color statusBg = AppTheme.successBg;
    IconData statusIcon = Icons.check_circle_rounded;
    
    if (isAbsent) {
      statusColor = AppTheme.error;
      statusBg = AppTheme.errorBg;
      statusIcon = Icons.cancel_rounded;
    } else if (isLeave) {
      statusColor = AppTheme.primary;
      statusBg = AppTheme.primary.withValues(alpha: 0.12);
      statusIcon = Icons.event_note_rounded;
    } else if (isHalfDay) {
      statusColor = AppTheme.warning;
      statusBg = AppTheme.warningBg;
      statusIcon = Icons.timelapse_rounded;
    } else if (!isSuccess) {
      statusColor = AppTheme.error;
      statusBg = AppTheme.errorBg;
      statusIcon = Icons.error_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.colors(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.colors(context).border),
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(statusIcon, color: statusColor, size: 18),
          ),
          const SizedBox(width: 12),

          // Date & Time
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateStr,
                  style: GoogleFonts.inter(
                    color: AppTheme.colors(context).textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.access_time_rounded, size: 11, color: AppTheme.colors(context).textMuted),
                    const SizedBox(width: 4),
                    Text(
                      isAbsent ? 'No scan record' : DateFormat('hh:mm a').format(log.timestamp),
                      style: GoogleFonts.inter(
                        color: AppTheme.colors(context).textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: statusColor.withValues(alpha: 0.25)),
            ),
            child: Text(
              statusLabel.toUpperCase(),
              style: GoogleFonts.inter(
                color: statusColor,
                fontWeight: FontWeight.w800,
                fontSize: 10,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
      decoration: BoxDecoration(
        color: AppTheme.colors(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.colors(context).border),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.colors(context).surfaceElevated,
            ),
            child: Icon(Icons.history_toggle_off_rounded, color: AppTheme.colors(context).textMuted, size: 36),
          ),
          const SizedBox(height: 14),
          Text(
            'No Records Found',
            style: GoogleFonts.inter(
              color: AppTheme.colors(context).textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'There are no verified scans for this duration.',
            style: GoogleFonts.inter(
              color: AppTheme.colors(context).textMuted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
