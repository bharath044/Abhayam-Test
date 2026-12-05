import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../role_router.dart';

/// Beneficiary Onboarding Input Screen.
/// Fills personal details, nominee/emergency contact, and medical info
/// immediately after registration BEFORE navigating to Beneficiary Home Dashboard.
class BeneficiaryOnboardingScreen extends StatefulWidget {
  const BeneficiaryOnboardingScreen({super.key});

  @override
  State<BeneficiaryOnboardingScreen> createState() =>
      _BeneficiaryOnboardingScreenState();
}

class _BeneficiaryOnboardingScreenState
    extends State<BeneficiaryOnboardingScreen> {
  int _step = 0;
  bool _busy = false;

  // Step 1: Personal Details
  final _ageCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  String _sex = 'Male';
  String? _bloodGroup;

  // Step 2: Emergency Contact (Nominee)
  final _c1NameCtrl = TextEditingController();
  final _c1PhoneCtrl = TextEditingController();
  final _c1EmailCtrl = TextEditingController();
  final _c1RelCtrl = TextEditingController();
  final _c1PwdCtrl = TextEditingController(text: '123456');

  // Step 3: Medical Information
  final _docNameCtrl = TextEditingController();
  final _docPhoneCtrl = TextEditingController();
  final _regHospCtrl = TextEditingController();
  final Set<String> _selectedDiseases = {};

  static const _sexOptions = ['Male', 'Female', 'Other'];
  static const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
  static const _commonDiseases = [
    'No Pre-existing Conditions (Healthy)',
    'Hypertension',
    'Diabetes',
    'Cardiac Issue',
    'Asthma',
    'Paralysis',
    'Dementia',
    'Arthritis',
    'Vision/Hearing Impairment',
    'Kidney Disease',
  ];

  @override
  void dispose() {
    _ageCtrl.dispose();
    _addressCtrl.dispose();
    _c1NameCtrl.dispose();
    _c1PhoneCtrl.dispose();
    _c1EmailCtrl.dispose();
    _c1RelCtrl.dispose();
    _c1PwdCtrl.dispose();
    _docNameCtrl.dispose();
    _docPhoneCtrl.dispose();
    _regHospCtrl.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    setState(() => _busy = true);
    try {
      final user = AuthService.user;
      if (user != null) {
        // 1. Update Profile Address & Nominee Info
        final nomineeName = _c1NameCtrl.text.trim();
        final nomineePhone = _c1PhoneCtrl.text.trim();
        final nomineeRel = _c1RelCtrl.text.trim().isNotEmpty ? _c1RelCtrl.text.trim() : 'Emergency Contact';

        await DataService.saveProfile({
          if (_addressCtrl.text.trim().isNotEmpty)
            'address': _addressCtrl.text.trim(),
          if (nomineeName.isNotEmpty) 'nominee_name': nomineeName,
          if (nomineePhone.isNotEmpty) 'nominee_phone': nomineePhone,
          if (nomineeRel.isNotEmpty) 'nominee_relation': nomineeRel,
        });

        // 2. Update Beneficiary Details
        await DataService.saveBeneficiary({
          if (_ageCtrl.text.trim().isNotEmpty) 'age': int.tryParse(_ageCtrl.text.trim()),
          'sex': _sex,
          if (_bloodGroup != null && _bloodGroup!.isNotEmpty) 'blood_group': _bloodGroup,
          if (_docNameCtrl.text.trim().isNotEmpty)
            'family_doctor_name': _docNameCtrl.text.trim(),
          if (_docPhoneCtrl.text.trim().isNotEmpty)
            'family_doctor_phone': _docPhoneCtrl.text.trim(),
          if (_regHospCtrl.text.trim().isNotEmpty)
            'regular_hospital': _regHospCtrl.text.trim(),
          'existing_diseases': _selectedDiseases.toList(),
        });

        // 3. Save Emergency Contact / Nominee & Create Nominee Auth Account
        if (_c1NameCtrl.text.trim().isNotEmpty) {
          final nomineePhone = _c1PhoneCtrl.text.trim();
          final nomineeName = _c1NameCtrl.text.trim();
          final nomineeRel = _c1RelCtrl.text.trim().isNotEmpty ? _c1RelCtrl.text.trim() : 'Emergency Contact';
          final nomineePassword = _c1PwdCtrl.text.trim().isNotEmpty ? _c1PwdCtrl.text.trim() : '123456';

          if (nomineePhone.length >= 10) {
            try {
              // 1. Create Nominee account in backend /auth/register
              await AuthService.registerAsAdmin(
                phone: nomineePhone,
                password: nomineePassword,
                fullName: '$nomineeName (Nominee)',
                role: 'nominee',
                email: _c1EmailCtrl.text.trim().isNotEmpty ? _c1EmailCtrl.text.trim() : null,
              );
            } catch (_) {}

            // 2. Also register locally so nominee can log in immediately
            AuthService.registerLocalNominee(nomineePhone, nomineePassword, '$nomineeName (Nominee)');

            // 3. Upsert profile
            try {
              await supa.from('profiles').upsert({
                'id': 'nominee_$nomineePhone',
                'phone': nomineePhone,
                'full_name': '$nomineeName (Nominee)',
                'role': 'nominee',
                'password': nomineePassword,
              });
            } catch (_) {}
          }

          await DataService.saveEmergencyContact(1, {
            'name': nomineeName,
            'phone': nomineePhone.isNotEmpty ? nomineePhone : '9876543210',
            'email': _c1EmailCtrl.text.trim(),
            'relationship': nomineeRel,
          });
        }
      }
    } catch (_) {}

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Onboarding completed! Welcome to ABHAYAM 🎉')),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RoleRouter()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Column(
        children: [
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Row(
                    children: [
                      if (_step > 0)
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => setState(() => _step--),
                        )
                      else
                        const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          _step == 0
                              ? 'Personal Details (1/3)'
                              : _step == 1
                                  ? 'Emergency Nominee (2/3)'
                                  : 'Medical Information (3/3)',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (index) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: index == _step ? 24 : 8,
                        height: 6,
                        decoration: BoxDecoration(
                          color: index == _step ? AppColors.gold : Colors.white24,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _buildCurrentStep(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                  onPressed: _busy
                      ? null
                      : () {
                          if (_step == 1 && _c1PhoneCtrl.text.trim().isNotEmpty) {
                            final currentPhone = (AuthService.demoSessionProfile?.phone ?? AuthService.user?.phone ?? '').replaceAll(RegExp(r'\D'), '');
                            final nomPhone = _c1PhoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
                            if (currentPhone.isNotEmpty && nomPhone == currentPhone) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: AppColors.red,
                                  content: Text('⚠️ Nominee mobile number cannot be the same as your Beneficiary mobile number.'),
                                ),
                              );
                              return;
                            }
                          }
                          if (_step < 2) {
                            setState(() => _step++);
                          } else {
                            final hasAnyMed = (_bloodGroup != null && _bloodGroup!.isNotEmpty) ||
                                _selectedDiseases.isNotEmpty ||
                                _docNameCtrl.text.trim().isNotEmpty ||
                                _regHospCtrl.text.trim().isNotEmpty;
                            if (!hasAnyMed) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: AppColors.red,
                                  duration: Duration(seconds: 4),
                                  content: Text('⚠️ Medical details are mandatory. Please select your Blood Group or at least one condition (e.g. "No Pre-existing Conditions").'),
                                ),
                              );
                              return;
                            }
                            _completeOnboarding();
                          }
                        },
                  child: _busy
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: AppProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          _step < 2 ? 'Next Step →' : 'Complete & Open Dashboard',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_step) {
      case 0:
        return InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Personal Information',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              const SizedBox(height: 12),
              ProfileImagePicker(
                role: 'beneficiary',
                onImageSelected: (url) {},
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Age (years)',
                        prefixIcon: Icon(Icons.cake_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _sex,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Gender',
                        prefixIcon: Icon(Icons.wc_outlined),
                      ),
                      items: _sexOptions
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _sex = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _bloodGroup,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Blood Group',
                  prefixIcon: Icon(Icons.bloodtype_outlined),
                ),
                items: _bloodGroups
                    .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _bloodGroup = val);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _addressCtrl,
                maxLines: 2,
                autocorrect: false,
                enableSuggestions: false,
                spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                decoration: const InputDecoration(
                  labelText: 'Home Address',
                  hintText: 'Door No, Street Name, Area, City',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
            ],
          ),
        );
      case 1:
        return InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Emergency Nominee / Family Contact',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Who should be alerted instantly during an emergency?',
                style: TextStyle(fontSize: 12, color: AppColors.textGrey),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _c1NameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nominee Full Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _c1PhoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Nominee Mobile Number (10 digits)',
                  counterText: '',
                  prefixIcon: const Icon(Icons.smartphone),
                  helperText: _c1PhoneCtrl.text.isNotEmpty && _c1PhoneCtrl.text.length == 10
                      ? '✅ Valid 10-digit mobile number'
                      : null,
                  helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11.5),
                  errorText: (_c1PhoneCtrl.text.isNotEmpty && _c1PhoneCtrl.text.length < 10)
                      ? '⚠️ Nominee mobile must be 10 digits (entered ${_c1PhoneCtrl.text.length}/10)'
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _c1PwdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nominee Login Password',
                  hintText: 'Enter password (Default: 123456)',
                  prefixIcon: Icon(Icons.lock_outline),
                  helperText: 'Nominee can login using their mobile number and this password',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _c1EmailCtrl,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                decoration: const InputDecoration(
                  labelText: 'Email Address (Optional)',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _c1RelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Relationship (e.g. Son, Daughter, Spouse)',
                  prefixIcon: Icon(Icons.family_restroom_outlined),
                ),
              ),
            ],
          ),
        );
      case 2:
      default:
        return InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Medical Details & Existing Conditions',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'This information is shared with attending doctors during service dispatches.',
                style: TextStyle(fontSize: 12, color: AppColors.textGrey),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _docNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Family Doctor Name (Optional)',
                  prefixIcon: Icon(Icons.local_hospital_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _docPhoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Doctor Phone (Optional - 10 digits)',
                  counterText: '',
                  prefixIcon: const Icon(Icons.phone),
                  errorText: (_docPhoneCtrl.text.isNotEmpty && _docPhoneCtrl.text.length < 10)
                      ? '⚠️ Must be 10 digits (entered ${_docPhoneCtrl.text.length}/10)'
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _regHospCtrl,
                decoration: const InputDecoration(
                  labelText: 'Regular Hospital (Optional)',
                  prefixIcon: Icon(Icons.domain),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Existing Medical Conditions:',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _commonDiseases.map((d) {
                  final sel = _selectedDiseases.contains(d);
                  return FilterChip(
                    label: Text(d, style: TextStyle(fontSize: 12, color: sel ? Colors.white : AppColors.textDark)),
                    selected: sel,
                    selectedColor: AppColors.navy,
                    checkmarkColor: Colors.white,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _selectedDiseases.add(d);
                        } else {
                          _selectedDiseases.remove(d);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
    }
  }
}
