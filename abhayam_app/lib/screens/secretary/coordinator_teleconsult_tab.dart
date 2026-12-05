import '../../core/async_ui.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class CoordinatorTeleConsultTab extends StatefulWidget {
  final Profile profile;
  final String? autoOpenConsultationId;
  const CoordinatorTeleConsultTab({
    super.key,
    required this.profile,
    this.autoOpenConsultationId,
  });

  @override
  State<CoordinatorTeleConsultTab> createState() => _CoordinatorTeleConsultTabState();
}

class _CoordinatorTeleConsultTabState extends State<CoordinatorTeleConsultTab> {
  bool _loading = true;
  List<TeleConsultation> _allConsultations = [];
  List<DoctorProfile> _doctors = [];
  String _filter = 'pending'; // 'pending', 'scheduled', 'completed', 'cancelled', 'all'
  String _searchQuery = '';
  StreamSubscription<List<TeleConsultation>>? _teleStreamSub;
  bool _hasAutoOpened = false;

  List<DoctorProfile> get _availableDoctors {
    final defaultDoc = DoctorProfile(
      id: 'doc_admin',
      fullName: 'Dr. Bhuvaneswaran J S',
      phone: '9494949494',
      specialty: 'Senior Geriatric Specialist',
      qualification: 'MD, DM, FACC',
      hospitalName: 'PSG Hospitals, Coimbatore',
      email: 'drbhucbe@gmail.com',
    );
    if (_doctors.isEmpty) return [defaultDoc];
    if (!_doctors.any((d) => d.id == 'doc_admin' || d.fullName.contains('Bhuvaneswaran'))) {
      return [defaultDoc, ..._doctors];
    }
    return _doctors;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
    _teleStreamSub = TeleConsultationService.stream().listen((list) {
      if (mounted) {
        setState(() {
          _allConsultations = list;
          _loading = false;
        });
        _checkAutoOpen();
      }
    });
  }

  @override
  void dispose() {
    _teleStreamSub?.cancel();
    super.dispose();
  }

  void _checkAutoOpen() {
    if (!_hasAutoOpened && widget.autoOpenConsultationId != null && _allConsultations.isNotEmpty) {
      final match = _allConsultations.firstWhere(
        (c) => c.id == widget.autoOpenConsultationId,
        orElse: () => _allConsultations.first,
      );
      _hasAutoOpened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showFullDetailModal(match);
        }
      });
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      TeleConsultationService.fetchAppointments(),
      TeleConsultationService.getDoctors(),
    ]);

    if (mounted) {
      setState(() {
        _allConsultations = results[0] as List<TeleConsultation>;
        _doctors = results[1] as List<DoctorProfile>;
        _loading = false;
      });
      _checkAutoOpen();
    }
  }

  Future<void> _openMeet(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open video call: $url')),
        );
      }
    }
  }

  List<TeleConsultation> get _filteredConsultations {
    return _allConsultations.where((c) {
      if (_filter == 'pending' && !c.isPending) return false;
      if (_filter == 'scheduled' && !c.isScheduled) return false;
      if (_filter == 'completed' && !c.isCompleted) return false;
      if (_filter == 'cancelled' && c.status.toLowerCase() != 'cancelled') return false;

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchNum = c.appointmentNumber.toLowerCase().contains(q);
        final matchBen = c.beneficiaryName.toLowerCase().contains(q);
        final matchDoc = (c.doctorName ?? '').toLowerCase().contains(q);
        final matchReason = (c.reason ?? '').toLowerCase().contains(q);
        if (!matchNum && !matchBen && !matchDoc && !matchReason) return false;
      }
      return true;
    }).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  // 1. FULL DETAIL MODAL WITH DIRECT IN-PLACE TIME SLOT ASSIGNMENT!
  // ════════════════════════════════════════════════════════════════════════════
  void _showFullDetailModal(TeleConsultation tc, {bool startInRescheduleMode = false}) {
    final defaultDoc = DoctorProfile(
      id: 'doc_bhuvaneswaran',
      fullName: 'Dr. J S Bhuvaneswaran',
      phone: '9494949494',
      specialty: 'Senior Geriatric Specialist',
      qualification: 'MD, DM, FACC',
      hospitalName: 'PSG Hospitals, Coimbatore',
      email: 'admin@abhayam.in',
    );
    final selectedDoc = defaultDoc;
    DateTime selectedDate = tc.appointmentDate != null ? DateTime.tryParse(tc.appointmentDate!) ?? DateTime.now() : DateTime.now();
    final todayFloor = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    if (selectedDate.isBefore(todayFloor)) {
      selectedDate = todayFloor;
    }
    String? selectedSlot = tc.slotTime;
    bool isRescheduling = tc.isPending || startInRescheduleMode; // If pending or requested reschedule, open directly in slot assignment mode!
    bool loadingSlots = false;
    List<Map<String, dynamic>> availableSlots = [];
    bool hasInitiatedFetch = false;
    final meetLinkCtrl = TextEditingController(
      text: tc.meetLink.isNotEmpty && !tc.meetLink.contains('jit.si') ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz',
    );

    final modalScrollCtrl = ScrollController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final now = DateTime.now();
          final isToday = selectedDate.year == now.year && selectedDate.month == now.month && selectedDate.day == now.day;

          // STRICT FILTER: Only show FUTURE slots for today, and available slots for future dates!
          List<Map<String, dynamic>> getBookableSlots() {
            return availableSlots.where((s) {
              if (s['is_available'] != true) return false;
              if (isToday) {
                final startTimeStr = s['start_time'] as String?;
                if (startTimeStr != null && startTimeStr.contains(':')) {
                  final parts = startTimeStr.split(':');
                  final h = int.tryParse(parts[0]) ?? 0;
                  final m = int.tryParse(parts[1]) ?? 0;
                  final slotDt = DateTime(now.year, now.month, now.day, h, m);
                  // Hide slots that have already passed (5-min buffer)
                  if (slotDt.isBefore(now.add(const Duration(minutes: 5)))) return false;
                }
              }
              return true;
            }).toList();
          }

          // List of already booked slots for this day so coordinator can clearly see what is booked
          List<Map<String, dynamic>> getBookedSlots() {
            return availableSlots.where((s) {
              if (s['is_booked'] == true) {
                if (isToday) {
                  final startTimeStr = s['start_time'] as String?;
                  if (startTimeStr != null && startTimeStr.contains(':')) {
                    final parts = startTimeStr.split(':');
                    final h = int.tryParse(parts[0]) ?? 0;
                    final m = int.tryParse(parts[1]) ?? 0;
                    final slotDt = DateTime(now.year, now.month, now.day, h, m);
                    if (slotDt.isBefore(now.subtract(const Duration(minutes: 60)))) return false;
                  }
                }
                return true;
              }
              return false;
            }).toList();
          }

          Future<void> fetchDocSlots() async {
            if (!ctx.mounted) return;
            setModalState(() => loadingSlots = true);
            final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);
            final slots = await TeleConsultationService.getSlots(doctorId: selectedDoc.id, date: dateStr);
            if (ctx.mounted) {
              setModalState(() {
                availableSlots = slots;
                final bookable = getBookableSlots();
                if (selectedSlot == null || !bookable.any((s) => s['slot_time'] == selectedSlot)) {
                  selectedSlot = bookable.isNotEmpty ? bookable.first['slot_time'] as String? : null;
                }
                loadingSlots = false;
              });
            }
          }

          if (isRescheduling && availableSlots.isEmpty && !loadingSlots && !hasInitiatedFetch) {
            hasInitiatedFetch = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) {
                fetchDocSlots();
              }
            });
          }

          final bookableSlots = getBookableSlots();
          final bookedSlots = getBookedSlots();
          if (selectedSlot == null && bookableSlots.isNotEmpty) {
            selectedSlot = bookableSlots.first['slot_time'] as String?;
          }

          Future<void> submitAndSchedule() async {
            if (selectedSlot == null) return;
            Navigator.pop(ctx);
            try {
              await TeleConsultationService.scheduleConsultation(
                id: tc.id,
                doctorId: selectedDoc.id,
                doctorName: selectedDoc.fullName,
                doctorPhone: selectedDoc.phone,
                doctorEmail: selectedDoc.email,
                hospitalName: selectedDoc.hospitalName,
                appointmentDate: DateFormat('yyyy-MM-dd').format(selectedDate),
                slotTime: selectedSlot!,
                meetLink: 'https://meet.google.com/cmc-opvv-ndz',
              );

              await _loadData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✅ Appointment ${tc.appointmentNumber} Scheduled for $selectedSlot! Confirmation emails sent to Doctor and Beneficiary.'),
                    backgroundColor: const Color(0xFF16A34A),
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error scheduling: $e'), backgroundColor: AppColors.red),
                );
              }
            }
          }

          final screenHeight = MediaQuery.of(ctx).size.height;
          final screenWidth = MediaQuery.of(ctx).size.width;

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: screenWidth > 640 ? 620 : screenWidth * 0.95,
              constraints: BoxConstraints(maxHeight: screenHeight * 0.88),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── 1. PINNED HEADER (Always at top, with close button) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.video_call_rounded, color: Color(0xFF0F766E), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Text(
                                    tc.appointmentNumber,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.navy),
                                  ),
                                  _buildStatusBadge(tc),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                'Created: ${DateFormat('MMM d, yyyy · hh:mm a').format(tc.createdAt)}',
                                style: const TextStyle(fontSize: 10.5, color: AppColors.textGrey),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // ── 2. SCROLLABLE CONTENT BODY ──
                  Flexible(
                    child: Scrollbar(
                      controller: modalScrollCtrl,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: modalScrollCtrl,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Beneficiary / Patient Information
                          const Text('Beneficiary / Patient Information 👤', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                _detailRow('Patient Name:', tc.beneficiaryName, isBold: true),
                                const SizedBox(height: 4),
                                _detailRow('Phone Number:', tc.beneficiaryPhone.isNotEmpty ? tc.beneficiaryPhone : '—'),
                                const SizedBox(height: 4),
                                _detailRow('Age & Blood Group:', '${tc.beneficiaryAge != null ? "${tc.beneficiaryAge} yrs" : "—"} · ${tc.beneficiaryBloodGroup ?? "—"}'),
                                if (tc.preferredSlot != null && tc.preferredSlot!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  _detailRow('Preferred Time:', tc.preferredSlot!, color: const Color(0xFF0F766E), isBold: true),
                                ],
                                if (tc.reason != null && tc.reason!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  _detailRow('Medical Complaint:', tc.reason!, isBold: true),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // TIME SLOT ASSIGNMENT SECTION
                          if (isRescheduling) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.edit_calendar_rounded, color: Color(0xFF16A34A), size: 18),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(
                                        tc.isScheduled ? 'Reschedule Appointment Slot 🩺' : 'Assign Doctor & 30-Min Time Slot 🩺',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)),
                                      )),
                                      const SizedBox(width: 8),
                                      if (tc.isScheduled)
                                        TextButton(
                                          onPressed: () => setModalState(() => isRescheduling = false),
                                          child: const Text('Back to Details', style: TextStyle(fontSize: 11.5)),
                                        ),
                                    ],
                                  ),
                                  const Divider(height: 14, color: Color(0xFFBBF7D0)),

                                  // 1. Doctor (Only Dr. J S Bhuvaneswaran)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF16A34A).withOpacity(0.12),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.medical_services_rounded, color: Color(0xFF16A34A), size: 16),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: const [
                                              Text(
                                                'Dr. J S Bhuvaneswaran',
                                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.navy),
                                              ),
                                              Text(
                                                'Senior Geriatric Specialist · PSG Hospitals, Coimbatore',
                                                style: TextStyle(fontSize: 10.5, color: AppColors.textGrey),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF16A34A).withOpacity(0.12),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'Doctor',
                                            style: TextStyle(color: Color(0xFF15803D), fontSize: 10.5, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // 2. Date Picker
                                  const Text('Select Appointment Date:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.navy)),
                                  const SizedBox(height: 4),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: selectedDate,
                                        firstDate: DateTime.now().subtract(const Duration(days: 1)),
                                        lastDate: DateTime.now().add(const Duration(days: 30)),
                                      );
                                      if (picked != null) {
                                        setModalState(() => selectedDate = picked);
                                        fetchDocSlots();
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFCBD5E1)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF0F766E)),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(
                                            DateFormat('EEEE, d MMMM yyyy').format(selectedDate),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.navy),
                                          )),
                                          const SizedBox(width: 8),
                                          const Icon(Icons.arrow_drop_down, color: AppColors.textGrey, size: 20),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // 3. Clickable Slot Chips
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      const Text('Choose 30-Minute Time Slot:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: AppColors.navy)),
                                      if (selectedSlot != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF16A34A).withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text('Selected: $selectedSlot', style: const TextStyle(color: Color(0xFF15803D), fontSize: 10.5, fontWeight: FontWeight.bold)),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  if (loadingSlots)
                                    const Center(child: Padding(padding: EdgeInsets.all(12), child: AppProgressIndicator(strokeWidth: 2)))
                                  else if (bookableSlots.isEmpty)
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFFFCA5A5)),
                                      ),
                                      child: Row(
                                        children: const [
                                          Icon(Icons.event_busy_rounded, color: AppColors.red, size: 18),
                                          SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'No remaining available slots for today. All earlier slots have passed or are booked. Please select tomorrow or another date.',
                                              style: TextStyle(color: AppColors.red, fontSize: 11.5, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else ...[
                                    Builder(builder: (_) {
                                      Widget buildSlotCard(Map<String, dynamic> s) {
                                        final slotLabel = s['slot_time'] as String;
                                        final isSelected = selectedSlot == slotLabel;

                                        return InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () => setModalState(() => selectedSlot = slotLabel),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFF0F766E) : Colors.white,
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isSelected ? const Color(0xFF0F766E) : const Color(0xFF10B981),
                                                width: isSelected ? 1.8 : 1.0,
                                              ),
                                              boxShadow: [
                                                if (isSelected)
                                                  BoxShadow(
                                                    color: const Color(0xFF0F766E).withOpacity(0.25),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2),
                                                  ),
                                              ],
                                            ),
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  isSelected ? Icons.check_circle_rounded : Icons.access_time_rounded,
                                                  size: 13,
                                                  color: isSelected ? Colors.white : const Color(0xFF10B981),
                                                ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(
                                                      slotLabel,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                                        color: isSelected ? Colors.white : AppColors.navy,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }

                                      return Column(
                                        children: [
                                          for (int i = 0; i < bookableSlots.length; i += 2) ...[
                                            Row(
                                              children: [
                                                Expanded(child: buildSlotCard(bookableSlots[i])),
                                                const SizedBox(width: 8),
                                                if (i + 1 < bookableSlots.length)
                                                  Expanded(child: buildSlotCard(bookableSlots[i + 1]))
                                                else
                                                  const Expanded(child: SizedBox()),
                                              ],
                                            ),
                                            const SizedBox(height: 7),
                                          ],
                                        ],
                                      );
                                    }),
                                  ],
                                  if (bookedSlots.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: const [
                                        Icon(Icons.lock_clock_rounded, size: 13, color: Color(0xFF64748B)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Already Booked Slots (Unavailable):',
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Builder(builder: (_) {
                                      Widget buildBookedCard(Map<String, dynamic> b) {
                                        final slotLabel = b['slot_time'] as String;
                                        final patient = b['patient_name'] ?? 'Booked';
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: const Color(0xFFCBD5E1)),
                                          ),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              const Icon(Icons.block_rounded, size: 12, color: Color(0xFFEF4444)),
                                              const SizedBox(width: 4),
                                              Flexible(
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    '$slotLabel ($patient)',
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: Color(0xFF64748B),
                                                      decoration: TextDecoration.lineThrough,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }

                                      return Column(
                                        children: [
                                          for (int i = 0; i < bookedSlots.length; i += 2) ...[
                                            Row(
                                              children: [
                                                Expanded(child: buildBookedCard(bookedSlots[i])),
                                                const SizedBox(width: 8),
                                                if (i + 1 < bookedSlots.length)
                                                  Expanded(child: buildBookedCard(bookedSlots[i + 1]))
                                                else
                                                  const Expanded(child: SizedBox()),
                                              ],
                                            ),
                                            const SizedBox(height: 5),
                                          ],
                                        ],
                                      );
                                    }),
                                  ],
                                  const SizedBox(height: 10),

                                  // 4. Meeting Link (Automatic Official Google Meet)
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFF86EFAC)),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF16A34A).withOpacity(0.12),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.video_camera_front_rounded, color: Color(0xFF16A34A), size: 18),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: const [
                                              Text(
                                                'Google Meet: Dr. J S Bhuvaneswaran',
                                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.navy),
                                              ),
                                              Text(
                                                'https://meet.google.com/cmc-opvv-ndz',
                                                style: TextStyle(fontSize: 10.5, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF16A34A).withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Text('⚡ Auto-Linked', style: TextStyle(color: Color(0xFF15803D), fontSize: 9.5, fontWeight: FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // Dual Email Notice Banner
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFF86EFAC)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.mark_email_read_rounded, color: Color(0xFF15803D), size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '📧 Confirmation emails with full meeting details & Google Meet link will be dispatched automatically to Doctor (${selectedDoc.fullName}) and Beneficiary (${tc.beneficiaryName}) upon clicking Submit.',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF14532D), fontWeight: FontWeight.w600, height: 1.3),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else if (tc.isScheduled) ...[
                            // Scheduled Details card
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFBBF7D0)),
                              ),
                              child: Column(
                                children: [
                                  _detailRow('Assigned Doctor:', tc.doctorName ?? 'Dr. J S Bhuvaneswaran', isBold: true),
                                  const SizedBox(height: 4),
                                  _detailRow('Appointment Date:', tc.appointmentDate != null ? DateFormat('EEEE, d MMMM yyyy').format(DateTime.tryParse(tc.appointmentDate!) ?? DateTime.now()) : '—'),
                                  const SizedBox(height: 4),
                                  _detailRow('Confirmed Time Slot:', tc.slotTime ?? '—', color: const Color(0xFF15803D), isBold: true),
                                  if (tc.meetLink.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    _detailRow('Video Consultation:', tc.meetLink, isBold: true, color: const Color(0xFF0F766E)),
                                  ],
                                ],
                              ),
                            ),
                          ] else if (tc.isCompleted) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                children: [
                                  _detailRow('Attending Doctor:', tc.doctorName ?? 'Dr. J S Bhuvaneswaran', isBold: true),
                                  const SizedBox(height: 4),
                                  _detailRow('Consultation Date:', tc.appointmentDate ?? '—'),
                                  const SizedBox(height: 4),
                                  _detailRow('Slot Time:', tc.slotTime ?? '—'),
                                  if (tc.prescription != null && tc.prescription!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    _detailRow('Prescription:', tc.prescription!, isBold: true, color: const Color(0xFF15803D)),
                                  ],
                                ],
                              ),
                            ),
                          ] else if (tc.isCancelled) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFCA5A5)),
                              ),
                              child: const Text(
                                'This Tele-Consultation was cancelled. Click "Re-Assign Doctor & Schedule Slot" below to reactivate.',
                                style: TextStyle(color: AppColors.red, fontSize: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                  const Divider(height: 1),

                  // ── 3. PINNED FOOTER (Always cleanly docked at bottom, zero empty space!) ──
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                    ),
                    child: Builder(builder: (_) {
                      if (isRescheduling) {
                        return Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  elevation: 2,
                                ),
                                icon: const Icon(Icons.send_rounded, size: 18),
                                label: Text(
                                  selectedSlot != null ? 'Submit & Confirm Appointment ($selectedSlot) 🚀' : 'Select a Slot Above',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                onPressed: selectedSlot == null ? null : submitAndSchedule,
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                foregroundColor: AppColors.textGrey,
                                side: const BorderSide(color: Color(0xFFCBD5E1)),
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              ),
                              child: Text(tc.isScheduled ? 'Back' : 'Cancel', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              onPressed: () {
                                if (tc.isScheduled) {
                                  setModalState(() => isRescheduling = false);
                                } else {
                                  Navigator.pop(ctx);
                                }
                              },
                            ),
                          ],
                        );
                      } else if (tc.isScheduled) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                backgroundColor: const Color(0xFF0F766E),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 2,
                              ),
                              icon: const Icon(Icons.video_call_rounded, size: 20),
                              label: const Text('Join Google Meet Now', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _openMeet(tc.meetLink.isNotEmpty ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz');
                              },
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                backgroundColor: const Color(0xFF25D366),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 1,
                              ),
                              icon: const Icon(Icons.share, size: 17),
                              label: const Text('Share Meet Link via WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                              onPressed: () => _shareViaWhatsApp(tc),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(0, 44),
                                      backgroundColor: const Color(0xFFD97706),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 1,
                                    ),
                                    icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                                    label: const Text('Reschedule', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    onPressed: () {
                                      setModalState(() {
                                        isRescheduling = true;
                                        availableSlots = [];
                                        hasInitiatedFetch = false;
                                      });
                                      fetchDocSlots();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(0, 44),
                                      backgroundColor: const Color(0xFF16A34A),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 1,
                                    ),
                                    icon: const Icon(Icons.check_circle_rounded, size: 15),
                                    label: const Text('Complete', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _markCompleted(tc);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(0, 44),
                                      backgroundColor: AppColors.red,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 1,
                                    ),
                                    icon: const Icon(Icons.cancel_rounded, size: 15),
                                    label: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _cancelConsultation(tc);
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      } else if (tc.isCancelled) {
                        return Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  backgroundColor: const Color(0xFF0F766E),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.replay_rounded, size: 18),
                                label: const Text('Re-Assign Doctor & Schedule Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                onPressed: () {
                                  setModalState(() {
                                    isRescheduling = true;
                                    availableSlots = [];
                                    hasInitiatedFetch = false;
                                  });
                                  fetchDocSlots();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Close'),
                            ),
                          ],
                        );
                      } else {
                        return Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close Details', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        );
                      }
                    }),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

    Widget _detailRow(String label, String value, {bool isBold = false, Color? color}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textGrey, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ?? AppColors.textDark,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _cancelConsultation(TeleConsultation tc) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 26),
            SizedBox(width: 8),
            Text('Cancel Tele-Consultation?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to cancel appointment ${tc.appointmentNumber} for ${tc.beneficiaryName}?',
                style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, height: 1.35)),
            const SizedBox(height: 14),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Cancellation Reason (Optional)',
                hintText: 'e.g. Beneficiary requested cancel / Doctor unavailable',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Appointment')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Cancel Appointment', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (ok == true) {
      await TeleConsultationService.updateConsultation(tc.id, status: 'cancelled');
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Appointment ${tc.appointmentNumber} cancelled successfully.'),
            backgroundColor: AppColors.red,
          ),
        );
      }
    }
  }

  Future<void> _markCompleted(TeleConsultation tc) async {
    final presCtrl = TextEditingController(text: tc.prescription ?? '');
    final notesCtrl = TextEditingController(text: tc.doctorNotes ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 24),
            SizedBox(width: 8),
            Text('Complete Consultation', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mark appointment ${tc.appointmentNumber} for ${tc.beneficiaryName} as completed.',
                  style: const TextStyle(fontSize: 13, color: AppColors.textDark)),
              const SizedBox(height: 14),
              TextField(
                controller: presCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Prescription / Advice (Optional)',
                  hintText: 'e.g. Tab Paracetamol 500mg, rest for 2 days',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.medication_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Doctor / Coordinator Notes (Optional)',
                  hintText: 'e.g. Patient feeling better, vitals normal',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.note_alt_outlined, size: 20),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Completed', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (ok == true) {
      await TeleConsultationService.updateConsultation(
        tc.id,
        status: 'completed',
        prescription: presCtrl.text.trim().isNotEmpty ? presCtrl.text.trim() : null,
        doctorNotes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Appointment ${tc.appointmentNumber} marked as Completed!'),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    }
  }

  void _shareViaWhatsApp(TeleConsultation tc) {
    String cleanPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.startsWith('0')) cleanPhone = cleanPhone.substring(1);
    if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';
    final docName = tc.doctorName?.isNotEmpty == true ? tc.doctorName! : 'Dr. J S Bhuvaneswaran';
    final meetUrl = tc.meetLink.isNotEmpty ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz';
    final aptDate = tc.appointmentDate != null ? tc.appointmentDate! : 'Confirmed Date';
    final slot = tc.slotTime ?? 'Confirmed Slot';

    final msg = 'Vanakkam ${tc.beneficiaryName},\n\n'
        'Your Doctor Tele-Consultation with $docName is confirmed.\n'
        '📅 Date: $aptDate\n'
        '⏰ Time: $slot\n\n'
        '🎥 Video Call Link (No email needed! Join directly):\n'
        '$meetUrl\n\n'
        'Please click the link above at the appointment time to join the video call with the doctor.\n'
        '— Abhayam Healthcare Team';

    final encoded = Uri.encodeComponent(msg);
    final waUrl = cleanPhone.isNotEmpty
        ? 'https://wa.me/$cleanPhone?text=$encoded'
        : 'https://wa.me/?text=$encoded';
    launchUrl(Uri.parse(waUrl), mode: LaunchMode.externalApplication);
  }

  Widget _buildStatusBadge(TeleConsultation tc) {
    Color badgeColor;
    String badgeText;
    IconData badgeIcon;

    if (tc.isPending) {
      badgeColor = const Color(0xFFD97706);
      badgeText = 'PENDING';
      badgeIcon = Icons.hourglass_top_rounded;
    } else if (tc.isScheduled) {
      badgeColor = const Color(0xFF16A34A);
      badgeText = 'SCHEDULED';
      badgeIcon = Icons.event_available_rounded;
    } else if (tc.status.toLowerCase() == 'cancelled') {
      badgeColor = AppColors.red;
      badgeText = 'CANCELLED';
      badgeIcon = Icons.cancel_rounded;
    } else {
      badgeColor = const Color(0xFF2563EB);
      badgeText = tc.status.toUpperCase();
      badgeIcon = Icons.check_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: badgeColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: badgeColor.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, size: 11, color: badgeColor),
          const SizedBox(width: 3.5),
          Text(badgeText, style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 9.5)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _allConsultations.where((c) => c.isPending).length;
    final scheduledCount = _allConsultations.where((c) => c.isScheduled).length;
    final completedCount = _allConsultations.where((c) => c.isCompleted).length;
    final cancelledCount = _allConsultations.where((c) => c.status.toLowerCase() == 'cancelled').length;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: _loading
          ? const Center(child: AppProgressIndicator(color: AppColors.navy))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: CustomScrollView(
                slivers: [
                  // ── TOP HEADER & KPIS ──
                  SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      color: AppColors.navy,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.video_call_rounded, color: Colors.white, size: 24),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Tele-Consultation Hub 🩺',
                                          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          'Review beneficiary requests, assign doctors, and dispatch links',
                                          style: TextStyle(color: Colors.white70, fontSize: 11.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Refresh',
                                    icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                                    onPressed: _loadData,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Responsive KPI Badges (2x2 on mobile, 4-in-a-row on desktop)
                              LayoutBuilder(
                                builder: (context, kpiConstraints) {
                                  final isMobile = kpiConstraints.maxWidth < 640;
                                  if (isMobile) {
                                    return Column(
                                      children: [
                                        Row(
                                          children: [
                                            _kpiCard('Pending', pendingCount.toString(), const Color(0xFFF59E0B), Icons.hourglass_top_rounded),
                                            const SizedBox(width: 8),
                                            _kpiCard('Scheduled', scheduledCount.toString(), const Color(0xFF10B981), Icons.event_available_rounded),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            _kpiCard('Completed', completedCount.toString(), const Color(0xFF3B82F6), Icons.check_circle_rounded),
                                            const SizedBox(width: 8),
                                            _kpiCard('Cancelled', cancelledCount.toString(), AppColors.red, Icons.cancel_outlined),
                                          ],
                                        ),
                                      ],
                                    );
                                  }
                                  return Row(
                                    children: [
                                      _kpiCard('Pending Assignment', pendingCount.toString(), const Color(0xFFF59E0B), Icons.hourglass_top_rounded),
                                      const SizedBox(width: 12),
                                      _kpiCard('Scheduled (30 Min)', scheduledCount.toString(), const Color(0xFF10B981), Icons.event_available_rounded),
                                      const SizedBox(width: 12),
                                      _kpiCard('Completed', completedCount.toString(), const Color(0xFF3B82F6), Icons.check_circle_rounded),
                                      const SizedBox(width: 12),
                                      _kpiCard('Cancelled', cancelledCount.toString(), AppColors.red, Icons.cancel_outlined),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ── SEARCH & FILTER TOOLBAR ──
                  SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Column(
                            children: [
                              TextField(
                                decoration: InputDecoration(
                                  hintText: 'Search by Appointment ID, Patient Name, Doctor, or Symptoms...',
                                  prefixIcon: const Icon(Icons.search, color: Color(0xFF0F766E)),
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                ),
                                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                              ),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _filterChip('pending', 'Pending Requests ($pendingCount)', const Color(0xFFD97706)),
                                    const SizedBox(width: 8),
                                    _filterChip('scheduled', 'Scheduled ($scheduledCount)', const Color(0xFF16A34A)),
                                    const SizedBox(width: 8),
                                    _filterChip('completed', 'Completed ($completedCount)', const Color(0xFF2563EB)),
                                    const SizedBox(width: 8),
                                    _filterChip('cancelled', 'Cancelled ($cancelledCount)', AppColors.red),
                                    const SizedBox(width: 8),
                                    _filterChip('all', 'All Requests (${_allConsultations.length})', AppColors.navy),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ── 2-COLUMN COMPACT GRID (1 ROW LA 2 BOX) ──
                  if (_filteredConsultations.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          margin: const EdgeInsets.all(24),
                          padding: const EdgeInsets.all(40),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.inbox_outlined, size: 48, color: Color(0xFF94A3B8)),
                              const SizedBox(height: 12),
                              const Text(
                                'No teleconsultations found matching current filter.',
                                style: TextStyle(color: AppColors.textGrey, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1200),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final isTwoCol = constraints.maxWidth >= 680;
                                if (!isTwoCol) {
                                  return ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: _filteredConsultations.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                                    itemBuilder: (context, i) => _buildCoordinatorCard(_filteredConsultations[i]),
                                  );
                                }

                                final cases = _filteredConsultations;
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (var i = 0; i < cases.length; i += 2)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 12),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(child: _buildCoordinatorCard(cases[i])),
                                            const SizedBox(width: 12),
                                            Expanded(child: i + 1 < cases.length
                                                ? _buildCoordinatorCard(cases[i + 1]) : const SizedBox()),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 80)),
                ],
              ),
            ),
    );
  }

  Widget _kpiCard(String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.12)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.18),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String filterKey, String label, Color activeColor) {
    final active = _filter == filterKey;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _filter = filterKey),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? activeColor : const Color(0xFFCBD5E1)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.textDark,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildCoordinatorCard(TeleConsultation tc) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _showFullDetailModal(tc),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── HEADER: AVATAR + NAME + STATUS BADGE ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFF0F766E).withOpacity(0.12),
                  child: Text(
                    tc.beneficiaryName.isNotEmpty ? tc.beneficiaryName[0].toUpperCase() : 'P',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E), fontSize: 14),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tc.beneficiaryName,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppColors.navy),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildStatusBadge(tc),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              tc.appointmentNumber,
                              style: const TextStyle(fontSize: 10.5, color: AppColors.navy, fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (tc.beneficiaryPhone.isNotEmpty)
                            Text(
                              tc.beneficiaryPhone,
                              style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                            ),
                          if (tc.beneficiaryAge != null)
                            Text(
                              '${tc.beneficiaryAge} yrs',
                              style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                            ),
                          if (tc.beneficiaryBloodGroup != null)
                            Text(
                              tc.beneficiaryBloodGroup!,
                              style: const TextStyle(fontSize: 11, color: AppColors.textGrey, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16, color: Color(0xFFF1F5F9)),

            // ── COMPLAINT (IF PRESENT) ──
            if (tc.reason != null && tc.reason!.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Complaint: ',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                    ),
                    Expanded(
                      child: Text(
                        tc.reason!,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textDark),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],

            // ── REQUESTED SLOT (IF PENDING) ──
            if (tc.preferredSlot != null && tc.preferredSlot!.isNotEmpty && tc.isPending) ...[
              Row(
                children: [
                  const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF0F766E)),
                  const SizedBox(width: 4),
                  const Text(
                    'Requested Slot: ',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                  ),
                  Expanded(
                    child: Text(
                      tc.preferredSlot!,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],

            // ── SCHEDULED DOCTOR & TIME CONTAINER (MULTI-LINE, NO CLIPPING) ──
            if (tc.isScheduled) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.medical_services_rounded, color: Color(0xFF16A34A), size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            tc.doctorName ?? 'Doctor Assigned',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF15803D)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (tc.isRescheduled)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Rescheduled',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, color: Color(0xFF15803D), size: 13),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${tc.appointmentDate ?? ""}  ·  ${tc.slotTime ?? ""}',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, color: Color(0xFF166534)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (tc.meetLink.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.videocam_rounded, color: Color(0xFF2563EB), size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              tc.meetLink,
                              style: const TextStyle(fontSize: 10.5, color: Color(0xFF2563EB), decoration: TextDecoration.underline),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (tc.status.toLowerCase() == 'cancelled') ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cancel_rounded, size: 14, color: AppColors.red),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tc.cancellationReason != null && tc.cancellationReason!.isNotEmpty
                            ? 'Cancelled: ${tc.cancellationReason}'
                            : 'Appointment Cancelled',
                        style: const TextStyle(fontSize: 11, color: AppColors.red, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (tc.isCompleted) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF2563EB)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Completed with ${tc.doctorName ?? "Doctor"}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // ── ACTION BUTTONS STRIP ──
            if (tc.isPending) ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.assignment_ind_rounded, size: 16),
                      label: const Text('Assign Doctor & Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => _showFullDetailModal(tc),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      foregroundColor: AppColors.red,
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    child: const Text('Cancel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => _cancelConsultation(tc),
                  ),
                ],
              ),
            ] else if (tc.isScheduled) ...[
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row 1: Primary actions (Join Call & WhatsApp Share)
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.video_call_rounded, size: 18),
                          label: const Text('Join Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          onPressed: () => _openMeet(tc.meetLink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            backgroundColor: const Color(0xFF25D366),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.share, size: 15),
                          label: const Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          onPressed: () => _shareViaWhatsApp(tc),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Row 2: Secondary actions (Reschedule, Cancel, Complete)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                            foregroundColor: const Color(0xFF0F766E),
                            side: const BorderSide(color: Color(0xFF0F766E)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          icon: const Icon(Icons.edit_calendar_rounded, size: 14),
                          label: const Text('Reschedule', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          onPressed: () => _showFullDetailModal(tc, startInRescheduleMode: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Cancel Meeting',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(7),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFFEE2E2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.cancel_outlined, size: 16, color: AppColors.red),
                        onPressed: () => _cancelConsultation(tc),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Mark Completed',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(7),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFDCFCE7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
                        onPressed: () => _markCompleted(tc),
                      ),
                    ],
                  ),
                ],
              ),
            ] else if (tc.status.toLowerCase() == 'cancelled') ...[
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Re-Assign Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => _showFullDetailModal(tc, startInRescheduleMode: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      foregroundColor: AppColors.navy,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    child: const Text('Details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => _showFullDetailModal(tc),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        foregroundColor: AppColors.navy,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('View Consultation Details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      onPressed: () => _showFullDetailModal(tc),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
