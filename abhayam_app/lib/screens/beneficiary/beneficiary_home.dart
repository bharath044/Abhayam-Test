import '../../core/logout_progress.dart';
import '../../core/case_stream_builder.dart';
import '../../core/async_ui.dart';
import '../../core/dashboard_back_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../case_detail_screen.dart';
import '../login_screen.dart';
import '../notifications_screen.dart';
import 'sos_flow.dart';
import 'my_requests_screen.dart';
import 'profile_screen.dart';
import 'medical_details_screen.dart';
import 'donation_screen.dart';
import 'tele_consult_booking_screen.dart';

class BeneficiaryHome extends StatefulWidget {
  final Profile profile;
  const BeneficiaryHome({super.key, required this.profile});
  @override
  State<BeneficiaryHome> createState() => _BeneficiaryHomeState();
}

class _BeneficiaryHomeState extends State<BeneficiaryHome> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    TeleConsultationService.startPolling();
    TeleConsultationService.fetchAppointments(beneficiaryId: widget.profile.id);
  }

  @override
  void dispose() {
    TeleConsultationService.stopPolling();
    super.dispose();
  }

  Future<void> _openSos() async {
    final activeCase = await SosService.getActiveCaseForCurrentBeneficiary();
    if (activeCase != null && mounted) {
      final caseNum = activeCase.displayCaseNumber;
      final caseStat = activeCase.status.replaceAll('_', ' ').toUpperCase();
      showDialog(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 26),
              SizedBox(width: 8),
              Text('Active Request in Progress', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You currently have an active request in progress ($caseNum · Status: $caseStat).',
                  style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, height: 1.35)),
              const SizedBox(height: 10),
              const Text('You cannot raise a new service request until your current ongoing request is completed or discharged.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textGrey)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Close', style: TextStyle(color: AppColors.textGrey)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
              icon: const Icon(Icons.location_searching_rounded, size: 16, color: Colors.white),
              label: const Text('Track Active Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.pop(dlgCtx);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CaseDetailScreen(sosCase: activeCase),
                ));
              },
            ),
          ],
        ),
      );
      return;
    }
    if (mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SosFlowScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeTab(
        profile: widget.profile,
        onSos: _openSos,
        onOpenAlerts: () => setState(() => _tab = 2),
      ),
      MyRequestsScreen(profile: widget.profile, onBackToHome: () => setState(() => _tab = 0)),
      NotificationsScreen(onBackToHome: () => setState(() => _tab = 0)),
      ProfileScreen(profile: widget.profile, onBackToHome: () => setState(() => _tab = 0)),
    ];
    return DashboardBackScope(
      isHome: _tab == 0,
      onBackToHome: () => setState(() => _tab = 0),
      child: Scaffold(
      body: AppTabStack(index: _tab, children: pages),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: (widget.profile.role.toLowerCase().contains('nominee') ||
              widget.profile.fullName.contains('(Nominee'))
          ? null
          : SizedBox(
              height: 68,
              width: 68,
              child: FloatingActionButton(
                onPressed: _openSos,
                backgroundColor: AppColors.red,
                elevation: 4,
                shape: const CircleBorder(
                    side: BorderSide(color: Colors.white, width: 4)),
                child: const Text('REQ',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
              ),
            ),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        elevation: 10,
        height: 66,
        padding: EdgeInsets.zero,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(0, Icons.home_rounded, 'Home'),
            _navItem(1, Icons.assignment_rounded, 'Requests'),
            const SizedBox(width: 60),
            _navItem(2, Icons.notifications_rounded, 'Alerts'),
            _navItem(3, Icons.person_rounded, 'Profile'),
          ],
        ),
      ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final active = _tab == i;
    Widget iconWidget = Icon(icon, color: active ? AppColors.red : AppColors.textGrey, size: 24);

    if (i == 2) {
      iconWidget = StreamBuilder<List<AppNotification>>(
        stream: NotificationService.stream(),
        builder: (context, notifSnap) {
          final unreadCount = (notifSnap.data ?? []).where((n) => !n.isRead).length;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(icon, color: active ? AppColors.red : AppColors.textGrey, size: 24),
              if (unreadCount > 0)
                Positioned(
                  right: -6,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: AppColors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      unreadCount > 9 ? '9+' : '$unreadCount',
                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return InkWell(
      onTap: () => setState(() => _tab = i),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          iconWidget,
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: active ? AppColors.red : AppColors.textGrey,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
        ]),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  final Profile profile;
  final VoidCallback onSos;
  final VoidCallback? onOpenAlerts;
  const _HomeTab({required this.profile, required this.onSos, this.onOpenAlerts});
  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  Beneficiary? _ben;
  bool _hasMedDetails = true;
  bool _hasNomDetails = true;
  bool _checkedIncomplete = false;
  final Set<String> _dismissedNotificationIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await DataService.myBeneficiary();
    final userId = supa.auth.currentUser?.id;

    bool hasMed = b != null && (
      (b.bloodGroup != null && b.bloodGroup!.isNotEmpty) ||
      (b.familyDoctorName != null && b.familyDoctorName!.isNotEmpty) ||
      (b.regularHospital != null && b.regularHospital!.isNotEmpty) ||
      (b.age != null) ||
      b.existingDiseases.isNotEmpty
    );

    bool hasNom = false;
    if (userId != null) {
      try {
        final contacts = await DataService.getEmergencyContacts(userId);
        if (contacts.isNotEmpty) hasNom = true;
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _ben = b;
        _hasMedDetails = hasMed;
        _hasNomDetails = hasNom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final firstName = widget.profile.fullName.split(' ').first;
    
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          // ── Navy header ──
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: SafeArea(
              bottom: false,
              child: Row(children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                        child: Image.asset('assets/images/logo.png',
                            fit: BoxFit.cover)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Welcome 👋',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 13)),
                        Text(firstName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Row(children: [
                          if (_ben?.code != null)
                            _headerChip(_ben!.code!, AppColors.green),

                        ]),
                      ]),
                ),
                StreamBuilder<List<AppNotification>>(
                  stream: NotificationService.stream(),
                  builder: (context, notifSnap) {
                    final unreadCount = (notifSnap.data ?? []).where((n) => !n.isRead).length;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        IconButton(
                          onPressed: () => widget.onOpenAlerts?.call(),
                          icon: const Icon(Icons.notifications_rounded, color: Colors.white, size: 24),
                          tooltip: 'Alerts & Notifications',
                        ),
                        if (unreadCount > 0)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: AppColors.red,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                              child: Text(
                                unreadCount > 9 ? '9+' : '$unreadCount',
                                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                IconButton(
                  onPressed: () async {
                    if (!await logoutWithProgress(context)) return;
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                          (_) => false);
                    }
                  },
                  icon: const Icon(Icons.logout, color: Colors.white70),
                ),
              ]),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                _buildTopAlertStrip(),
                // ── ABHAYAM 5 CARE SERVICES (IN EXACT REQUESTED ORDER) ──
                // 1. Tele Consultation  2. IP Service  3. OP Service  4. Emergency  5. Other Services
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _push(const SosFlowScreen(initialService: 'Tele Consultation')),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFF0F766E).withOpacity(0.35), width: 1.5),
                      boxShadow: const [BoxShadow(color: Color(0x0C000000), blurRadius: 8, offset: Offset(0, 3))],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Center(
                            child: Icon(Icons.video_call_rounded, color: Color(0xFF0F766E), size: 26),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                '1. Tele Consultation 🩺',
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'by Dr J S Bhuvaneswaran',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF0F766E)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Row 1: 2. IP Service | 3. OP Service
                Row(
                  children: [
                    Expanded(
                      child: _serviceMiniCard(
                        number: '2',
                        title: 'IP Service 🏥',
                        subtitle: 'Hospital Admission & ICU',
                        badge: 'INPATIENT',
                        color: const Color(0xFF7E22CE),
                        icon: Icons.hotel_rounded,
                        onTap: () => _push(const SosFlowScreen(initialService: 'IP Service')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _serviceMiniCard(
                        number: '3',
                        title: 'OP Service 🩺',
                        subtitle: 'Doctor Visit & Checkup',
                        badge: 'OUTPATIENT',
                        color: const Color(0xFF0284C7),
                        icon: Icons.local_hospital_outlined,
                        onTap: () => _push(const SosFlowScreen(initialService: 'OP Service')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Row 2: 4. Emergency | 5. Other Services
                Row(
                  children: [
                    Expanded(
                      child: _serviceMiniCard(
                        number: '4',
                        title: 'Emergency 🚨',
                        subtitle: 'Immediate Req & Help',
                        badge: 'URGENT REQ',
                        color: AppColors.red,
                        icon: Icons.emergency_rounded,
                        onTap: () => _push(const SosFlowScreen(initialService: 'Emergency')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _serviceMiniCard(
                        number: '5',
                        title: 'Other Services 🤝',
                        subtitle: 'Nurse, Medicine & Care',
                        badge: 'CARE SUPPORT',
                        color: const Color(0xFF334155),
                        icon: Icons.handshake_outlined,
                        onTap: () => _push(const SosFlowScreen(initialService: 'Others')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const SectionTitle('Quick Actions'),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.25,
                  children: [
                    GridActionCard(
                      icon: Icons.person_outline,
                      color: AppColors.navy,
                      title: 'My Profile',
                      subtitle: 'Personal & nominee info',
                      onTap: () => _push(ProfileScreen(profile: widget.profile)),
                    ),
                    _HighlightDonateCard(
                      onTap: () async {
                        await _push(const DonationScreen());
                        _load();
                      },
                    ),
                    GridActionCard(
                      icon: Icons.medical_information_outlined,
                      color: AppColors.red,
                      title: 'Medical Details',
                      subtitle: 'Conditions & medicines',
                      onTap: () async {
                        await _push(const MedicalDetailsScreen());
                        _load();
                      },
                    ),
                    GridActionCard(
                      icon: Icons.assignment_outlined,
                      color: AppColors.green,
                      title: 'My Requests',
                      subtitle: 'Active & closed cases',
                      onTap: () => _push(const MyRequestsScreen()),
                    ),
                  ],
                ),
                _buildActiveRequestSection(),
                const SizedBox(height: 90),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildTopAlertStrip() {
    return StreamBuilder<List<AppNotification>>(
      stream: NotificationService.stream(),
      builder: (context, snap) {
        final notifs = (snap.data ?? []).where((n) {
          if (n.isRead) return false;
          if (_dismissedNotificationIds.contains(n.id)) return false;
          // Filter out resolved, completed, closed, or cancelled requests
          final titleLower = n.title.toLowerCase();
          final bodyLower = (n.body ?? '').toLowerCase();
          final isClosedOrResolved = titleLower.contains('resolved') ||
              titleLower.contains('completed') ||
              titleLower.contains('closed') ||
              bodyLower.contains('resolved & completed') ||
              bodyLower.contains('case closed') ||
              bodyLower.contains('cancelled') ||
              bodyLower.contains('consultation completed');
          if (isClosedOrResolved) return false;
          return true;
        }).toList();
        if (notifs.isEmpty) return const SizedBox.shrink();
        final latest = notifs.first;
        final isTele = latest.title.toLowerCase().contains('tele') || (latest.body ?? '').contains('meet.google.com');

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isTele 
                  ? [const Color(0xFFF0FDF4), const Color(0xFFDCFCE7)]
                  : [const Color(0xFFFEF2F2), const Color(0xFFFEE2E2)],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isTele ? const Color(0xFF86EFAC) : const Color(0xFFFECACA),
              width: 1.2,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2))
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    setState(() => _dismissedNotificationIds.add(latest.id));
                    await NotificationService.markAsRead(latest.id, caseId: latest.caseId);
                    widget.onOpenAlerts?.call();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isTele ? const Color(0xFF16A34A) : AppColors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isTele ? Icons.video_call_rounded : Icons.notifications_active_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    latest.title,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: isTele ? const Color(0xFF14532D) : const Color(0xFF991B1B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: isTele ? const Color(0xFF16A34A) : AppColors.red,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'NEW ALERT',
                                    style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            if (latest.body != null && latest.body!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                latest.body!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isTele ? const Color(0xFF166534) : const Color(0xFF7F1D1D),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppColors.navy),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () async {
                  setState(() => _dismissedNotificationIds.add(latest.id));
                  await NotificationService.markAsRead(latest.id, caseId: latest.caseId);
                },
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(6.0),
                  child: Icon(Icons.close_rounded, size: 18, color: AppColors.textGrey),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActiveTeleConsultWidget(TeleConsultation tc, {SosCase? sosCase}) {
    if (tc.isCancelled || (sosCase != null && sosCase.isCancelled)) {
      return const SizedBox.shrink();
    }
    final isScheduled = tc.isScheduled || (tc.appointmentDate != null && tc.slotTime != null);
    final docName = tc.doctorName?.isNotEmpty == true ? tc.doctorName! : 'Dr. J S Bhuvaneswaran';
    final docSpecialty = tc.doctorSpecialty?.isNotEmpty == true ? tc.doctorSpecialty! : 'Cardiologist & General Physician';
    final hosp = tc.hospitalName?.isNotEmpty == true ? tc.hospitalName! : 'PSG Hospitals, Coimbatore';
    final slot = tc.slotTime ?? 'Confirmed Slot';
    String dateStr = '';
    if (tc.appointmentDate != null && tc.appointmentDate!.isNotEmpty) {
      try {
        dateStr = DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(tc.appointmentDate!));
      } catch (_) {
        dateStr = tc.appointmentDate!;
      }
    }
    final meetUrl = tc.meetLink.isNotEmpty ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz';

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.video_call_rounded, color: Color(0xFF16A34A), size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isScheduled ? 'Doctor Video Consultation Confirmed' : 'Tele-Consultation Request',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)),
                ),
              ),
              if (isScheduled)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text('SCHEDULED', style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$docName · $docSpecialty',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
          ),
          Text(
            hosp,
            style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
          ),
          if (dateStr.isNotEmpty || slot.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (dateStr.isNotEmpty) ...[
                  const Icon(Icons.calendar_today_rounded, size: 13, color: Color(0xFF2563EB)),
                  const SizedBox(width: 4),
                  Text(dateStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy)),
                  const SizedBox(width: 10),
                ],
                const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF16A34A)),
                const SizedBox(width: 4),
                Text(slot, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
              ],
            ),
          ],
          if (isScheduled) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 13, color: Color(0xFFB45309)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'No email required! Join Google Meet directly below.',
                      style: TextStyle(fontSize: 10.5, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 1,
                ),
                icon: const Icon(Icons.video_call_rounded, size: 18),
                label: const Text('Join Google Meet Video Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                onPressed: () => launchUrl(Uri.parse(meetUrl), mode: LaunchMode.externalApplication),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 13),
                    label: const Text('Copy Link', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: meetUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('✅ Google Meet link copied to clipboard!'),
                          backgroundColor: Color(0xFF16A34A),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0.5,
                    ),
                    icon: const Icon(Icons.share, size: 13),
                    label: const Text('WhatsApp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      final benPhone = tc.beneficiaryPhone.isNotEmpty ? tc.beneficiaryPhone : (sosCase?.beneficiaryPhone ?? widget.profile.phone ?? '');
                      String cleanPhone = benPhone.replaceAll(RegExp(r'\D'), '');
                      if (cleanPhone.startsWith('0')) cleanPhone = cleanPhone.substring(1);
                      if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';
                      final msg = 'Abhayam Doctor Tele-Consultation\n'
                          'Doctor: $docName\n'
                          'Date & Time: $dateStr at $slot\n'
                          'Meet Link: $meetUrl\n'
                          '(No email needed, tap to join directly)';
                      final encoded = Uri.encodeComponent(msg);
                      final waUrl = cleanPhone.length >= 10
                          ? 'https://wa.me/$cleanPhone?text=$encoded'
                          : 'https://wa.me/?text=$encoded';
                      launchUrl(Uri.parse(waUrl), mode: LaunchMode.externalApplication);
                    },
                  ),
                ),
              ],
            ),
            _buildCancelCallWidget(),
          ] else ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFCD34D).withOpacity(0.5)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.hourglass_top_rounded, size: 14, color: Color(0xFFD97706)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Coordinator is assigning doctor & time slot. Meeting link will appear here.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            _buildCancelCallWidget(),
          ],
        ],
      ),
    );
  }

  Widget _buildCancelCallWidget() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.0),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 340;
          final callBtn = ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            icon: const Icon(Icons.call, size: 13, color: Colors.white),
            label: const Text(
              '+91 95146 92026',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            onPressed: () => launchUrl(Uri.parse('tel:+919514692026'), mode: LaunchMode.externalApplication),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEE2E2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFFDC2626)),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'If you want to cancel:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: callBtn,
                ),
              ],
            );
          }

          return Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFFDC2626)),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'If you want to cancel:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ),
              callBtn,
            ],
          );
        },
      ),
    );
  }

  TeleConsultation? _findMatchingTc(SosCase currentCase, List<TeleConsultation> tcs) {
    final normPhone = currentCase.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    for (final t in tcs) {
      if ((currentCase.notes ?? '').contains(t.appointmentNumber) ||
          (currentCase.notes ?? '').contains(t.id) ||
          t.appointmentNumber == currentCase.caseNumber ||
          t.id == currentCase.id) {
        return t;
      }
    }
    return tcs.where((t) {
      final tPhone = t.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
      return t.beneficiaryId == currentCase.beneficiaryId ||
             (normPhone.isNotEmpty && tPhone.isNotEmpty && (tPhone == normPhone || tPhone.endsWith(normPhone) || normPhone.endsWith(tPhone)));
    }).firstOrNull;
  }

  Widget _buildActiveRequestSection() {
    return CaseStreamBuilder(
      stream: SosService.myCasesStream(),
      initialData: SosService.getMyCases(),
      builder: (context, snap) {
        final allCases = (snap.data ?? []).toList()..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
        final activeCases = allCases.where((c) => c.status != 'closed' && c.status != 'cancelled').toList();

        // 1. If active SOS / General case exists
        Widget? activeSosWidget;
        if (activeCases.isNotEmpty) {
          final currentCase = activeCases.first;
          final isTele = currentCase.serviceType == 'Tele Consultation' || (currentCase.notes ?? '').toLowerCase().contains('tele');

          activeSosWidget = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 20),
                  SizedBox(width: 6),
                  Text(
                    'Current Active Request',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => CaseDetailScreen(sosCase: currentCase))),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.red.withOpacity(0.4), width: 1.5),
                    boxShadow: const [
                      BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [AppColors.red, AppColors.redDark]),
                            ),
                            child: const Center(
                              child: Text('REQ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            currentCase.displayCaseNumber,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.navy,
                                            ),
                                          ),
                                          ServiceTypeBadge(serviceType: currentCase.serviceType, isCompact: true),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusChip(status: currentCase.status),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Beneficiary: ${currentCase.beneficiaryName}${currentCase.beneficiaryPhone.isNotEmpty ? " (${currentCase.beneficiaryPhone})" : ""}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  DateFormat('dd MMM yyyy · hh:mm a').format(currentCase.triggeredAt),
                                  style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      // If Tele-consultation, display rich video consultation widget
                      if (isTele) ...[
                        StreamBuilder<List<TeleConsultation>>(
                          stream: TeleConsultationService.stream(),
                          initialData: TeleConsultationService.cachedAppointments,
                          builder: (context, tcSnap) {
                            final tcs = tcSnap.data ?? TeleConsultationService.cachedAppointments;
                            final matched = _findMatchingTc(currentCase, tcs);
                            if (matched != null) {
                              return _buildActiveTeleConsultWidget(matched, sosCase: currentCase);
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ] else if (currentCase.assignedVolunteerId != null && currentCase.assignedVolunteerId!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        FutureBuilder<Profile?>(
                          future: AuthService.getProfileById(currentCase.assignedVolunteerId!),
                          builder: (context, sProf) {
                            final execName = sProf.data?.fullName ?? currentCase.raw['assigned_staff_name'] ?? 'Field Executive';
                            final execPhone = sProf.data?.phone ?? currentCase.raw['assigned_staff_phone'] ?? '';
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF86EFAC)),
                              ),
                              child: Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 14,
                                    backgroundColor: Color(0xFF16A34A),
                                    child: Icon(Icons.person, color: Colors.white, size: 16),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Assigned Field Executive: $execName',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF14532D)),
                                        ),
                                        if (execPhone.isNotEmpty)
                                          Text(
                                            'Mobile: $execPhone',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (execPhone.isNotEmpty)
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF16A34A),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      icon: const Icon(Icons.call, size: 13),
                                      label: const Text('Call', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                      onPressed: () => launchUrl(Uri.parse('tel:$execPhone')),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        // 2. Upcoming TeleConsultation stream (shows if not already shown inside activeSosWidget)
        return StreamBuilder<List<TeleConsultation>>(
          stream: TeleConsultationService.stream(),
          initialData: TeleConsultationService.cachedAppointments,
          builder: (context, tcSnap) {
            final tcs = tcSnap.data ?? TeleConsultationService.cachedAppointments;
            final normProfPhone = (widget.profile.phone ?? '').replaceAll(RegExp(r'\D'), '');

            final activeTc = tcs.where((t) {
              final tPhone = t.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
              final isMatch = t.beneficiaryId == widget.profile.id ||
                  (normProfPhone.isNotEmpty && tPhone.isNotEmpty && (tPhone == normProfPhone || tPhone.endsWith(normProfPhone) || normProfPhone.endsWith(tPhone)));
              return isMatch && (t.isScheduled || t.isPending);
            }).firstOrNull;

            final isTeleAlreadyShownInSos = activeCases.isNotEmpty && (activeCases.first.serviceType == 'Tele Consultation' || (activeCases.first.notes ?? '').toLowerCase().contains('tele'));

            Widget? activeTcWidget;
            if (activeTc != null && !isTeleAlreadyShownInSos) {
              activeTcWidget = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  const Row(
                    children: [
                      Icon(Icons.video_call_rounded, color: Color(0xFF16A34A), size: 20),
                      SizedBox(width: 6),
                      Text(
                        'Upcoming Doctor Tele-Consultation',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                      boxShadow: const [
                        BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: [Color(0xFF0D9488), Color(0xFF0F766E)]),
                              ),
                              child: const Center(
                                child: Icon(Icons.video_call_rounded, color: Colors.white, size: 22),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          activeTc.appointmentNumber,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.navy,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: activeTc.isScheduled ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          activeTc.status.toUpperCase(),
                                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Specialist Tele-Consultation',
                                    style: TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        _buildActiveTeleConsultWidget(activeTc),
                      ],
                    ),
                  ),
                ],
              );
            }

            if (activeSosWidget == null && activeTcWidget == null) {
              return const SizedBox.shrink();
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (activeTcWidget != null) activeTcWidget,
                if (activeSosWidget != null) activeSosWidget,
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Widget _serviceMiniCard({
    required String number,
    required String title,
    required String subtitle,
    required String badge,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.3)),
          boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$number. $badge',
                    style: TextStyle(color: color, fontSize: 9.5, fontWeight: FontWeight.w800),
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 10.5, color: AppColors.textGrey), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  void _showTeleConsultationPopUp(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.medical_services_rounded, color: AppColors.navy, size: 24),
            SizedBox(width: 8),
            Text(
              'Tele Consultation',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.navy),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Connect with Abhayam Tele Consultation helpline for immediate medical guidance and assistance.',
              style: TextStyle(fontSize: 13, color: AppColors.textGrey),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () => launchUrl(Uri.parse('tel:+919514692026'), mode: LaunchMode.externalApplication),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.navy.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.navy.withOpacity(0.15)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                      child: const Icon(Icons.phone_in_talk_rounded, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tele Helpline & Cancellation', style: TextStyle(fontSize: 11, color: AppColors.textGrey)),
                          SizedBox(height: 2),
                          Text('+91 95146 92026', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
                          Text('Tap to call directly', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.green)),
                        ],
                      ),
                    ),
                    const Icon(Icons.call, color: AppColors.green, size: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.bold)),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.navy),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.edit_document, size: 16, color: AppColors.navy),
            label: const Text('Submit Request', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
            onPressed: () async {
              Navigator.pop(ctx);
              final activeCase = await SosService.getActiveCaseForCurrentBeneficiary();
              if (activeCase != null && context.mounted) {
                final stat = activeCase.status.toLowerCase();
                final isDone = ['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(stat);
                if (!isDone) {
                  final caseNum = activeCase.displayCaseNumber;
                  final caseStat = activeCase.status.replaceAll('_', ' ').toUpperCase();
                  showDialog(
                  context: context,
                  builder: (dlgCtx) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    title: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 26),
                        SizedBox(width: 8),
                        Text('Active Case Exists', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('You currently have an active undischarged case ($caseNum · Status: $caseStat). You cannot raise a new service request until your current case is discharged.',
                            style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, height: 1.35)),
                        const SizedBox(height: 12),
                        const Text('Please track your existing request or contact your coordinator.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.textGrey)),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dlgCtx),
                        child: const Text('Close', style: TextStyle(color: AppColors.textGrey)),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                        icon: const Icon(Icons.my_location_rounded, size: 16, color: Colors.white),
                        label: const Text('Track Active Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        onPressed: () {
                          Navigator.pop(dlgCtx);
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => CaseDetailScreen(sosCase: activeCase),
                          ));
                        },
                      ),
                    ],
                  ),
                );
                return;
              }
            }
              if (context.mounted) {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => TeleConsultBookingScreen(profile: widget.profile),
                ));
              }
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.green,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.call, color: Colors.white, size: 16),
            label: const Text('Call Now', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('📞 Dialing Tele Helpline: +91 98765 43210...')),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _headerChip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: TextStyle(
                color: color == AppColors.gold ? AppColors.gold : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      );
}

class _HighlightDonateCard extends StatelessWidget {
  final VoidCallback onTap;
  const _HighlightDonateCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFFFDF5), Color(0xFFFEF3C7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF59E0B), width: 1.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33F59E0B),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFD97706),
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(color: Color(0x40D97706), blurRadius: 6, offset: Offset(0, 2)),
                ],
              ),
              child: const Icon(Icons.volunteer_activism, color: Colors.white, size: 22),
            ),
            const SizedBox(height: 10),
            const Text(
              'Donate',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Color(0xFFB45309),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            const Text(
              'Support Abhayam Trust',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
                height: 1.2,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
