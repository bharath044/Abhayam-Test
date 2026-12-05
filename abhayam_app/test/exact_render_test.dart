import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/core/theme.dart';
import 'package:abhayam_app/core/services.dart';

Widget _buildStatusBadge(TeleConsultation tc) => const Text('Badge');

class TestPage extends StatefulWidget {
  final TeleConsultation tc;
  const TestPage({super.key, required this.tc});
  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> {
  Future<void> _cancelConsultation(TeleConsultation tc) async {}
  Future<void> _loadData() async {}
  Future<void> _openMeet(String url) async {}

  Widget _detailRow(String label, String value, {bool isBold = false, Color? color}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 140, child: Text(label)),
        Expanded(child: Text(value)),
      ],
    );
  }

void _showFullDetailModal(TeleConsultation tc) {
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
    String? selectedSlot = tc.slotTime;
    bool loadingSlots = false;
    List<Map<String, dynamic>> availableSlots = [];
    bool isRescheduling = tc.isPending; // If pending, open directly in slot assignment mode!
    bool hasInitiatedFetch = false;
    final meetLinkCtrl = TextEditingController(
      text: tc.meetLink.isNotEmpty && !tc.meetLink.contains('jit.si') ? tc.meetLink : 'https://meet.google.com/zxr-oedz-qfu',
    );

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

          Future<void> fetchDocSlots() async {
            if (!ctx.mounted) return;
            setModalState(() => loadingSlots = true);
            // Simulating network response
            if (ctx.mounted) {
              setModalState(() {
                
              availableSlots = [
                {"slot_time": "02:30 PM - 03:00 PM", "start_time": "14:30", "end_time": "15:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "03:00 PM - 03:30 PM", "start_time": "15:00", "end_time": "15:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "03:30 PM - 04:00 PM", "start_time": "15:30", "end_time": "16:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "04:00 PM - 04:30 PM", "start_time": "16:00", "end_time": "16:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "04:30 PM - 05:00 PM", "start_time": "16:30", "end_time": "17:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "05:00 PM - 05:30 PM", "start_time": "17:00", "end_time": "17:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "05:30 PM - 06:00 PM", "start_time": "17:30", "end_time": "18:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "06:00 PM - 06:30 PM", "start_time": "18:00", "end_time": "18:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "06:30 PM - 07:00 PM", "start_time": "18:30", "end_time": "19:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "07:00 PM - 07:30 PM", "start_time": "19:00", "end_time": "19:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "07:30 PM - 08:00 PM", "start_time": "19:30", "end_time": "20:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "08:00 PM - 08:30 PM", "start_time": "20:00", "end_time": "20:30", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null},
                {"slot_time": "08:30 PM - 09:00 PM", "start_time": "20:30", "end_time": "21:00", "is_available": true, "is_booked": false, "is_blocked": false, "is_passed": false, "patient_name": null}
              ];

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
          if (selectedSlot == null && bookableSlots.isNotEmpty) {
            selectedSlot = bookableSlots.first['slot_time'] as String?;
          }

          final screenHeight = MediaQuery.of(ctx).size.height;
          final screenWidth = MediaQuery.of(ctx).size.width;

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: SizedBox(
              width: screenWidth > 640 ? 620 : screenWidth * 0.95,
              height: screenHeight * 0.85,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── FIXED HEADER (ALWAYS PINNED AT TOP) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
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

                  // ── SCROLLABLE BODY ──
                  Expanded(
                    child: SingleChildScrollView(
                      primary: false,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ── PATIENT INFORMATION ──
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

                            // ── TIME SLOT ASSIGNMENT SECTION ──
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
                                        Text(
                                          tc.isScheduled ? 'Reschedule Appointment Slot 🩺' : 'Assign Doctor & 30-Min Time Slot 🩺',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)),
                                        ),
                                        const Spacer(),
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
                                            Text(
                                              DateFormat('EEEE, d MMMM yyyy').format(selectedDate),
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.navy),
                                            ),
                                            const Spacer(),
                                            const Icon(Icons.arrow_drop_down, color: AppColors.textGrey, size: 20),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),

                                    // 3. Clickable Slot Chips (FUTURE AVAILABLE ONLY!)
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
                                      const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)))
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
                                    else
                                      Wrap(
                                        spacing: 7,
                                        runSpacing: 7,
                                        children: bookableSlots.map((s) {
                                          final slotLabel = s['slot_time'] as String;
                                          final isSelected = selectedSlot == slotLabel;

                                          return InkWell(
                                            borderRadius: BorderRadius.circular(8),
                                            onTap: () => setModalState(() => selectedSlot = slotLabel),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isSelected ? Icons.check_circle_rounded : Icons.access_time_rounded,
                                                    size: 13,
                                                    color: isSelected ? Colors.white : const Color(0xFF10B981),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    slotLabel,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                                      color: isSelected ? Colors.white : AppColors.navy,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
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
                                          const Icon(Icons.video_camera_front_rounded, color: Color(0xFF16A34A), size: 20),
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
                                                  'https://meet.google.com/zxr-oedz-qfu',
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

                  const Divider(height: 1),

                  // ── FIXED FOOTER WITH SUBMIT BUTTON (ALWAYS PINNED AT BOTTOM!) ──
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                    ),
                    child: Row(
                      children: [
                        if (isRescheduling) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF16A34A),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 2,
                              ),
                              icon: const Icon(Icons.check_circle_rounded, size: 18),
                              label: Text(
                                selectedSlot != null ? 'Confirm & Schedule: $selectedSlot' : 'Select a Slot Above',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              onPressed: selectedSlot == null
                                  ? null
                                  : () async {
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
                                          meetLink: 'https://meet.google.com/zxr-oedz-qfu',
                                        );

                                        await _loadData();
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('✅ Appointment ${tc.appointmentNumber} Scheduled for $selectedSlot!'),
                                              backgroundColor: const Color(0xFF16A34A),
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
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.red,
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                            ),
                            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _cancelConsultation(tc);
                            },
                          ),
                        ] else ...[
                          if (tc.isScheduled) ...[
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0F766E),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.video_call_rounded, size: 18),
                                label: const Text('Join Google Meet Now', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _openMeet(tc.meetLink.isNotEmpty ? tc.meetLink : 'https://meet.google.com/zxr-oedz-qfu');
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F766E),
                                side: const BorderSide(color: Color(0xFF0F766E)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              icon: const Icon(Icons.edit_calendar_rounded, size: 16),
                              label: const Text('Reschedule', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              onPressed: () => setModalState(() => isRescheduling = true),
                            ),
                          ] else if (tc.isCancelled) ...[
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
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
                                  });
                                },
                              ),
                            ),
                          ] else ...[
                            Expanded(
                              child: TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close Details', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: () => _showFullDetailModal(widget.tc),
      child: const Text('Open'),
    );
  }
}

void main() {
  testWidgets('Test exact render of modal with live slots', (tester) async {
    final tcJson = {
      'id': 'tc_1788504587_552',
      'appointment_number': 'TC-2026-2389',
      'beneficiary_id': 'user_1788447961',
      'beneficiary_name': 'Gopi',
      'beneficiary_phone': '8484848484',
      'beneficiary_email': 'shyamala7680@gmail.com',
      'doctor_id': null,
      'doctor_name': null,
      'doctor_phone': null,
      'doctor_email': null,
      'hospital_name': null,
      'appointment_date': null,
      'slot_time': null,
      'duration_minutes': 30,
      'meet_link': 'https://meet.google.com/zxr-oedz-qfu',
      'reason': 'Doctor Tele-Consultation Request (by Dr J S Bhuvaneswaran)',
      'prescription': null,
      'doctor_notes': null,
      'status': 'pending',
      'created_at': '2026-09-04 06:49:47',
      'preferred_slot': 'Any Time (Coordinator assigns best slot)',
      'beneficiary_age': 88,
      'beneficiary_blood_group': 'B-',
      'beneficiary_conditions': ['No Pre-existing Conditions (Healthy)']
    };
    final tc = TeleConsultation.fromJson(tcJson);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TestPage(tc: tc),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pump();
    print('Pump 1 complete');

    await tester.pump(const Duration(milliseconds: 100));
    print('Pump 2 complete');

    await tester.pump(const Duration(milliseconds: 100));
    print('Pump 3 complete');
    print('Found 02:30 slot chips: ${find.text('02:30 PM - 03:00 PM').evaluate().length}');
    print('Found 03:00 slot chips: ${find.text('03:00 PM - 03:30 PM').evaluate().length}');
    print('Found Gopi: ${find.text('Gopi').evaluate().length}');
    print('Found Schedule button: ${find.textContaining('Confirm & Schedule').evaluate().length}');
    print('Found CircularProgressIndicator: ${find.byType(CircularProgressIndicator).evaluate().length}');
    print('Found No remaining slots: ${find.textContaining('No remaining available slots').evaluate().length}');
  });
}
