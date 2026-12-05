import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';
import 'report_email_settings.dart';

// Brand & Modern Palette (Deep Navy #1B2A5B matching user swatch)
const reportNavy = Color(0xFF1B2A5B);      // Deep Brand Navy
const reportHeaderNavy = Color(0xFF1B2A5B); // Swatch Navy for all Table Headers
const reportSlate = Color(0xFF334155);     // Slate 700
const reportMuted = Color(0xFF64748B);     // Slate 500
const reportBorder = Color(0xFFE2E8F0);    // Slate 200
const reportSurface = Color(0xFFF8FAFC);   // Slate 50

// Vibrant Metrics Colors
const metricBlue = Color(0xFF2563EB);      // Total Requests
const metricBlueBg = Color(0xFFEFF6FF);
const metricGreen = Color(0xFF10B981);     // Completed
const metricGreenBg = Color(0xFFECFDF5);
const metricAmber = Color(0xFFF59E0B);     // Pending
const metricAmberBg = Color(0xFFFFFBEB);
const metricPurple = Color(0xFF8B5CF6);    // Completion Rate
const metricPurpleBg = Color(0xFFF5F3FF);
const metricTeal = Color(0xFF0D9488);      // Beneficiaries
const metricTealBg = Color(0xFFF0FDFA);
const metricGold = Color(0xFFEAB308);      // Reviews
const metricGoldBg = Color(0xFFFEF9C3);
const metricRed = Color(0xFFEF4444);       // Cancelled / Escalated
const metricRedBg = Color(0xFFFEF2F2);

// Harmonious Bar Chart Palette
const chartColors = [
  Color(0xFF2563EB), // Blue
  Color(0xFF10B981), // Emerald
  Color(0xFFF59E0B), // Amber
  Color(0xFFEC4899), // Pink
  Color(0xFF8B5CF6), // Purple
  Color(0xFF06B6D4), // Cyan
  Color(0xFF64748B), // Slate
];

class ReportPage extends StatefulWidget {
  final VoidCallback? onOpenEmailSettings;
  const ReportPage({super.key, this.onOpenEmailSettings});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  late DateTime _from;
  late DateTime _to;
  Map<String, dynamic>? _report;
  bool _loading = false;
  bool _exporting = false;
  String? _error;
  int _request = 0;
  String? _activePreset = 'this_month';

  String _date(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
  String _formatDisplayDate(dynamic dateVal) {
    if (dateVal == null) return '';
    try {
      final dt = DateTime.parse(dateVal.toString());
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return dateVal.toString();
    }
  }
  bool get _dirty =>
      _report == null ||
      _report!['from'] != _date(_from) ||
      _report!['to'] != _date(_to);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    _to = DateTime(now.year, now.month, now.day);
    _from = DateTime(now.year, now.month, 1);
    _activePreset = 'this_month';
    _load();
  }

  Future<void> _pick(bool from) async {
    final date = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: from ? 'From date (IST)' : 'To date (IST, inclusive)',
    );
    if (date != null && mounted) {
      setState(() {
        _activePreset = null;
        if (from) {
          _from = date;
          if (_from.isAfter(_to)) {
            _to = _from;
          }
        } else {
          _to = date;
          if (_to.isBefore(_from)) {
            _from = _to;
          }
        }
      });
      _load();
    }
  }

  void _applyPreset(String preset) {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    final today = DateTime(now.year, now.month, now.day);
    DateTime newFrom;
    DateTime newTo = today;

    if (preset == 'this_month') {
      newFrom = DateTime(today.year, today.month, 1);
    } else if (preset == 'last_month') {
      final firstOfThisMonth = DateTime(today.year, today.month, 1);
      final lastOfLastMonth = firstOfThisMonth.subtract(const Duration(days: 1));
      newFrom = DateTime(lastOfLastMonth.year, lastOfLastMonth.month, 1);
      newTo = DateTime(lastOfLastMonth.year, lastOfLastMonth.month, lastOfLastMonth.day);
    } else if (preset == '30d') {
      newFrom = today.subtract(const Duration(days: 29));
    } else if (preset == '7d') {
      newFrom = today.subtract(const Duration(days: 6));
    } else {
      return;
    }

    setState(() {
      _activePreset = preset;
      _from = newFrom;
      _to = newTo;
    });
    _load();
  }

  Future<void> _load() async {
    if (_from.isAfter(_to)) {
      setState(() => _error = 'From date must be on or before To date.');
      return;
    }
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Api.get(
        '/reports/summary?from=${_date(_from)}&to=${_date(_to)}',
        useCache: false,
      );
      if (mounted && request == _request) {
        setState(() => _report = Map<String, dynamic>.from(result));
      }
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e.toString());
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _export(String format) async {
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final result = await Api.get(
        '/reports/summary?from=${_report!['from']}&to=${_report!['to']}&format=$format',
        useCache: false,
        timeout: const Duration(seconds: 120),
      );
      final url = Uri.base.resolve('${Api.base}${result['download_path']}');
      if (!await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      )) {
        throw Exception('Unable to open the download. Please try again.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final s = r?['summary'];
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 700;
    final isDesktop = width >= 960;

    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 24,
        vertical: 20,
      ),
      children: [
        _buildHeroControlCard(isMobile),
        if (_loading || _exporting) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(
              minHeight: 4,
              backgroundColor: Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(metricBlue),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          _buildErrorBanner(),
        ],
        if (r != null) ...[
          const SizedBox(height: 20),
          if ((s?['total'] ?? 0) == 0) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, color: Color(0xFFB45309), size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No care requests recorded between ${_formatDisplayDate(r['from'])} and ${_formatDisplayDate(r['to'])}. Showing zero metrics.',
                      style: const TextStyle(
                        color: Color(0xFF92400E),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          _buildKpiSection(r, s),
          const SizedBox(height: 16),
          _buildSubMetricsBar(r, s, isMobile),
          const SizedBox(height: 10),

          // Structured Responsive Grid & Sections
          _buildSectionsAndCharts(r, isDesktop),

          // Notes Card
          if ((r['notes'] as List).isNotEmpty) ...[
            const SizedBox(height: 24),
            _buildNotesCard(r['notes'] as List),
          ],
          const SizedBox(height: 48),
        ],
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // HERO STAT PILL HELPER
  // ─────────────────────────────────────────────────────────────────
  Widget _buildStatPill({
    required IconData icon,
    required String label,
    required String count,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                '$label: ',
                style: const TextStyle(fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.w500),
              ),
              Text(
                count,
                style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // HERO CONTROL CARD (NAVY GRADIENT HEADER, EXPORT BUTTONS & DATE CONTROLS)
  // ─────────────────────────────────────────────────────────────────
  Widget _buildHeroControlCard(bool isMobile) {
    final r = _report;
    final s = (r?['summary'] ?? r?['status']) as Map<String, dynamic>?;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title & Action Buttons Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(
                        Icons.bar_chart_rounded,
                        color: AppColors.gold,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Reports & Analytics',
                            style: TextStyle(
                              fontSize: isMobile ? 18 : 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isMobile
                                ? 'Performance metrics & operations audit'
                                : 'Performance metrics, hospital response times & operations audit',
                            maxLines: 2,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isMobile) ...[
                const SizedBox(width: 12),
                _buildExportAndActionButtons(isMobile),
              ],
            ],
          ),

          if (isMobile) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _buildExportAndActionButtons(isMobile),
            ),
          ],

          const SizedBox(height: 14),

          // Stat Summary Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatPill(
                  icon: Icons.receipt_long_rounded,
                  label: 'Total Volume',
                  count: '${s?['total'] ?? 0}',
                  color: const Color(0xFF38BDF8),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.check_circle_rounded,
                  label: 'Completed',
                  count: '${s?['completed'] ?? 0}',
                  color: const Color(0xFF10B981),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.pending_actions_rounded,
                  label: 'Pending',
                  count: '${s?['pending'] ?? 0}',
                  color: const Color(0xFFF59E0B),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.groups_rounded,
                  label: 'Beneficiaries',
                  count: '${r?['beneficiaries'] ?? 0}',
                  color: const Color(0xFFA855F7),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.star_rounded,
                  label: 'Reviews',
                  count: '${r?['reviews'] ?? 0}',
                  color: AppColors.gold,
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.local_hospital_rounded,
                  label: 'Hospitals',
                  count: '${r?['hospitals'] is List ? (r!['hospitals'] as List).length : (r?['hospitals'] is Map ? (r!['hospitals'] as Map).length : 0)}',
                  color: const Color(0xFF0EA5E9),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.12),
          ),
          const SizedBox(height: 14),

          // Date Filters & Quick Presets Row
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Quick preset pills
              _buildPresetPills(),
              const SizedBox(width: 4),

              // From Date Picker
              InkWell(
                onTap: _loading ? null : () => _pick(true),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.gold),
                      const SizedBox(width: 8),
                      Text(
                        'From: ${DateFormat('dd/MM/yyyy').format(_from)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // To Date Picker
              InkWell(
                onTap: _loading ? null : () => _pick(false),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.gold),
                      const SizedBox(width: 8),
                      Text(
                        'To: ${DateFormat('dd/MM/yyyy').format(_to)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Apply Dates Button
              FilledButton.icon(
                onPressed: _loading ? null : _load,
                style: FilledButton.styleFrom(
                  backgroundColor: _dirty ? AppColors.gold : Colors.white.withValues(alpha: 0.16),
                  foregroundColor: _dirty ? AppColors.navy : Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  elevation: _dirty ? 2 : 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _loading
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Icon(Icons.refresh_rounded, size: 16, color: _dirty ? AppColors.navy : Colors.white),
                label: Text(
                  _loading ? 'Loading...' : (_dirty ? 'Apply dates' : 'Refresh'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: _dirty ? AppColors.navy : Colors.white,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          // Info row with IST indicator & dirty alert
          Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 14, color: Colors.white60),
              const SizedBox(width: 5),
              const Expanded(
                child: Text(
                  'Dates are inclusive, in India Standard Time (IST).',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ),
              if (_dirty && _report != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 13, color: AppColors.gold),
                      SizedBox(width: 4),
                      Text(
                        'Dates changed • Click Apply',
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // ACTION BUTTONS (PDF, EXCEL & EMAIL SETTINGS)
  // ─────────────────────────────────────────────────────────────────
  Widget _buildExportAndActionButtons(bool isMobile) {
    final canExport = !_loading && !_exporting && _report != null;

    final excelButton = ElevatedButton.icon(
      onPressed: canExport ? () => _export('xlsx') : null,
      style: ElevatedButton.styleFrom(
        foregroundColor: AppColors.navy,
        backgroundColor: canExport ? AppColors.gold : Colors.white24,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        elevation: canExport ? 1 : 0,
      ),
      icon: Icon(Icons.table_view_rounded, size: 16, color: canExport ? AppColors.navy : Colors.white54),
      label: Text(
        'Excel',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: canExport ? AppColors.navy : Colors.white54),
      ),
    );

    final pdfButton = ElevatedButton.icon(
      onPressed: canExport ? () => _export('pdf') : null,
      style: ElevatedButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: canExport ? const Color(0xFFEF4444) : Colors.white12,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        elevation: canExport ? 1 : 0,
      ),
      icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
      label: const Text(
        'PDF',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
      ),
    );

    final emailButton = OutlinedButton.icon(
      onPressed: () {
        if (widget.onOpenEmailSettings != null) {
          widget.onOpenEmailSettings!();
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const Scaffold(
                body: SafeArea(
                  child: ReportEmailSettingsPage(showBack: true),
                ),
              ),
            ),
          );
        }
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1.1),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      icon: const Icon(Icons.mark_email_read_rounded, size: 16, color: AppColors.gold),
      label: const Text(
        'Email Settings',
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: Colors.white),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        excelButton,
        const SizedBox(width: 8),
        pdfButton,
        const SizedBox(width: 8),
        emailButton,
      ],
    );
  }

  Widget _buildPresetPills() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      padding: const EdgeInsets.all(3),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildPresetButton('This Month', 'this_month'),
            _buildPresetButton('Last Month', 'last_month'),
            _buildPresetButton('30 Days', '30d'),
            _buildPresetButton('7 Days', '7d'),
          ],
        ),
      ),
    );
  }

  Widget _buildPresetButton(String title, String preset) {
    final isActive = _activePreset == preset;
    return InkWell(
      onTap: _loading ? null : () => _applyPreset(preset),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? AppColors.gold : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
            color: isActive ? AppColors.navy : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: metricRedBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: metricRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFF991B1B)),
            onPressed: () => setState(() => _error = null),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // KPI STATS CARDS
  // ─────────────────────────────────────────────────────────────────
  Widget _buildKpiSection(Map<String, dynamic> r, dynamic s) {
    final completionRateNum = (s['completion_rate'] as num?)?.toDouble();
    final completionRateStr = completionRateNum == null
        ? 'n.a.'
        : '${(completionRateNum * 100).toStringAsFixed(1)}%';

    final kpis = [
      _KpiData(
        title: 'Total Requests',
        value: '${s['total']}',
        subtext: 'Service & care volume',
        icon: Icons.assignment_rounded,
        color: metricBlue,
        bgColor: metricBlueBg,
      ),
      _KpiData(
        title: 'Completed',
        value: '${s['completed']}',
        subtext: s['total'] != null && s['total'] > 0
            ? '${((s['completed'] / s['total']) * 100).toStringAsFixed(0)}% of total'
            : 'Closed requests',
        icon: Icons.check_circle_rounded,
        color: metricGreen,
        bgColor: metricGreenBg,
      ),
      _KpiData(
        title: 'Pending',
        value: '${s['pending']}',
        subtext: 'Active / ongoing care',
        icon: Icons.pending_actions_rounded,
        color: metricAmber,
        bgColor: metricAmberBg,
      ),
      _KpiData(
        title: 'Completion Rate',
        value: completionRateStr,
        subtext: 'Resolution ratio',
        icon: Icons.trending_up_rounded,
        color: metricPurple,
        bgColor: metricPurpleBg,
        progress: completionRateNum,
      ),
      _KpiData(
        title: 'Beneficiaries',
        value: '${r['beneficiaries']}',
        subtext: 'Registered seniors',
        icon: Icons.elderly_rounded,
        color: metricTeal,
        bgColor: metricTealBg,
      ),
      _KpiData(
        title: 'Reviews',
        value: '${r['reviews']}',
        subtext: 'Feedback submitted',
        icon: Icons.star_rounded,
        color: metricGold,
        bgColor: metricGoldBg,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w > 1050 ? 6 : (w > 650 ? 3 : 2);
        final itemWidth = (w - (cols - 1) * 12) / cols;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: kpis.map((kpi) {
            return SizedBox(
              width: itemWidth,
              child: _buildModernKpiCard(kpi),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildModernKpiCard(_KpiData kpi) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: reportBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  kpi.title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: reportMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: kpi.bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(kpi.icon, color: kpi.color, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            kpi.value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: reportNavy,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            kpi.subtext,
            style: const TextStyle(
              fontSize: 11.5,
              color: reportMuted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (kpi.progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: kpi.progress!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: const Color(0xFFF1F5F9),
                valueColor: AlwaysStoppedAnimation<Color>(kpi.color),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubMetricsBar(Map<String, dynamic> r, dynamic s, bool isMobile) {
    final avgRating = (r['average_rating'] as num?)?.toStringAsFixed(1) ?? 'n.a.';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: reportBorder),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildInfoChip(
            icon: Icons.calendar_month_rounded,
            color: metricBlue,
            bgColor: metricBlueBg,
            label: 'Period: ${_formatDisplayDate(r['from'])} - ${_formatDisplayDate(r['to'])}',
          ),
          _buildInfoChip(
            icon: Icons.phonelink_erase_rounded,
            color: metricAmber,
            bgColor: metricAmberBg,
            label: 'Without mobile: ${r['without_mobile']}',
          ),
          _buildInfoChip(
            icon: Icons.cancel_outlined,
            color: metricRed,
            bgColor: metricRedBg,
            label: 'Cancelled: ${s['cancelled']}',
          ),
          _buildInfoChip(
            icon: Icons.star_rate_rounded,
            color: metricGold,
            bgColor: metricGoldBg,
            label: 'Average rating: $avgRating / 5',
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String label,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: reportSlate,
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // RESPONSIVE SECTIONS & CHARTS (BALANCED 2-COLUMN GRID ON DESKTOP)
  // ─────────────────────────────────────────────────────────────────
  Widget _buildSectionsAndCharts(Map<String, dynamic> r, bool isDesktop) {
    final sections = (r['sections'] as List).map((x) {
      final s = Map<String, dynamic>.from(x as Map);
      final title = (s['title'] ?? '').toString();
      if (title.contains('Request Types @ Hospitals')) {
        final headers = List<dynamic>.from(s['headers'] as List? ?? []);
        final removeIndices = <int>{};
        for (int i = 0; i < headers.length; i++) {
          final h = headers[i].toString().toLowerCase();
          if (h.contains('tele') || h.contains('other')) {
            removeIndices.add(i);
          }
        }
        if (removeIndices.isNotEmpty) {
          final newHeaders = <dynamic>[];
          for (int i = 0; i < headers.length; i++) {
            if (!removeIndices.contains(i)) newHeaders.add(headers[i]);
          }
          final newRows = <dynamic>[];
          final rawRows = (s['rows'] as List? ?? []);
          final hasTotalCol = headers.isNotEmpty && headers.last.toString().toLowerCase() == 'total';
          for (final row in rawRows) {
            if (row is List) {
              final newRow = <dynamic>[];
              int hospSum = 0;
              for (int i = 0; i < row.length; i++) {
                if (hasTotalCol && i == row.length - 1) {
                  continue; // Recompute total from remaining hospital types
                }
                if (!removeIndices.contains(i)) {
                  newRow.add(row[i]);
                  if (i > 0) {
                    hospSum += int.tryParse(row[i].toString()) ?? 0;
                  }
                }
              }
              if (hasTotalCol) {
                newRow.add(hospSum);
              }
              newRows.add(newRow);
            }
          }
          s['headers'] = newHeaders;
          s['rows'] = newRows;
        }
      }
      return s;
    }).toList();
    final charts = (r['charts'] as List).map((x) => Map<String, dynamic>.from(x)).toList();

    // Helper to safely get section by keyword or title
    Map<String, dynamic>? findSec(String keyword) {
      final kw = keyword.toLowerCase();
      for (final s in sections) {
        final t = (s['title'] ?? '').toString().toLowerCase();
        if (t.contains(kw)) return s;
      }
      return null;
    }

    final secStatus = findSec('request status summary');
    final secTypes = findSec('request types summary');
    Map<String, dynamic>? catStatusSec = findSec('category - status') ?? findSec('requests category');
    if (catStatusSec == null && r['requests'] is List) {
      final reqList = r['requests'] as List;
      final counts = <String, Map<String, int>>{
        'OP': {'completed': 0, 'pending': 0, 'cancelled': 0, 'total': 0},
        'IP': {'completed': 0, 'pending': 0, 'cancelled': 0, 'total': 0},
        'Emergency': {'completed': 0, 'pending': 0, 'cancelled': 0, 'total': 0},
        'Others': {'completed': 0, 'pending': 0, 'cancelled': 0, 'total': 0},
        'Tel-Cons': {'completed': 0, 'pending': 0, 'cancelled': 0, 'total': 0},
      };
      for (final item in reqList) {
        if (item is Map) {
          final t = (item['type'] ?? '').toString();
          final s = (item['status'] ?? '').toString().toLowerCase();
          String catKey = 'Others';
          if (t == 'OP') {
            catKey = 'OP';
          } else if (t == 'IP') {
            catKey = 'IP';
          } else if (t.contains('Emergency') || t == 'SOS') {
            catKey = 'Emergency';
          } else if (t.contains('Tele')) {
            catKey = 'Tel-Cons';
          } else {
            catKey = 'Others';
          }

          String statKey = 'pending';
          if (['closed', 'discharged', 'resolved', 'completed'].contains(s)) {
            statKey = 'completed';
          } else if (['cancelled', 'canceled', 'rejected'].contains(s)) {
            statKey = 'cancelled';
          }

          counts[catKey]!['total'] = (counts[catKey]!['total'] ?? 0) + 1;
          counts[catKey]![statKey] = (counts[catKey]![statKey] ?? 0) + 1;
        }
      }
      final summary = (r['summary'] is Map) ? (r['summary'] as Map) : {};
      catStatusSec = {
        'title': 'Requests Category - Status Distribution',
        'headers': ['Status', 'OP', 'IP', 'Emergency', 'Others', 'Tel-Cons', 'Total'],
        'rows': [
          ['Completed', counts['OP']!['completed'], counts['IP']!['completed'], counts['Emergency']!['completed'], counts['Others']!['completed'], counts['Tel-Cons']!['completed'], summary['completed'] ?? 0],
          ['Ongoing', counts['OP']!['pending'], counts['IP']!['pending'], counts['Emergency']!['pending'], counts['Others']!['pending'], counts['Tel-Cons']!['pending'], summary['pending'] ?? 0],
          ['Cancelled', counts['OP']!['cancelled'], counts['IP']!['cancelled'], counts['Emergency']!['cancelled'], counts['Others']!['cancelled'], counts['Tel-Cons']!['cancelled'], summary['cancelled'] ?? 0],
          ['Total Requests', counts['OP']!['total'], counts['IP']!['total'], counts['Emergency']!['total'], counts['Others']!['total'], counts['Tel-Cons']!['total'], summary['total'] ?? 0],
        ]
      };
    }

    final secParams = findSec('parameters');
    final secDist = findSec('request distribution @ hospitals');
    final secHospTypes = findSec('request types @ hospitals');
    final secReviewDist = findSec('review distribution @ hospitals');
    final secRatings = findSec('hospital-wise ratings') ?? findSec('ratings');
    final secFieldExec = findSec('field executive');
    final secCoord = findSec('coordinator');
    final secHospPerf = findSec('hospital-wise performance');
    final secCompletion = findSec('completion time');

    Widget buildRowPair(Widget left, Widget right) {
      if (isDesktop) {
        return Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 18),
              Expanded(child: right),
            ],
          ),
        );
      }
      return Column(
        children: [
          Padding(padding: const EdgeInsets.only(top: 18), child: left),
          Padding(padding: const EdgeInsets.only(top: 18), child: right),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Status Summary & Request Types Summary
        if (secStatus != null && secTypes != null)
          buildRowPair(
            ReportTable(section: secStatus),
            ReportTable(section: secTypes),
          )
        else if (secStatus != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secStatus),
          )
        else if (secTypes != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secTypes),
          ),

        // 1b. Requests Category - Status Distribution (Matching User Excel Template)
        if (catStatusSec != null)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(section: catStatusSec),
          ),

        // 2. Chart 0: Requests Overview
        if (charts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportChart(chart: charts[0]),
          ),

        // 3. Parameters & Request Distribution @ Hospitals
        if (secParams != null && secDist != null)
          buildRowPair(
            ReportTable(section: secParams),
            ReportTable(section: secDist),
          )
        else if (secParams != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secParams),
          )
        else if (secDist != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secDist),
          ),

        // 4. Request Types @ Hospitals (Wide multi-column breakdown)
        if (secHospTypes != null)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(section: secHospTypes),
          ),

        // 5. Review Distribution & Hospital Ratings
        if (secReviewDist != null && secRatings != null)
          buildRowPair(
            ReportTable(section: secReviewDist),
            ReportTable(section: secRatings),
          )
        else if (secReviewDist != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secReviewDist),
          )
        else if (secRatings != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secRatings),
          ),

        // 6. Chart 1: Parameters, Requests & Reviews
        if (charts.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportChart(chart: charts[1]),
          ),

        // 7. Field Executive Performance & Coordinator Performance
        if (secFieldExec != null && secCoord != null)
          buildRowPair(
            ReportTable(section: secFieldExec),
            ReportTable(section: secCoord),
          )
        else if (secFieldExec != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secFieldExec),
          )
        else if (secCoord != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ReportTable(section: secCoord),
          ),

        // 8. Hospital-wise Performance (Wide)
        if (secHospPerf != null)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(section: secHospPerf),
          ),

        // 9. Pending Requests Requiring Attention (Wide)
        if (r['attention'] != null && (r['attention'] as List).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(
              section: {
                'title':
                    'Pending Requests Requiring Attention (${r['attention_hours']}+ hours or escalated)',
                'headers': [
                  'Request',
                  'Received (IST)',
                  'Hospital',
                  'Type',
                  'Field Executive',
                  'Coordinator',
                  'Age (hours)',
                  'Escalated',
                ],
                'rows': (r['attention'] as List)
                    .map(
                      (x) => [
                        x['number'],
                        x['received_at'],
                        x['hospital'],
                        x['type'],
                        x['field_executive'],
                        x['coordinator'],
                        x['age_hours'],
                        x['escalated'] == true ? 'Yes' : 'No',
                      ],
                    )
                    .toList(),
              },
            ),
          ),

        // 10. Feedback / Reviews (Wide)
        if (r['feedback'] != null && (r['feedback'] as List).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(
              section: {
                'title': 'Feedback / Reviews',
                'headers': [
                  'Date (IST)',
                  'Request',
                  'Hospital',
                  'Rating / 5',
                  'Feedback',
                ],
                'rows': (r['feedback'] as List)
                    .map(
                      (x) => [
                        x['date'],
                        x['request'],
                        x['hospital'],
                        x['rating'] ?? 'n.a.',
                        x['feedback'],
                      ],
                    )
                    .toList(),
              },
            ),
          ),

        // 11. Completion Time and Activity
        if (secCompletion != null)
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: ReportTable(section: secCompletion),
          ),
      ],
    );
  }

  Widget _buildNotesCard(List notes) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.info_outline_rounded, color: Color(0xFF0369A1), size: 20),
              SizedBox(width: 10),
              Text(
                'Report Notes & Audit Information',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Color(0xFF0C4A6E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(color: Color(0xFF0369A1), fontWeight: FontWeight.bold)),
                  Expanded(
                    child: Text(
                      '$note',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF0369A1), height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KpiData {
  final String title;
  final String value;
  final String subtext;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final double? progress;
  _KpiData({
    required this.title,
    required this.value,
    required this.subtext,
    required this.icon,
    required this.color,
    required this.bgColor,
    this.progress,
  });
}

// ─────────────────────────────────────────────────────────────────
// MODERN REPORT TABLE (FULL WIDTH ALIGNMENT & AUTO-EXPANSION)
// ─────────────────────────────────────────────────────────────────
class ReportTable extends StatelessWidget {
  final Map<String, dynamic> section;
  const ReportTable({super.key, required this.section});

  IconData _iconForTitle(String title) {
    final t = title.toLowerCase();
    if (t.contains('category')) return Icons.grid_view_rounded;
    if (t.contains('status')) return Icons.donut_large_rounded;
    if (t.contains('type')) return Icons.category_rounded;
    if (t.contains('hospital')) return Icons.local_hospital_rounded;
    if (t.contains('performance')) return Icons.leaderboard_rounded;
    if (t.contains('rating') || t.contains('feedback') || t.contains('review')) return Icons.star_rounded;
    if (t.contains('attention') || t.contains('pending')) return Icons.warning_amber_rounded;
    if (t.contains('activity') || t.contains('time')) return Icons.timer_rounded;
    if (t.contains('parameter')) return Icons.tune_rounded;
    return Icons.table_chart_rounded;
  }

  Color _accentColorForTitle(String title) {
    final t = title.toLowerCase();
    if (t.contains('category')) return const Color(0xFFD97706);
    if (t.contains('attention')) return metricRed;
    if (t.contains('feedback') || t.contains('rating') || t.contains('review')) return metricGold;
    if (t.contains('status')) return metricBlue;
    if (t.contains('type')) return metricTeal;
    if (t.contains('parameter')) return metricPurple;
    if (t.contains('hospital')) return const Color(0xFF0284C7);
    return const Color(0xFF4F46E5);
  }

  @override
  Widget build(BuildContext context) {
    final rawRows = (section['rows'] as List?) ?? const [];
    final headers = (section['headers'] as List?) ?? const [];
    final title = (section['title'] ?? '').toString();
    final icon = _iconForTitle(title);
    final accent = _accentColorForTitle(title);
    final tLower = title.toLowerCase();

    final rows = rawRows.where((row) {
      if (row is! List || row.isEmpty) return true;
      final firstVal = row[0]?.toString().trim().toLowerCase() ?? '';
      if (tLower.contains('hospital')) {
        if (firstVal == 'not recorded' ||
            firstVal == 'direct / other services' ||
            firstVal == 'unrecorded' ||
            firstVal.contains('not recorded')) {
          return false;
        }
      }
      if (tLower.contains('field executive') &&
          (firstVal == 'not assigned' ||
              firstVal == 'unassigned' ||
              firstVal.contains('not assigned'))) {
        return false;
      }
      if (tLower.contains('coordinator') &&
          (firstVal == 'not recorded' ||
              firstVal == 'unrecorded' ||
              firstVal.contains('not recorded'))) {
        return false;
      }
      return true;
    }).toList();

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table Card Header Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accent.withValues(alpha: 0.28)),
                  ),
                  child: Icon(icon, color: accent, size: 19),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    '${rows.length} ${rows.length == 1 ? 'row' : 'rows'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Table Content
          if (rows.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 36, color: Colors.grey.shade400),
                  const SizedBox(height: 8),
                  const Text(
                    'No records found for this period',
                    style: TextStyle(
                      color: reportMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          else if (headers.length <= 4)
            // FULL-WIDTH EXPANDED FLEX TABLE (Solves empty right-side alignment)
            _buildFlexExpandedTable(headers, rows)
          else
            // MULTI-COLUMN DATA TABLE WITH MIN-WIDTH CONTAINER (Fills full width on desktop)
            _buildMultiColumnDataTable(headers, rows),
        ],
      ),
    );
  }

  // Flex table that always distributes 100% of the available width
  Widget _buildFlexExpandedTable(List headers, List rows) {
    return Column(
      children: [
        // Header Row with Elegant Navy Gradient
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11.5),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border(
              bottom: BorderSide(color: Color(0xFF0F172A), width: 1.5),
            ),
          ),
          child: Row(
            children: headers.asMap().entries.map((entry) {
              final idx = entry.key;
              final h = entry.value;
              final isFirst = idx == 0;
              return Expanded(
                flex: isFirst ? 4 : 2,
                child: Text(
                  '$h',
                  textAlign: isFirst ? TextAlign.left : TextAlign.right,
                  style: const TextStyle(
                    color: Color(0xFFF8FAFC),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // Data Rows
        ...rows.asMap().entries.map((entry) {
          final rowIndex = entry.key;
          final row = entry.value as List;
          final isEven = rowIndex % 2 == 0;
          final firstColText = (row.isNotEmpty ? '${row[0]}' : '').toLowerCase();
          final isTotal = firstColText.contains('total');
          final isRate = firstColText.contains('rate');

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11.5),
            decoration: BoxDecoration(
              color: isTotal
                  ? const Color(0xFFEFF6FF).withValues(alpha: 0.75)
                  : isRate
                      ? const Color(0xFFF0FDF4).withValues(alpha: 0.65)
                      : (isEven ? Colors.white : const Color(0xFFF8FAFC)),
              border: Border(
                top: (isTotal || isRate)
                    ? BorderSide(color: isRate ? const Color(0xFFBBF7D0) : const Color(0xFFBFDBFE), width: 1.5)
                    : BorderSide.none,
                bottom: const BorderSide(color: Color(0xFFF1F5F9), width: 1),
              ),
            ),
            child: Row(
              children: row.asMap().entries.map((cEntry) {
                final cIdx = cEntry.key;
                final v = cEntry.value;
                final isFirst = cIdx == 0;

                return Expanded(
                  flex: isFirst ? 4 : 2,
                  child: Align(
                    alignment: isFirst ? Alignment.centerLeft : Alignment.centerRight,
                    child: _buildCellWidget('$v', isTotal: isTotal || isRate, isFirstCol: isFirst),
                  ),
                );
              }).toList(),
            ),
          );
        }),
      ],
    );
  }

  // Multi-column table with horizontal scroll and 100% minWidth expansion
  Widget _buildMultiColumnDataTable(List headers, List rows) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              headingRowHeight: 44,
              dataRowMinHeight: 46,
              dataRowMaxHeight: 76,
              horizontalMargin: isNarrow ? 12 : 18,
              columnSpacing: isNarrow ? 16 : 26,
              headingRowColor: WidgetStateProperty.all(const Color(0xFF1E293B)),
              columns: headers.asMap().entries.map((entry) {
                final idx = entry.key;
                final h = entry.value;
                final isFirst = idx == 0;
                return DataColumn(
                  numeric: !isFirst && !_isTextColumn('$h'),
                  label: Text(
                    '$h',
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 0.3,
                    ),
                  ),
                );
              }).toList(),
              rows: rows.asMap().entries.map((entry) {
                final rowIndex = entry.key;
                final row = entry.value as List;
                final isEven = rowIndex % 2 == 0;
                final firstVal = (row.isNotEmpty ? '${row[0]}' : '').toLowerCase();
                final isTotal = firstVal.contains('total');

                return DataRow(
                  color: WidgetStateProperty.all(
                    isTotal
                        ? const Color(0xFFEFF6FF).withValues(alpha: 0.75)
                        : (isEven ? Colors.white : const Color(0xFFF8FAFC)),
                  ),
                  cells: row.asMap().entries.map((cEntry) {
                    final cIdx = cEntry.key;
                    final v = cEntry.value;
                    return DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: _buildCellWidget('$v', isTotal: isTotal, isFirstCol: cIdx == 0),
                      ),
                    );
                  }).toList(),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  bool _isTextColumn(String header) {
    final h = header.toLowerCase();
    return h.contains('date') ||
        h.contains('request') ||
        h.contains('hospital') ||
        h.contains('type') ||
        h.contains('executive') ||
        h.contains('coordinator') ||
        h.contains('feedback') ||
        h.contains('name') ||
        h.contains('escalated') ||
        h.contains('metric');
  }

  Widget _buildCellWidget(String rawVal, {bool isTotal = false, bool isFirstCol = false}) {
    final v = rawVal.trim();

    // 1. Status Badges
    if (v == 'Completed') {
      return _buildBadge('Completed', const Color(0xFF16A34A), const Color(0xFFDCFCE7), icon: Icons.check_circle_rounded);
    }
    if (v == 'Ongoing') {
      return _buildBadge('Ongoing', const Color(0xFFD97706), const Color(0xFFFEF3C7), icon: Icons.timelapse_rounded);
    }
    if (v == 'Pending') {
      return _buildBadge('Pending', const Color(0xFFD97706), const Color(0xFFFEF3C7), icon: Icons.hourglass_top_rounded);
    }
    if (v == 'Cancelled') {
      return _buildBadge('Cancelled', const Color(0xFFDC2626), const Color(0xFFFEE2E2), icon: Icons.cancel_rounded);
    }
    if (v == 'Yes') {
      return _buildBadge('Escalated', const Color(0xFFDC2626), const Color(0xFFFEE2E2), icon: Icons.priority_high_rounded);
    }
    if (v == 'No') {
      return _buildBadge('Normal', const Color(0xFF64748B), const Color(0xFFF1F5F9));
    }

    // 2. First Column Special Badges / Icons
    if (isFirstCol) {
      final vLower = v.toLowerCase();

      // Request Types
      if (v == 'OP') {
        return _buildBadge('OP (Outpatient)', const Color(0xFF2563EB), const Color(0xFFEFF6FF), icon: Icons.person_outline_rounded);
      }
      if (v == 'IP') {
        return _buildBadge('IP (Inpatient)', const Color(0xFF7C3AED), const Color(0xFFF5F3FF), icon: Icons.hotel_rounded);
      }
      if (v == 'Emergency') {
        return _buildBadge('Emergency', const Color(0xFFDC2626), const Color(0xFFFEF2F2), icon: Icons.warning_amber_rounded);
      }
      if (v == 'Tele-consultation' || v == 'Teleconsultation') {
        return _buildBadge('Tele-consultation', const Color(0xFF0D9488), const Color(0xFFF0FDFA), icon: Icons.video_call_rounded);
      }
      if (v == 'Others' || vLower == 'others') {
        return _buildBadge('Others', const Color(0xFF475569), const Color(0xFFF1F5F9), icon: Icons.medical_services_rounded);
      }

      // Parameters
      if (vLower.contains('beneficiary registrations')) {
        return _buildIconTextRow(Icons.how_to_reg_rounded, const Color(0xFF0D9488), v);
      }
      if (vLower.contains('without mobile number') || vLower.contains('without mobile')) {
        return _buildIconTextRow(Icons.mobile_off_rounded, const Color(0xFFD97706), 'Without Mobile Numbers');
      }
      if (vLower == 'requests') {
        return _buildIconTextRow(Icons.assignment_rounded, const Color(0xFF2563EB), v);
      }
      if (vLower == 'reviews') {
        return _buildIconTextRow(Icons.star_rounded, const Color(0xFFEAB308), v);
      }

      // Hospital distribution
      if (vLower == 'not recorded') {
        return const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.help_outline_rounded, size: 14, color: Color(0xFF94A3B8)),
            SizedBox(width: 6),
            Text('Not recorded', style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontStyle: FontStyle.italic)),
          ],
        );
      }
      if (vLower.contains('other services') || vLower.contains('direct')) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.medical_services_rounded, size: 14, color: Color(0xFF0D9488)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                v,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0D9488)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      }
      if (vLower.contains('hospital') || vLower.contains('hospitals')) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.local_hospital_rounded, size: 14, color: Color(0xFF0284C7)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                v,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      }
    }

    // 3. Percentage / Rate values (e.g. 50.0%)
    if (v.endsWith('%')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.trending_up_rounded, size: 13, color: Color(0xFF059669)),
            const SizedBox(width: 4),
            Text(
              v,
              style: const TextStyle(color: Color(0xFF059669), fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    // 4. Numeric Values (Counts)
    final numVal = int.tryParse(v);
    if (numVal != null) {
      if (numVal == 0) {
        return const Text(
          '0',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Color(0xFF94A3B8),
          ),
        );
      }

      if (isTotal) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFFDBEAFE),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            v,
            style: const TextStyle(
              color: Color(0xFF1E40AF),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      }

      return Text(
        v,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.bold,
          color: Color(0xFF0F172A),
        ),
      );
    }

    // Fallback standard text
    return Text(
      v.isEmpty ? '—' : v,
      style: TextStyle(
        fontSize: 13,
        fontWeight: isTotal ? FontWeight.w800 : (isFirstCol ? FontWeight.w600 : FontWeight.normal),
        color: isTotal ? const Color(0xFF1E3A8A) : const Color(0xFF334155),
      ),
    );
  }

  Widget _buildIconTextRow(IconData icon, Color iconColor, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: iconColor),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(String label, Color color, Color bg, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// MODERN REPORT BAR CHART
// ─────────────────────────────────────────────────────────────────
class ReportChart extends StatelessWidget {
  final Map<String, dynamic> chart;
  const ReportChart({super.key, required this.chart});

  @override
  Widget build(BuildContext context) {
    final series = chart['series'] as List;
    final categories = chart['categories'] as List;
    final title = (chart['title'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chart Header
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: metricBlueBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.insert_chart_rounded,
                  color: metricBlue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: reportNavy,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${categories.length} categories • Visual comparison',
                      style: const TextStyle(
                        color: reportMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Scrollable Chart Canvas
          LayoutBuilder(
            builder: (context, constraints) {
              final minWidth = math.max(
                constraints.maxWidth,
                categories.length * math.max(100.0, series.length * 30.0),
              ).toDouble();

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: minWidth,
                  height: 290,
                  child: CustomPaint(
                    painter: _ReportChartPainter(chart),
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: reportBorder),
          const SizedBox(height: 12),

          // Modern Legend Pills
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (int i = 0; i < series.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: reportSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: reportBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: chartColors[i % chartColors.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${series[i]['name']}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: reportSlate,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReportChartPainter extends CustomPainter {
  final Map<String, dynamic> chart;
  _ReportChartPainter(this.chart);

  void label(
    Canvas canvas,
    String text,
    Offset offset,
    double width, {
    double size = 11,
    FontWeight weight = FontWeight.normal,
    Color color = reportSlate,
    TextAlign align = TextAlign.center,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: weight,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    );
    painter.layout(maxWidth: width);
    painter.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final series = chart['series'] as List;
    final categories = chart['categories'] as List;
    if (categories.isEmpty) return;

    double rawMax = 1;
    for (final s in series) {
      for (final v in s['values']) {
        rawMax = math.max(rawMax, (v as num).toDouble());
      }
    }

    // Determine clean round step size with at least 25% headroom
    // so bars never touch the ceiling and labels above bars have generous room
    int gridSteps = 4;
    double targetMax = rawMax * 1.25;
    double step;
    if (targetMax <= 4) {
      step = 1;
      gridSteps = math.max(1, targetMax.ceil());
    } else if (targetMax <= 8) {
      step = 2;
      gridSteps = 4;
    } else if (targetMax <= 12) {
      step = 3;
      gridSteps = 4;
    } else if (targetMax <= 16) {
      step = 4;
      gridSteps = 4;
    } else if (targetMax <= 20) {
      step = 5;
      gridSteps = 4;
    } else if (targetMax <= 25) {
      step = 5;
      gridSteps = 5;
    } else if (targetMax <= 30) {
      step = 6;
      gridSteps = 5;
    } else if (targetMax <= 50) {
      step = 10;
      gridSteps = 5;
    } else if (targetMax <= 100) {
      step = 20;
      gridSteps = 5;
    } else {
      double roughStep = targetMax / 5;
      double pow10 = math.pow(10, (math.log(roughStep) / math.ln10).floor()).toDouble();
      step = (roughStep / pow10).ceil() * pow10;
      gridSteps = 5;
    }
    final double max = step * gridSteps;

    const double chartTop = 26.0;
    const double chartBottom = 225.0;
    const double chartHeight = chartBottom - chartTop;
    const double leftMargin = 45.0;
    const double rightMargin = 20.0;
    final double plotWidth = size.width - leftMargin - rightMargin;

    // Draw horizontal grid lines & Y-axis labels
    for (int i = 0; i <= gridSteps; i++) {
      final y = chartBottom - (i / gridSteps) * chartHeight;
      canvas.drawLine(
        Offset(leftMargin, y),
        Offset(size.width - rightMargin, y),
        Paint()
          ..color = i == 0 ? const Color(0xFFCBD5E1) : const Color(0xFFF1F5F9)
          ..strokeWidth = i == 0 ? 1.5 : 1,
      );

      final val = (step * i).round().toString();
      label(
        canvas,
        val,
        Offset(2, y - 7),
        leftMargin - 8,
        size: 11,
        weight: FontWeight.w600,
        color: reportMuted,
        align: TextAlign.right,
      );
    }

    final categoryWidth = plotWidth / categories.length;
    const barGroupPadding = 18.0;
    final availableBarWidth = categoryWidth - barGroupPadding;
    final barWidth = math.min(
      36.0,
      availableBarWidth / math.max(1, series.length),
    );

    // Draw bars & category labels
    for (int i = 0; i < categories.length; i++) {
      final categoryX = leftMargin + i * categoryWidth;
      final groupStartX = categoryX + (barGroupPadding / 2);

      for (int j = 0; j < series.length; j++) {
        final valNum = (series[j]['values'][i] as num).toDouble();
        final h = (chartHeight * (valNum / max)).clamp(0.0, chartHeight);
        final barX = groupStartX + j * barWidth;
        final barY = chartBottom - h;
        final barW = math.max(2.0, barWidth - 4);

        final barPaint = Paint()
          ..color = chartColors[j % chartColors.length];

        if (h > 0) {
          // Rounded top corners
          final rrect = RRect.fromRectAndCorners(
            Rect.fromLTWH(barX, barY, barW, h),
            topLeft: const Radius.circular(6),
            topRight: const Radius.circular(6),
          );
          canvas.drawRRect(rrect, barPaint);

          // Bar value label on top
          label(
            canvas,
            valNum.round().toString(),
            Offset(barX - 4, barY - 18),
            barW + 8,
            size: 11,
            weight: FontWeight.bold,
            color: reportNavy,
            align: TextAlign.center,
          );
        } else {
          // Zero value baseline indicator and explicit "0" label
          final zeroRect = RRect.fromRectAndRadius(
            Rect.fromLTWH(barX, chartBottom - 2, barW, 2),
            const Radius.circular(1),
          );
          canvas.drawRRect(
            zeroRect,
            Paint()..color = const Color(0xFFCBD5E1),
          );

          label(
            canvas,
            '0',
            Offset(barX - 4, chartBottom - 18),
            barW + 8,
            size: 10.5,
            weight: FontWeight.w600,
            color: const Color(0xFF94A3B8),
            align: TextAlign.center,
          );
        }
      }

      // X-Axis Category Name with safe padding so it never clips
      label(
        canvas,
        '${categories[i]}',
        Offset(categoryX, chartBottom + 12),
        categoryWidth,
        size: 11.5,
        weight: FontWeight.w600,
        color: reportSlate,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReportChartPainter oldDelegate) =>
      oldDelegate.chart != chart;
}
