import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../core/theme.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/case_edit_store.dart';

class EditRequestDialog extends StatefulWidget {
  final SosCase sosCase;
  final VoidCallback? onSaved;
  final bool isFullScreen;

  const EditRequestDialog({
    super.key,
    required this.sosCase,
    this.onSaved,
    this.isFullScreen = false,
  });

  static Future<SosCase?> show(
    BuildContext context, {
    required SosCase sosCase,
    VoidCallback? onSaved,
  }) {
    final isMobile = MediaQuery.of(context).size.width < 700;
    if (isMobile) {
      return Navigator.of(context).push<SosCase>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (ctx) => EditRequestDialog(
            sosCase: sosCase,
            onSaved: onSaved,
            isFullScreen: true,
          ),
        ),
      );
    }

    return showDialog<SosCase>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 780),
          child: EditRequestDialog(
            sosCase: sosCase,
            onSaved: onSaved,
            isFullScreen: false,
          ),
        ),
      ),
    );
  }

  @override
  State<EditRequestDialog> createState() => _EditRequestDialogState();
}

class _EditRequestDialogState extends State<EditRequestDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _notesCtrl;

  late String _beneficiaryName;
  late String _beneficiaryPhone;
  String? _beneficiaryCode;
  String _originalBenTag = '';
  String _originalCreatorTag = '';

  late String _selectedServiceType;
  String? _selectedHospitalId;
  late String _selectedStatus;
  String? _selectedStaffId;
  DateTime? _appointmentAt;

  List<Hospital> _hospitals = [];
  List<Map<String, dynamic>> _staffList = [];
  bool _loadingData = true;
  bool _isSaving = false;

  static const List<String> _serviceTypeOptions = [
    'Hospital OP Service',
    'Hospital IP Admission',
    'Emergency Assistance',
    'Doctor Tele-Consultation',
    'Other Care Assistance',
  ];

  static const List<Map<String, String>> _statusOptions = [
    {'value': 'triggered', 'label': 'Pending / New Request', 'desc': 'Awaiting staff allocation'},
    {'value': 'volunteer_assigned', 'label': 'Field Executive Assigned', 'desc': 'Assigned to executive'},
    {'value': 'ambulance_dispatched', 'label': 'Ambulance / Staff Dispatched', 'desc': 'On the way to patient'},
    {'value': 'received_by_volunteer', 'label': 'Beneficiary Received', 'desc': 'Staff has met the beneficiary'},
    {'value': 'reached_hospital', 'label': 'Reached Hospital', 'desc': 'Arrived at the healthcare facility'},
    {'value': 'under_treatment', 'label': 'Under Treatment', 'desc': 'Doctor consultation / care ongoing'},
    {'value': 'discharged', 'label': 'Discharged', 'desc': 'Medical procedure completed'},
    {'value': 'resolved', 'label': 'Completed / Closed', 'desc': 'Request fulfilled and verified'},
    {'value': 'cancelled', 'label': 'Cancelled', 'desc': 'Request cancelled'},
  ];

  @override
  void initState() {
    super.initState();
    final c = widget.sosCase;

    // 1. Beneficiary details - locked and permanent
    _beneficiaryName = c.beneficiaryName;
    _beneficiaryPhone = c.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    _beneficiaryCode = (c.raw['beneficiary_code'] ?? c.raw['code'])?.toString();

    // Preserve existing tags
    String rawNotes = c.notes ?? '';
    final benMatch = RegExp(r'⟦BEN\|.*?⟧').firstMatch(rawNotes);
    if (benMatch != null) {
      _originalBenTag = benMatch.group(0)!;
      if (_beneficiaryName == 'Beneficiary Member' || _beneficiaryName == 'Senior Beneficiary') {
        final parts = _originalBenTag.replaceAll('⟦BEN|', '').replaceAll('⟧', '').split('|');
        if (parts.isNotEmpty && parts[0].trim().isNotEmpty) {
          _beneficiaryName = parts[0].trim();
        }
        if (parts.length > 1 && parts[1].trim().isNotEmpty && _beneficiaryPhone.isEmpty) {
          _beneficiaryPhone = parts[1].trim();
        }
      }
    }

    final creatorMatch = RegExp(r'⟦CREATOR\|.*?⟧').firstMatch(rawNotes);
    if (creatorMatch != null) {
      _originalCreatorTag = creatorMatch.group(0)!;
    }

    if (rawNotes.contains('⟦BEN|')) {
      rawNotes = rawNotes.replaceAll(RegExp(r'⟦BEN\|.*?⟧'), '').trim();
    }
    if (rawNotes.contains('⟦CREATOR|')) {
      rawNotes = rawNotes.replaceAll(RegExp(r'⟦CREATOR\|.*?⟧'), '').trim();
    }
    _notesCtrl = TextEditingController(text: rawNotes);

    // 2. Initialize Service Type
    final rawSt = c.serviceType.toLowerCase();
    if (rawSt.contains('op')) {
      _selectedServiceType = 'Hospital OP Service';
    } else if (rawSt.contains('ip')) {
      _selectedServiceType = 'Hospital IP Admission';
    } else if (rawSt.contains('emergency') || rawSt.contains('sos')) {
      _selectedServiceType = 'Emergency Assistance';
    } else if (rawSt.contains('tele')) {
      _selectedServiceType = 'Doctor Tele-Consultation';
    } else if (rawSt.contains('other')) {
      _selectedServiceType = 'Other Care Assistance';
    } else {
      _selectedServiceType = 'Hospital OP Service';
    }

    // 3. Initialize Hospital, Status, Staff, Appointment
    _selectedHospitalId = c.hospitalId;
    _selectedStatus = c.status;
    _selectedStaffId = (c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty)
        ? c.assignedVolunteerId
        : null;
    _appointmentAt = c.appointmentAt;

    _loadData();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final hosps = await DataService.hospitals();
      final Map<String, Hospital> cleanHospMap = {};
      for (final h in hosps) {
        if (!cleanHospMap.containsKey(h.name)) {
          cleanHospMap[h.name] = h;
        }
      }
      final cleanHospitals = cleanHospMap.values.toList();

      // Look up canonical beneficiary info from profiles & beneficiaries
      final benId = widget.sosCase.beneficiaryId;
      if (benId.isNotEmpty && !benId.startsWith('dummy_')) {
        try {
          final pRow = await supa.from('profiles').select('full_name, phone').eq('id', benId).maybeSingle();
          if (pRow != null) {
            final pName = (pRow['full_name'] ?? '').toString().trim();
            final pPhone = (pRow['phone'] ?? '').toString().trim().replaceAll(RegExp(r'\D'), '');
            if (pName.isNotEmpty && (_beneficiaryName == 'Beneficiary Member' || _beneficiaryName == 'Senior Beneficiary' || _beneficiaryName.isEmpty)) {
              _beneficiaryName = pName;
            }
            if (pPhone.isNotEmpty && _beneficiaryPhone.isEmpty) {
              _beneficiaryPhone = pPhone;
            }
          }
          final bRow = await supa.from('beneficiaries').select('beneficiary_code').eq('id', benId).maybeSingle();
          if (bRow != null && bRow['beneficiary_code'] != null) {
            final codeVal = bRow['beneficiary_code'].toString().trim();
            if (codeVal.isNotEmpty) _beneficiaryCode = codeVal;
          }
        } catch (e) {
          debugPrint('Beneficiary detail fetch note: $e');
        }
      }

      // Load active staff (Field Executives and Volunteers)
      List<Map<String, dynamic>> staff = [];
      try {
        final rows = await supa
            .from('profiles')
            .select('id, full_name, phone, role, volunteer_type, hospital_id')
            .order('full_name')
            .limit(100);
        if (rows is List) {
          for (final r in rows) {
            if (r is Map) {
              final role = (r['role'] ?? '').toString().toLowerCase();
              final vType = (r['volunteer_type'] ?? '').toString().toLowerCase();
              if (role == 'field_executive' ||
                  role == 'field_exec' ||
                  role == 'volunteer' ||
                  role.contains('exec') ||
                  vType == 'salaried') {
                staff.add(Map<String, dynamic>.from(r));
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Staff fetch note: $e');
      }

      if (mounted) {
        setState(() {
          _hospitals = cleanHospitals;
          _staffList = staff;
          _loadingData = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading Edit Request dialog data: $e');
      if (mounted) setState(() => _loadingData = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _appointmentAt ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.navy,
            onPrimary: Colors.white,
            onSurface: AppColors.navy,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      final currentHour = _appointmentAt?.hour ?? 10;
      final currentMinute = _appointmentAt?.minute ?? 0;
      setState(() {
        _appointmentAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          currentHour,
          currentMinute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final initial = TimeOfDay.fromDateTime(_appointmentAt ?? DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.navy,
            onPrimary: Colors.white,
            onSurface: AppColors.navy,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      final baseDate = _appointmentAt ?? DateTime.now();
      setState(() {
        _appointmentAt = DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    final cleanNotes = _notesCtrl.text.trim();

    setState(() => _isSaving = true);

    try {
      // 1. Prepare effective notes with existing embedded metadata tags preserved
      String effectiveNotes = cleanNotes;
      if (_originalBenTag.isNotEmpty && !effectiveNotes.contains('⟦BEN|')) {
        effectiveNotes = '$effectiveNotes $_originalBenTag'.trim();
      }
      if (_originalCreatorTag.isNotEmpty && !effectiveNotes.contains('⟦CREATOR|')) {
        effectiveNotes = '$effectiveNotes $_originalCreatorTag'.trim();
      }

      // 2. Prepare case changes map
      final isTele = _selectedServiceType.contains('Tele');
      final isOther = _selectedServiceType.contains('Other');
      final effectiveHospId = (isTele || isOther) ? null : _selectedHospitalId;

      final finalStaffId = (_selectedStaffId != null && _selectedStaffId!.isNotEmpty && _selectedStaffId != 'none')
          ? _selectedStaffId
          : null;
      Map<String, dynamic>? selectedStaffObj;
      if (finalStaffId != null) {
        final matches = _staffList.where((s) => s['id'] == finalStaffId);
        if (matches.isNotEmpty) selectedStaffObj = matches.first;
      }
      final staffName = selectedStaffObj?['name']?.toString();
      final staffPhone = selectedStaffObj?['phone']?.toString();
      if (finalStaffId != null && staffName != null && !effectiveNotes.contains('Assigned to')) {
        final phoneTag = (staffPhone != null && staffPhone.isNotEmpty) ? ' (Ph: $staffPhone)' : '';
        effectiveNotes = '$effectiveNotes · Assigned to $staffName$phoneTag';
      }

      final changes = <String, dynamic>{
        'status': _selectedStatus,
        'hospital_id': effectiveHospId,
        'service_type': _selectedServiceType,
        'notes': effectiveNotes,
        'appointment_at': _appointmentAt?.toUtc().toIso8601String(),
        'assigned_volunteer_id': finalStaffId,
      };

      // 3. Save updates to database via CaseEditStore
      final savedRow = await CaseEditStore.save(widget.sosCase.id, changes);
      if (finalStaffId != null) {
        savedRow['assigned_staff_name'] = staffName;
        savedRow['assigned_staff_phone'] = staffPhone;
        savedRow['assigned_volunteer_id'] = finalStaffId;
      } else {
        savedRow['assigned_staff_name'] = null;
        savedRow['assigned_staff_phone'] = null;
        savedRow['assigned_volunteer_id'] = null;
      }
      savedRow['service_type'] = _selectedServiceType;
      final updatedCase = SosCase.fromJson(savedRow);

      // (Care Request edits must NEVER mutate beneficiary profiles! Profiles table remains untouched)

      // 4. Audit timeline entry
      try {
        await SosService.addUpdate(
          widget.sosCase.id,
          _selectedStatus,
          note: 'Request updated by Coordinator: status=$_selectedStatus, service=$_selectedServiceType',
          updateCaseStatus: false,
        );
      } catch (_) {}

      // 6. Refresh state
      Api.invalidateCache();
      await SosService.refreshLiveQueueNow();
      widget.onSaved?.call();

      if (mounted) {
        Navigator.pop(context, updatedCase);
        AppPopup.showSuccess(
          context,
          title: 'Request Updated',
          message: '✓ Request ${widget.sosCase.displayCaseNumber} updated successfully!',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.red,
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Failed to update request: ${e.toString().replaceAll('Exception:', '').replaceAll('StateError:', '')}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.sosCase;
    final isTele = _selectedServiceType.contains('Tele');
    final isOther = _selectedServiceType.contains('Other');

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 1,
        title: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: AppColors.gold, size: 22),
            const SizedBox(width: 8),
            const Text(
              'Edit Care Request',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.18),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white30, width: 0.8),
              ),
              child: Text(
                c.displayCaseNumber,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded, color: Colors.white70),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: _loadingData
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  // ── SECTION 1: BENEFICIARY INFORMATION (LOCKED / READ-ONLY) ──
                  _buildSectionHeader(
                    icon: Icons.person_rounded,
                    title: '1. Beneficiary Information',
                    subtitle: 'Linked beneficiary record for this care request',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 12, color: Color(0xFF64748B)),
                          SizedBox(width: 4),
                          Text(
                            'FIXED',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF475569),
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: AppColors.navy.withOpacity(0.08),
                              child: Text(
                                _beneficiaryName.isNotEmpty ? _beneficiaryName[0].toUpperCase() : 'B',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.navy,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _beneficiaryName.isNotEmpty ? _beneficiaryName : 'Beneficiary Member',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        _beneficiaryPhone.isNotEmpty ? Icons.phone_rounded : Icons.phone_disabled_rounded,
                                        size: 13,
                                        color: _beneficiaryPhone.isNotEmpty ? AppColors.green : AppColors.textGrey,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _beneficiaryPhone.isNotEmpty
                                            ? '+91 $_beneficiaryPhone'
                                            : 'No mobile registered',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _beneficiaryPhone.isNotEmpty ? const Color(0xFF334155) : AppColors.textGrey,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_beneficiaryCode != null && _beneficiaryCode!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.gold.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.gold.withOpacity(0.4)),
                                ),
                                child: Text(
                                  _beneficiaryCode!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.navy),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'This Care Request is permanently bound to this beneficiary record ${c.beneficiaryId.isNotEmpty ? "(${c.beneficiaryId})" : ""}. You can adjust request parameters below.',
                                  style: const TextStyle(fontSize: 11, color: AppColors.textGrey, height: 1.3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── SECTION 2: SERVICE TYPE & HOSPITAL ──
                  _buildSectionHeader(
                    icon: Icons.medical_services_rounded,
                    title: '2. Service Type & Hospital',
                    subtitle: 'Designate the care category and target medical facility',
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          value: _selectedServiceType,
                          decoration: _inputDecoration(
                            label: 'Care Service Category *',
                            icon: Icons.category_outlined,
                          ),
                          items: _serviceTypeOptions
                              .map((st) => DropdownMenuItem(
                                    value: st,
                                    child: Text(st, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedServiceType = val);
                            }
                          },
                        ),
                        if (!isTele && !isOther) ...[
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            value: _hospitals.any((h) => h.id == _selectedHospitalId)
                                ? _selectedHospitalId
                                : (_hospitals.isNotEmpty ? _hospitals.first.id : null),
                            decoration: _inputDecoration(
                              label: 'Partner Hospital *',
                              icon: Icons.local_hospital_rounded,
                            ),
                            items: _hospitals
                                .map((h) => DropdownMenuItem(
                                      value: h.id,
                                      child: Text(
                                        '${h.name} (${h.area})',
                                        style: const TextStyle(fontSize: 12.5),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              setState(() => _selectedHospitalId = val);
                            },
                          ),
                        ] else ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.navy.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline, size: 14, color: AppColors.navy),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    isTele
                                        ? 'Tele-consultation requests are conducted online by doctors.'
                                        : 'General care requests do not require physical hospital allocation.',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.navy),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── SECTION 3: APPOINTMENT DATE & TIME ──
                  _buildSectionHeader(
                    icon: Icons.calendar_month_rounded,
                    title: '3. Appointment Scheduling',
                    subtitle: 'Scheduled date and arrival time at the hospital',
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: _appointmentAt != null ? const Color(0xFFEFF6FF) : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _appointmentAt != null ? const Color(0xFF93C5FD) : Colors.grey.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 18,
                                color: _appointmentAt != null ? const Color(0xFF1D4ED8) : AppColors.textGrey,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _appointmentAt != null
                                      ? DateFormat('EEEE, dd MMMM yyyy · hh:mm a').format(_appointmentAt!)
                                      : 'No appointment date scheduled (Immediate / As-Needed)',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: _appointmentAt != null ? FontWeight.w700 : FontWeight.w500,
                                    color: _appointmentAt != null ? const Color(0xFF1E3A8A) : AppColors.textGrey,
                                  ),
                                ),
                              ),
                              if (_appointmentAt != null)
                                IconButton(
                                  tooltip: 'Clear Appointment',
                                  icon: const Icon(Icons.cancel_outlined, size: 18, color: AppColors.red),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () => setState(() => _appointmentAt = null),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.navy,
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.calendar_today_rounded, size: 14),
                                label: const Text('Change Date', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: _pickDate,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.navy,
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.schedule_rounded, size: 14),
                                label: const Text('Change Time', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                onPressed: _pickTime,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── SECTION 4: FIELD EXECUTIVE ALLOCATION ──
                  _buildSectionHeader(
                    icon: Icons.person_pin_circle_rounded,
                    title: '4. Staff Allocation',
                    subtitle: 'Assign or reassign an active Field Executive or Volunteer',
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(),
                    child: DropdownButtonFormField<String?>(
                      value: _selectedStaffId,
                      decoration: _inputDecoration(
                        label: 'Assigned Executive / Volunteer',
                        icon: Icons.assignment_ind_rounded,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            '-- (Unassigned / Available in Pool) --',
                            style: TextStyle(fontSize: 12.5, color: AppColors.textGrey, fontStyle: FontStyle.italic),
                          ),
                        ),
                        ..._staffList.map((s) {
                          final id = (s['id'] ?? '').toString();
                          final name = (s['full_name'] ?? 'Staff').toString();
                          final phone = (s['phone'] ?? '').toString();
                          final role = (s['role'] ?? '').toString();
                          final vType = (s['volunteer_type'] ?? '').toString();
                          final isExec = role == 'field_executive' || role == 'field_exec' || vType == 'salaried';
                          final title = isExec ? 'Field Executive' : 'Volunteer';
                          return DropdownMenuItem<String?>(
                            value: id,
                            child: Text(
                              '$name ($title · $phone)',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                      ],
                      onChanged: (val) {
                        setState(() {
                          _selectedStaffId = val;
                          // If assigning someone from unassigned status, auto-suggest volunteer_assigned
                          if (val != null && _selectedStatus == 'triggered') {
                            _selectedStatus = 'volunteer_assigned';
                          }
                        });
                      },
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── SECTION 5: REQUEST STATUS & NOTES ──
                  _buildSectionHeader(
                    icon: Icons.track_changes_rounded,
                    title: '5. Request Status & Instructions',
                    subtitle: 'Current operational stage and medical requirements',
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          value: _selectedStatus,
                          decoration: _inputDecoration(
                            label: 'Request Operational Stage *',
                            icon: Icons.sync_rounded,
                          ),
                          items: _statusOptions
                              .map((opt) => DropdownMenuItem(
                                    value: opt['value']!,
                                    child: Row(
                                      children: [
                                        _statusIndicator(opt['value']!),
                                        const SizedBox(width: 8),
                                        Text(
                                          opt['label']!,
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedStatus = val);
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _notesCtrl,
                          maxLines: 3,
                          decoration: _inputDecoration(
                            label: 'Care Instructions / Symptoms / Notes',
                            icon: Icons.note_alt_outlined,
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ── SECTION 6: ACTIONS FOOTER ──
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textGrey,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _isSaving ? null : () => Navigator.pop(context),
                          child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.navy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 2,
                          ),
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.check_circle_rounded, color: AppColors.gold, size: 18),
                          label: Text(
                            _isSaving ? 'Saving Changes...' : 'Save Request Changes',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          onPressed: _isSaving ? null : _saveChanges,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.navy.withOpacity(0.08),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, color: AppColors.navy, size: 16),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.02),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? counterText,
    bool alignLabelWithHint = false,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 17, color: AppColors.navy),
      counterText: counterText,
      alignLabelWithHint: alignLabelWithHint,
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFFBFBFB),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppColors.navy, width: 1.5),
      ),
      labelStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
    );
  }

  Widget _statusIndicator(String st) {
    Color color;
    switch (st) {
      case 'triggered':
        color = const Color(0xFFEAB308);
        break;
      case 'volunteer_assigned':
        color = const Color(0xFF3B82F6);
        break;
      case 'ambulance_dispatched':
        color = const Color(0xFFF97316);
        break;
      case 'received_by_volunteer':
      case 'reached_hospital':
      case 'under_treatment':
        color = const Color(0xFF8B5CF6);
        break;
      case 'discharged':
      case 'resolved':
        color = const Color(0xFF16A34A);
        break;
      case 'cancelled':
        color = const Color(0xFFEF4444);
        break;
      default:
        color = AppColors.navy;
    }
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}
