import '../core/case_stream_builder.dart';
import '../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/push_service.dart';
import 'case_detail_screen.dart';
import 'beneficiary/my_requests_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;
  const NotificationsScreen({super.key, this.onBackToHome});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _nomineeLinks = [];
  String _filter = 'active'; // 'active', 'all'
  bool _sourcesReady = false;
  bool _loadFailed = false;
  Stream<List<AppNotification>>? _notificationStream;

  @override
  void initState() {
    super.initState();
    TeleConsultationService.startPolling();
    _loadSources();
  }

  Future<void> _loadSources() async {
    setState(() => _loadFailed = false);
    try {
      await Future.wait([
        _loadLinks(),
        TeleConsultationService.fetchAppointments(),
        SosService.refreshLiveQueueNow(),
      ]);
      if (!mounted) return;
      setState(() {
        _notificationStream = NotificationService.stream(refresh: _loadFailed || _notificationStream != null);
        _sourcesReady = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Widget _loadState({bool failed = false}) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (failed) ...[
        const Text('Unable to load your alerts.'),
        TextButton(onPressed: _loadSources, child: const Text('Retry')),
      ] else ...[
        const AppProgressIndicator(),
        const SizedBox(height: 16),
        const Text('Loading your alerts…'),
      ],
    ]),
  );

  Future<void> _loadLinks() async {
    try {
      final links = await SosService.myLinkedBeneficiaries();
      if (mounted) setState(() => _nomineeLinks = links);
      final benIds = links.map((l) => l['beneficiary_id']?.toString() ?? '').where((id) => id.isNotEmpty);
      NotificationService.addLinkedTargetIds(benIds);
    } catch (_) {}
  }

  String? _extractMeetLink(String? text) {
    if (text == null || text.isEmpty) return null;
    final regExp = RegExp(r'https://meet\.google\.com/[a-zA-Z0-9\-]+');
    final match = regExp.firstMatch(text);
    return match?.group(0);
  }

  void _shareViaWhatsApp({required String phone, required String message}) {
    var cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.startsWith('0')) cleanPhone = cleanPhone.substring(1);
    if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';
    final encodedMsg = Uri.encodeComponent(message);
    final url = cleanPhone.isNotEmpty
        ? 'https://wa.me/$cleanPhone?text=$encodedMsg'
        : 'https://wa.me/?text=$encodedMsg';
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _showTeleConsultationDetailsModal(TeleConsultation tc) {
    final docName = tc.doctorName?.isNotEmpty == true ? tc.doctorName! : 'Dr. J S Bhuvaneswaran';
    final hosp = tc.hospitalName?.isNotEmpty == true ? tc.hospitalName! : 'PSG Hospitals, Coimbatore';
    final docSpecialty = tc.doctorSpecialty?.isNotEmpty == true ? tc.doctorSpecialty! : 'Cardiologist & General Physician';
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

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.video_call_rounded, color: Color(0xFF16A34A), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Doctor Tele-Consultation',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                      Text(
                        'Ref: ${tc.appointmentNumber}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textGrey, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tc.status.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 16, color: Color(0xFF15803D)),
                      const SizedBox(width: 6),
                      Text(docName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.navy)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.only(left: 22),
                    child: Text('$docSpecialty · $hosp', style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
                  ),
                  const Divider(height: 16, color: Color(0xFFE2E8F0)),
                  Row(
                    children: [
                      if (dateStr.isNotEmpty) ...[
                        const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF2563EB)),
                        const SizedBox(width: 6),
                        Text(dateStr, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.navy)),
                        const SizedBox(width: 12),
                      ],
                      const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF16A34A)),
                      const SizedBox(width: 6),
                      Text(slot, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                    ],
                  ),
                  if (tc.beneficiaryName.isNotEmpty) ...[
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    Row(
                      children: [
                        const Icon(Icons.account_circle_outlined, size: 14, color: AppColors.textGrey),
                        const SizedBox(width: 6),
                        Text('Beneficiary: ${tc.beneficiaryName}', style: const TextStyle(fontSize: 12, color: AppColors.textDark, fontWeight: FontWeight.w600)),
                        if (tc.beneficiaryPhone.isNotEmpty)
                          Text(' (${tc.beneficiaryPhone})', style: const TextStyle(fontSize: 12, color: AppColors.textGrey)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: Color(0xFFB45309)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No email required! You can join the Google Meet call right from this app or share the link via WhatsApp.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 2,
                ),
                icon: const Icon(Icons.video_call_rounded, size: 22),
                label: const Text('Join Google Meet Video Call', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                onPressed: () => launchUrl(Uri.parse(meetUrl), mode: LaunchMode.externalApplication),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Link', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: meetUrl));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('✅ Google Meet link copied to clipboard!'),
                          backgroundColor: Color(0xFF16A34A),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 1,
                    ),
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text('WhatsApp', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      final msg = 'Abhayam Doctor Tele-Consultation\n'
                          'Doctor: $docName ($docSpecialty)\n'
                          'Date & Time: $dateStr at $slot\n'
                          'Join Video Call: $meetUrl\n'
                          '(No email needed, tap to join directly)';
                      _shareViaWhatsApp(phone: '', message: msg);
                    },
                  ),
                ),
              ],
            ),
            _buildCancelCallWidget(),
          ],
        ),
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

  void _showQuickMeetModal(AppNotification n, String meetUrl) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.video_call_rounded, color: Color(0xFF16A34A), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    n.title.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                  ),
                ),
              ],
            ),
            if (n.body != null && n.body!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                n.body!.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ'),
                style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.4),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: Color(0xFFB45309)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No email needed! Tap below to join your Google Meet video consultation immediately.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 2,
                ),
                icon: const Icon(Icons.video_call_rounded, size: 22),
                label: const Text('Join Google Meet Video Call', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                onPressed: () => launchUrl(Uri.parse(meetUrl), mode: LaunchMode.externalApplication),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Link', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: meetUrl));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('✅ Google Meet link copied to clipboard!'),
                          backgroundColor: Color(0xFF16A34A),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 1,
                    ),
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text('WhatsApp', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      final msg = 'Abhayam Video Consultation Link:\n$meetUrl\n(No email needed, tap to join directly)';
                      _shareViaWhatsApp(phone: '', message: msg);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleNotificationTap(AppNotification n) async {
    await NotificationService.markAsRead(n.id, caseId: n.caseId);
    if (mounted) setState(() {});

    final caseId = n.caseId?.trim();
    final isTele = n.title.toLowerCase().contains('tele') || 
                   (n.body ?? '').toLowerCase().contains('tele') || 
                   (caseId != null && caseId.startsWith('tc_'));

    // 1. Try resolving via SosService if caseId is provided
    if (caseId != null && caseId.isNotEmpty) {
      final c = await SosService.getCaseById(caseId);
      if (c != null && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
        );
        return;
      }
    }

    // 2. If it's a Tele-consultation notification, try finding consultation record
    if (isTele || (caseId != null && caseId.isNotEmpty)) {
      TeleConsultation? matchedTc;
      if (caseId != null && caseId.isNotEmpty) {
        matchedTc = await TeleConsultationService.getConsultationById(caseId);
      }
      
      // Fallback: check cached or fresh consultations
      if (matchedTc == null) {
        final allTcs = TeleConsultationService.cachedAppointments.isNotEmpty
            ? TeleConsultationService.cachedAppointments
            : await TeleConsultationService.fetchAppointments();
        for (final tc in allTcs) {
          if ((n.title.contains(tc.appointmentNumber)) ||
              (n.body != null && n.body!.contains(tc.appointmentNumber)) ||
              (caseId != null && (caseId == tc.id || caseId == tc.appointmentNumber))) {
            matchedTc = tc;
            break;
          }
        }
      }

      if (matchedTc != null && mounted) {
        // If there's an associated SosCase, open CaseDetailScreen
        final myCases = SosService.getMyCases();
        final matchingSos = myCases.where((sc) => 
            sc.caseNumber == matchedTc!.appointmentNumber ||
            (sc.notes ?? '').contains(matchedTc.appointmentNumber)
        ).firstOrNull;

        if (matchingSos != null) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: matchingSos)),
          );
          return;
        }

        // Otherwise, open dedicated TeleConsultation modal with GMeet Join & Details
        _showTeleConsultationDetailsModal(matchedTc);
        return;
      }
    }

    // 3. If there is a meet link in the notification body, show quick join modal
    final meetLink = _extractMeetLink(n.body);
    if (meetLink != null && mounted) {
      _showQuickMeetModal(n, meetLink);
      return;
    }

    // 4. Default: navigate to MyRequestsScreen
    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MyRequestsScreen()),
      );
    }
  }

  Widget _filterChip(String label, String value) {
    final active = _filter == value;
    return InkWell(
      onTap: () => setState(() => _filter = value),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? AppColors.navy : AppColors.border),
          boxShadow: active
              ? const [BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 2))]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: active ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final linkedBenIds = _nomineeLinks
        .map((l) => l['beneficiary_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Notifications & Alerts'),
        leading: BackButton(
          onPressed: () {
            if (widget.onBackToHome != null) {
              widget.onBackToHome!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        actions: [
          if (PushService.instance.supported)
            IconButton(
              icon: const Icon(Icons.notifications_active_outlined),
              tooltip: 'Enable push notifications',
              onPressed: () async {
                await PushService.instance.initialize();
                await PushService.instance.register(requestPermission: true);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(PushService.status.value)));
              },
            ),
          IconButton(
            icon: const Icon(Icons.done_all_rounded, size: 20),
            tooltip: 'Mark all as read',
            onPressed: () async {
              await NotificationService.markAllAsRead();
              setState(() {});
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined, size: 22),
            tooltip: 'Clear alert history',
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear Alerts'),
                  content: const Text('Are you sure you want to clear your alerts history?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Clear All'),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                await NotificationService.clearAll();
                if (mounted) setState(() {});
              }
            },
          ),
        ],
      ),
      body: !_sourcesReady ? _loadState(failed: _loadFailed) : CaseStreamBuilder(
        stream: SosService.liveQueueStream(),
        initialData: SosService.cachedLiveQueue,
        builder: (context, caseSnap) {
          final allLiveCases = caseSnap.data ?? SosService.cachedLiveQueue;

          return StreamBuilder<List<TeleConsultation>>(
            stream: TeleConsultationService.stream(),
            initialData: TeleConsultationService.cachedAppointments,
            builder: (context, tcSnap) {
              final allTeleConsults = tcSnap.data ?? TeleConsultationService.cachedAppointments;

              return StreamBuilder<List<AppNotification>>(
                stream: _notificationStream,
                initialData: NotificationService.cachedNotifications,
                builder: (context, notifSnap) {
                  if (!notifSnap.hasData) {
                    return _loadState(failed: notifSnap.hasError || _loadFailed);
                  }
                  final rawNotifs = (notifSnap.data ?? []).toList();

                  final u = AuthService.user;
                  final prof = AuthService.demoSessionProfile;
                  final userPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');
                  final userPhone10 = userPhone.length == 12 && userPhone.startsWith('91') ? userPhone.substring(2) : userPhone;
                  final userId = u?.id ?? prof?.id ?? '';
                  final userRole = (prof?.role ?? u?.userMetadata?['role'] ?? '').toString().toLowerCase();
                  final isVol = userRole.contains('vol') || userRole.contains('exec') || userRole.contains('field');
                  final isNom = userRole.contains('nom');
                  final isBen = userRole.contains('ben');

                  // 1. Synthesize alerts for relevant active cases (SOS, OP, IP, Emergency, Care)
                  final synthesized = <AppNotification>[];
                  for (final c in allLiveCases) {
                    if (c.displayCaseNumber == 'REQ-2026-0001') continue;

                    final isClosed = ['closed', 'discharged', 'resolved', 'cancelled'].contains(c.status.toLowerCase());
                    // Never synthesize active alerts for closed/discharged requests!
                    if (isClosed) continue;

                    bool isRelevant = false;
                    if (isVol) {
                      // Volunteer / Field Executive ONLY receives alerts for cases assigned to them
                      final isAssigned = (c.assignedVolunteerId != null && c.assignedVolunteerId == userId) ||
                          (userPhone.isNotEmpty && (c.raw['assigned_staff_phone']?.toString().contains(userPhone) == true ||
                                                  c.raw['assigned_volunteer_phone']?.toString().contains(userPhone) == true));
                      isRelevant = isAssigned;
                    } else if (isNom || isBen) {
                      final cBen = c.beneficiaryId.trim();
                      isRelevant = linkedBenIds.any((id) => id == cBen || id.contains(cBen) || cBen.contains(id)) ||
                          (userPhone.isNotEmpty && c.beneficiaryPhone.contains(userPhone)) ||
                          (userId.isNotEmpty && c.beneficiaryId == userId);
                    } else {
                      // Coordinator / Admin: see live requests
                      isRelevant = true;
                    }

                    if (!isRelevant) continue;

                    final hasExplicitNotif = rawNotifs.any((n) => n.caseId == c.id || (n.body ?? '').contains(c.displayCaseNumber));
                    if (!hasExplicitNotif) {
                      final sType = c.serviceType;
                      final notifTitle = c.isEmergency
                          ? '🚨 Emergency Care Request · ${c.displayCaseNumber}'
                          : (sType == 'OP Service'
                              ? '🩺 OP Service Request · ${c.displayCaseNumber}'
                              : (sType == 'IP Service'
                                  ? '🏥 IP Admission Request · ${c.displayCaseNumber}'
                                  : (sType == 'Tele Consultation'
                                      ? '📞 Tele Consultation · ${c.displayCaseNumber}'
                                      : '🤝 Care Service Request · ${c.displayCaseNumber}')));
                      final statText = (caseStatusLabels[c.status] ?? c.status).split('·').first.trim();
                      final notifBody = 'Beneficiary: ${c.beneficiaryName} · Hospital: ${c.hospitalName ?? "PSG Hospitals"} · Status: $statText';

                      synthesized.add(AppNotification(
                        id: 'case_notif_${c.id}',
                        title: notifTitle,
                        body: notifBody,
                        caseId: c.id,
                        isRead: false,
                        createdAt: c.triggeredAt,
                      ));
                    }
                  }

                  // 2. Synthesize alerts for all Tele-Consultations (Beneficiary, Nominee & Coordinator)
                  for (final tc in allTeleConsults) {
                    bool isTcRelevant = false;
                    if (isNom || isBen) {
                      final tcBen = tc.beneficiaryId.trim();
                      final tcPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
                      final tcPhone10 = tcPhone.length == 12 && tcPhone.startsWith('91') ? tcPhone.substring(2) : tcPhone;

                      isTcRelevant = (userId.isNotEmpty && (tcBen == userId || tcBen.contains(userId) || userId.contains(tcBen))) ||
                          linkedBenIds.any((id) => id == tcBen || id.contains(tcBen) || tcBen.contains(id)) ||
                          (userPhone10.isNotEmpty && (tcPhone10 == userPhone10 || tcPhone.contains(userPhone10) || userPhone.contains(tcPhone10)));
                    } else if (!isVol) {
                      // Coordinator / Admin: see all teleconsultations
                      isTcRelevant = true;
                    }

                    if (!isTcRelevant) continue;

                    final hasExplicitNotif = rawNotifs.any((n) =>
                        n.caseId == tc.id ||
                        n.caseId == tc.appointmentNumber ||
                        (n.body ?? '').contains(tc.appointmentNumber) ||
                        n.title.contains(tc.appointmentNumber));

                    if (!hasExplicitNotif) {
                      final notifTitle = tc.isCancelled
                          ? '❌ Teleconsultation Cancelled · ${tc.appointmentNumber}'
                          : (tc.isRescheduled
                              ? '🩺 Teleconsultation Rescheduled · ${tc.appointmentNumber}'
                              : (tc.isScheduled
                                  ? '🩺 Teleconsultation Confirmed · ${tc.appointmentNumber}'
                                  : (tc.isCompleted
                                      ? '✅ Teleconsultation Completed · ${tc.appointmentNumber}'
                                      : '🩺 Teleconsultation Request · ${tc.appointmentNumber}')));

                      final dateStr = (tc.appointmentDate != null && tc.appointmentDate!.isNotEmpty)
                          ? tc.appointmentDate!
                          : (tc.preferredSlot ?? 'Date Pending');
                      final timeStr = tc.slotTime ?? tc.preferredSlot ?? 'Time Pending';
                      final docStr = tc.doctorName != null && tc.doctorName!.isNotEmpty ? tc.doctorName! : 'PSG Specialist Doctor';
                      final hospStr = tc.hospitalName != null && tc.hospitalName!.isNotEmpty ? tc.hospitalName! : 'PSG Hospitals';
                      final meetInfo = tc.meetLink.isNotEmpty
                          ? ' Video call link: ${tc.meetLink} (No email needed, tap to join directly)'
                          : '';

                      final notifBody = tc.isCancelled
                          ? 'Doctor: $docStr · Cancelled. Reason: ${tc.cancellationReason ?? "Patient/Coordinator request"}'
                          : (tc.isScheduled || tc.isRescheduled
                              ? 'Doctor: $docStr ($hospStr) · Confirmed for $dateStr at $timeStr.$meetInfo'
                              : (tc.isCompleted
                                  ? 'Doctor: $docStr ($hospStr) · Completed on $dateStr.'
                                  : 'Doctor: $docStr ($hospStr) · Request received for $dateStr ($timeStr). Coordinator will confirm slot soon.'));

                      synthesized.add(AppNotification(
                        id: 'tc_notif_${tc.id}',
                        title: notifTitle,
                        body: notifBody,
                        caseId: tc.id,
                        isRead: false,
                        createdAt: tc.createdAt,
                      ));
                    }
                  }

                  final combined = [...rawNotifs, ...synthesized]..sort((a, b) {
                    final aIsActiveTele = (a.title.toLowerCase().contains('tele') || (a.body ?? '').contains('meet.google.com')) &&
                        !a.title.toLowerCase().contains('cancel') && !a.title.toLowerCase().contains('complete');
                    final bIsActiveTele = (b.title.toLowerCase().contains('tele') || (b.body ?? '').contains('meet.google.com')) &&
                        !b.title.toLowerCase().contains('cancel') && !b.title.toLowerCase().contains('complete');
                    if (aIsActiveTele && !bIsActiveTele) return -1;
                    if (!aIsActiveTele && bIsActiveTele) return 1;
                    return b.createdAt.compareTo(a.createdAt);
                  });
                  final seenKeys = <String>{};
                  final notifs = <AppNotification>[];
                  for (final n in combined) {
                    final cleanTitle = n.title.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ').replaceAll('🚨', '').trim();
                    final key = '${cleanTitle}_${(n.body ?? '').trim()}';
                    if (!seenKeys.contains(key)) {
                      seenKeys.add(key);
                      notifs.add(n);
                    }
                  }

                  // Active filter: show active requests and active teleconsultations
                  final activeNotifs = notifs.where((n) {
                    final titleLower = n.title.toLowerCase();
                    final bodyLower = (n.body ?? '').toLowerCase();
                    final isTele = titleLower.contains('tele') || bodyLower.contains('tele');

                    // Check matching TeleConsultation
                    final matchingTc = allTeleConsults.cast<TeleConsultation?>().firstWhere(
                      (t) => t != null && (t.id == n.caseId || t.appointmentNumber == n.caseId || (n.body ?? '').contains(t.appointmentNumber) || n.title.contains(t.appointmentNumber)),
                      orElse: () => null,
                    );

                    if (matchingTc != null || isTele) {
                      if (matchingTc != null) {
                        // Pending and scheduled teleconsultations are always active
                        if (!matchingTc.isCancelled && !matchingTc.isCompleted) return true;
                        // For cancelled or completed, keep until marked read
                        return !n.isRead;
                      }
                      return !n.isRead;
                    }

                    // Check matching SOS case
                    final matchingCase = allLiveCases.cast<SosCase?>().firstWhere(
                      (c) => c != null && (c.id == n.caseId || c.displayCaseNumber == n.caseId),
                      orElse: () => null,
                    );
                    if (matchingCase != null) {
                      final isClosed = ['closed', 'discharged', 'resolved', 'cancelled'].contains(matchingCase.status.toLowerCase());
                      if (isClosed) return false;
                      return true;
                    }

                    // If notification text indicates discharged/closed/cancelled/resolved
                    final isDoneText = titleLower.contains('resolved') ||
                        titleLower.contains('completed') ||
                        titleLower.contains('discharge') ||
                        titleLower.contains('closed') ||
                        titleLower.contains('cancel') ||
                        bodyLower.contains('resolved & completed') ||
                        bodyLower.contains('case closed') ||
                        bodyLower.contains('discharged') ||
                        bodyLower.contains('consultation completed');
                    if (isDoneText) return false;

                    return true;
                  }).toList();

              final displayNotifs = _filter == 'active' ? activeNotifs : notifs;

              return Column(
                children: [
                  // Filter header
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _filterChip('Active Alerts (${activeNotifs.length})', 'active'),
                          const SizedBox(width: 8),
                          _filterChip('All History (${notifs.length})', 'all'),
                        ],
                      ),
                    ),
                  ),

                  Expanded(
                    child: displayNotifs.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: _filter == 'active' ? const Color(0xFFF0FDF4) : const Color(0xFFEFF6FF),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _filter == 'active' ? Icons.check_circle_outline_rounded : Icons.notifications_active_outlined,
                                      size: 48,
                                      color: _filter == 'active' ? const Color(0xFF16A34A) : AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _filter == 'active' ? 'All Caught Up!' : 'No Alert History',
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.navy),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _filter == 'active'
                                        ? 'No active alerts. All assigned requests have been cleared or resolved.'
                                        : 'You will receive instant alerts here when requests are created or updated.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey, height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 850),
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                                itemCount: displayNotifs.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, i) {
                                  final n = displayNotifs[i];

                      // Find matching case to verify current live status
                      final matchingCase = allLiveCases.cast<SosCase?>().firstWhere(
                        (c) => c != null && (c.id == n.caseId || c.displayCaseNumber == n.caseId),
                        orElse: () => null,
                      );

                      final isClosed = (matchingCase != null &&
                              ['closed', 'discharged', 'resolved', 'cancelled'].contains(matchingCase.status.toLowerCase())) ||
                          n.title.toLowerCase().contains('discharge') ||
                          (n.body ?? '').toLowerCase().contains('discharged');

                      final effectiveStatusLabel = matchingCase != null
                          ? (caseStatusLabels[matchingCase.status]?.split('·').first.trim() ?? matchingCase.status)
                          : 'Discharged';

                      final sType = matchingCase?.serviceType ??
                          (n.title.contains('OP')
                              ? 'OP Service'
                              : (n.title.contains('IP')
                                  ? 'IP Service'
                                  : (n.title.contains('Tele')
                                      ? 'Tele Consultation'
                                      : 'Emergency')));
                      final isEmg = (matchingCase?.isEmergency ?? false) ||
                          n.title.contains('🚨') ||
                          n.title.toLowerCase().contains('emergency');

                      Color avatarBg;
                      Color avatarColor;
                      IconData avatarIcon;

                      if (isClosed) {
                        avatarBg = const Color(0xFFE8F5E9);
                        avatarColor = const Color(0xFF16A34A);
                        avatarIcon = Icons.check_circle_rounded;
                      } else if (sType == 'OP Service') {
                        avatarBg = const Color(0xFFE0F2FE);
                        avatarColor = const Color(0xFF0284C7);
                        avatarIcon = Icons.local_hospital_outlined;
                      } else if (sType == 'IP Service') {
                        avatarBg = const Color(0xFFF3E8FF);
                        avatarColor = const Color(0xFF7E22CE);
                        avatarIcon = Icons.hotel_rounded;
                      } else if (sType == 'Tele Consultation') {
                        avatarBg = const Color(0xFFFEF3C7);
                        avatarColor = const Color(0xFFD97706);
                        avatarIcon = Icons.video_call_rounded;
                      } else if (isEmg) {
                        avatarBg = const Color(0xFFFFEBEE);
                        avatarColor = AppColors.red;
                        avatarIcon = Icons.emergency_rounded;
                      } else {
                        avatarBg = const Color(0xFFF1F5F9);
                        avatarColor = const Color(0xFF475569);
                        avatarIcon = Icons.handshake_outlined;
                      }

                      final cardMeetLink = _extractMeetLink(n.body);
                      final isNotificationTele = sType == 'Tele Consultation' || 
                          n.title.toLowerCase().contains('tele') || 
                          (n.body ?? '').toLowerCase().contains('tele') ||
                          cardMeetLink != null;

                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _handleNotificationTap(n),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: n.isRead ? Colors.white : const Color(0xFFFFFDF5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: n.isRead ? AppColors.border.withOpacity(0.5) : AppColors.gold,
                              width: n.isRead ? 1.0 : 1.5,
                            ),
                            boxShadow: const [
                              BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2))
                            ],
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: avatarBg,
                                child: Icon(
                                  avatarIcon,
                                  size: 18,
                                  color: avatarColor,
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
                                          child: Text(
                                            n.title.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ').replaceAll('🆘', 'REQ'),
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: n.isRead ? FontWeight.w600 : FontWeight.bold,
                                              color: AppColors.navy,
                                            ),
                                          ),
                                        ),
                                        if (!n.isRead && !isClosed) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: AppColors.gold,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('NEW', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.white)),
                                          ),
                                        ] else if (isClosed) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE2E8F0),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              effectiveStatusLabel.toUpperCase(),
                                              style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: AppColors.navy),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (n.body != null && n.body!.isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        n.body!.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ').replaceAll('🆘', 'REQ'),
                                        style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, height: 1.35),
                                      ),
                                    ],
                                    if (cardMeetLink != null) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0FDF4),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFF86EFAC)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.video_call_rounded, size: 15, color: Color(0xFF16A34A)),
                                                SizedBox(width: 5),
                                                Expanded(
                                                  child: Text(
                                                    'Google Meet Ready · No email required',
                                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFF16A34A),
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                                                      minimumSize: const Size(0, 30),
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                                    ),
                                                    icon: const Icon(Icons.video_call_rounded, size: 14),
                                                    label: const Text('Join Meet', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                                    onPressed: () => launchUrl(Uri.parse(cardMeetLink), mode: LaunchMode.externalApplication),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                OutlinedButton.icon(
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: const Color(0xFF16A34A),
                                                    side: const BorderSide(color: Color(0xFF86EFAC)),
                                                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                                                    minimumSize: const Size(0, 30),
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                                  ),
                                                  icon: const Icon(Icons.copy_rounded, size: 12),
                                                  label: const Text('Copy', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                                  onPressed: () {
                                                    Clipboard.setData(ClipboardData(text: cardMeetLink));
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      const SnackBar(
                                                        content: Text('✅ Google Meet link copied to clipboard!'),
                                                        backgroundColor: Color(0xFF16A34A),
                                                        duration: Duration(seconds: 2),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          DateFormat('dd MMM yyyy · hh:mm a').format(n.createdAt),
                                          style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              isNotificationTele ? 'View Details' : 'View Case',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.navy),
                                            ),
                                            const Icon(Icons.chevron_right, size: 14, color: AppColors.navy),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  },
);
        },
      ),
    );
  }
}
