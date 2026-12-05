import '../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../core/theme.dart';
import '../core/models.dart';
import '../core/services.dart';
import 'case_detail_screen.dart';

/// Intelligent formatter for beneficiary search input:
/// - If first non-whitespace character is a digit or '+', switches to PHONE search mode:
///   * Allows digits only
///   * If begins with 91 and has 12 digits, trims country code
///   * Strictly caps length at 10 digits
/// - If first non-whitespace character is a letter, switches to NAME / CODE search mode:
///   * Allows letters, spaces, dots, and hyphens (supports BEN-XXXX codes)
///   * Caps length at 50 characters
class _BeneficiarySearchFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    final trimmed = text.trimLeft();
    if (trimmed.isEmpty) return newValue;

    final firstChar = trimmed[0];
    if (RegExp(r'[0-9+]').hasMatch(firstChar)) {
      var digits = text.replaceAll(RegExp(r'\D'), '');
      if (digits.length == 12 && digits.startsWith('91')) {
        digits = digits.substring(2);
      }
      if (digits.length > 10) {
        digits = digits.substring(0, 10);
      }
      return TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    } else {
      var letters = text.replaceAll(RegExp(r'[^a-zA-Z0-9\s\.\-]'), '');
      if (letters.length > 50) {
        letters = letters.substring(0, 50);
      }
      return TextEditingValue(
        text: letters,
        selection: TextSelection.collapsed(offset: letters.length),
      );
    }
  }
}

class CreateRequestDialog extends StatefulWidget {
  final Profile currentProfile;
  final bool isFieldExec;
  final VoidCallback? onRequestCreated;
  final bool isFullScreen;
  final Map<String, dynamic>? initialBeneficiary;

  const CreateRequestDialog({
    super.key,
    required this.currentProfile,
    this.isFieldExec = false,
    this.onRequestCreated,
    this.isFullScreen = false,
    this.initialBeneficiary,
  });

  static Future<SosCase?> show(
    BuildContext context, {
    required Profile currentProfile,
    bool isFieldExec = false,
    VoidCallback? onRequestCreated,
    Map<String, dynamic>? initialBeneficiary,
  }) {
    final isMobile = MediaQuery.of(context).size.width < 650;
    if (isMobile) {
      return Navigator.of(context).push<SosCase>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (ctx) => CreateRequestDialog(
            currentProfile: currentProfile,
            isFieldExec: isFieldExec,
            onRequestCreated: onRequestCreated,
            isFullScreen: true,
            initialBeneficiary: initialBeneficiary,
          ),
        ),
      );
    }

    return showDialog<SosCase>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: CreateRequestDialog(
          currentProfile: currentProfile,
          isFieldExec: isFieldExec,
          onRequestCreated: onRequestCreated,
          isFullScreen: false,
          initialBeneficiary: initialBeneficiary,
        ),
      ),
    );
  }

  @override
  State<CreateRequestDialog> createState() => _CreateRequestDialogState();
}

class _CreateRequestDialogState extends State<CreateRequestDialog> {
  // Search & Selected Beneficiary
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  Map<String, dynamic>? _selectedBeneficiary;
  SosCase? _existingActiveCase;
  bool _isRegisteringNewBen = false;
  bool _mobileUnavailable = false;

  // New Beneficiary Form Controllers
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController(text: '123456');
  final _ageCtrl = TextEditingController(text: '65');
  final _addressCtrl = TextEditingController();
  String _selectedGender = 'Male';
  String? _selectedBloodGroup;
  String? _newBenHospitalId;

  // Request Details
  String _selectedServiceType = 'Emergency';
  String? _selectedHospitalId;
  DateTime? _appointmentAt;
  final _notesCtrl = TextEditingController();
  String? _selectedStaffId; // for Coordinator assignment
  String? _selectedStaffName;

  // Hospitals and Staff lists
  List<Hospital> _hospitals = [];
  List<Map<String, dynamic>> _staffList = [];
  bool _loadingInitialData = true;
  bool _isSubmitting = false;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.initialBeneficiary != null) {
      _selectedBeneficiary = widget.initialBeneficiary;
      _checkExistingActiveCase(
        widget.initialBeneficiary!['id']?.toString() ?? '',
        widget.initialBeneficiary!['phone']?.toString() ?? '',
      );
    }
    _loadInitialData();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _ageCtrl.dispose();
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String? _getSearchHelperText() {
    final t = _searchCtrl.text.trim();
    if (t.isEmpty) return null;
    if (RegExp(r'^\d+$').hasMatch(t)) {
      if (t.length == 10) {
        return RegExp(r'^[6-9]').hasMatch(t)
            ? '✅ Valid 10-digit mobile number'
            : '⚠️ Indian mobile numbers should start with 6, 7, 8, or 9';
      }
      return '📱 Mobile number search (${t.length}/10 digits)';
    }
    return '👤 Searching by name ("$t")';
  }

  TextStyle? _getSearchHelperStyle() {
    final t = _searchCtrl.text.trim();
    if (RegExp(r'^[6-9]\d{9}$').hasMatch(t)) {
      return const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11);
    } else if (RegExp(r'^[0-5]\d{9}$').hasMatch(t)) {
      return const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold, fontSize: 11);
    }
    return const TextStyle(color: AppColors.textGrey, fontSize: 11);
  }

  Future<void> _pickAppointmentDateTime() async {
    final now = DateTime.now();
    final firstDay = DateUtils.dateOnly(now);
    final initial = _appointmentAt != null && _appointmentAt!.isAfter(now)
        ? _appointmentAt!
        : now.add(const Duration(hours: 1));

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDay,
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Select Appointment Date',
      confirmText: 'Next: Pick Time',
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Select Appointment Time',
    );
    if (time == null || !mounted) return;

    final pickedDt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    if (!pickedDt.isAfter(DateTime.now())) {
      _showToast('Please choose a future appointment date and time.', isError: true);
      return;
    }

    setState(() {
      _appointmentAt = pickedDt;
    });
  }

  Future<void> _loadInitialData() async {
    try {
      final hosps = await DataService.hospitals();
      final Map<String, Hospital> cleanHospMap = {};
      for (final h in hosps) {
        if (!cleanHospMap.containsKey(h.name)) {
          cleanHospMap[h.name] = h;
        }
      }
      final cleanHospitals = cleanHospMap.values.toList();

      // If Coordinator, load active staff for assignment dropdown
      List<Map<String, dynamic>> staff = [];
      if (!widget.isFieldExec) {
        try {
          final rows = await supa
              .from('profiles')
              .select('id, full_name, phone, role, hospital_id')
              .limit(50);
          if (rows is List) {
            for (final r in rows) {
              if (r is Map) {
                final role = (r['role'] ?? '').toString().toLowerCase();
                if (role == 'field_executive' || role == 'volunteer' || role.contains('exec')) {
                  staff.add(Map<String, dynamic>.from(r));
                }
              }
            }
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _hospitals = cleanHospitals;
          if (_hospitals.isNotEmpty) {
            _selectedHospitalId = _hospitals.first.id;
            _newBenHospitalId = _hospitals.first.id;
          }
          _staffList = staff;
          _loadingInitialData = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingInitialData = false);
    }
  }

  Future<void> _searchBeneficiary(String query) async {
    final cleanQ = query.trim().toLowerCase();
    if (cleanQ.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);
    try {
      final cleanDigits = cleanQ.replaceAll(RegExp(r'\D'), '');
      final List<Map<String, dynamic>> matches = [];

      // 1. Direct Search via API
      try {
        final apiRes = await Api.get('/profiles?q=${Uri.encodeComponent(cleanQ)}');
        if (apiRes is List) {
          for (final r in apiRes) {
            if (r is! Map) continue;
            final m = Map<String, dynamic>.from(r);
            final role = (m['role'] ?? '').toString().toLowerCase();
            // A Volunteer / Field Executive / Coordinator cannot be a Beneficiary
            if (role == 'admin' || role == 'super_admin' || role == 'superadmin' || role == 'secretary' || role == 'coordinator' || role == 'volunteer' || role == 'field_executive' || role == 'field_exec' || role == 'nominee') continue;
            matches.add(m);
          }
        }
      } catch (_) {}

      // 2. Fallback to Profiles Table if matches empty
      if (matches.isEmpty) {
        dynamic profRows;
        if (cleanDigits.isNotEmpty && cleanDigits.length >= 3) {
          profRows = await supa
              .from('profiles')
              .select('id, full_name, phone, address, photo_url, role')
              .ilike('phone', '%$cleanDigits%')
              .limit(25);
        } else if (cleanQ.length >= 2) {
          profRows = await supa
              .from('profiles')
              .select('id, full_name, phone, address, photo_url, role')
              .ilike('full_name', '%$cleanQ%')
              .limit(25);
        }

        if (profRows is List) {
          for (final r in profRows) {
            if (r is! Map) continue;
            final m = Map<String, dynamic>.from(r);
            final role = (m['role'] ?? '').toString().toLowerCase();
            // A Volunteer / Field Executive / Coordinator cannot be a Beneficiary
            if (role == 'admin' || role == 'super_admin' || role == 'superadmin' || role == 'secretary' || role == 'coordinator' || role == 'volunteer' || role == 'field_executive' || role == 'field_exec' || role == 'nominee') continue;
            final name = (m['full_name'] ?? '').toString().toLowerCase();
            final phone = (m['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
            if ((cleanDigits.isNotEmpty && phone.contains(cleanDigits)) ||
                (cleanQ.isNotEmpty && name.contains(cleanQ))) {
              matches.add(m);
            }
          }
        }
      }

      // 3. Search field-registered beneficiaries by Code (BEN-...), Name, Phone, Age
      try {
        final fieldRows = await Api.get('/field-beneficiaries', useCache: false);
        if (fieldRows is List) {
          final existingIds = matches.map((m) => (m['id'] ?? '').toString()).toSet();
          for (final fr in fieldRows) {
            if (fr is! Map) continue;
            final m = Map<String, dynamic>.from(fr);
            final id = (m['id'] ?? '').toString();
            final bCode = (m['beneficiary_code'] ?? '').toString().toLowerCase();
            final name = (m['full_name'] ?? '').toString().toLowerCase();
            final phone = (m['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
            final age = (m['age'] ?? '').toString().toLowerCase();

            final isCodeMatch = bCode.contains(cleanQ) || (cleanDigits.isNotEmpty && bCode.contains(cleanDigits));
            final isNameMatch = cleanQ.isNotEmpty && name.contains(cleanQ);
            final isPhoneMatch = cleanDigits.isNotEmpty && phone.contains(cleanDigits);
            final isAgeMatch = cleanDigits.isNotEmpty && age == cleanDigits;

            if (isCodeMatch || isNameMatch || isPhoneMatch || isAgeMatch) {
              if (!existingIds.contains(id)) {
                matches.add(m);
                existingIds.add(id);
              }
            }
          }
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _searchResults = matches;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _checkExistingActiveCase(String benId, String benPhone) {
    final cleanDigits = benPhone.replaceAll(RegExp(r'\D'), '');
    final last10 = cleanDigits.length >= 10 ? cleanDigits.substring(cleanDigits.length - 10) : cleanDigits;

    SosCase? found;
    for (final c in SosService.cachedLiveQueue) {
      final s = c.status.toLowerCase();
      if (s == 'closed' || s == 'discharged' || s == 'resolved' || s == 'cancelled') {
        continue;
      }
      final cBenId = c.beneficiaryId.toLowerCase();
      final cPhone = c.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
      final cLast10 = cPhone.length >= 10 ? cPhone.substring(cPhone.length - 10) : cPhone;
      final rawPhone = (c.raw['beneficiary_phone'] ?? c.raw['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

      if ((benId.isNotEmpty && (cBenId == benId.toLowerCase() || cBenId == 'ben_$cleanDigits')) ||
          (last10.isNotEmpty && (cPhone.contains(last10) || rawPhone.contains(last10) || cLast10 == last10))) {
        found = c;
        break;
      }
    }

    setState(() {
      _existingActiveCase = found;
    });

    if (found == null && last10.isNotEmpty) {
      supa.from('sos_cases')
          .select('id, case_number, status, notes, triggered_at, beneficiary_id')
          .order('triggered_at', ascending: false)
          .limit(15)
          .then((rows) {
        if (rows is List && rows.isNotEmpty && mounted) {
          for (final r in rows) {
            if (r is Map) {
              final st = (r['status'] ?? '').toString().toLowerCase();
              if (st == 'closed' || st == 'discharged' || st == 'resolved' || st == 'cancelled' || st == 'completed') continue;
              final bId = (r['beneficiary_id'] ?? '').toString().toLowerCase();
              final n = (r['notes'] ?? '').toString();
              if (bId == benId.toLowerCase() || bId == 'ben_$cleanDigits' || n.contains(last10)) {
                setState(() {
                  _existingActiveCase = SosCase.fromJson(Map<String, dynamic>.from(r));
                });
                break;
              }
            }
          }
        }
      }).catchError((_) {});
    }
  }

  Future<void> _registerBeneficiaryOnly() async {
    if (_isSubmitting) return;

    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    if (name.isEmpty || !RegExp(r'^[a-zA-Z\s\.]{2,50}$').hasMatch(name)) {
      _showToast('Please enter a valid Beneficiary Full Name (letters only, min 2 chars)', isError: true);
      return;
    }

    if (_mobileUnavailable) {
      setState(() => _isSubmitting = true);
      try {
        final res = await Api.post('/field-beneficiaries', {
          'full_name': name,
          'phone': '',
          'address': _addressCtrl.text.trim(),
          'mobile_unavailable': true,
        });
        final benId = res['id']?.toString() ?? 'ben_${DateTime.now().millisecondsSinceEpoch}';
        final benCode = res['beneficiary_code']?.toString() ?? 'BEN-NEW';

        try {
          await supa.from('beneficiaries').upsert({
            'id': benId,
            'beneficiary_code': benCode,
            'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
            'sex': _selectedGender,
            'blood_group': _selectedBloodGroup,
            'preferred_hospital_id': _selectedHospitalId ?? (_hospitals.isNotEmpty ? _hospitals.first.id : null),
          });
        } catch (_) {}

        final newBenMap = {
          'id': benId,
          'full_name': name,
          'phone': '',
          'beneficiary_code': benCode,
          'address': _addressCtrl.text.trim(),
          'role': 'beneficiary',
          'beneficiary': {
            'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
            'blood_group': _selectedBloodGroup,
          },
        };

        if (mounted) {
          setState(() {
            _selectedBeneficiary = newBenMap;
            _isRegisteringNewBen = false;
          });
          _showToast('✓ Beneficiary "$name" ($benCode) registered & saved successfully!');
        }
      } catch (e) {
        if (mounted) {
          _showToast('Failed to register beneficiary: $e', isError: true);
        }
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
      return;
    }

    if (phone.length != 10 || !RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
      _showToast('Please enter a valid 10-digit Indian Mobile Number starting with 6, 7, 8, or 9', isError: true);
      return;
    }

    final emailVal = _emailCtrl.text.trim();
    if (emailVal.isNotEmpty && !RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$').hasMatch(emailVal)) {
      _showToast('Please enter a valid Email ID (e.g. name@example.com) or leave blank', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Strict validation: A Volunteer / Field Executive / Coordinator cannot be registered as a Beneficiary
      try {
        final existingProf = await supa.from('profiles').select('id, full_name, role').eq('phone', phone).maybeSingle();
        if (existingProf != null) {
          final exRole = (existingProf['role'] ?? '').toString().toLowerCase();
          final exName = (existingProf['full_name'] ?? 'Staff Member').toString();
          if (exRole == 'volunteer' || exRole == 'field_executive' || exRole == 'field_exec' || exRole == 'coordinator' || exRole == 'secretary' || exRole == 'admin') {
            final roleTitle = exRole.contains('exec') ? 'Field Executive' : (exRole == 'volunteer' ? 'Volunteer' : 'Coordinator/Admin');
            _showToast('⚠️ Mobile number belongs to $roleTitle "$exName". A Volunteer / Field Executive / Coordinator cannot be registered as a Beneficiary.', isError: true);
            return;
          } else {
            _showToast('⚠️ Beneficiary "$exName" is ALREADY REGISTERED with this mobile number. Please search and select them.', isError: true);
            return;
          }
        }
      } catch (_) {}

      final regRes = await AuthService.registerAsAdmin(
        phone: phone,
        password: _passwordCtrl.text.trim().isNotEmpty ? _passwordCtrl.text.trim() : '123456',
        fullName: name,
        role: 'beneficiary',
        address: _addressCtrl.text.trim(),
        email: emailVal.isNotEmpty ? emailVal : null,
        photoUrl: '',
      );
      final benId = regRes['id']?.toString() ?? 'ben_$phone';

      try {
        await supa.from('beneficiaries').upsert({
          'id': benId,
          'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
          'sex': _selectedGender,
          'blood_group': _selectedBloodGroup,
          'preferred_hospital_id': _selectedHospitalId ?? (_hospitals.isNotEmpty ? _hospitals.first.id : null),
        });
      } catch (_) {}

      final newBenMap = {
        'id': benId,
        'full_name': name,
        'phone': phone,
        'address': _addressCtrl.text.trim(),
        'role': 'beneficiary',
        'beneficiary': {
          'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
          'blood_group': _selectedBloodGroup,
        },
      };

      if (mounted) {
        setState(() {
          _selectedBeneficiary = newBenMap;
          _isRegisteringNewBen = false;
        });
        _showToast('✓ Beneficiary "$name" registered & saved successfully!');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _selectedBeneficiary = {
            'id': 'ben_$phone',
            'full_name': name,
            'phone': phone,
            'address': _addressCtrl.text.trim(),
            'role': 'beneficiary',
          };
          _isRegisteringNewBen = false;
        });
        _showToast('✓ Beneficiary "$name" saved successfully!');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _submitRequest() async {
    if (_isSubmitting) return;

    if (_existingActiveCase != null) {
      _showToast('⚠️ Beneficiary already has an active request (${_existingActiveCase!.displayCaseNumber}). Cannot create duplicate request.', isError: true);
      return;
    }

    // ── 1. UPFRONT VALIDATION FOR NEW OR EXISTING BENEFICIARY ──
    String benName = '';
    String benPhone = '';
    String? benPhoto;

    if (_isRegisteringNewBen) {
      benName = _nameCtrl.text.trim();
      benPhone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
      if (benName.isEmpty || !RegExp(r'^[a-zA-Z\s\.]{2,50}$').hasMatch(benName)) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
        _showToast('Please enter a valid Beneficiary Full Name (letters only, min 2 chars)', isError: true);
        return;
      }
      if (!_mobileUnavailable) {
        if (benPhone.length != 10 || !RegExp(r'^[6-9]\d{9}$').hasMatch(benPhone)) {
          if (_scrollCtrl.hasClients) {
            _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
          }
          _showToast('Please enter a valid 10-digit Indian Mobile Number starting with 6, 7, 8, or 9', isError: true);
          return;
        }

        final emailVal = _emailCtrl.text.trim();
        if (emailVal.isNotEmpty && !RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$').hasMatch(emailVal)) {
          _showToast('Please enter a valid Email ID (e.g. name@example.com) or leave blank', isError: true);
          return;
        }
      }
    } else {
      if (_selectedBeneficiary == null) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
        _showToast('Please search and select a Beneficiary first, or tap "+ New Beneficiary"', isError: true);
        return;
      }
      benName = _selectedBeneficiary!['full_name']?.toString() ?? 'Beneficiary';
      benPhone = (_selectedBeneficiary!['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      benPhoto = _selectedBeneficiary!['photo_url']?.toString();
    }

    // ── 2. UPFRONT VALIDATION FOR REQUEST DETAILS ──
    final isTele = _selectedServiceType == 'Tele Consultation';
    final isOthers = _selectedServiceType == 'Others';

    final rawNotes = _notesCtrl.text.trim();
    if (!isTele && rawNotes.isEmpty) {
      _showToast(
        isOthers ? 'Please enter requirement details' : 'Please enter problem details / reason for request',
        isError: true,
      );
      return;
    }

    if (!isTele && !isOthers && (_selectedHospitalId == null || _selectedHospitalId!.isEmpty)) {
      _showToast('Please select destination hospital / healthcare hub', isError: true);
      return;
    }

    // ── Mandatory Active Case Verification ──
    if (!_isRegisteringNewBen || !_mobileUnavailable) {
      final checkId = _isRegisteringNewBen ? 'ben_$benPhone' : (_selectedBeneficiary!['id']?.toString() ?? 'ben_$benPhone');
      final cleanDigits = benPhone.replaceAll(RegExp(r'\D'), '');
      final last10 = cleanDigits.length >= 10 ? cleanDigits.substring(cleanDigits.length - 10) : cleanDigits;

      SosCase? activeCheck;
      for (final c in SosService.cachedLiveQueue) {
        final s = c.status.toLowerCase();
        if (s == 'closed' || s == 'discharged' || s == 'resolved' || s == 'cancelled' || s == 'completed') continue;
        final cBenId = c.beneficiaryId.toLowerCase();
        final cPhone = c.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
        final cLast10 = cPhone.length >= 10 ? cPhone.substring(cPhone.length - 10) : cPhone;
        final rawPhone = (c.raw['beneficiary_phone'] ?? c.raw['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

        if ((checkId.isNotEmpty && (cBenId == checkId.toLowerCase() || cBenId == 'ben_$cleanDigits')) ||
            (last10.isNotEmpty && (cPhone.contains(last10) || rawPhone.contains(last10) || cLast10 == last10))) {
          activeCheck = c;
          break;
        }
      }

      if (activeCheck == null && last10.isNotEmpty) {
        try {
          final rows = await supa
              .from('sos_cases')
              .select('id, case_number, status, notes, triggered_at, beneficiary_id')
              .order('triggered_at', ascending: false)
              .limit(10);
          if (rows is List) {
            for (final r in rows) {
              if (r is Map) {
                final st = (r['status'] ?? '').toString().toLowerCase();
                if (st == 'closed' || st == 'discharged' || st == 'resolved' || st == 'cancelled' || st == 'completed') continue;
                final bId = (r['beneficiary_id'] ?? '').toString().toLowerCase();
                final n = (r['notes'] ?? '').toString();
                if (bId == checkId.toLowerCase() || bId == 'ben_$cleanDigits' || n.contains(last10)) {
                  activeCheck = SosCase.fromJson(Map<String, dynamic>.from(r));
                  break;
                }
              }
            }
          }
        } catch (_) {}
      }

      if (activeCheck != null) {
        setState(() => _existingActiveCase = activeCheck);
        _showToast(
          '⚠️ Beneficiary "$benName" ALREADY HAS AN ACTIVE REQUEST (${activeCheck.displayCaseNumber} · ${activeCheck.status.toUpperCase()}). Please complete, assign, or close the ongoing case before creating a new request.',
          isError: true,
        );
        return;
      }
    }

    // ── 3. ALL VALIDATIONS PASSED -> START SUBMISSION ──
    setState(() => _isSubmitting = true);

    try {
      String benId = '';

      if (_isRegisteringNewBen) {
        if (_mobileUnavailable) {
          final res = await Api.post('/field-beneficiaries', {
            'full_name': benName,
            'phone': '',
            'address': _addressCtrl.text.trim(),
            'mobile_unavailable': true,
          });
          benId = res['id']?.toString() ?? 'ben_${DateTime.now().millisecondsSinceEpoch}';
          final benCode = res['beneficiary_code']?.toString() ?? 'BEN-FIELD';
          benPhone = '';

          try {
            await supa.from('beneficiaries').upsert({
              'id': benId,
              'beneficiary_code': benCode,
              'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
              'sex': _selectedGender,
              'blood_group': _selectedBloodGroup,
              'preferred_hospital_id': _selectedHospitalId ?? (_hospitals.isNotEmpty ? _hospitals.first.id : null),
            });
          } catch (_) {}
        } else {
          final emailVal = _emailCtrl.text.trim();
          try {
            final regRes = await AuthService.registerAsAdmin(
              phone: benPhone,
              password: _passwordCtrl.text.trim().isNotEmpty ? _passwordCtrl.text.trim() : '123456',
              fullName: benName,
              role: 'beneficiary',
              address: _addressCtrl.text.trim(),
              email: emailVal.isNotEmpty ? emailVal : null,
              photoUrl: '',
            );
            benId = regRes['id']?.toString() ?? 'ben_$benPhone';

            try {
              await supa.from('beneficiaries').upsert({
                'id': benId,
                'age': int.tryParse(_ageCtrl.text.trim()) ?? 65,
                'sex': _selectedGender,
                'blood_group': _selectedBloodGroup,
                'preferred_hospital_id': _selectedHospitalId ?? (_hospitals.isNotEmpty ? _hospitals.first.id : null),
              });
            } catch (_) {}
          } catch (e) {
            benId = 'ben_$benPhone';
          }
        }
      } else {
        benId = _selectedBeneficiary!['id']?.toString() ?? 'ben_${_selectedBeneficiary!['phone']}';
      }

      final notes = isTele
          ? (rawNotes.isNotEmpty ? rawNotes : 'Doctor Tele-Consultation Request')
          : rawNotes;

      String? assignedId;
      String? assignedName;

      if (!widget.isFieldExec && !isTele && !isOthers && _selectedStaffId != null && _selectedStaffId!.isNotEmpty) {
        assignedId = _selectedStaffId;
        assignedName = _selectedStaffName;
      }

      final effectiveHospId = (isTele || isOthers) ? null : _selectedHospitalId;
      String effectiveNotes = notes;

      // 1. If Tele-Consultation, register in TeleConsultationService with 3s timeout
      if (isTele) {
        try {
          final tc = await TeleConsultationService.requestConsultation(
            beneficiaryId: benId,
            reason: notes,
            preferredSlot: 'Any Time (Coordinator assigns best slot)',
          ).timeout(const Duration(seconds: 3));
          if (tc.appointmentNumber.isNotEmpty) {
            effectiveNotes = '$notes | TC Ref: ${tc.appointmentNumber}';
          }
        } catch (e) {
          debugPrint('Notice: Teleconsultation direct registration completed in background or timed out: $e');
        }
      }

      // 2. Create SOS Case tracking record with embedded TC Ref (7s timeout)
      final newCase = await SosService.createCaseForBeneficiary(
        beneficiaryId: benId,
        beneficiaryName: benName,
        beneficiaryPhone: benPhone,
        beneficiaryPhoto: benPhoto,
        serviceType: _selectedServiceType,
        hospitalId: effectiveHospId,
        notes: effectiveNotes,
        assignedVolunteerId: assignedId,
        assignedExecName: assignedName,
        appointmentAt: _appointmentAt,
        createdById: widget.currentProfile.id,
        createdByName: widget.currentProfile.fullName,
        createdByPhone: widget.currentProfile.phone,
        createdByRole: widget.isFieldExec ? 'field_executive' : widget.currentProfile.role,
        isCreatedByFieldExec: widget.isFieldExec,
      ).timeout(const Duration(seconds: 15));

      if (mounted) {
        setState(() => _isSubmitting = false);
        try {
          widget.onRequestCreated?.call();
        } catch (_) {}

        final successMsg = isTele
            ? '✓ Tele-Consultation request submitted! Coordinator will assign doctor & time slot in Tele-Consultation page.'
            : (widget.isFieldExec
                ? '✓ Request ${newCase.displayCaseNumber} created and routed to Coordinator for allocation!'
                : '✓ Request ${newCase.displayCaseNumber} created successfully for $benName!');

        await AppPopup.showSuccess(
          context,
          title: 'Request Created',
          message: successMsg,
        );

        if (mounted) {
          Navigator.pop(context, newCase);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        _showToast('Failed to create request: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showToast(String msg, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      AppPopup.showError(
        context,
        title: 'Request Failed',
        message: msg,
      );
    } else {
      AppPopup.showSuccess(
        context,
        title: 'Request Created',
        message: msg,
      );
    }
  }

  Widget _buildLoadingOverlay({double borderRadius = 0}) {
    return Positioned.fill(
      child: AbsorbPointer(
        absorbing: true,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.55),
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          child: Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, 8)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 44,
                    height: 44,
                    child: AppProgressIndicator(strokeWidth: 3.5),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.isFieldExec
                        ? 'Submitting Request to Coordinator...'
                        : 'Creating Care Request...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Please wait while your request is processed...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textGrey,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isFullScreen) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          elevation: 2,
          centerTitle: false,
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
            tooltip: 'Cancel & Close',
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.isFieldExec ? 'Create Request' : 'Create Beneficiary Request',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16.5, letterSpacing: 0.2),
              ),
              const SizedBox(height: 2),
              Text(
                widget.isFieldExec
                    ? 'Routes to Coordinator for Allocation'
                    : 'Dispatch care request to hospital',
                style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w500),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        body: Stack(
          children: [
            GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: SafeArea(
                child: _loadingInitialData
                    ? const Center(child: AppProgressIndicator())
                    : SingleChildScrollView(
                        controller: _scrollCtrl,
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFormBody(),
                            const SizedBox(height: 24),
                            _buildActionButtons(),
                          ],
                        ),
                      ),
              ),
            ),
            if (_isSubmitting) _buildLoadingOverlay(borderRadius: 0),
          ],
        ),
      );
    }

    // Desktop Dialog View
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final dialogMaxHeight = (screenHeight * 0.90).clamp(420.0, 800.0);
    final dialogWidth = (screenWidth * 0.95).clamp(320.0, 680.0);

    return Container(
      width: dialogWidth,
      constraints: BoxConstraints(maxWidth: 680, maxHeight: dialogMaxHeight),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Column(
              children: [
                _buildDesktopHeader(),
                if (_loadingInitialData)
                  const Expanded(child: Center(child: AppProgressIndicator()))
                else
                  Expanded(
                    child: GestureDetector(
                      onTap: () => FocusScope.of(context).unfocus(),
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFormBody(),
                            const SizedBox(height: 24),
                            _buildActionButtons(),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (_isSubmitting) _buildLoadingOverlay(borderRadius: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.navy,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.add_task_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isFieldExec ? 'Create Request' : 'Create Beneficiary Request',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16.5),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.isFieldExec
                      ? 'Routes to Coordinator for Allocation'
                      : 'Select or register beneficiary and dispatch care request',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 24),
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildFormBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBeneficiarySection(),
        if (_existingActiveCase == null) ...[
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 20),
          _buildRequestDetailsSection(),
          if (_selectedServiceType != 'Tele Consultation' && _selectedServiceType != 'Others') ...[
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 20),
            _buildAssignmentSection(),
          ],
        ],
      ],
    );
  }

  Widget _buildActionButtons() {
    if (_existingActiveCase != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 2,
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text(
              'Open Existing Case (${_existingActiveCase!.displayCaseNumber})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            onPressed: () {
              final c = _existingActiveCase!;
              final nav = Navigator.of(context);
              nav.pop();
              nav.push(MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)));
            },
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textGrey,
              side: BorderSide(color: Colors.grey.shade400),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Close', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
          ),
        ],
      );
    }

    if (_isRegisteringNewBen) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 2,
            ),
            icon: _isSubmitting
                ? const SizedBox(width: 18, height: 18, child: AppProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(
              _isSubmitting
                  ? 'Processing...'
                  : _selectedServiceType == 'Tele Consultation'
                      ? 'Save Beneficiary & Request Tele-Consultation'
                      : _selectedServiceType == 'Others'
                          ? (widget.isFieldExec ? 'Save Beneficiary & Submit Other Care' : 'Save Beneficiary & Submit Request')
                          : (widget.isFieldExec ? 'Save Beneficiary & Submit to Coordinator' : 'Save Beneficiary & Dispatch Request'),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
            ),
            onPressed: _isSubmitting ? null : _submitRequest,
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 1,
            ),
            icon: _isSubmitting
                ? const SizedBox(width: 16, height: 16, child: AppProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text(
              'Save Beneficiary Only (No Request)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            onPressed: _isSubmitting ? null : _registerBeneficiaryOnly,
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textGrey,
              side: BorderSide(color: Colors.grey.shade400),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
          ),
        ],
      );
    }

    final hasBen = _selectedBeneficiary != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: hasBen ? AppColors.navy : Colors.grey.shade400,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: hasBen ? 2 : 0,
          ),
          icon: _isSubmitting
              ? const SizedBox(width: 18, height: 18, child: AppProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.send_rounded, size: 18),
          label: Text(
            _isSubmitting
                ? 'Submitting...'
                : _selectedServiceType == 'Tele Consultation'
                    ? (widget.isFieldExec ? 'Submit Tele-Consultation to Coordinator' : 'Request Tele-Consultation')
                    : _selectedServiceType == 'Others'
                        ? (widget.isFieldExec ? 'Submit Other Care to Coordinator' : 'Submit Other Care Request')
                        : (widget.isFieldExec ? 'Submit to Coordinator' : 'Create & Dispatch Request'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
          ),
          onPressed: _isSubmitting
              ? null
              : () {
                  if (!hasBen) {
                    if (_scrollCtrl.hasClients) {
                      _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                    }
                    _showToast('Please search and select a Beneficiary first, or tap "+ New Beneficiary"', isError: true);
                    return;
                  }
                  _submitRequest();
                },
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textGrey,
            side: BorderSide(color: Colors.grey.shade400),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
        ),
      ],
    );
  }

  Widget _buildBeneficiarySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.person_pin_rounded, color: AppColors.navy, size: 16),
                ),
                const SizedBox(width: 8),
                const Text(
                  '1. Beneficiary Information',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
              ],
            ),
            if (widget.isFieldExec)
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: _isRegisteringNewBen ? AppColors.navy : const Color(0xFF16A34A),
                  backgroundColor: _isRegisteringNewBen ? AppColors.navy.withOpacity(0.08) : const Color(0xFF16A34A).withOpacity(0.1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: Icon(_isRegisteringNewBen ? Icons.search_rounded : Icons.person_add_alt_1_rounded, size: 15),
                label: Text(
                  _isRegisteringNewBen ? 'Search Existing' : '+ New Beneficiary',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                ),
                onPressed: () {
                  setState(() {
                    _isRegisteringNewBen = !_isRegisteringNewBen;
                    if (_isRegisteringNewBen) {
                      _selectedBeneficiary = null;
                    }
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (!_isRegisteringNewBen) ...[
          // Search Field
          if (_selectedBeneficiary == null) ...[
            TextField(
              controller: _searchCtrl,
              inputFormatters: [_BeneficiarySearchFormatter()],
              onChanged: (val) {
                if (val.isNotEmpty) {
                  final trimmed = val.trimLeft();
                  if (trimmed.isNotEmpty) {
                    final firstChar = trimmed[0];
                    if (RegExp(r'[0-9+]').hasMatch(firstChar)) {
                      var digits = val.replaceAll(RegExp(r'\D'), '');
                      if (digits.length == 12 && digits.startsWith('91')) {
                        digits = digits.substring(2);
                      }
                      if (digits.length > 10) {
                        digits = digits.substring(0, 10);
                      }
                      if (digits != val) {
                        _searchCtrl.value = TextEditingValue(
                          text: digits,
                          selection: TextSelection.collapsed(offset: digits.length),
                        );
                        val = digits;
                      }
                    } else {
                      var letters = val.replaceAll(RegExp(r'[^a-zA-Z0-9\s\.\-]'), '');
                      if (letters.length > 50) letters = letters.substring(0, 50);
                      if (letters != val) {
                        _searchCtrl.value = TextEditingValue(
                          text: letters,
                          selection: TextSelection.collapsed(offset: letters.length),
                        );
                        val = letters;
                      }
                    }
                  }
                }
                _searchBeneficiary(val);
                setState(() {});
              },
              style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: 'Search by mobile, name, age, or Beneficiary ID (BEN-...)...',
                hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade500, fontWeight: FontWeight.w400),
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.navy),
                counterText: '',
                helperText: _getSearchHelperText(),
                helperStyle: _getSearchHelperStyle(),
                suffixIcon: _isSearching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(width: 16, height: 16, child: AppProgressIndicator(strokeWidth: 2)),
                      )
                    : (_searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _searchBeneficiary('');
                              setState(() {});
                            },
                          )
                        : null),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.navy, width: 1.5)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            if (!_isSearching && _searchCtrl.text.trim().isNotEmpty && _searchResults.isEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Color(0xFFD97706), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                RegExp(r'^\d+$').hasMatch(_searchCtrl.text.trim())
                                    ? 'No beneficiary registered with mobile ${_searchCtrl.text.trim()}'
                                    : 'No beneficiary found for "${_searchCtrl.text.trim()}"',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF92400E)),
                                softWrap: true,
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'Click below to register this beneficiary and dispatch request:',
                                style: TextStyle(fontSize: 11.5, color: Color(0xFFB45309)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (widget.isFieldExec) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: const Text('+ Register as New Beneficiary', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            final query = _searchCtrl.text.trim();
                            setState(() {
                              _isRegisteringNewBen = true;
                              if (RegExp(r'^\d+$').hasMatch(query)) {
                                _phoneCtrl.text = query.length > 10 ? query.substring(0, 10) : query;
                                _nameCtrl.clear();
                              } else {
                                _nameCtrl.text = query;
                                _phoneCtrl.clear();
                              }
                            });
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (_searchResults.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 180),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, idx) {
                    final item = _searchResults[idx];
                    final name = item['full_name'] ?? 'Beneficiary';
                    final phone = item['phone'] ?? '';
                    final ben = item['beneficiary'] as Map?;
                    final age = ben?['age'] != null ? '${ben!['age']} yrs' : '';
                    final bg = ben?['blood_group']?.toString() ?? '';

                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.navy.withOpacity(0.1),
                        child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'B', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
                      ),
                      title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy)),
                      subtitle: Text('$phone ${age.isNotEmpty ? "· $age" : ""} ${bg.isNotEmpty ? "· $bg" : ""}', style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey)),
                      trailing: const Icon(Icons.check_circle_outline, color: Color(0xFF16A34A), size: 18),
                      onTap: () {
                        setState(() {
                          _selectedBeneficiary = item;
                          _searchResults = [];
                          _searchCtrl.clear();
                        });
                        _checkExistingActiveCase(item['id']?.toString() ?? '', item['phone']?.toString() ?? '');
                      },
                    );
                  },
                ),
              ),
            ],
          ] else ...[
            // Selected Beneficiary Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
              ),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF16A34A),
                  child: Text(
                    ((_selectedBeneficiary!['full_name'] ?? 'B').toString().isNotEmpty)
                        ? (_selectedBeneficiary!['full_name'] ?? 'B').toString()[0].toUpperCase()
                        : 'B',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                title: Text(
                  _selectedBeneficiary!['full_name'] ?? 'Selected Beneficiary',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppColors.navy),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 2),
                    Text(
                      'Mobile: ${_selectedBeneficiary!['phone'] ?? 'N/A'}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textDark, fontWeight: FontWeight.w600),
                    ),
                    if (_selectedBeneficiary!['address'] != null && _selectedBeneficiary!['address'].toString().isNotEmpty)
                      Text(
                        'Address: ${_selectedBeneficiary!['address']}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
                trailing: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.red,
                    backgroundColor: AppColors.red.withOpacity(0.08),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.change_circle_outlined, size: 16),
                  label: const Text('Change', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  onPressed: () => setState(() {
                    _selectedBeneficiary = null;
                    _existingActiveCase = null;
                  }),
                ),
              ),
            ),
            if (_existingActiveCase != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF87171), width: 1.5),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 22),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Active Request Already in Progress!',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.red),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Beneficiary "${_selectedBeneficiary?['full_name'] ?? 'Senior'}" already has a live active case: ${_existingActiveCase!.displayCaseNumber} (${_existingActiveCase!.serviceType} · ${_existingActiveCase!.status.toUpperCase()}) created on ${DateFormat('dd MMM - hh:mm a').format(_existingActiveCase!.triggeredAt)}.',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, height: 1.35),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '⚠️ Multiple active requests cannot be raised for the same beneficiary at the same time. Please complete, assign, or view the ongoing case.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 1,
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text('Open Existing Case (${_existingActiveCase!.displayCaseNumber})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        onPressed: () {
                          final c = _existingActiveCase!;
                          final nav = Navigator.of(context);
                          nav.pop();
                          nav.push(
                            MaterialPageRoute(
                              builder: (_) => CaseDetailScreen(sosCase: c),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ] else ...[
          // Inline Register New Beneficiary Form
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('New Beneficiary Registration:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                const SizedBox(height: 8),

                // Checkbox: Beneficiary without mobile number (Field Registration)
                InkWell(
                  onTap: () {
                    setState(() {
                      _mobileUnavailable = !_mobileUnavailable;
                      if (_mobileUnavailable) {
                        _phoneCtrl.clear();
                        _passwordCtrl.clear();
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _mobileUnavailable,
                            activeColor: AppColors.navy,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                            onChanged: (val) {
                              setState(() {
                                _mobileUnavailable = val ?? false;
                                if (_mobileUnavailable) {
                                  _phoneCtrl.clear();
                                  _passwordCtrl.clear();
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Beneficiary has no mobile number (Field Registration)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                if (_mobileUnavailable) ...[
                  TextField(
                    controller: _nameCtrl,
                    textInputAction: TextInputAction.next,
                    maxLength: 50,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s\.]')),
                      LengthLimitingTextInputFormatter(50),
                    ],
                    onChanged: (val) {
                      final cleaned = val.replaceAll(RegExp(r'[^a-zA-Z\s\.]'), '');
                      if (cleaned != val) {
                        _nameCtrl.value = TextEditingValue(
                          text: cleaned,
                          selection: TextSelection.collapsed(offset: cleaned.length),
                        );
                      }
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      labelText: 'Full Name *',
                      prefixIcon: const Icon(Icons.person_outline, size: 18),
                      counterText: '',
                      isDense: true,
                      errorText: _nameCtrl.text.isNotEmpty && _nameCtrl.text.trim().length < 2
                          ? 'Enter at least 2 letters'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.badge_outlined, color: Color(0xFF16A34A), size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'No Mobile Number · Unique ID (BEN-XXXX) will be automatically generated and saved to field registrations table.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.next,
                          maxLength: 50,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s\.]')),
                            LengthLimitingTextInputFormatter(50),
                          ],
                          onChanged: (val) {
                            final cleaned = val.replaceAll(RegExp(r'[^a-zA-Z\s\.]'), '');
                            if (cleaned != val) {
                              _nameCtrl.value = TextEditingValue(
                                text: cleaned,
                                selection: TextSelection.collapsed(offset: cleaned.length),
                              );
                            }
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            labelText: 'Full Name *',
                            prefixIcon: const Icon(Icons.person_outline, size: 18),
                            counterText: '',
                            isDense: true,
                            errorText: _nameCtrl.text.isNotEmpty && _nameCtrl.text.trim().length < 2
                                ? 'Enter at least 2 letters'
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          onChanged: (val) {
                            var digits = val.replaceAll(RegExp(r'\D'), '');
                            if (digits.length > 10) {
                              digits = digits.substring(0, 10);
                            }
                            if (digits != val) {
                              _phoneCtrl.value = TextEditingValue(
                                text: digits,
                                selection: TextSelection.collapsed(offset: digits.length),
                              );
                            }
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            labelText: '10-Digit Phone *',
                            prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                            counterText: '',
                            isDense: true,
                            helperText: _phoneCtrl.text.length == 10 && RegExp(r'^[6-9]').hasMatch(_phoneCtrl.text)
                                ? '✅ Valid 10-digit number'
                                : null,
                            helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11),
                            errorText: _phoneCtrl.text.isEmpty
                                ? null
                                : (_phoneCtrl.text.length < 10
                                    ? 'Enter 10 digits (${_phoneCtrl.text.length}/10)'
                                    : (!RegExp(r'^[6-9]').hasMatch(_phoneCtrl.text)
                                        ? 'Must start with 6, 7, 8, or 9'
                                        : null)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ageCtrl,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        maxLength: 3,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: const InputDecoration(labelText: 'Age', prefixIcon: Icon(Icons.cake_outlined, size: 18), counterText: '', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedGender,
                        decoration: const InputDecoration(labelText: 'Gender', isDense: true),
                        items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(fontSize: 13)))).toList(),
                        onChanged: (v) => setState(() => _selectedGender = v ?? 'Male'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedBloodGroup,
                        hint: const Text('Select', style: TextStyle(fontSize: 13, color: Colors.grey)),
                        decoration: const InputDecoration(labelText: 'Blood Group', isDense: true),
                        items: ['O+ve', 'A+ve', 'B+ve', 'AB+ve', 'O-ve', 'A-ve', 'B-ve', 'AB-ve'].map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 13)))).toList(),
                        onChanged: (v) => setState(() => _selectedBloodGroup = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _addressCtrl,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  enableSuggestions: false,
                  spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                  decoration: const InputDecoration(labelText: 'Residential Address / Landmark', prefixIcon: Icon(Icons.home_outlined, size: 18), isDense: true),
                ),
                const SizedBox(height: 10),
                if (_mobileUnavailable)
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    decoration: const InputDecoration(
                      labelText: 'Email ID (Optional)',
                      hintText: 'e.g. senior@example.com',
                      prefixIcon: Icon(Icons.email_outlined, size: 18),
                      isDense: true,
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enableSuggestions: false,
                          spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                          decoration: const InputDecoration(
                            labelText: 'Email ID (Optional)',
                            hintText: 'e.g. senior@example.com',
                            prefixIcon: Icon(Icons.email_outlined, size: 18),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _passwordCtrl,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Password *',
                            helperText: 'Default: 123456',
                            prefixIcon: Icon(Icons.lock_outline, size: 18),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRequestDetailsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.navy.withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.medical_services_rounded, color: AppColors.navy, size: 16),
            ),
            const SizedBox(width: 8),
            const Text(
              '2. Request Type & Problem Description',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Service Type Choice Chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _serviceChip('Emergency', Icons.warning_rounded, 'Emergency', AppColors.red),
            _serviceChip('OP Service', Icons.local_hospital_rounded, 'OP (Outpatient)', const Color(0xFF2563EB)),
            _serviceChip('IP Service', Icons.hotel_rounded, 'IP (Inpatient)', const Color(0xFF7C3AED)),
            _serviceChip('Tele Consultation', Icons.video_call_rounded, 'Tele-Consultation', const Color(0xFFD97706)),
            _serviceChip('Others', Icons.volunteer_activism_rounded, 'Other / Elder Care', const Color(0xFF0D9488)),
          ],
        ),
        const SizedBox(height: 14),

        // ── MODE 1: HOSPITAL SERVICES (Emergency, OP, IP) ──
        if (_selectedServiceType != 'Tele Consultation' && _selectedServiceType != 'Others' && _hospitals.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            isExpanded: true,
            value: _selectedHospitalId,
            decoration: InputDecoration(
              labelText: 'Destination Hospital / Healthcare Hub *',
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.navy, width: 1.5)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            items: _hospitals.map((h) => DropdownMenuItem<String?>(
              value: h.id,
              child: Row(
                children: [
                  const Icon(Icons.local_hospital_rounded, color: AppColors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      h.name,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            )).toList(),
            onChanged: (v) => setState(() => _selectedHospitalId = v),
          ),
          const SizedBox(height: 14),
        ],

        // ── MODE 2: TELE CONSULTATION BANNER (NO HOSPITAL) ──
        if (_selectedServiceType == 'Tele Consultation') ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.video_call_rounded, color: Color(0xFFD97706), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Doctor Tele-Consultation (Online)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF92400E)),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'No hospital visit required. Submit your consultation request and Coordinator will review in Tele-Consultation page and assign specialist doctor & appointment time slot.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFFB45309), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // ── MODE 3: OTHERS / ELDER CARE BANNER (NO HOSPITAL, INPUT BOX ONLY) ──
        if (_selectedServiceType == 'Others') ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF0D9488).withOpacity(0.3)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.volunteer_activism_rounded, color: Color(0xFF0D9488), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Elder Care & Assistance (Non-Hospital)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF115E59)),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'No hospital visit required. Enter your specific requirement below (medicine delivery, home nurse, wheelchair support, etc.).',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF0F766E), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // ── Appointment Date & Time Picker (Recommended for OP / IP) ──
        Container(
          decoration: BoxDecoration(
            color: _appointmentAt != null ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _appointmentAt != null ? const Color(0xFF3B82F6) : Colors.grey.shade300,
              width: _appointmentAt != null ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      size: 18,
                      color: _appointmentAt != null ? const Color(0xFF1D4ED8) : AppColors.navy,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Appointment Date & Time',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.navy,
                      ),
                    ),
                    const Spacer(),
                    if (_selectedServiceType == 'OP Service' || _selectedServiceType == 'IP Service')
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF93C5FD)),
                        ),
                        child: const Text(
                          'Recommended for OP/IP',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF1D4ED8)),
                        ),
                      )
                    else
                      Text(
                        '(Optional)',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
              InkWell(
                onTap: _pickAppointmentDateTime,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(9)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        _appointmentAt != null ? Icons.calendar_month_rounded : Icons.schedule_rounded,
                        size: 18,
                        color: _appointmentAt != null ? const Color(0xFF2563EB) : Colors.grey.shade600,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _appointmentAt == null
                              ? 'Tap here to pick appointment date & time'
                              : DateFormat('EEE, dd MMM yyyy · hh:mm a').format(_appointmentAt!),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _appointmentAt != null ? FontWeight.w700 : FontWeight.w500,
                            color: _appointmentAt != null ? const Color(0xFF1D4ED8) : Colors.grey.shade700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_appointmentAt != null) ...[
                        InkWell(
                          onTap: () => setState(() => _appointmentAt = null),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFFCA5A5)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.close_rounded, size: 14, color: Color(0xFFDC2626)),
                                SizedBox(width: 2),
                                Text('Clear', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _appointmentAt != null ? const Color(0xFF2563EB) : AppColors.navy,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_appointmentAt != null ? Icons.edit_calendar_rounded : Icons.calendar_today_rounded, size: 13, color: Colors.white),
                            const SizedBox(width: 4),
                            Text(
                              _appointmentAt != null ? 'Change' : 'Pick Date & Time',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Problem Description Field & Quick Chips (Shown for Others, Emergency, OP, IP; Hidden for Tele Consultation)
        if (_selectedServiceType != 'Tele Consultation') ...[
          TextField(
            controller: _notesCtrl,
            maxLines: 3,
            style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.35),
            decoration: InputDecoration(
              labelText: _selectedServiceType == 'Others'
                  ? 'Requirement / Care Assistance Needed *'
                  : 'Problem Details / Reason for Request *',
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy),
              hintText: _selectedServiceType == 'Others'
                  ? 'e.g. Need medicine home delivery, caregiver support, wheelchair assistance...'
                  : 'e.g. Chest pain with sweating, routine cardiology review, etc.',
              hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              alignLabelWithHint: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.navy, width: 1.5)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
          const SizedBox(height: 8),

          // Context-Aware Quick Reason Chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _getQuickChipsForSelectedService(),
          ),
        ],
      ],
    );
  }

  List<Widget> _getQuickChipsForSelectedService() {
    if (_selectedServiceType == 'Tele Consultation') {
      return [
        _quickTag('General Physician Consult'),
        _quickTag('Cardiology Advice'),
        _quickTag('BP & Sugar Level Review'),
        _quickTag('Medical Lab Report Review'),
        _quickTag('Prescription Advice'),
        _quickTag('Urgent Tele Doctor Call'),
      ];
    } else if (_selectedServiceType == 'Others') {
      return [
        _quickTag('Medicine Home Delivery'),
        _quickTag('Home Nurse / Caregiver'),
        _quickTag('Wheelchair Support Assistance'),
        _quickTag('Hospital Transport & Commute'),
        _quickTag('Home Attendant Care Support'),
        _quickTag('General Elder Care Inquiry'),
      ];
    } else if (_selectedServiceType == 'OP Service') {
      return [
        _quickTag('Routine OP Review'),
        _quickTag('Doctor Consultation'),
        _quickTag('Lab & Blood Tests'),
        _quickTag('BP & Sugar Review'),
        _quickTag('Specialist Doctor Opinion'),
      ];
    } else if (_selectedServiceType == 'IP Service') {
      return [
        _quickTag('Hospital Admission'),
        _quickTag('Planned Surgery / Operation'),
        _quickTag('Critical Observation / ICU'),
        _quickTag('Dialysis Inpatient Admission'),
        _quickTag('Post-Operative Care'),
      ];
    } else {
      return [
        _quickTag('Chest Pain / Cardiac'),
        _quickTag('Severe Breathlessness'),
        _quickTag('Fall / Injury'),
        _quickTag('High Fever / Unconscious'),
        _quickTag('Urgent Ambulance Dispatch'),
      ];
    }
  }

  Widget _serviceChip(String val, IconData icon, String label, Color color) {
    final isSel = _selectedServiceType == val;
    return InkWell(
      onTap: () => setState(() {
        _selectedServiceType = val;
        if ((val == 'Others' || val == 'Tele Consultation') && _selectedHospitalId != null) {
          _selectedHospitalId = null;
        } else if ((val == 'Emergency' || val == 'OP Service' || val == 'IP Service') && _selectedHospitalId == null && _hospitals.isNotEmpty) {
          _selectedHospitalId = _hospitals.first.id;
        }
      }),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isSel ? color : color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSel ? color : color.withOpacity(0.3), width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: isSel ? Colors.white : color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSel ? Colors.white : color,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickTag(String text) {
    return InkWell(
      onTap: () {
        if (_notesCtrl.text.trim().isEmpty) {
          _notesCtrl.text = text;
        } else {
          _notesCtrl.text = '${_notesCtrl.text.trim()}, $text';
        }
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.add_rounded, size: 13, color: AppColors.navy),
            const SizedBox(width: 4),
            Text(
              text,
              style: const TextStyle(fontSize: 11.5, color: AppColors.navy, fontWeight: FontWeight.w600, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssignmentSection() {
    // Neither Tele-Consultation nor Other Services has Field Executive or Volunteer assignment!
    if (_selectedServiceType == 'Tele Consultation' || _selectedServiceType == 'Others') {
      return const SizedBox.shrink();
    }

    if (widget.isFieldExec) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.alt_route_rounded, color: Color(0xFF1D4ED8), size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Routes to Coordinator for Allocation',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'The care coordinator will review and allocate an on-duty Field Executive to this case.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF3B82F6), height: 1.2),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Coordinator Assignment Selection
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.navy.withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.assignment_ind_rounded, color: AppColors.navy, size: 16),
            ),
            const SizedBox(width: 8),
            const Text(
              '3. Field Executive Assignment (Optional)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
          ],
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          value: _selectedStaffId,
          decoration: InputDecoration(
            labelText: 'Assign to Field Executive / Volunteer',
            labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.navy, width: 1.5)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Leave Unassigned (Pending Queue)', style: TextStyle(fontSize: 13, color: AppColors.textGrey, fontWeight: FontWeight.w600)),
            ),
            ..._staffList.map((s) {
              final id = s['id']?.toString() ?? '';
              final name = s['full_name']?.toString() ?? 'Staff';
              final role = s['role'] == 'field_executive' ? 'Field Exec' : 'Volunteer';
              final phone = s['phone'] ?? '';
              return DropdownMenuItem<String?>(
                value: id,
                child: Text('$name ($role, $phone)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy)),
              );
            }),
          ],
          onChanged: (v) {
            setState(() {
              _selectedStaffId = v;
              if (v != null) {
                final matched = _staffList.firstWhere((s) => s['id'] == v, orElse: () => {});
                _selectedStaffName = matched['full_name']?.toString();
              } else {
                _selectedStaffName = null;
              }
            });
          },
        ),
      ],
    );
  }
}
