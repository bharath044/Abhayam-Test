import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../case_detail_screen.dart';
import 'donation_screen.dart';
import 'tele_consult_booking_screen.dart';

/// Request for Service — supports 5 service types:
/// 1. OP Service (Outpatient Consultation / Hospital Visit)
/// 2. IP Service (Inpatient Admission / Surgery)
/// 3. Emergency (Urgent SOS / Ambulance Dispatch)
/// 4. Tele Consultation (Doctor Phone/Video Call)
/// 5. Others (Medicine Delivery, Caregiver, Wheelchair, etc.)
class SosFlowScreen extends StatefulWidget {
  final String? initialService;
  const SosFlowScreen({super.key, this.initialService});

  @override
  State<SosFlowScreen> createState() => _SosFlowScreenState();
}

class _SosFlowScreenState extends State<SosFlowScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
      vsync: this, duration: const Duration(seconds: 3))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _openServiceModal(widget.initialService);
    });
  bool _busy = false;
  bool _loadingOptions = false;
  bool _serviceFlowOpen = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _startHold() {
    if (!_busy && !_serviceFlowOpen) {
      _hold.reset();
      _hold.forward();
    }
  }

  void _cancelHold() {
    if (!_busy && !_serviceFlowOpen) {
      _hold.reset();
    }
  }

  Future<void> _createCaseWithDetails(String? hospId, String serviceType, String finalNotes) async {
    if (_busy) return;
    setState(() => _busy = true);
    double? lat, lng;
    try {
      final ben = await DataService.myBeneficiary();
      final targetHospId = (serviceType == 'Others' || serviceType == 'Tele Consultation')
          ? null
          : (hospId ?? ben?.preferredHospitalId);

      if (serviceType == 'Tele Consultation') {
        try {
          final prof = await AuthService.myProfile();
          final userId = prof?.id ?? prof?.phone ?? ben?.id ?? '';
          if (userId.isNotEmpty) {
            final tc = await TeleConsultationService.requestConsultation(
              beneficiaryId: userId,
              reason: 'Doctor Tele-Consultation Request (by Dr J S Bhuvaneswaran)',
              preferredSlot: 'Any Time (Coordinator assigns best slot)',
            );
            if (tc.appointmentNumber.isNotEmpty) {
              finalNotes = '$finalNotes | TC Ref: ${tc.appointmentNumber}';
            }
          }
        } catch (_) {}
      }

      final c = await SosService.triggerSos(
          lat: lat, lng: lng, hospitalId: targetHospId, notes: finalNotes);
      if (!mounted) return;
      // Keep the sending state visible until the replacement route takes over.
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => _RequestSentScreen(sosCase: c)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _hold.reset();
      final msg = e.toString();
      if (msg.contains('ACTIVE_CASE_EXISTS')) {
        final parts = msg.split(':');
        final caseNum = parts.length > 1 ? parts[1] : 'Active Case';
        final caseStat = parts.length > 2 ? parts[2].replaceAll('_', ' ').toUpperCase() : 'In Progress';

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
                Text('You already have an active request in progress ($caseNum · Status: $caseStat).',
                    style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, height: 1.35)),
                const SizedBox(height: 10),
                const Text('Please wait until your current case is discharged or completed before raising a new service request.',
                    style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dlgCtx);
                  if (Navigator.canPop(context)) Navigator.pop(context);
                },
                child: const Text('Close', style: TextStyle(color: AppColors.textGrey)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                icon: const Icon(Icons.location_searching_rounded, size: 16),
                label: const Text('Track Active Request'),
                onPressed: () async {
                  Navigator.pop(dlgCtx);
                  final c = await SosService.getActiveCaseForCurrentBeneficiary();
                  if (c != null && mounted) {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)));
                  }
                },
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not send request: $e')));
      }
    }
  }

  Future<void> _openServiceModal([String? initialPreset]) async {
    if (_busy || _serviceFlowOpen || !mounted) return;
    setState(() {
      _serviceFlowOpen = true;
      _loadingOptions = true;
    });
    _hold.reset();
    try {
      await _loadAndShowServiceModal(initialPreset);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not load service options. Please try again.'),
        ));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loadingOptions = false;
          _serviceFlowOpen = false;
        });
      }
    }
  }

  Future<void> _loadAndShowServiceModal(String? initialPreset) async {
    final activeCase = await SosService.getActiveCaseForCurrentBeneficiary();
    if (!mounted) return;
    if (activeCase != null) {
      final stat = activeCase.status.toLowerCase();
      final isDone = ['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(stat);
      if (!isDone) {
        final statLabel = caseStatusLabels[activeCase.status] ?? activeCase.status;
        setState(() => _loadingOptions = false);
        await showDialog(
          context: context,
          builder: (dlgCtx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.gold, size: 26),
                SizedBox(width: 8),
                Text('Active Request in Progress', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You already have an active request in progress (${activeCase.displayCaseNumber} - ${activeCase.serviceType}).',
                    style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, height: 1.35)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, color: AppColors.navy, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Current Status: $statLabel',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text('Please wait until this case is completed or discharged before raising a new request.',
                    style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dlgCtx);
                  if (Navigator.canPop(context)) Navigator.pop(context);
                },
                child: const Text('Close', style: TextStyle(color: AppColors.textGrey)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                icon: const Icon(Icons.location_searching_rounded, size: 16),
                label: const Text('Track Active Request'),
                onPressed: () {
                  Navigator.pop(dlgCtx);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: activeCase)),
                  );
                },
              ),
            ],
          ),
        );
        return;
      }
    }


    int currentStep = initialPreset != null ? 2 : 1;
    String selectedService = initialPreset ?? 'OP Service';
    String selectedHospName = 'PSG Hospitals';
    String? selectedHospId = 'hosp_psg';
    final customProblemCtrl = TextEditingController();
    List<Hospital> hospitalsList = [];

    try {
      hospitalsList = await DataService.hospitals();
      if (hospitalsList.isNotEmpty) {
        selectedHospName = hospitalsList.first.name;
        selectedHospId = hospitalsList.first.id;
      }
    } catch (_) {}

    if (!mounted) return;

    final defaultHospitals = [
      'PSG Hospitals',
      'Sri Ramakrishna Hospital',
      'Kovai Medical Center & Hospital (KMCH)',
      'Ganga Hospital',
      'G. Kuppuswamy Naidu Memorial Hospital',
    ];

    final rawList = hospitalsList.isEmpty
        ? defaultHospitals
        : hospitalsList.map((h) => h.name).toList();

    final displayHospitals = <String>[];
    for (final h in rawList) {
      String name = h;
      if (name == 'PSG Hospital') name = 'PSG Hospitals';
      if (name == 'Ramakrishna Hospital') name = 'Sri Ramakrishna Hospital';
      if (name == 'KMCH Hospital') name = 'Kovai Medical Center & Hospital (KMCH)';
      if (!displayHospitals.contains(name)) {
        displayHospitals.add(name);
      }
    }

    if (!displayHospitals.contains(selectedHospName) && displayHospitals.isNotEmpty) {
      selectedHospName = displayHospitals.first;
    }

    final Map<String, List<String>> quickOptions = {
      'Tele Consultation': [
        '👨‍⚕️ General Physician Consult',
        '❤️ Cardiology Advice',
        '🩸 Diabetes & Diet Consult',
        '🧴 Skin / Allergy Consultation',
        '📋 Medical Lab Report Review',
        '⚡ Urgent Tele Doctor Call',
      ],
      'IP Service': [
        '🚨 Emergency Admission',
        '🏥 Planned Surgery / Operation',
        '🛏️ Critical Observation / ICU',
        '🩺 General Ward Admission',
        '🩺 Dialysis Inpatient Admission',
        '🩹 Post-Operative Care Support',
      ],
      'OP Service': [
        '👨‍⚕️ Doctor Consultation',
        '🩺 Routine Health Checkup',
        '🧪 Lab & Blood Tests',
        '💓 BP & Sugar Level Review',
        '👁️ Specialist Doctor Opinion',
        '💊 Prescription Refill & Review',
      ],
      'Emergency': [
        '🩺 Chest Pain / Heart Emergency',
        '🫁 Breathing Difficulty',
        '🤕 Injury / Sudden Fall',
        '🤒 High Fever / Unconscious',
        '🚑 Urgent Ambulance Dispatch',
        '💬 Immediate Req & Response',
      ],
      'Others': [
        '💊 Medicine Home Delivery',
        '🧑‍⚕️ Home Nurse / Caregiver',
        '♿ Wheelchair Support Assistance',
        '🚗 Hospital Transport & Commute',
        '🏠 Home Attendant Care Support',
        '❓ General Elder Care Inquiry',
      ],
    };

    final isDesktop = MediaQuery.of(context).size.width > 600;

    Widget buildSheetContent(BuildContext sheetCtx, StateSetter setSheetState) {
      Color serviceThemeColor;
      IconData serviceIcon;
      switch (selectedService) {
        case 'OP Service':
          serviceThemeColor = const Color(0xFF0284C7);
          serviceIcon = Icons.local_hospital_outlined;
          break;
        case 'IP Service':
          serviceThemeColor = const Color(0xFF7E22CE);
          serviceIcon = Icons.hotel_rounded;
          break;
        case 'Tele Consultation':
          serviceThemeColor = const Color(0xFFD97706);
          serviceIcon = Icons.video_call_rounded;
          break;
        case 'Others':
          serviceThemeColor = const Color(0xFF334155);
          serviceIcon = Icons.handshake_outlined;
          break;
        case 'Emergency':
        default:
          serviceThemeColor = AppColors.red;
          serviceIcon = Icons.emergency_rounded;
          break;
      }

      final activeChips = quickOptions[selectedService] ?? quickOptions['OP Service']!;

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          if (currentStep == 2 && initialPreset == null) {
            setSheetState(() => currentStep = 1);
            return;
          }
          final shouldExit = await showDialog<bool>(
            context: sheetCtx,
            builder: (dlgCtx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Exit Request Form?', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
              content: const Text('Are you sure you want to exit? Your request details will not be submitted.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dlgCtx, false),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.bold)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.red,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.pop(dlgCtx, true),
                  child: const Text('Exit Form', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          );
          if (shouldExit == true && sheetCtx.mounted) {
            Navigator.pop(sheetCtx);
          }
        },
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: isDesktop
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            bottom: isDesktop ? 16 : MediaQuery.of(sheetCtx).viewInsets.bottom + 14,
            top: isDesktop ? 16 : 10,
            left: 16,
            right: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDesktop)
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                if (currentStep == 1)
                  // ── STEP 1: ONLY THE 5 SERVICE CATEGORIES ──
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Request for Service',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.navy,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Choose a service category to proceed',
                                style: TextStyle(fontSize: 11, color: AppColors.textGrey),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: AppColors.textGrey, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => Navigator.pop(sheetCtx),
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      const Text(
                        'Select Required Service Category:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                      const SizedBox(height: 8),

                      // 1. Tele Consultation
                      _buildCategoryCard(
                        number: '01',
                        badgeText: 'TELE CONSULT',
                        title: 'Tele Consultation',
                        subtitle: 'Doctor Video / Phone Consultation & 30-Min Slot Booking',
                        color: const Color(0xFF0F766E),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const TeleConsultBookingScreen(),
                          ));
                        },
                      ),
                      const SizedBox(height: 7),

                      // 2. IP Service
                      _buildCategoryCard(
                        number: '02',
                        badgeText: 'IP',
                        title: 'IP Service',
                        subtitle: 'Hospital Admission, Planned Surgery, ICU & Inpatient Care',
                        color: const Color(0xFF7E22CE),
                        onTap: () {
                          setSheetState(() {
                            selectedService = 'IP Service';
                            currentStep = 2;
                          });
                        },
                      ),
                      const SizedBox(height: 7),

                      // 3. OP Service
                      _buildCategoryCard(
                        number: '03',
                        badgeText: 'OP',
                        title: 'OP Service',
                        subtitle: 'Doctor Consultation, Lab Tests & Routine Health Checkup',
                        color: const Color(0xFF0284C7),
                        onTap: () {
                          setSheetState(() {
                            selectedService = 'OP Service';
                            currentStep = 2;
                          });
                        },
                      ),
                      const SizedBox(height: 7),

                      // 4. Emergency
                      _buildCategoryCard(
                        number: '04',
                        badgeText: 'EMERGENCY',
                        title: 'Emergency',
                        subtitle: 'Urgent Medical Emergency, Immediate Doctor & Ambulance Dispatch',
                        color: AppColors.red,
                        onTap: () {
                          setSheetState(() {
                            selectedService = 'Emergency';
                            currentStep = 2;
                          });
                        },
                      ),
                      const SizedBox(height: 7),

                      // 5. Others
                      _buildCategoryCard(
                        number: '05',
                        badgeText: 'OTHERS',
                        title: 'Others',
                        subtitle: 'Medicine Delivery, Home Nurse, Wheelchair & Caregiver Support',
                        color: const Color(0xFF334155),
                        onTap: () {
                          setSheetState(() {
                            selectedService = 'Others';
                            currentStep = 2;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                  )
                // ── STEP 2: HOSPITAL SELECTION & INPUT BOX ──
                else
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Step 2 Header with Back Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back_rounded, color: AppColors.navy, size: 20),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () {
                                  setSheetState(() => currentStep = 1);
                                },
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    selectedService,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: serviceThemeColor,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    selectedService == 'Tele Consultation'
                                        ? 'Doctor Consultation Details'
                                        : selectedService == 'Others'
                                            ? 'Other Service Assistance Details'
                                            : 'Hospital & Request Details',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: AppColors.textGrey, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => Navigator.pop(sheetCtx),
                          ),
                        ],
                      ),
                      const Divider(height: 14),

                      // ── MODE A: OP, IP & EMERGENCY (HOSPITAL SELECTION FIRST) ──
                      if (selectedService == 'Emergency' || selectedService == 'OP Service' || selectedService == 'IP Service') ...[
                        const Text(
                          'Select Hospital:',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: serviceThemeColor.withOpacity(0.4), width: 1.1),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: selectedHospName,
                              items: displayHospitals
                                  .map((name) => DropdownMenuItem(
                                        value: name,
                                        child: Row(
                                          children: [
                                            Icon(Icons.local_hospital_rounded, color: serviceThemeColor, size: 15),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                name,
                                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.navy),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setSheetState(() {
                                    selectedHospName = val;
                                    String? foundId;
                                    for (final h in hospitalsList) {
                                      if (h.name.toLowerCase() == val.toLowerCase()) {
                                        foundId = h.id;
                                        break;
                                      }
                                    }
                                    if (foundId == null) {
                                      if (val.contains('PSG')) foundId = 'hosp_psg';
                                      else if (val.contains('Ramakrishna')) foundId = 'hosp_srirama';
                                      else if (val.contains('KMCH') || val.contains('Kovai')) foundId = 'hosp_kmch';
                                      else if (val.contains('Ganga')) foundId = 'hosp_ganga';
                                      else if (val.contains('GKNM') || val.contains('Kuppuswamy')) foundId = 'hosp_gknm';
                                    }
                                    selectedHospId = foundId ?? 'hosp_psg';
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          selectedService == 'Emergency'
                              ? 'Emergency Condition:'
                              : selectedService == 'OP Service'
                                  ? 'Consultation Reason:'
                                  : 'Inpatient Reason:',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: customProblemCtrl,
                          maxLines: 2,
                          onChanged: (val) => setSheetState(() {}),
                          decoration: InputDecoration(
                            hintText: selectedService == 'Emergency'
                                ? 'Type emergency details (e.g. Chest pain, fall, unconscious)...'
                                : 'Type reason (e.g. Doctor checkup, BP review, tests)...',
                            hintStyle: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                            filled: true,
                            fillColor: AppColors.cream,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: serviceThemeColor, width: 1.3)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                      ],

                      // ── MODE B: TELE CONSULTATION (DIRECT SUBMIT ONLY) ──
                      if (selectedService == 'Tele Consultation') ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFD97706).withOpacity(0.3)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.phone_in_talk_rounded, color: Color(0xFFD97706), size: 24),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Doctor Tele Consultation (by Dr J S Bhuvaneswaran)',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      'Our Medical Coordinator will schedule your tele-consultation with Dr J S Bhuvaneswaran and send the video call link to your phone.',
                                      style: TextStyle(fontSize: 11.5, color: AppColors.textDark, height: 1.3),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── MODE C: OTHERS (FOCUSED INPUT BOX) ──
                      if (selectedService == 'Others') ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF475569).withOpacity(0.25)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.edit_note_rounded, color: Color(0xFF475569), size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Other Medical Assistance',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.navy),
                                    ),
                                    SizedBox(height: 1),
                                    Text(
                                      'Enter requirement (Medicine delivery, home nurse, wheelchair, etc.)',
                                      style: TextStyle(fontSize: 10.5, color: AppColors.textDark),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Enter Requirement *',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: customProblemCtrl,
                          maxLines: 2,
                          autofocus: true,
                          onChanged: (val) => setSheetState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Type requirement (e.g. Medicine delivery, home nurse visit, wheelchair support)...',
                            hintStyle: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                            filled: true,
                            fillColor: AppColors.cream,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: serviceThemeColor, width: 1.3)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                      ],

                      // Quick Suggestions (Only for OP, IP, Emergency)
                      if (selectedService != 'Tele Consultation' && selectedService != 'Others') ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.auto_awesome_rounded, size: 13, color: serviceThemeColor),
                            const SizedBox(width: 4),
                            const Text(
                              'Quick Suggestions:',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        // 2-Column Balanced Grid
                        for (int i = 0; i < activeChips.length; i += 2) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _buildSuggestionTile(
                                  label: activeChips[i],
                                  isSelected: customProblemCtrl.text == activeChips[i],
                                  themeColor: serviceThemeColor,
                                  onTap: () {
                                    setSheetState(() {
                                      customProblemCtrl.text = activeChips[i];
                                    });
                                  },
                                ),
                              ),
                              if (i + 1 < activeChips.length) ...[
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildSuggestionTile(
                                    label: activeChips[i + 1],
                                    isSelected: customProblemCtrl.text == activeChips[i + 1],
                                    themeColor: serviceThemeColor,
                                    onTap: () {
                                      setSheetState(() {
                                        customProblemCtrl.text = activeChips[i + 1];
                                      });
                                    },
                                  ),
                                ),
                              ] else
                                const Spacer(),
                            ],
                          ),
                          const SizedBox(height: 4.5),
                        ],
                        const SizedBox(height: 10),
                      ],

                      // SUBMIT BUTTON (All go to Coordinator!)
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton.icon(
                          icon: _busy
                              ? const SizedBox(width: 16, height: 16, child: AppProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Icon(Icons.send_rounded, color: Colors.white, size: 16),
                          label: Text(
                            _busy
                                ? 'SUBMITTING REQUEST...'
                                : selectedService == 'Tele Consultation'
                                    ? 'SUBMIT TELE CONSULTATION REQUEST'
                                    : selectedService == 'Others'
                                        ? 'SUBMIT OTHER SERVICE REQUEST'
                                        : 'SUBMIT ${selectedService.toUpperCase()} REQUEST',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: serviceThemeColor,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 2,
                          ),
                          onPressed: _busy
                              ? null
                              : () {
                                  if (_busy) return;
                                  Navigator.pop(sheetCtx);
                                  final problemText = customProblemCtrl.text.trim().isNotEmpty
                                      ? customProblemCtrl.text.trim()
                                      : (selectedService == 'Others'
                                          ? 'Other Medical / Elder Assistance'
                                          : (activeChips.isNotEmpty ? activeChips.first : 'General Consultation'));
                                  
                                  String finalNotes;
                                  if (selectedService == 'Others') {
                                    finalNotes = 'Service: Others | Requirement: $problemText';
                                  } else if (selectedService == 'Tele Consultation') {
                                    finalNotes = 'Service: Tele Consultation | Doctor Consult: Doctor Phone Consultation & Medical Advice';
                                  } else {
                                    finalNotes = 'Service: $selectedService | Hospital: $selectedHospName | Reason: $problemText';
                                  }
                                  final effectiveHospId = (selectedService == 'Others' || selectedService == 'Tele Consultation')
                                      ? null
                                      : selectedHospId;
                                  _createCaseWithDetails(effectiveHospId, selectedService, finalNotes);
                                },
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    }

    setState(() => _loadingOptions = false);
    try {
      if (isDesktop) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (sheetCtx) {
            return StatefulBuilder(
              builder: (ctx, setSheetState) {
                return Dialog(
                  backgroundColor: Colors.transparent,
                  insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  child: buildSheetContent(sheetCtx, setSheetState),
                );
              },
            );
          },
        );
      } else {
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          isDismissible: false,
          enableDrag: false,
          backgroundColor: Colors.transparent,
          builder: (sheetCtx) {
            return StatefulBuilder(
              builder: (ctx, setSheetState) {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: buildSheetContent(sheetCtx, setSheetState),
                );
              },
            );
          },
        );
      }
    } finally {
      if (mounted) {
        _hold.reset();
        setState(() {});
      }
    }
  }

  Widget _buildCategoryCard({
    required String number,
    required String badgeText,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3), width: 1.1),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Number pill
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                number,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Title & subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            color: color,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textDark,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: color.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.chevron_right_rounded, color: color, size: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionTile({
    required String label,
    required bool isSelected,
    required Color themeColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6.5),
          decoration: BoxDecoration(
            color: isSelected ? themeColor : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? themeColor : const Color(0xFFE2E8F0),
              width: isSelected ? 1.3 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: themeColor.withOpacity(0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.8,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? Colors.white : AppColors.navy,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 4),
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 13),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Request for Service',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            letterSpacing: 0.3,
          ),
        ),
      ),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 485),
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(),
                AnimatedBuilder(
                  animation: _hold,
                  builder: (context, _) {
                    final v = _hold.value;
                    final secsLeft = (3 - v * 3).ceil().clamp(1, 3);
                    final loading = _busy || _loadingOptions;
                    return Column(
                      children: [
                        Text(
                          _busy
                              ? 'Sending your request…'
                              : _loadingOptions
                                  ? 'Loading service options…'
                                  : v == 0
                                      ? (widget.initialService != null
                                          ? 'Hold button for 3 seconds to request ${widget.initialService}'
                                          : 'Hold button for 3 seconds to select service')
                                      : 'Opening ${widget.initialService ?? "service options"} in $secsLeft seconds…',
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _busy
                              ? 'Please wait while we send your request'
                              : _loadingOptions
                                  ? 'Please wait while we prepare your services'
                                  : v == 0
                                      ? 'Press & hold continuously to open request menu'
                                      : '$secsLeft seconds remaining',
                          style: TextStyle(
                            color: v == 0 ? Colors.white60 : AppColors.gold,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 34),
                        GestureDetector(
                          onTapDown: (_) => _startHold(),
                          onTapUp: (_) => _cancelHold(),
                          onTapCancel: _cancelHold,
                          child: SizedBox(
                            width: 240,
                            height: 240,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: 236,
                                  height: 236,
                                  child: AppProgressIndicator(
                                    key: const ValueKey('service-request-progress'),
                                    value: loading ? null : v,
                                    semanticsLabel: _busy
                                        ? 'Sending your request'
                                        : _loadingOptions
                                            ? 'Loading service options'
                                            : 'Hold to request a service',
                                    strokeWidth: 8,
                                    backgroundColor: Colors.white12,
                                    valueColor: const AlwaysStoppedAnimation(AppColors.gold),
                                  ),
                                ),
                                Container(
                                  width: 190,
                                  height: 190,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      colors: [AppColors.red, AppColors.redDark],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.red.withValues(alpha: .5),
                                        blurRadius: 34,
                                        spreadRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          loading
                                              ? (_busy ? 'SENDING' : 'LOADING')
                                              : widget.initialService != null
                                                  ? widget.initialService!.toUpperCase()
                                                  : 'REQUEST',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: widget.initialService != null && widget.initialService!.length > 10 ? 19 : 26,
                                            fontWeight: FontWeight.w800,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        Text(
                                          loading
                                              ? 'PLEASE WAIT'
                                              : v == 0 ? 'HOLD 3 SEC' : 'HOLDING… $secsLeft',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11.5,
                                            letterSpacing: 1.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const Spacer(),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ── Request Sent → live progress ──
class _RequestSentScreen extends StatefulWidget {
  final SosCase sosCase;
  const _RequestSentScreen({required this.sosCase});

  @override
  State<_RequestSentScreen> createState() => _RequestSentScreenState();
}

class _RequestSentScreenState extends State<_RequestSentScreen> {
  late final Widget _cachedCaseDetail = CaseDetailScreen(sosCase: widget.sosCase, embedded: true);
  bool _isCompleted = false;

  @override
  Widget build(BuildContext context) {
    final sosCase = widget.sosCase;
    final isTele = sosCase.serviceType == 'Tele Consultation';
    final isOthers = sosCase.serviceType == 'Others';
    final isOp = sosCase.serviceType == 'OP Service';
    final isIp = sosCase.serviceType == 'IP Service';

    Color headerBg;
    IconData headerIcon;
    String headerTitle;
    String headerSubtitle;

    if (isTele) {
      headerBg = const Color(0xFFD97706);
      headerIcon = Icons.phone_in_talk_rounded;
      headerTitle = 'Tele Consultation Requested!';
      headerSubtitle = 'An on-duty doctor will call your registered phone shortly.';
    } else if (isOthers) {
      headerBg = const Color(0xFF0D9488);
      headerIcon = Icons.medical_services_rounded;
      headerTitle = 'Service Request Sent!';
      headerSubtitle = 'Coordinator is reviewing your elder care request.';
    } else if (isOp) {
      headerBg = const Color(0xFF0284C7);
      headerIcon = Icons.local_hospital_rounded;
      headerTitle = 'OP Consultation Request Sent!';
      headerSubtitle = 'Coordinator is arranging your hospital consultation.';
    } else if (isIp) {
      headerBg = const Color(0xFF7E22CE);
      headerIcon = Icons.hotel_rounded;
      headerTitle = 'Inpatient Admission Request Sent!';
      headerSubtitle = 'Coordinator is coordinating with hospital admission desk.';
    } else {
      headerBg = AppColors.green;
      headerIcon = Icons.check_circle_rounded;
      headerTitle = 'Emergency Alert Sent!';
      headerSubtitle = 'Coordinator & emergency response team alerted immediately.';
    }

    final isDone = _isCompleted || ['closed', 'discharged', 'resolved', 'cancelled', 'completed'].contains(sosCase.status.toLowerCase());

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Column(
        children: [
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 26),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: headerBg,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: headerBg.withOpacity(0.45),
                          blurRadius: 18,
                          spreadRadius: 3,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Icon(headerIcon, color: Colors.white, size: 36),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    headerTitle,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    headerSubtitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Case ${sosCase.displayCaseNumber}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      ServiceTypeBadge(serviceType: sosCase.serviceType, isCompact: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: _cachedCaseDetail),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                      onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                      child: const Text('Back to Home'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
