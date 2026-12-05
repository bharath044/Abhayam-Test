import '../../core/case_stream_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../case_detail_screen.dart';

class MyRequestsScreen extends StatefulWidget {
  final Profile? profile;
  final VoidCallback? onBackToHome;
  const MyRequestsScreen({super.key, this.profile, this.onBackToHome});

  @override
  State<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends State<MyRequestsScreen> {
  List<TeleConsultation> _consultations = [];
  StreamSubscription? _teleSub;

  @override
  void initState() {
    super.initState();
    final String? pId = widget.profile?.id;
    final String pPhone = (widget.profile?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    _consultations = TeleConsultationService.cachedAppointments.where((tc) {
      if (pId == null && pPhone.isEmpty) return true;
      final tcPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
      return tc.beneficiaryId == pId || (pPhone.isNotEmpty && tcPhone.isNotEmpty && (tcPhone == pPhone || tcPhone.endsWith(pPhone) || pPhone.endsWith(tcPhone)));
    }).toList();

    TeleConsultationService.startPolling(beneficiaryId: pId);
    TeleConsultationService.fetchAppointments(beneficiaryId: pId);

    _teleSub = TeleConsultationService.stream().listen((list) {
      if (mounted) {
        final filtered = list.where((tc) {
          if (pId == null && pPhone.isEmpty) return true;
          final tcPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
          return tc.beneficiaryId == pId || (pPhone.isNotEmpty && tcPhone.isNotEmpty && (tcPhone == pPhone || tcPhone.endsWith(pPhone) || pPhone.endsWith(tcPhone)));
        }).toList();
        setState(() => _consultations = filtered);
      }
    });
  }

  @override
  void dispose() {
    _teleSub?.cancel();
    super.dispose();
  }

  TeleConsultation? _findMatchingTc(SosCase c) {
    // 1. By explicit TC Ref in notes
    for (final tc in _consultations) {
      if ((c.notes ?? '').contains(tc.appointmentNumber)) {
        return tc;
      }
    }
    // 2. If this case is already resolved/completed/closed, do not match another active consultation
    final isDone = ['resolved', 'completed', 'closed', 'discharged', 'cancelled'].contains(c.status.toLowerCase());
    if (isDone) {
      return null;
    }

    // 3. For active cases, match by beneficiary ID / Phone
    final benTcs = _consultations.where((tc) =>
        (tc.beneficiaryId == c.beneficiaryId ||
        (c.beneficiaryPhone.isNotEmpty && tc.beneficiaryPhone == c.beneficiaryPhone)) &&
        !tc.isCancelled).toList();
    if (benTcs.isNotEmpty) {
      return benTcs.first;
    }
    return null;
  }

  String _effectiveStatus(SosCase c, TeleConsultation? tc) {
    if (c.serviceType == 'Tele Consultation' || (c.notes ?? '').toLowerCase().contains('tele')) {
      if (tc != null) {
        if (tc.isCompleted) return 'resolved';
        if (tc.isScheduled) return 'scheduled';
        if (tc.isCancelled) return 'cancelled';
      }
    }
    return c.status;
  }

  Widget _buildTeleConsultationSummary(SosCase c, TeleConsultation? tc) {
    final effectiveStat = _effectiveStatus(c, tc).toLowerCase();
    final isCancelled = effectiveStat == 'cancelled' ||
        c.status.toLowerCase() == 'cancelled' ||
        (tc != null && tc.isCancelled);

    if (isCancelled) {
      final cancelReason = c.cancelReason ?? tc?.cancellationReason;
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_outlined, size: 15, color: Color(0xFFDC2626)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                cancelReason != null && cancelReason.trim().isNotEmpty
                    ? 'Tele-Consultation Cancelled ($cancelReason)'
                    : 'Tele-Consultation Request Cancelled',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF991B1B),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (tc != null && tc.isScheduled) {
      final docName = tc.doctorName?.isNotEmpty == true ? tc.doctorName! : 'Dr. J S Bhuvaneswaran';
      final hospName = tc.hospitalName?.isNotEmpty == true ? tc.hospitalName! : 'PSG Hospitals, Coimbatore';
      final slotTime = tc.slotTime ?? 'Confirmed Slot';
      String dateStr = '';
      if (tc.appointmentDate != null && tc.appointmentDate!.isNotEmpty) {
        try {
          dateStr = DateFormat('dd MMM yyyy').format(DateTime.parse(tc.appointmentDate!));
        } catch (_) {
          dateStr = tc.appointmentDate!;
        }
      }
      final meetLink = tc.meetLink.isNotEmpty ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz';

      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.event_available_rounded, size: 15, color: Color(0xFF16A34A)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Assigned: $docName · $hospName',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (dateStr.isNotEmpty) ...[
                  const Icon(Icons.calendar_month_rounded, size: 13, color: Color(0xFF2563EB)),
                  const SizedBox(width: 4),
                  Text(
                    dateStr,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.navy),
                  ),
                  const SizedBox(width: 10),
                ],
                const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF16A34A)),
                const SizedBox(width: 4),
                Text(
                  slotTime,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 12, color: Color(0xFFB45309)),
                  SizedBox(width: 4),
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
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  elevation: 0.5,
                ),
                icon: const Icon(Icons.video_call_rounded, size: 17),
                label: const Text('Join Google Meet Video Call', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                onPressed: () => launchUrl(Uri.parse(meetLink), mode: LaunchMode.externalApplication),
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
                    icon: const Icon(Icons.copy_rounded, size: 12),
                    label: const Text('Copy Link', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: meetLink));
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
                const SizedBox(width: 6),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0.5,
                    ),
                    icon: const Icon(Icons.share, size: 12),
                    label: const Text('WhatsApp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      final benPhone = c.beneficiaryPhone;
                      String cleanPhone = benPhone.replaceAll(RegExp(r'\D'), '');
                      if (cleanPhone.startsWith('0')) cleanPhone = cleanPhone.substring(1);
                      if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';
                      final msg = 'Abhayam Doctor Tele-Consultation\n'
                          'Doctor: $docName\n'
                          'Date & Time: $dateStr at $slotTime\n'
                          'Meet Link: $meetLink\n'
                          '(No email needed, tap to join directly)';
                      final encoded = Uri.encodeComponent(msg);
                      final waUrl = 'https://wa.me/?text=$encoded';
                      launchUrl(Uri.parse(waUrl), mode: LaunchMode.externalApplication);
                    },
                  ),
                ),
              ],
            ),
            _buildCancelCallWidget(),
          ],
        ),
      );
    }
    final isDone = (tc != null && tc.isCompleted) ||
        ['resolved', 'completed', 'closed', 'discharged'].contains(effectiveStat);
    if (isDone) {
      final docName = tc?.doctorName?.isNotEmpty == true ? tc!.doctorName! : 'Dr. J S Bhuvaneswaran';
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF86EFAC)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF16A34A)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Doctor Tele-Consultation completed with $docName',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
              ),
            ),
          ],
        ),
      );
    }
    // Default: Pending assignment
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD97706).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.schedule_rounded, size: 15, color: Color(0xFFD97706)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Awaiting Slot: Coordinator assigning specialist doctor',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
                ),
              ),
            ],
          ),
          _buildCancelCallWidget(),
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Requests'),
        leading: BackButton(
          onPressed: () {
            if (widget.onBackToHome != null) {
              widget.onBackToHome!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: CaseStreamBuilder(
        stream: SosService.myCasesStream(),
        initialData: SosService.getMyCases(),
        builder: (context, snap) {
          final cases = (snap.data ?? SosService.getMyCases()).toList();

          for (final tc in _consultations) {
            final alreadyPresent = cases.any((c) =>
                c.caseNumber == tc.appointmentNumber ||
                (c.notes ?? '').contains(tc.appointmentNumber) ||
                c.id == tc.id);
            if (!alreadyPresent) {
              cases.add(SosCase(
                id: tc.id,
                caseNumber: tc.appointmentNumber,
                beneficiaryId: tc.beneficiaryId,
                status: tc.isCompleted
                    ? 'resolved'
                    : (tc.isScheduled
                        ? 'scheduled'
                        : (tc.isCancelled ? 'cancelled' : 'pending')),
                notes: 'Service: Tele Consultation | Details: ${tc.reason ?? "Doctor Tele-Consultation"} · ${tc.appointmentNumber}',
                triggeredAt: tc.createdAt,
                raw: {
                  'id': tc.id,
                  'case_number': tc.appointmentNumber,
                  'beneficiary_id': tc.beneficiaryId,
                  'beneficiary_name': tc.beneficiaryName,
                  'beneficiary_phone': tc.beneficiaryPhone,
                  'service_type': 'Tele Consultation',
                  'doctor_name': tc.doctorName,
                  'hospital_name': tc.hospitalName,
                  'appointment_date': tc.appointmentDate,
                  'slot_time': tc.slotTime,
                  'meet_link': tc.meetLink,
                  'status': tc.status,
                },
              ));
            }
          }
          cases.sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));
          if (cases.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.assignment_outlined,
                    size: 70, color: AppColors.border),
                const SizedBox(height: 10),
                Text('No requests yet', style: t.titleMedium),
                Text('Your requests will appear here.',
                    style: t.bodyMedium),
              ]),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            itemCount: cases.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final c = cases[i];
              final isTele = c.serviceType == 'Tele Consultation' || (c.notes ?? '').toLowerCase().contains('tele');
              final tc = isTele ? _findMatchingTc(c) : null;
              final effectiveStat = _effectiveStatus(c, tc);

              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => CaseDetailScreen(sosCase: c))),
                child: InfoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        CircleAvatar(
                            radius: 22,
                            backgroundColor: isTele
                                ? const Color(0xFFEFF6FF)
                                : c.serviceType == 'OP Service'
                                    ? const Color(0xFFE0F2FE)
                                    : c.serviceType == 'IP Service'
                                        ? const Color(0xFFF3E8FF)
                                        : c.serviceType == 'Others'
                                            ? const Color(0xFFF1F5F9)
                                            : const Color(0xFFFFEBEE),
                            child: Icon(
                              isTele
                                  ? Icons.video_call_rounded
                                  : c.serviceType == 'OP Service'
                                      ? Icons.local_hospital_outlined
                                      : c.serviceType == 'IP Service'
                                          ? Icons.hotel_rounded
                                          : c.serviceType == 'Others'
                                              ? Icons.handshake_outlined
                                              : Icons.emergency_rounded,
                              color: isTele
                                  ? const Color(0xFF2563EB)
                                  : c.serviceType == 'OP Service'
                                      ? const Color(0xFF0284C7)
                                      : c.serviceType == 'IP Service'
                                          ? const Color(0xFF7E22CE)
                                          : c.serviceType == 'Others'
                                              ? const Color(0xFF475569)
                                              : AppColors.red,
                              size: 20,
                            )),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(c.displayCaseNumber,
                                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                                    ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Beneficiary: ${c.beneficiaryName}${c.beneficiaryPhone.isNotEmpty ? " · ${c.beneficiaryPhone}" : ""}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600),
                                ),
                                Text(
                                    DateFormat('dd MMM yyyy · hh:mm a')
                                        .format(c.triggeredAt),
                                    style: t.bodyMedium!.copyWith(fontSize: 11.5)),
                              ]),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(status: effectiveStat),
                      ]),
                      // Teleconsultation details
                      if (isTele) ...[
                        _buildTeleConsultationSummary(c, tc),
                      ],
                      // Field Executive details
                      if (c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        FutureBuilder<Profile?>(
                          future: AuthService.getProfileById(c.assignedVolunteerId!),
                          builder: (context, sProf) {
                            final execName = sProf.data?.fullName ?? c.raw['assigned_staff_name'] ?? 'Field Executive';
                            final execPhone = sProf.data?.phone ?? c.raw['assigned_staff_phone'] ?? '';
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF86EFAC)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF16A34A)),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Assigned: $execName${execPhone.isNotEmpty ? " · $execPhone" : ""}',
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (execPhone.isNotEmpty)
                                    GestureDetector(
                                      onTap: () => launchUrl(Uri.parse('tel:$execPhone')),
                                      child: const Text('Call', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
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
              );
            },
          );
        },
      ),
    );
  }
}

