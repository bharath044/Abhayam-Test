import '../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'role_router.dart';
import 'volunteer/volunteer_onboarding.dart';
import 'beneficiary/beneficiary_onboarding.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final String _role = 'beneficiary';
  String? _selectedPhotoUrl;
  bool _busy = false;
  bool _hidePassword = true;

  Future<void> _register() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim().replaceAll(RegExp(r'\D'), '');
    final email = _email.text.trim();
    final password = _password.text;

    // 1. Mandatory Name Check
    if (name.isEmpty) {
      _snack('⚠️ Please enter Full Name *');
      return;
    }

    // 3. Mandatory Phone Number Check (10 digits)
    if (phone.length != 10) {
      _snack('⚠️ Please enter a valid 10-digit Mobile Number *');
      return;
    }

    // 4. Mandatory Email Check
    if (email.isEmpty || !email.contains('@')) {
      _snack('⚠️ Please enter a valid Email Address *');
      return;
    }

    // 5. Mandatory Password Check (6+ chars)
    if (password.length < 6) {
      _snack('⚠️ Password must be at least 6 characters *');
      return;
    }

    setState(() => _busy = true);

    // 6. Duplicate / Already Registered Check
    bool alreadyRegistered = false;
    try {
      final existing = await supa.from('profiles').select('id, full_name').eq('phone', phone).maybeSingle().timeout(const Duration(seconds: 2));
      if (existing != null) alreadyRegistered = true;
    } catch (_) {}

    if (!alreadyRegistered) {
      await AuthService.loadLocalAccounts();
      if (AuthService.registeredLocalAccounts.containsKey(phone)) {
        alreadyRegistered = true;
      }
    }

    if (alreadyRegistered) {
      setState(() => _busy = false);
      _snack('⚠️ Mobile number $phone is ALREADY REGISTERED! Please login instead.');
      return;
    }

    try {
      await AuthService.signUp(
        phone: phone,
        password: password,
        fullName: name,
        role: _role,
        volunteerType: _role == 'field_executive' ? 'salaried' : (_role == 'volunteer' ? 'part_time' : null),
        photoUrl: _selectedPhotoUrl,
        email: email,
      );
      if (!mounted) return;
      if (_role == 'volunteer' || _role == 'field_executive') {
        final type = _role == 'field_executive' ? 'salaried' : 'part_time';
        // Volunteers & Field Execs complete onboarding (type, availability, hospital)
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => VolunteerOnboarding(initialType: type)),
            (_) => false);
      } else if (_role == 'beneficiary') {
        // Beneficiaries complete personal & medical onboarding input screen
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const BeneficiaryOnboardingScreen()),
            (_) => false);
      } else {
        // Nominees go directly to role router dashboard
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const RoleRouter()),
            (_) => false);
      }
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('already') || msg.contains('registered')) {
        _snack('⚠️ This mobile number is already registered. Please login instead.');
      } else if (msg.contains('YOUR_PROJECT_REF') ||
          msg.contains('Failed host lookup') ||
          msg.contains('SocketException') ||
          msg.contains('ClientException')) {
        _snack('Not connected to the backend. Start the Node server and set apiBaseUrl in app_config.dart.');
      } else {
        _snack('Registration failed: $msg');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: m.startsWith('⚠️') ? Colors.red.shade800 : AppColors.navy,
        duration: const Duration(seconds: 4),
        content: Text(m),
      ));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(title: const Text('Create Account')),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 485),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(children: [
              const BrandLogo(size: 130),
              const SizedBox(height: 20),
              InfoCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Center(
                    child: Column(
                      children: [
                        Text('Join the circle of care', style: t.titleLarge, textAlign: TextAlign.center),
                        const SizedBox(height: 4),
                        Text('Register with ABHAYAM · Bhuvana Dharmam Trust',
                            style: t.bodyMedium, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ProfileImagePicker(
                    role: _role,
                    onImageSelected: (url) => setState(() => _selectedPhotoUrl = url),
                  ),
                  TextField(
                    controller: _name,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    decoration: const InputDecoration(
                        hintText: 'Full Name *', prefixIcon: Icon(Icons.badge_outlined)),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Mobile Number (10 digits) *',
                      counterText: '',
                      prefixIcon: const Icon(Icons.smartphone),
                      helperText: _phone.text.length == 10 && RegExp(r'^[6-9]').hasMatch(_phone.text)
                          ? '✅ Valid 10-digit mobile number'
                          : null,
                      helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11.5),
                      errorText: _phone.text.isEmpty
                          ? null
                          : (_phone.text.length < 10
                              ? '⚠️ Mobile number must be 10 digits (entered ${_phone.text.length}/10)'
                              : (!RegExp(r'^[6-9]').hasMatch(_phone.text)
                                  ? '⚠️ Indian mobile numbers should start with 6, 7, 8, or 9'
                                  : null)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    decoration: const InputDecoration(
                        hintText: 'Email Address *',
                        prefixIcon: Icon(Icons.email_outlined)),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _password,
                    obscureText: _hidePassword,
                    decoration: InputDecoration(
                      hintText: 'Password (min 6 characters) *',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _hidePassword ? Icons.visibility_off : Icons.visibility,
                          color: AppColors.textGrey,
                        ),
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: .06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.navy.withValues(alpha: .15)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.elderly_rounded, color: AppColors.navy, size: 24),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Beneficiary Registration', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy)),
                              Text('Register for senior healthcare & emergency support', style: TextStyle(fontSize: 11, color: AppColors.textGrey)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _busy ? null : _register,
                    child: _busy
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: AppProgressIndicator(
                                color: Colors.white, strokeWidth: 2.5))
                        : const Text('Register'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Already have an account? ', style: t.bodyMedium),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => Navigator.of(context).pop(),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                            child: Text(
                              'Login',
                              style: TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text('Secretary & Admin accounts are created by the Trust.',
                        style: t.bodyMedium!.copyWith(fontSize: 12.5)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
