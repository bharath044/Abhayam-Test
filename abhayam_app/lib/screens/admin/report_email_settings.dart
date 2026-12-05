import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';

// Brand colors
const _navy = Color(0xFF1B2A5B);
const _slate = Color(0xFF334155);
const _muted = Color(0xFF64748B);
const _border = Color(0xFFE2E8F0);
const _surface = Color(0xFFF8FAFC);
const _blue = Color(0xFF2563EB);
const _green = Color(0xFF10B981);
const _amber = Color(0xFFF59E0B);
const _red = Color(0xFFEF4444);

class ReportEmailSettingsPage extends StatefulWidget {
  final bool showBack;
  final VoidCallback? onBackToReports;

  const ReportEmailSettingsPage({
    super.key,
    this.showBack = false,
    this.onBackToReports,
  });

  @override
  State<ReportEmailSettingsPage> createState() => _ReportEmailSettingsPageState();
}

class _ReportEmailSettingsPageState extends State<ReportEmailSettingsPage> {
  int _attentionHours = 48;
  bool _daily = true;
  bool _weekly = true;
  String _dailyTime = '20:00';
  String _weeklyDay = 'saturday';
  String _weeklyTime = '19:00';
  bool _busy = false;
  bool _loaded = false;
  String? _error;
  List<dynamic> _recipients = [];
  List<dynamic> _deliveries = [];

  static const _dailyTimeOptions = [
    {'value': '20:00', 'label': '8:00 PM (Evening)'},
    {'value': '21:00', 'label': '9:00 PM (Night)'},
    {'value': '22:00', 'label': '10:00 PM (Night)'},
    {'value': '19:00', 'label': '7:00 PM (Evening)'},
    {'value': '23:00', 'label': '11:00 PM (Night)'},
  ];

  static const _weeklyDayOptions = [
    {'value': 'saturday', 'label': 'Every Saturday'},
    {'value': 'sunday', 'label': 'Every Sunday'},
    {'value': 'friday', 'label': 'Every Friday'},
    {'value': 'monday', 'label': 'Every Monday'},
  ];

  static const _weeklyTimeOptions = [
    {'value': '19:00', 'label': '7:00 PM'},
    {'value': '20:00', 'label': '8:00 PM'},
    {'value': '21:00', 'label': '9:00 PM'},
    {'value': '10:00', 'label': '10:00 AM'},
    {'value': '18:00', 'label': '6:00 PM'},
  ];

  String _formatTimeLabel(String time) {
    final parts = time.split(':');
    if (parts.length < 2) return time;
    final hour = int.tryParse(parts[0]) ?? 20;
    final minute = int.tryParse(parts[1]) ?? 0;
    final timeOfDay = TimeOfDay(hour: hour, minute: minute);
    final period = timeOfDay.period == DayPeriod.am ? 'AM' : 'PM';
    final h = timeOfDay.hourOfPeriod == 0 ? 12 : timeOfDay.hourOfPeriod;
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m $period';
  }

  String _formatTimeLabelWithPeriod(String time) {
    return _formatTimeLabel(time);
  }

  Future<void> _pickDeliveryTime({required bool isDaily}) async {
    final currentStr = isDaily ? _dailyTime : _weeklyTime;
    final parts = currentStr.split(':');
    final initialHour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? (isDaily ? 20 : 19)) : 20;
    final initialMinute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
      helpText: isDaily
          ? 'SELECT DAILY REPORT DELIVERY TIME'
          : 'SELECT WEEKLY REPORT DELIVERY TIME',
      confirmText: 'SET TIME',
      cancelText: 'CANCEL',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _navy,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _navy,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      final newTime = '$hh:$mm';
      setState(() {
        if (isDaily) {
          _dailyTime = newTime;
        } else {
          _weeklyTime = newTime;
        }
      });
      _saveSettings();
    }
  }

  String _formatDayLabel(String day) {
    final d = day.toLowerCase();
    if (d == 'saturday') return 'Saturday';
    if (d == 'sunday') return 'Sunday';
    if (d == 'friday') return 'Friday';
    if (d == 'monday') return 'Monday';
    return day.isNotEmpty ? day[0].toUpperCase() + day.substring(1) : day;
  }

  bool _on(dynamic value) => value == true || value == 1 || value == '1';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final value = await Api.get('/reports/settings', useCache: false);
      if (!mounted) return;
      setState(() {
        _daily = _on(value['daily_enabled']);
        _weekly = _on(value['weekly_enabled']);
        _attentionHours = value['attention_hours'] ?? 48;
        _dailyTime = (value['daily_time'] ?? '20:00').toString();
        _weeklyDay = (value['weekly_day'] ?? 'saturday').toString().toLowerCase();
        _weeklyTime = (value['weekly_time'] ?? '19:00').toString();
        _recipients = List<dynamic>.from(value['recipients'] ?? []);
        _deliveries = List<dynamic>.from(value['deliveries'] ?? []);
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveSettings() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.patch('/reports/settings', {
        'daily_enabled': _daily,
        'weekly_enabled': _weekly,
        'attention_hours': _attentionHours,
        'daily_time': _dailyTime,
        'weekly_day': _weeklyDay,
        'weekly_time': _weeklyTime,
      });
      if (mounted) {
        AppPopup.showSuccess(
          context,
          title: 'Schedule Updated',
          message: 'Report schedule settings saved successfully.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
        AppPopup.showError(
          context,
          title: 'Save Failed',
          message: e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTestReport(String kind) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await Api.get('/reports/cron?force=$kind', useCache: false);
      if (!mounted) return;
      final results = res['result']?[kind] as Map<String, dynamic>? ?? {};
      int sentCount = 0;
      int failCount = 0;
      results.forEach((email, status) {
        if (status == 'sent') {
          sentCount++;
        } else {
          failCount++;
        }
      });

      if (sentCount > 0) {
        AppPopup.showSuccess(
          context,
          title: '${kind == 'daily' ? 'Daily' : 'Weekly'} Report Sent',
          message: 'Report emailed successfully to $sentCount recipient(s)${failCount > 0 ? " ($failCount failed)" : ""}.',
        );
      } else if (failCount > 0) {
        AppPopup.showError(
          context,
          title: 'Delivery Failed',
          message: 'Could not send report to recipients. Please check the logs.',
        );
      } else {
        AppPopup.showInfo(
          context,
          title: 'Report Processed',
          message: 'No recipients enabled for $kind report, or report is already sent.',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        AppPopup.showError(
          context,
          title: 'Send Test Failed',
          message: e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? recipient]) async {
    final email = TextEditingController(text: recipient?['email'] ?? '');
    final name = TextEditingController(text: recipient?['name'] ?? '');
    var daily = recipient == null || _on(recipient['daily_enabled']);
    var weekly = recipient == null || _on(recipient['weekly_enabled']);
    bool saving = false;
    String? error;
    final form = GlobalKey<FormState>();

    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.person_add_rounded, color: _blue, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                recipient == null ? 'Add Report Recipient' : 'Edit Report Recipient',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _navy),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Recipient will receive automated operational reports as a private recipient.',
                      style: TextStyle(fontSize: 12.5, color: _muted),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: name,
                      enabled: !saving,
                      maxLength: 150,
                      decoration: InputDecoration(
                        labelText: 'Recipient Name (optional)',
                        hintText: 'e.g. Dr. Ramesh Kumar (Director)',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: email,
                      enabled: !saving,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email Address *',
                        hintText: 'management@abhayam.in',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
                      ),
                      validator: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((v ?? '').trim())
                          ? null
                          : 'Enter a valid email address',
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Select Report Subscriptions',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slate),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                      ),
                      child: Column(
                        children: [
                          CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            title: const Text('Daily Activity Report', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                            subtitle: Text('Every day at ${_formatTimeLabel(_dailyTime)} IST · PDF Summary', style: const TextStyle(fontSize: 11.5, color: _muted)),
                            value: daily,
                            activeColor: _navy,
                            onChanged: saving ? null : (v) => update(() => daily = v ?? false),
                          ),
                          const Divider(height: 1, color: _border),
                          CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            title: const Text('Weekly Performance Report', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                            subtitle: Text('Every ${_formatDayLabel(_weeklyDay)} at ${_formatTimeLabel(_weeklyTime)} IST · Excel & PDF', style: const TextStyle(fontSize: 11.5, color: _muted)),
                            value: weekly,
                            activeColor: _navy,
                            onChanged: saving ? null : (v) => update(() => weekly = v ?? false),
                          ),
                        ],
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(error!, style: const TextStyle(color: _red, fontSize: 12.5)),
                      ),
                    ],
                    if (saving) ...[
                      const SizedBox(height: 14),
                      const LinearProgressIndicator(),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      update(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        final data = {
                          'email': email.text.trim(),
                          'name': name.text.trim(),
                          'daily_enabled': daily,
                          'weekly_enabled': weekly,
                        };
                        if (recipient == null) {
                          await Api.post('/reports/recipients', data);
                        } else {
                          await Api.patch('/reports/recipients/${recipient['id']}', data);
                        }
                        if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                      } catch (e) {
                        if (dialogContext.mounted) {
                          update(() {
                            error = e.toString();
                            saving = false;
                          });
                        }
                      }
                    },
              child: const Text('Save Recipient'),
            ),
          ],
        ),
      ),
    );

    Future.delayed(const Duration(milliseconds: 400), () {
      email.dispose();
      name.dispose();
    });
    if (changed == true && mounted) await _load();
  }

  Future<void> _remove(Map<String, dynamic> recipient) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Report Recipient?'),
        content: Text(
          '${recipient['email']} will no longer receive automated daily or weekly management reports.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: _muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.delete('/reports/recipients/${recipient['id']}');
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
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

  // Modern Navy Gradient Hero Header Card
  Widget _buildNavyHeroHeaderCard(bool isDesktop) {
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
      padding: EdgeInsets.all(isDesktop ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isDesktop) ...[
            // Mobile Row 1: Icon + Title & Subtitle + Back & Refresh
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(Icons.mark_email_read_rounded, color: AppColors.gold, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'Automated Email Reports',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.showBack && widget.onBackToReports != null) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: widget.onBackToReports,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.arrow_back_rounded, size: 10, color: Colors.white70),
                                    SizedBox(width: 3),
                                    Text('Back', style: TextStyle(fontSize: 10, color: Colors.white70)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Operational report distribution & attention rules',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 21),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Refresh list',
                  onPressed: _busy ? null : _load,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Mobile Row 2: Add Button (Full Width)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.navy,
                  padding: const EdgeInsets.symmetric(vertical: 9.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 1,
                ),
                onPressed: _busy ? null : () => _edit(),
                icon: const Icon(Icons.add_rounded, size: 16, color: AppColors.navy),
                label: const Text(
                  'Add Report Recipient',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                ),
              ),
            ),
          ] else ...[
            // Desktop Layout: Side-by-Side
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                        child: const Icon(Icons.mark_email_read_rounded, color: AppColors.gold, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    'Automated Email Reports',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (widget.showBack && widget.onBackToReports != null) ...[
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: widget.onBackToReports,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.arrow_back_rounded, size: 12, color: Colors.white70),
                                          SizedBox(width: 4),
                                          Text('Back to Reports', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Configure automated operational report distribution, delivery timings, and attention thresholds.',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 1,
                      ),
                      onPressed: _busy ? null : () => _edit(),
                      icon: const Icon(Icons.add_rounded, size: 18, color: AppColors.navy),
                      label: const Text(
                        'Add Recipient',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                      tooltip: 'Refresh list',
                      onPressed: _busy ? null : _load,
                    ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatPill(
                  icon: Icons.today_rounded,
                  label: 'Daily Digest',
                  count: _daily ? 'Active (${_formatTimeLabel(_dailyTime)})' : 'Disabled',
                  color: _daily ? const Color(0xFF10B981) : Colors.white60,
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.date_range_rounded,
                  label: 'Weekly Report',
                  count: _weekly
                      ? 'Active (${_formatDayLabel(_weeklyDay).substring(0, 3)} ${_formatTimeLabel(_weeklyTime)})'
                      : 'Disabled',
                  color: _weekly ? const Color(0xFF8B5CF6) : Colors.white60,
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.people_alt_rounded,
                  label: 'Recipients',
                  count: '${_recipients.length} Configured',
                  color: const Color(0xFF38BDF8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;

    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 22 : 14,
        vertical: 16,
      ),
      children: [
        _buildNavyHeroHeaderCard(isDesktop),

        if (_busy && !_loaded)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          ),

        if (_error != null)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: _red, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_error!, style: const TextStyle(color: _red, fontSize: 13)),
                ),
                TextButton(
                  onPressed: _load,
                  child: const Text('Retry', style: TextStyle(color: _red, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),

        if (_loaded) ...[
          const SizedBox(height: 16),
          if (isDesktop) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: _buildScheduleCard(),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 6,
                  child: _buildRecipientsCard(),
                ),
              ],
            ),
          ] else ...[
            _buildScheduleCard(),
            const SizedBox(height: 16),
            _buildRecipientsCard(),
          ],

          const SizedBox(height: 16),
          _buildDeliveryHistoryCard(),
        ],
      ],
    );
  }

  // Schedules & Delivery Rules Card
  Widget _buildScheduleCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.schedule_rounded, color: _navy, size: 18),
              ),
              const SizedBox(width: 12),
              const Text(
                'Report Delivery Schedules',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _navy),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 16),

          // Daily Activity Report Item
          _buildConfigurableScheduleItem(
            icon: Icons.today_rounded,
            iconColor: _blue,
            iconBg: const Color(0xFFEFF6FF),
            title: 'Daily Activity Report',
            enabled: _daily,
            onToggle: (v) {
              setState(() => _daily = v);
              _saveSettings();
            },
            description: "Covers today's operations, requests volume, and hospital activity up to ${_formatTimeLabel(_dailyTime)}.",
            formatBadges: [
              _formatBadge('PDF Summary', const Color(0xFFDC2626), const Color(0xFFFEF2F2)),
            ],
            timingWidget: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.access_time_rounded, size: 14, color: _slate),
                    SizedBox(width: 4),
                    Text('Delivery Time:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _slate)),
                  ],
                ),
                _buildTimePickerButton(
                  value: _dailyTime,
                  onTap: () => _pickDeliveryTime(isDaily: true),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFDBEAFE)),
                  ),
                  child: const Text(
                    'IST · Every Day',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _blue),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),

          // Weekly Performance Report Item
          _buildConfigurableScheduleItem(
            icon: Icons.date_range_rounded,
            iconColor: const Color(0xFF8B5CF6),
            iconBg: const Color(0xFFF5F3FF),
            title: 'Weekly Performance Report',
            enabled: _weekly,
            onToggle: (v) {
              setState(() => _weekly = v);
              _saveSettings();
            },
            description: 'Comprehensive week-over-week hospital performance, ratings, and coordinator metrics.',
            formatBadges: [
              _formatBadge('Excel Sheet', const Color(0xFF16A34A), const Color(0xFFECFDF5)),
              const SizedBox(width: 6),
              _formatBadge('PDF Report', const Color(0xFFDC2626), const Color(0xFFFEF2F2)),
            ],
            timingWidget: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_repeat_rounded, size: 14, color: _slate),
                    SizedBox(width: 4),
                    Text('Delivery Schedule:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _slate)),
                  ],
                ),
                _buildTimeDropdown(
                  value: _weeklyDay,
                  options: _weeklyDayOptions,
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _weeklyDay = v);
                      _saveSettings();
                    }
                  },
                ),
                _buildTimePickerButton(
                  value: _weeklyTime,
                  onTap: () => _pickDeliveryTime(isDaily: false),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFEDE9FE)),
                  ),
                  child: const Text(
                    'IST',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              PopupMenuButton<String>(
                tooltip: 'Send Test Report Now',
                onSelected: (kind) => _sendTestReport(kind),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'daily',
                    child: Row(
                      children: [
                        Icon(Icons.today_rounded, size: 18, color: _blue),
                        SizedBox(width: 10),
                        Text('Send Daily Report Now', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'weekly',
                    child: Row(
                      children: [
                        Icon(Icons.date_range_rounded, size: 18, color: Color(0xFF8B5CF6)),
                        SizedBox(width: 10),
                        Text('Send Weekly Report Now', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.send_rounded, size: 15, color: _navy),
                      SizedBox(width: 8),
                      Text('Send Test Report', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: _navy)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_drop_down_rounded, size: 18, color: _navy),
                    ],
                  ),
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 1,
                ),
                onPressed: _busy ? null : _saveSettings,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Save Delivery Schedules', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimePickerButton({
    required String value,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.1),
            boxShadow: const [
              BoxShadow(color: Color(0x06000000), blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.access_time_rounded, size: 15, color: _navy),
              const SizedBox(width: 6),
              Text(
                _formatTimeLabelWithPeriod(value),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _navy,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_calendar_rounded, size: 11, color: _blue),
                    SizedBox(width: 3),
                    Text(
                      'Pick Time',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _blue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimeDropdown({
    required String value,
    required List<Map<String, String>> options,
    required ValueChanged<String?> onChanged,
  }) {
    final current = options.any((o) => o['value'] == value)
        ? value
        : (options.isNotEmpty ? options.first['value']! : value);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          isDense: true,
          elevation: 3,
          borderRadius: BorderRadius.circular(10),
          icon: const Icon(Icons.arrow_drop_down_rounded, color: _navy, size: 20),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _navy,
          ),
          onChanged: _busy ? null : onChanged,
          items: options.map((opt) {
            return DropdownMenuItem<String>(
              value: opt['value'],
              child: Text(opt['label']!),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildConfigurableScheduleItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required String description,
    required List<Widget> formatBadges,
    required Widget timingWidget,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _navy,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            Switch.adaptive(
              value: enabled,
              activeColor: _navy,
              onChanged: _busy ? null : onToggle,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: timingWidget,
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(fontSize: 12, color: _muted, height: 1.3),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            ...formatBadges,
            const Spacer(),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: _busy ? null : () => _sendTestReport(title.toLowerCase().contains('daily') ? 'daily' : 'weekly'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.send_rounded, size: 13, color: iconColor),
                      const SizedBox(width: 4),
                      Text(
                        'Send Now',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: iconColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Recipients Card
  Widget _buildRecipientsCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 450;
              final headerContent = Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.people_outline_rounded, color: _green, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Authorized Recipients',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _navy),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${_recipients.length}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _blue),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Each recipient receives an individual email without exposing other recipients.',
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final addBtn = ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _busy ? null : () => _edit(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Recipient', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    headerContent,
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: addBtn),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerContent),
                  const SizedBox(width: 12),
                  addBtn,
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),

          if (_recipients.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.mark_email_unread_outlined, size: 44, color: Colors.grey.shade300),
                    const SizedBox(height: 10),
                    const Text(
                      'No Report Recipients Configured',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _slate),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Add management email addresses to start receiving automated digest reports.',
                      style: TextStyle(fontSize: 12.5, color: _muted),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () => _edit(),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add First Recipient'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _blue,
                        side: const BorderSide(color: _blue),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recipients.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final r = _recipients[index] as Map<String, dynamic>;
                final name = (r['name'] ?? '').toString().trim();
                final email = (r['email'] ?? '').toString().trim();
                final daily = _on(r['daily_enabled']);
                final weekly = _on(r['weekly_enabled']);
                final initial = (name.isNotEmpty ? name[0] : (email.isNotEmpty ? email[0] : 'R')).toUpperCase();

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFFEFF6FF),
                        child: Text(
                          initial,
                          style: const TextStyle(color: _blue, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isNotEmpty ? name : 'Management Recipient',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _navy),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              email,
                              style: const TextStyle(fontSize: 12.5, color: _slate),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                _statusChip('Daily Report', daily),
                                const SizedBox(width: 8),
                                _statusChip('Weekly Report', weekly),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit recipient',
                        onPressed: _busy ? null : () => _edit(r),
                        icon: const Icon(Icons.edit_outlined, size: 19, color: _slate),
                      ),
                      IconButton(
                        tooltip: 'Remove recipient',
                        onPressed: _busy ? null : () => _remove(r),
                        icon: const Icon(Icons.delete_outline_rounded, size: 19, color: _red),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // Delivery History Card
  Widget _buildDeliveryHistoryCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.history_rounded, color: _navy, size: 18),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recent Delivery Attempts & Audit Trail',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _navy),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Real-time delivery verification. "Sent" confirms acceptance by the SMTP mail gateway.',
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),

          if (_deliveries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Column(
                  children: const [
                    Icon(Icons.inbox_rounded, size: 36, color: _border),
                    SizedBox(height: 8),
                    Text(
                      'No Delivery Logs Yet',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _slate),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Automated sending records will appear here once the cron daemon executes.',
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _deliveries.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: _border),
              itemBuilder: (context, index) {
                final d = _deliveries[index] as Map<String, dynamic>;
                final kind = (d['kind'] ?? '').toString();
                final date = (d['schedule_date'] ?? '').toString();
                final status = (d['status'] ?? '').toString().toLowerCase();
                final email = (d['recipient_email'] ?? '').toString();
                final attempts = d['attempts'] ?? 1;
                final lastError = (d['last_error'] ?? '').toString();

                final isDelivered = status == 'sent' || status == 'delivered' || status == 'success';

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isDelivered ? Icons.check_circle_rounded : Icons.error_rounded,
                          color: isDelivered ? _green : _red,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  kind.toUpperCase(),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _navy),
                                ),
                                const SizedBox(width: 8),
                                Text('• $date', style: const TextStyle(fontSize: 12, color: _muted)),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              email,
                              style: const TextStyle(fontSize: 12.5, color: _slate),
                            ),
                            if (lastError.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(lastError, style: const TextStyle(fontSize: 11, color: _red)),
                            ],
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDelivered ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isDelivered ? _green : _red,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Attempts: $attempts',
                            style: const TextStyle(fontSize: 10.5, color: _muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _formatBadge(String label, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _statusChip(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFECFDF5) : _surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: active ? const Color(0xFFA7F3D0) : _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle_rounded : Icons.cancel_outlined,
            size: 12,
            color: active ? _green : _muted,
          ),
          const SizedBox(width: 4),
          Text(
            '$label: ${active ? 'Active' : 'Off'}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? const Color(0xFF065F46) : _muted,
            ),
          ),
        ],
      ),
    );
  }
}
