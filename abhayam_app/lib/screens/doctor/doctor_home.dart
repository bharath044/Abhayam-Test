import '../../core/logout_progress.dart';
import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import '../../core/dashboard_back_scope.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../login_screen.dart';

class DoctorHome extends StatefulWidget {
  final Profile profile;
  const DoctorHome({super.key, required this.profile});

  @override
  State<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends State<DoctorHome> {
  int _tab = 0; // 0: Consultations, 1: History, 2: Slot Schedule, 3: Profile
  bool _loading = true;
  bool _isDutyActive = true;
  List<TeleConsultation> _appointments = [];
  String _selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());

  @override
  void initState() {
    super.initState();
    _isDutyActive = widget.profile.isActive;
    _loadAppointments();
  }

  Future<void> _loadAppointments() async {
    setState(() => _loading = true);
    try {
      final list = await TeleConsultationService.fetchAppointments(
        doctorId: widget.profile.id,
      );
      if (mounted) {
        setState(() {
          _appointments = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout(BuildContext context) async {
    if (!await logoutWithProgress(context)) return;
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }
  }

  Future<void> _toggleDutyStatus(bool newVal) async {
    setState(() => _isDutyActive = newVal);
    try {
      await TeleConsultationService.updateDoctor(
        id: widget.profile.id,
        isActive: newVal,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: newVal ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
            content: Text(newVal ? 'You are now ON DUTY (Available for patient bookings)' : 'You are now OFF DUTY (Unavailable for bookings)'),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _toggleSlot(String slotTime) async {
    final ok = await TeleConsultationService.toggleSlotAvailability(
      doctorId: widget.profile.id,
      date: _selectedDate,
      slotTime: slotTime,
    );
    if (ok && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('Availability updated for $slotTime ✓'),
        ),
      );
    }
  }

  Future<void> _openMeet(String? url) async {
    if (url == null || url.isEmpty) return;
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  void _showPrescriptionDialog(TeleConsultation tc) {
    final notesCtrl = TextEditingController(text: tc.doctorNotes ?? '');
    final rxCtrl = TextEditingController(text: tc.prescription ?? '');
    bool saving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.medical_information_rounded, color: AppColors.navy, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Consultation Notes · ${tc.beneficiaryName}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appointment: ${tc.appointmentNumber} · Slot: ${tc.slotTime}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textGrey, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Clinical Observations / Notes',
                    hintText: 'Enter symptoms, patient vitals, diagnosis...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: rxCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Prescription & Advice',
                    hintText: 'e.g. Tab Paracetamol 650mg (1-0-1), Review in 3 days...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textGrey)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: AppProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.check_circle_rounded, size: 16, color: Colors.white),
              label: const Text('Save & Complete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() => saving = true);
                      await TeleConsultationService.updateConsultation(
                        tc.id,
                        status: 'completed',
                        doctorNotes: notesCtrl.text.trim(),
                        prescription: rxCtrl.text.trim(),
                      );
                      if (mounted) {
                        Navigator.pop(dlgCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Consultation completed for ${tc.beneficiaryName} ✓')),
                        );
                        _loadAppointments();
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheduled = _appointments.where((a) => a.isScheduled).toList();
    final completed = _appointments.where((a) => a.isCompleted).toList();
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final todayAppointments = _appointments.where((a) => a.appointmentDate == todayStr).toList();

    return DashboardBackScope(
      isHome: _tab == 0,
      onBackToHome: () => setState(() => _tab = 0),
      child: LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 850;
        if (isDesktop) {
          return _buildDesktopLayout(scheduled, completed, todayAppointments);
        } else {
          return _buildMobileLayout(scheduled, completed, todayAppointments);
        }
      },
    ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // A. DESKTOP LAYOUT (Full Screen with Sidebar & Rich Controls)
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildDesktopLayout(
    List<TeleConsultation> scheduled,
    List<TeleConsultation> completed,
    List<TeleConsultation> todayAppointments,
  ) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Row(
        children: [
          // Left Sidebar (260px)
          Container(
            width: 270,
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              border: Border(right: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: Column(
              children: [
                // Doctor Profile Box
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: const Color(0xFF2563EB),
                        backgroundImage: widget.profile.photoUrl != null && widget.profile.photoUrl!.isNotEmpty
                            ? NetworkImage(widget.profile.photoUrl!)
                            : null,
                        child: widget.profile.photoUrl == null || widget.profile.photoUrl!.isEmpty
                            ? const Icon(Icons.person, color: Colors.white, size: 36)
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.profile.fullName,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.profile.specialty ?? 'Consultant Physician',
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        widget.profile.hospitalName ?? 'Abhayam Healthcare',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),

                      // Availability Duty Switch Box
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _isDutyActive ? const Color(0xFF064E3B) : const Color(0xFF7F1D1D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isDutyActive ? const Color(0xFF059669) : const Color(0xFFDC2626),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: _isDutyActive ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _isDutyActive ? 'ON DUTY' : 'OFF DUTY',
                                  style: TextStyle(
                                    color: _isDutyActive ? const Color(0xFFA7F3D0) : const Color(0xFFFECDD3),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            Switch(
                              value: _isDutyActive,
                              activeColor: const Color(0xFF10B981),
                              onChanged: _toggleDutyStatus,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Color(0xFF1E293B), height: 1),

                // Navigation Items
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                    children: [
                      _desktopNavItem(0, Icons.video_call_rounded, 'Active Consultations', scheduled.length),
                      _desktopNavItem(1, Icons.history_edu_rounded, 'Completed History', completed.length),
                      _desktopNavItem(2, Icons.schedule_rounded, 'Slot Schedule & Availability', null),
                      _desktopNavItem(3, Icons.badge_rounded, 'Doctor Profile & Credentials', null),
                    ],
                  ),
                ),

                // Logout Bottom Bar
                const Divider(color: Color(0xFF1E293B), height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF87171),
                      side: const BorderSide(color: Color(0xFF7F1D1D)),
                      minimumSize: const Size.fromHeight(42),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () => _logout(context),
                  ),
                ),
              ],
            ),
          ),

          // Main Body
          Expanded(
            child: Column(
              children: [
                // Top Header Banner with KPIs
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _desktopTitle(),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy),
                          ),
                          const Text(
                            'Abhayam Tele-Consultation Specialist Portal',
                            style: TextStyle(fontSize: 12, color: AppColors.textGrey),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          _kpiTileDesktop("Today's Consults", "${todayAppointments.length}", Icons.calendar_today_rounded, const Color(0xFF2563EB)),
                          const SizedBox(width: 12),
                          _kpiTileDesktop("Upcoming", "${scheduled.length}", Icons.video_call_rounded, const Color(0xFF059669)),
                          const SizedBox(width: 12),
                          _kpiTileDesktop("Completed", "${completed.length}", Icons.check_circle_rounded, const Color(0xFFD97706)),
                          const SizedBox(width: 16),
                          IconButton(
                            tooltip: 'Refresh Appointments',
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFFF1F5F9),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.refresh_rounded, color: AppColors.navy),
                            onPressed: _loadAppointments,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Active View Body
                Expanded(
                  child: _loading
                      ? const Center(child: AppProgressIndicator())
                      : AppTabStack(index: _tab, children: [
                    for (var i = 0; i < 4; i++) Builder(builder: (context) => _buildDesktopBody(scheduled, completed, tab: i)),
                  ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopNavItem(int idx, IconData icon, String label, int? count) {
    final isSel = _tab == idx;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: () => setState(() => _tab = idx),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isSel ? const Color(0xFF2563EB) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: isSel ? Colors.white : const Color(0xFF94A3B8)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isSel ? Colors.white : const Color(0xFFCBD5E1),
                    fontSize: 13,
                    fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
              if (count != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSel ? Colors.white.withOpacity(0.2) : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: isSel ? Colors.white : const Color(0xFF94A3B8),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiTileDesktop(String label, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(val, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
              Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textGrey)),
            ],
          ),
        ],
      ),
    );
  }

  String _desktopTitle() {
    switch (_tab) {
      case 0:
        return 'Live & Upcoming Patient Consultations';
      case 1:
        return 'Completed Consultation History';
      case 2:
        return '30-Minute Daily Slot Schedule & Availability';
      case 3:
        return 'Doctor Profile & Login Credentials';
      default:
        return 'Doctor Dashboard';
    }
  }

  Widget _buildDesktopBody(List<TeleConsultation> scheduled, List<TeleConsultation> completed, {required int tab}) {
    switch (tab) {
      case 0:
        return _buildAppointmentList(scheduled, isScheduled: true);
      case 1:
        return _buildHistoryList(completed);
      case 2:
        return _buildScheduleView(isDesktop: true);
      case 3:
        return _buildProfileTab();
      default:
        return _buildAppointmentList(scheduled, isScheduled: true);
    }
  }

  // ════════════════════════════════════════════════════════════════════════════
  // B. MOBILE LAYOUT (Clean, Compact, Non-Truncated Navigation)
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildMobileLayout(
    List<TeleConsultation> scheduled,
    List<TeleConsultation> completed,
    List<TeleConsultation> todayAppointments,
  ) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // Navy Header with Duty Switch
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Row(
                    children: [
                      InitialsAvatar(
                        name: widget.profile.fullName,
                        photoUrl: widget.profile.photoUrl,
                        radius: 20,
                        bg: Colors.white.withValues(alpha: 0.2),
                        fg: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.profile.fullName,
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              widget.profile.specialty ?? 'Consultant Physician',
                              style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      // Mobile Duty Switch Chip
                      InkWell(
                        onTap: () => _toggleDutyStatus(!_isDutyActive),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _isDutyActive ? const Color(0xFF064E3B) : const Color(0xFF7F1D1D),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _isDutyActive ? const Color(0xFF34D399) : const Color(0xFFF87171),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _isDutyActive ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _isDutyActive ? 'ON DUTY' : 'OFF DUTY',
                                style: TextStyle(
                                  color: _isDutyActive ? const Color(0xFFA7F3D0) : const Color(0xFFFECDD3),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.logout_rounded, color: Colors.white70, size: 20),
                        onPressed: () => _logout(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // KPI Cards Row
                  Row(
                    children: [
                      _kpiCard("Today's Consults", "${todayAppointments.length}", Icons.calendar_today_rounded, const Color(0xFF38BDF8)),
                      const SizedBox(width: 8),
                      _kpiCard("Upcoming", "${scheduled.length}", Icons.video_call_rounded, const Color(0xFF34D399)),
                      const SizedBox(width: 8),
                      _kpiCard("Completed", "${completed.length}", Icons.check_circle_rounded, const Color(0xFFFBBF24)),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Body
          Expanded(
            child: _loading
                ? const Center(child: AppProgressIndicator())
                : AppTabStack(index: _tab, children: [
                    for (var i = 0; i < 4; i++) Builder(builder: (context) => _buildBody(scheduled, completed, tab: i)),
                  ]),
          ),
        ],
      ),

      // Mobile Bottom Bar (Clean Labels, Non-Truncated)
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        child: BottomNavigationBar(
          currentIndex: _tab,
          onTap: (i) => setState(() => _tab = i),
          backgroundColor: Colors.white,
          selectedItemColor: const Color(0xFF2563EB),
          unselectedItemColor: AppColors.textGrey,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
          unselectedLabelStyle: const TextStyle(fontSize: 10.5),
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          items: [
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: scheduled.isNotEmpty,
                label: Text('${scheduled.length}'),
                child: const Icon(Icons.video_call_rounded),
              ),
              label: 'Consults',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: completed.isNotEmpty,
                label: Text('${completed.length}'),
                backgroundColor: const Color(0xFF10B981),
                child: const Icon(Icons.history_edu_rounded),
              ),
              label: 'History',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.schedule_rounded),
              label: 'Schedule',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.badge_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(List<TeleConsultation> scheduled, List<TeleConsultation> completed, {required int tab}) {
    switch (tab) {
      case 0:
        return _buildAppointmentList(scheduled, isScheduled: true);
      case 1:
        return _buildHistoryList(completed);
      case 2:
        return _buildScheduleView(isDesktop: false);
      case 3:
        return _buildProfileTab();
      default:
        return _buildAppointmentList(scheduled, isScheduled: true);
    }
  }

  Widget _kpiCard(String label, String val, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(val, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                  Text(label, style: const TextStyle(color: Colors.white70, fontSize: 9.5, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // C. SCHEDULE & AVAILABILITY TAB (WITH 1-CLICK TOGGLE TO BLOCK/UNBLOCK)
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildScheduleView({required bool isDesktop}) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: TeleConsultationService.getSlots(doctorId: widget.profile.id, date: _selectedDate),
      builder: (context, snapshot) {
        final slots = snapshot.data ?? [];
        return ListView(
          padding: EdgeInsets.all(isDesktop ? 24 : 16),
          children: [
            // Controls Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '30-Min Schedule & Slot Availability (6 AM - 9 PM)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '💡 Tap any green slot to mark Unavailable (Block). Tap a blocked slot to make it Available.',
                        style: TextStyle(fontSize: 11.5, color: Colors.blue.shade800),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: Text(_selectedDate, style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(_selectedDate) ?? DateTime.now(),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 14)),
                      );
                      if (picked != null) {
                        setState(() => _selectedDate = DateFormat('yyyy-MM-dd').format(picked));
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Legend Row
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _legendChip(const Color(0xFF10B981), 'Available (Click to Block)'),
                _legendChip(const Color(0xFFF59E0B), 'Blocked by You (Click to Open)'),
                _legendChip(const Color(0xFF2563EB), 'Booked by Patient'),
                _legendChip(const Color(0xFF94A3B8), 'Time Passed'),
              ],
            ),
            const SizedBox(height: 14),

            if (slots.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(40), child: AppProgressIndicator()))
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: isDesktop ? 4 : 2,
                  childAspectRatio: isDesktop ? 2.5 : 2.2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: slots.length,
                itemBuilder: (context, i) {
                  final s = slots[i];
                  final isBooked = s['is_booked'] == true;
                  final isBlocked = s['is_blocked'] == true;
                  final isAvailable = s['is_available'] == true;
                  final isPassed = s['is_passed'] == true;
                  final slotTime = s['slot_time'] ?? '';
                  final patientName = s['patient_name'];

                  Color bg;
                  Color border;
                  Color textCol;
                  String statusLabel;
                  IconData icon;

                  if (isBooked) {
                    bg = const Color(0xFFEFF6FF);
                    border = const Color(0xFF3B82F6);
                    textCol = const Color(0xFF1D4ED8);
                    statusLabel = '● BOOKED${patientName != null ? ' · $patientName' : ''}';
                    icon = Icons.person_rounded;
                  } else if (isBlocked) {
                    bg = const Color(0xFFFFFBEB);
                    border = const Color(0xFFF59E0B);
                    textCol = const Color(0xFFB45309);
                    statusLabel = '🚫 BLOCKED (Tap to Open)';
                    icon = Icons.lock_outline_rounded;
                  } else if (isAvailable) {
                    bg = const Color(0xFFECFDF5);
                    border = const Color(0xFF10B981);
                    textCol = const Color(0xFF047857);
                    statusLabel = '● FREE (Tap to Block)';
                    icon = Icons.event_available_rounded;
                  } else {
                    bg = const Color(0xFFF1F5F9);
                    border = const Color(0xFFCBD5E1);
                    textCol = const Color(0xFF64748B);
                    statusLabel = '● PASSED';
                    icon = Icons.history_rounded;
                  }

                  return InkWell(
                    onTap: (isPassed || isBooked) ? null : () => _toggleSlot(slotTime),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: border, width: (isBlocked || isAvailable) ? 1.5 : 1),
                        boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 4, offset: Offset(0, 1))],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(icon, size: 14, color: textCol),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  slotTime,
                                  style: TextStyle(
                                    fontSize: isDesktop ? 12 : 11,
                                    fontWeight: FontWeight.bold,
                                    color: textCol,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: textCol,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _legendChip(Color col, String txt) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(txt, style: const TextStyle(fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.w500)),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // D. CONSULTATION APPOINTMENT LISTS & HISTORY
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildAppointmentList(List<TeleConsultation> list, {required bool isScheduled}) {
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isScheduled ? Icons.video_camera_front_outlined : Icons.check_circle_outline_rounded,
                size: 56,
                color: const Color(0xFFCBD5E1),
              ),
              const SizedBox(height: 12),
              Text(
                isScheduled ? 'No upcoming consultations' : 'No completed history',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.navy),
              ),
              const SizedBox(height: 4),
              const Text(
                'Beneficiary video requests booked for your duty slots will appear here.',
                style: TextStyle(fontSize: 12, color: AppColors.textGrey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final tc = list[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${tc.appointmentNumber} · ${tc.beneficiaryName}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.navy),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tc.isCompleted ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tc.status.toUpperCase(),
                        style: TextStyle(
                          color: tc.isCompleted ? const Color(0xFF15803D) : const Color(0xFFB45309),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Date: ${tc.appointmentDate} · Slot: ${tc.slotTime} (30 Min)',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF0284C7), fontWeight: FontWeight.w600),
                ),
                if (tc.reason != null && tc.reason!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Chief Complaint / Symptoms: ${tc.reason}', style: const TextStyle(fontSize: 12, color: AppColors.navy, fontStyle: FontStyle.italic)),
                ],
                const SizedBox(height: 12),
                // Action Buttons
                Row(
                  children: [
                    if (tc.meetLink.isNotEmpty)
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.video_call_rounded, size: 18),
                          label: const Text('Join Video Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          onPressed: () => _openMeet(tc.meetLink),
                        ),
                      ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Call Patient',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFECFDF5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF047857)),
                      onPressed: () => launchUrl(Uri.parse('tel:${tc.beneficiaryPhone}')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.navy,
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Notes & Rx', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () => _showPrescriptionDialog(tc),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryList(List<TeleConsultation> list) {
    if (list.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: Text('No completed consultations yet.', style: TextStyle(color: AppColors.textGrey, fontSize: 14)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final tc = list[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${tc.appointmentNumber} · ${tc.beneficiaryName}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.navy)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                      child: const Text('COMPLETED', style: TextStyle(color: Color(0xFF16A34A), fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${tc.appointmentDate} · ${tc.slotTime}', style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
                if (tc.prescription != null && tc.prescription!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(8)),
                    child: Text('Rx: ${tc.prescription}', style: const TextStyle(fontSize: 12.5, color: Color(0xFF15803D), fontWeight: FontWeight.w600)),
                  ),
                ],
                if (tc.doctorNotes != null && tc.doctorNotes!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Observations: ${tc.doctorNotes}', style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // E. PROFILE TAB
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: const Color(0xFF2563EB),
                backgroundImage: widget.profile.photoUrl != null && widget.profile.photoUrl!.isNotEmpty
                    ? NetworkImage(widget.profile.photoUrl!)
                    : null,
                child: widget.profile.photoUrl == null || widget.profile.photoUrl!.isEmpty
                    ? const Icon(Icons.person, color: Colors.white, size: 40)
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                widget.profile.fullName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy),
              ),
              Text(
                '${widget.profile.qualification ?? "MBBS"} · ${widget.profile.specialty ?? "Consultant Physician"}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF0284C7), fontWeight: FontWeight.w600),
              ),
              Text(
                widget.profile.hospitalName ?? 'Abhayam Healthcare Network',
                style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
              ),
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 12),

              _profileInfoRow(Icons.phone_android_rounded, 'Login Mobile Number', widget.profile.phone ?? ''),
              _profileInfoRow(Icons.email_outlined, 'Registered Email', widget.profile.email ?? 'doctor@abhayam.in'),
              _profileInfoRow(Icons.local_hospital_outlined, 'Hospital Affiliation', widget.profile.hospitalName ?? 'Abhayam Healthcare Network'),
              _profileInfoRow(Icons.verified_user_outlined, 'Consultation Status', _isDutyActive ? 'ON DUTY (Active)' : 'OFF DUTY (Unavailable)'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileInfoRow(IconData icon, String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.navy),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                Text(val, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
