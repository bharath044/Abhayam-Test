import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../role_router.dart';

/// Onboarding router for Field Executives and Part-Time Volunteers.
const _cleanInputDec = InputDecoration(
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  errorBorder: InputBorder.none,
  focusedErrorBorder: InputBorder.none,
  isDense: true,
  contentPadding: EdgeInsets.zero,
);
/// Automatically renders:
/// - Field Executive (Salaried) screen if type is 'salaried' / 'field_executive'
/// - Volunteer (Part-Time) 2-step screen if type is 'part_time' / 'volunteer'
class VolunteerOnboarding extends StatefulWidget {
  final String initialType;
  const VolunteerOnboarding({super.key, this.initialType = 'part_time'});
  @override
  State<VolunteerOnboarding> createState() => _VolunteerOnboardingState();
}

class _VolunteerOnboardingState extends State<VolunteerOnboarding> {
  int _step = 0;

  // Controllers & Form Data
  late String _type = widget.initialType;
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  final _dob = TextEditingController(text: '');
  String _govtIdType = 'Aadhaar';
  final _govtId = TextEditingController(text: '');
  final _doj = TextEditingController(text: '');
  late final TextEditingController _emgContact;
  String? _selectedArea;
  bool _ownTransport = true;

  static const _coimbatoreAreas = [
    'RS Puram',
    'Gandhipuram',
    'Peelamedu',
    'Saibaba Colony',
    'Race Course',
    'Singanallur',
    'Tidel Park',
    'Ganapathy',
    'Vadavalli',
    'Kuniyamuthur',
    'Ukkadam',
    'Ondipudur',
    'Kovaipudur',
    'Sulur',
    'Pollachi Road',
    'Pappanaickenpalayam',
    'Kalapatti',
    'Sowripalayam',
    'Ramanathapuram',
    'Othakalmandapam',
  ];

  // Step 2 selections for Volunteer Part-Time
  final Set<String> _days = {'Mon', 'Tue', 'Thu', 'Fri', 'Sat'};
  final Set<String> _shifts = {'9 AM – 11 AM', '2 PM – 4 PM'};
  final Set<String> _hospitalIds = {};
  List<Hospital> _hospitals = [];
  bool _busy = false;

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _dayKeys = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _shiftSlots = [
    '9 AM – 11 AM',
    '11 AM – 1 PM',
    '2 PM – 4 PM',
    '4 PM – 6 PM'
  ];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: AuthService.user?.userMetadata?['full_name'] ?? '');
    _phone = TextEditingController(text: AuthService.user?.phone ?? '');
    _email = TextEditingController(text: '');
    _address = TextEditingController(text: '');
    _emgContact = TextEditingController(text: '');

    DataService.hospitals().then((hList) {
      if (mounted) {
        final Map<String, Hospital> cleanHospMap = {};
        for (final h in hList) {
          if (!cleanHospMap.containsKey(h.name)) {
            cleanHospMap[h.name] = h;
          }
        }
        setState(() {
          _hospitals = cleanHospMap.values.toList();
          if (_hospitalIds.isEmpty) {
            _hospitalIds.add('any');
          }
        });
      }
    });
  }

  Future<void> _finish() async {
    if (_days.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Please select at least one Available Day *'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_shifts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Please select at least one Shift Timing *'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_govtId.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚠️ Government ID proof number ($_govtIdType) is mandatory *'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_hospitalIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Please select your preferred hospital *'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final vType = (_type == 'salaried' || _type == 'field_executive') ? 'salaried' : 'part_time';
      final selHospId = (_hospitalIds.contains('any') || _hospitalIds.isEmpty)
          ? null
          : _hospitalIds.first;
      await supa.from('volunteers').update({
        'volunteer_type': vType,
        'govt_id_type': _govtIdType,
        'govt_id_number': _govtId.text.trim(),
        'preferred_area': _selectedArea ?? '',
        'area_filters': _selectedArea == null ? [] : [_selectedArea!],
        'emergency_contact_phone': _emgContact.text.trim(),
        'own_transport': _ownTransport,
        'time_availability':
            VolunteerSchedule(isDayWise: false, days: _days, shifts: _shifts).toFormattedString(),
        'hospital_id': selHospId,
      }).eq('id', AuthService.user!.id);

      await supa.from('profiles').update({
        if (_name.text.trim().isNotEmpty) 'full_name': _name.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
        'volunteer_type': vType,
      }).eq('id', AuthService.user!.id);
    } catch (_) {}

    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const RoleRouter()), (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_type == 'salaried' || _type == 'field_executive') {
      return _buildFieldExecutiveScreen();
    }
    return _buildVolunteerPartTimeScreen();
  }

  // ─────────────────────────────────────────────────────────────
  // 1. FIELD EXECUTIVE (SALARIED) — 100% Matches Uploaded Design
  // ─────────────────────────────────────────────────────────────
  Widget _buildFieldExecutiveScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F4EF),
      body: Column(
        children: [
          // Navy Header
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B4F7D),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.person, color: AppColors.gold, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Field Executive',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Full-time field staff — full KYC, joining record & live geo tracking',
                          style: TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Full-Time',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Main Form Card
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              children: [
                ProfileImagePicker(
                  role: _type,
                  onImageSelected: (url) {},
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))
                    ],
                  ),
                  child: Column(
                    children: [
                      _formRow(
                        icon: Icons.person_outline,
                        label: 'Full Name',
                        child: TextField(
                          controller: _name,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.phone_outlined,
                        iconColor: AppColors.red,
                        label: 'Phone Number',
                        child: TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: _cleanInputDec.copyWith(counterText: ''),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.email_outlined,
                        label: 'Email',
                        child: TextField(
                          controller: _email,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.home_outlined,
                        label: 'Address',
                        child: TextField(
                          controller: _address,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.cake_outlined,
                        label: 'Date of Birth',
                        child: TextField(
                          controller: _dob,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.badge_outlined,
                        iconColor: AppColors.red,
                        label: 'Govt ID Proof * (Mandatory)',
                        child: Row(
                          children: [
                            DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _govtIdType,
                                items: const [
                                  DropdownMenuItem(value: 'Aadhaar', child: Text('Aadhaar')),
                                  DropdownMenuItem(value: 'PAN', child: Text('PAN')),
                                  DropdownMenuItem(value: 'Voter ID', child: Text('Voter ID')),
                                ],
                                onChanged: (v) => setState(() => _govtIdType = v ?? 'Aadhaar'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _govtId,
                                decoration: _cleanInputDec.copyWith(hintText: 'Enter $_govtIdType No *'),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.calendar_month_outlined,
                        label: 'Date of Joining',
                        child: TextField(
                          controller: _doj,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.emergency_outlined,
                        iconColor: AppColors.red,
                        label: 'Emergency Contact',
                        child: TextField(
                          controller: _emgContact,
                          decoration: _cleanInputDec,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.pin_drop_outlined,
                        iconColor: AppColors.red,
                        label: 'Preferred Area (Coimbatore)',
                        child: DropdownButton<String>(
                          value: _selectedArea,
                          isExpanded: true,
                          underline: const SizedBox(),
                          hint: const Text('Select area in Coimbatore',
                              style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Colors.black87),
                          items: _coimbatoreAreas
                              .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                              .toList(),
                          onChanged: (v) => setState(() => _selectedArea = v),
                        ),
                      ),
                      const Divider(height: 1),
                      _formRow(
                        icon: Icons.my_location_outlined,
                        label: 'Live Geo Tracking',
                        child: const Text(
                          'Enabled · location shared on duty',
                          style: TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Register Action Button (Green for Field Executive)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B5E20),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _busy ? null : _finish,
                  child: _busy
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: AppProgressIndicator(
                              color: Colors.white, strokeWidth: 2.4))
                      : const Text(
                          'Register Field Executive',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // 2. VOLUNTEER (PART-TIME) — 100% Matches Uploaded 2-Step Design
  // ─────────────────────────────────────────────────────────────
  Widget _buildVolunteerPartTimeScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F4EF),
      body: Column(
        children: [
          // Navy Header
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  if (_step == 1)
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => setState(() => _step = 0),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.volunteer_activism, color: AppColors.navy, size: 22),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _step == 0 ? 'Volunteer' : 'Availability & Hospital',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _step == 0
                              ? 'Volunteer your service — flexible availability & hospital preferences'
                              : 'Choose the days, shift slots & hospitals you can support',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _step == 0 ? 'Step 1/2' : 'Step 2/2',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Main Step View
          Expanded(
            child: _step == 0 ? _buildStepOneView() : _buildStepTwoView(),
          ),

          // Action Button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: _step == 0
                    ? ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          final name = _name.text.trim();
                          final phone = _phone.text.trim().replaceAll(RegExp(r'\D'), '');
                          final email = _email.text.trim();
                          final address = _address.text.trim();
                          final govtId = _govtId.text.trim().replaceAll(RegExp(r'\D'), '');

                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Please enter Full Name *')),
                            );
                            return;
                          }
                          if (phone.length != 10) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Please enter a valid 10-digit Phone Number *')),
                            );
                            return;
                          }
                          if (email.isEmpty || !email.contains('@')) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Please enter a valid Email Address *')),
                            );
                            return;
                          }
                          if (address.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Please enter Address / Location *')),
                            );
                            return;
                          }
                          if (_govtIdType == 'Aadhaar') {
                            if (govtId.length != 12) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Aadhaar Card number must be exactly 12 digits *')),
                              );
                              return;
                            }
                          } else if (_govtId.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: Colors.red, content: Text('⚠️ Please enter $_govtIdType Number *')),
                            );
                            return;
                          }

                          setState(() => _step = 1);
                        },
                        child: const Text(
                          'Next — Availability',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      )
                    : ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _busy ? null : _finish,
                        child: _busy
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: AppProgressIndicator(
                                    color: Colors.white, strokeWidth: 2.4))
                            : const Text(
                                'Register as Volunteer',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepOneView() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))
            ],
          ),
          child: Column(
            children: [
              _formRow(
                icon: Icons.person_outline,
                label: 'Full Name *',
                child: TextField(
                  controller: _name,
                  decoration: _cleanInputDec,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.phone_outlined,
                iconColor: AppColors.red,
                label: 'Phone Number *',
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: _cleanInputDec.copyWith(counterText: ''),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.email_outlined,
                label: 'Email Address *',
                child: TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _cleanInputDec,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.home_outlined,
                label: 'Address / Location *',
                child: TextField(
                  controller: _address,
                  decoration: _cleanInputDec,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.badge_outlined,
                label: 'Govt ID Proof *',
                child: Row(
                  children: [
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _govtIdType,
                        items: const [
                          DropdownMenuItem(value: 'Aadhaar', child: Text('Aadhaar')),
                          DropdownMenuItem(value: 'PAN', child: Text('PAN')),
                          DropdownMenuItem(value: 'Voter ID', child: Text('Voter ID')),
                        ],
                        onChanged: (v) => setState(() => _govtIdType = v ?? 'PAN'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _govtId,
                        decoration: _cleanInputDec.copyWith(
                          hintText: _govtIdType == 'Aadhaar' ? '12-digit number' : 'ID number',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.emergency_outlined,
                iconColor: AppColors.red,
                label: 'Emergency Contact',
                child: TextField(
                  controller: _emgContact,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: _cleanInputDec.copyWith(counterText: ''),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Divider(height: 1),
              _formRow(
                icon: Icons.map_outlined,
                label: 'Area Filters (Coimbatore)',
                child: DropdownButton<String>(
                  value: _selectedArea,
                  isExpanded: true,
                  underline: const SizedBox(),
                  hint: const Text('Select your area', style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87),
                  items: _coimbatoreAreas
                      .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedArea = v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'PREFERENCES',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: Row(
            children: [
              const Icon(Icons.two_wheeler, color: AppColors.red, size: 20),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Own transport available', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              ),
              Switch(
                value: _ownTransport,
                activeColor: AppColors.green,
                onChanged: (v) => setState(() => _ownTransport = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepTwoView() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        const Text(
          'DAYS AVAILABLE',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (int i = 0; i < 7; i++)
              GestureDetector(
                onTap: () => setState(() => _days.contains(_dayKeys[i])
                    ? _days.remove(_dayKeys[i])
                    : _days.add(_dayKeys[i])),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _days.contains(_dayKeys[i]) ? const Color(0xFFE8F5E9) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _days.contains(_dayKeys[i]) ? AppColors.green : AppColors.border,
                      width: 1.5,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      _dayLabels[i],
                      style: TextStyle(
                        color: _days.contains(_dayKeys[i]) ? AppColors.green : AppColors.textDark,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('Tap a day to toggle. Green = available.', style: TextStyle(fontSize: 11, color: AppColors.textGrey)),
        const SizedBox(height: 20),
        const Text(
          'SHIFT TIMING',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 3.2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: _shiftSlots.length,
          itemBuilder: (_, index) {
            final slot = _shiftSlots[index];
            final sel = _shifts.contains(slot);
            return GestureDetector(
              onTap: () => setState(() => sel ? _shifts.remove(slot) : _shifts.add(slot)),
              child: Container(
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFFE8F5E9) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: sel ? AppColors.green : AppColors.border, width: 1.5),
                ),
                child: Center(
                  child: Text(
                    slot,
                    style: TextStyle(color: sel ? AppColors.green : AppColors.textDark, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        const Text(
          'PREFERRED HOSPITAL * (Mandatory)',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () {
            setState(() {
              if (_hospitalIds.contains('any')) {
                _hospitalIds.remove('any');
              } else {
                _hospitalIds.clear();
                _hospitalIds.add('any');
              }
            });
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _hospitalIds.contains('any') ? const Color(0xFFE8F5E9) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _hospitalIds.contains('any') ? AppColors.green : AppColors.border,
                width: _hospitalIds.contains('any') ? 1.8 : 1,
              ),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.green.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.domain_verification_rounded, color: AppColors.green, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Open to serve any hospital', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy)),
                      SizedBox(height: 2),
                      Text('Available for duty across all network hospitals in Coimbatore', style: TextStyle(color: AppColors.textGrey, fontSize: 11.5)),
                    ],
                  ),
                ),
                Icon(
                  _hospitalIds.contains('any') ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: _hospitalIds.contains('any') ? AppColors.green : AppColors.border,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
        if (_hospitals.isEmpty)
          const Padding(padding: EdgeInsets.all(12), child: Center(child: AppProgressIndicator())),
        for (final h in _hospitals)
          GestureDetector(
            onTap: () {
              setState(() {
                _hospitalIds.remove('any');
                if (_hospitalIds.contains(h.id)) {
                  _hospitalIds.remove(h.id);
                } else {
                  _hospitalIds.add(h.id);
                }
              });
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _hospitalIds.contains(h.id) ? const Color(0xFFE8F5E9) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hospitalIds.contains(h.id) ? AppColors.green : AppColors.border,
                  width: _hospitalIds.contains(h.id) ? 1.8 : 1,
                ),
                boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF673AB7).withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.local_hospital, color: Color(0xFF673AB7), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(h.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Text(
                          (h.area != null && h.area!.isNotEmpty) ? h.area! : 'Coimbatore',
                          style: const TextStyle(color: AppColors.textGrey, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _hospitalIds.contains(h.id) ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: _hospitalIds.contains(h.id) ? AppColors.green : AppColors.border,
                    size: 24,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _formRow({
    required IconData icon,
    Color iconColor = AppColors.navy,
    required String label,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                const SizedBox(height: 2),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
