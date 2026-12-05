import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class TeleConsultBookingScreen extends StatefulWidget {
  final Profile? profile;
  const TeleConsultBookingScreen({super.key, this.profile});

  @override
  State<TeleConsultBookingScreen> createState() => _TeleConsultBookingScreenState();
}

class _TeleConsultBookingScreenState extends State<TeleConsultBookingScreen> {
  Profile? _currentProfile;
  Beneficiary? _beneficiary;
  bool _loading = true;
  bool _submitting = false;

  List<TeleConsultation> _myConsultations = [];

  @override
  void initState() {
    super.initState();
    _currentProfile = widget.profile;
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    if (_currentProfile == null) {
      _currentProfile = await AuthService.myProfile();
    }
    _beneficiary = await DataService.myBeneficiary();

    final userId = _currentProfile?.id ?? _currentProfile?.phone ?? '';
    if (userId.isNotEmpty) {
      final list = await TeleConsultationService.fetchAppointments(beneficiaryId: userId);
      if (mounted) {
        setState(() {
          _myConsultations = list;
          _loading = false;
        });
      }
    } else {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitRequest() async {
    final userId = _currentProfile?.id ?? _currentProfile?.phone ?? '';
    if (userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to resolve beneficiary ID. Please re-login.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final tc = await TeleConsultationService.requestConsultation(
        beneficiaryId: userId,
        reason: 'Doctor Tele-Consultation Request',
        preferredSlot: 'Any Time (Coordinator assigns best slot)',
      );

      await _loadData();

      if (mounted) {
        _showSuccessDialog(tc);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to submit request: '),
            backgroundColor: AppColors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSuccessDialog(TeleConsultation tc) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 40),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Request Submitted! 🩺',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Request ID: ',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Our Medical Coordinator will review your request, assign an available specialist doctor, and send the video call link to your phone.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.45),
              ),
              const SizedBox(height: 10),
              _buildCancelCallWidget(),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK, Got It', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openMeet(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open video call: ')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tele-Consultation 🩺', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
            Text('by Dr J S Bhuvaneswaran', style: TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: AppProgressIndicator(color: AppColors.navy))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── PATIENT BANNER ──
                  _buildPatientBanner(),
                  const SizedBox(height: 18),

                  // ── ONE-CLICK SUBMIT CARD ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x08000000), blurRadius: 10, offset: Offset(0, 3)),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.video_call_rounded, color: Color(0xFF0F766E), size: 36),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Doctor Video Consultation',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'by Dr J S Bhuvaneswaran',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F766E),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Click Submit below to request a tele-consultation. Our Medical Coordinator will schedule your appointment and notify you with the video call link.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppColors.textGrey, height: 1.45),
                        ),
                        const SizedBox(height: 24),

                        // ONLY SUBMIT BUTTON
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 2,
                            ),
                            icon: _submitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: AppProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                  )
                                : const Icon(Icons.send_rounded, size: 22),
                            label: Text(
                              _submitting ? 'Submitting Request…' : 'Submit Tele-Consultation Request',
                              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                            ),
                            onPressed: _submitting ? null : _submitRequest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),

                  // ── MY REQUESTS ──
                  const Text(
                    'My Tele-Consultations 📋',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                  ),
                  const SizedBox(height: 10),
                  if (_myConsultations.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.video_call_outlined, size: 40, color: Color(0xFF94A3B8)),
                          SizedBox(height: 8),
                          Text('No tele-consultation requests raised yet.', style: TextStyle(fontSize: 13, color: AppColors.textGrey)),
                          SizedBox(height: 4),
                          Text('Click Submit above to raise your request.', style: TextStyle(fontSize: 11.5, color: AppColors.textGrey)),
                        ],
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _myConsultations.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => _buildConsultationCard(_myConsultations[i]),
                    ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildPatientBanner() {
    final name = _currentProfile?.fullName ?? 'Beneficiary';
    final phone = _currentProfile?.phone ?? '';
    final code = _beneficiary?.code ?? '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.white24,
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : 'B',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (code.isNotEmpty) code,
                    if (phone.isNotEmpty) phone,
                  ].join(' · '),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'BENEFICIARY',
              style: TextStyle(color: Color(0xFF16A34A), fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsultationCard(TeleConsultation tc) {
    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    if (tc.isPending) {
      statusColor = const Color(0xFFD97706); // Amber
      statusLabel = 'PENDING COORDINATOR REVIEW';
      statusIcon = Icons.hourglass_top_rounded;
    } else if (tc.isScheduled) {
      statusColor = const Color(0xFF16A34A); // Green
      statusLabel = 'SCHEDULED · 30 MIN SLOT';
      statusIcon = Icons.event_available_rounded;
    } else if (tc.isCompleted || ['completed', 'resolved', 'closed'].contains(tc.status.toLowerCase())) {
      statusColor = const Color(0xFF16A34A); // Green
      statusLabel = 'COMPLETED';
      statusIcon = Icons.check_circle_rounded;
    } else {
      statusColor = const Color(0xFF64748B); // Grey
      statusLabel = tc.status.toUpperCase();
      statusIcon = Icons.check_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tc.appointmentNumber,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          if (tc.isScheduled) ...[
            Row(
              children: [
                const Icon(Icons.person_rounded, size: 16, color: Color(0xFF0F766E)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Doctor: ${tc.doctorName} (${tc.hospitalName ?? "PSG Hospitals"})',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF16A34A)),
                const SizedBox(width: 6),
                Text(
                  '${tc.appointmentDate ?? ""} · ${tc.slotTime ?? ""}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    icon: const Icon(Icons.video_call_rounded, color: Colors.white, size: 18),
                    label: const Text('Join Video Call', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    onPressed: () => _openMeet(tc.meetLink),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('Cancel Meeting', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  onPressed: () => _cancelAppointment(tc),
                ),
              ],
            ),
            _buildCancelCallWidget(),
          ] else if (tc.isPending) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.hourglass_bottom_rounded, size: 16, color: Color(0xFFB45309)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Our Medical Coordinator is assigning an available specialist doctor. You will receive an SMS/Email with the video call link.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
            ),
            _buildCancelCallWidget(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.red),
                icon: const Icon(Icons.cancel_outlined, size: 16),
                label: const Text('Cancel Request', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: () => _cancelAppointment(tc),
              ),
            ),
          ] else if (tc.isCompleted || ['completed', 'resolved', 'closed'].contains(tc.status.toLowerCase())) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF16A34A)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tele-Consultation Completed with ${tc.doctorName?.isNotEmpty == true ? tc.doctorName : "Dr. J S Bhuvaneswaran"}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF14532D)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Hospital: ${tc.hospitalName?.isNotEmpty == true ? tc.hospitalName : "PSG Hospitals, Coimbatore"} · ${tc.appointmentDate ?? ""}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF166534)),
                  ),
                ],
              ),
            ),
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

  Future<void> _cancelAppointment(TeleConsultation tc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Tele-Consultation?'),
        content: Text('Are you sure you want to cancel appointment ${tc.appointmentNumber}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Appointment')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Cancel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (ok == true) {
      await TeleConsultationService.updateConsultation(tc.id, status: 'cancelled');
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appointment cancelled.'), backgroundColor: AppColors.red),
        );
      }
    }
  }
}
