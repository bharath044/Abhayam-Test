import '../core/async_ui.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'register_screen.dart';
import 'otp_screen.dart';
import 'role_router.dart';
import '../core/session_storage_stub.dart'
    if (dart.library.html) '../core/session_storage_web.dart';

class CountryCode {
  final String flag;
  final String code;
  final String name;

  const CountryCode(this.flag, this.code, this.name);
}

const List<CountryCode> kWorldCountryCodes = [
  CountryCode('🇮🇳', '+91', 'India'),
  CountryCode('🇺🇸', '+1', 'United States'),
  CountryCode('🇬🇧', '+44', 'United Kingdom'),
  CountryCode('🇦🇪', '+971', 'UAE'),
  CountryCode('🇸🇬', '+65', 'Singapore'),
  CountryCode('🇲🇾', '+60', 'Malaysia'),
  CountryCode('🇸🇦', '+966', 'Saudi Arabia'),
  CountryCode('🇶🇦', '+974', 'Qatar'),
  CountryCode('🇴🇲', '+968', 'Oman'),
  CountryCode('🇰🇼', '+965', 'Kuwait'),
  CountryCode('🇧🇭', '+973', 'Bahrain'),
  CountryCode('🇱🇰', '+94', 'Sri Lanka'),
  CountryCode('🇦🇺', '+61', 'Australia'),
  CountryCode('🇨🇦', '+1', 'Canada'),
  CountryCode('🇩🇪', '+49', 'Germany'),
  CountryCode('🇫🇷', '+33', 'France'),
];

class CountryCodePicker extends StatelessWidget {
  final CountryCode selected;
  final ValueChanged<CountryCode> onChanged;

  const CountryCodePicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  void _showPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Select Country Code',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.navy,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: kWorldCountryCodes.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
                  itemBuilder: (_, index) {
                    final c = kWorldCountryCodes[index];
                    final isSel = c.code == selected.code && c.flag == selected.flag;
                    return ListTile(
                      dense: true,
                      leading: Text(c.flag, style: const TextStyle(fontSize: 22)),
                      title: Text(
                        c.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          color: isSel ? AppColors.navy : AppColors.textDark,
                        ),
                      ),
                      trailing: Text(
                        c.code,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isSel ? AppColors.red : AppColors.textGrey,
                        ),
                      ),
                      onTap: () {
                        onChanged(c);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _showPicker(context),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(selected.flag, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 4),
            Text(selected.code, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.navy)),
            const Icon(Icons.arrow_drop_down, color: AppColors.navy, size: 18),
          ],
        ),
      ),
    );
  }
}

class _SmartPhoneInputFormatter extends TextInputFormatter {
  final String Function()? getCountryCode;
  _SmartPhoneInputFormatter({this.getCountryCode});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.trim();
    if (text.isEmpty) return newValue;

    // 1. Allow typing or pasting email addresses or Beneficiary / User IDs (starts with a letter or contains '@')
    final startsWithLetter = RegExp(r'^[a-zA-Z]').hasMatch(text);
    if (startsWithLetter || text.contains('@')) {
      if (text.length > 60) return oldValue;
      return newValue;
    }

    // 2. Otherwise, user is typing a mobile number: allow ONLY digits (0-9).
    // Reject any letters, symbols, or alphanumeric characters typed into phone number.
    String digits = text.replaceAll(RegExp(r'\D'), '');

    final countryCode = getCountryCode?.call() ?? '+91';
    final isIndia = countryCode == '+91';

    // Normalize country prefix if pasted (e.g. +91 9876543210 -> 9876543210)
    if (isIndia) {
      if (digits.startsWith('91') && digits.length >= 12) {
        digits = digits.substring(2);
      } else if (digits.startsWith('0') && digits.length >= 11) {
        digits = digits.substring(1);
      }
    }

    final maxLen = isIndia ? 10 : 15;

    // If user already entered maxLen digits and tries to type more, strictly reject the new input (keep oldValue)
    final oldDigits = oldValue.text.replaceAll(RegExp(r'\D'), '');
    if (oldDigits.length >= maxLen && digits.length > oldDigits.length) {
      return oldValue;
    }

    // Strictly limit mobile numbers to maxLen digits (first 10 digits, never slice from end)
    if (digits.length > maxLen) {
      digits = digits.substring(0, maxLen);
    }

    final int newOffset = digits.length < newValue.selection.end
        ? digits.length
        : newValue.selection.end.clamp(0, digits.length);

    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: newOffset),
    );
  }
}

/// Matches the uploaded login design: navy arch top, logo, white card with
/// mobile/password, red Login, Google, OTP, trust badges footer.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with WidgetsBindingObserver {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true, _busy = false;
  CountryCode _selectedCountry = kWorldCountryCodes.first;

  // Persistent In-Card Password Reset State
  bool _isForgotMode = false;
  bool _otpSent = false;
  bool _isResetting = false;
  String? _dialogError;
  String _maskedEmail = '';
  final _resetEmailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _hideNewPass = true;
  bool _hideConfirmPass = true;
  dynamic _windowFocusSub;

  String? get _phoneHelperText {
    final val = _phone.text.trim();
    if (val.isEmpty) return null;

    final isEmail = val.contains('@');
    final isBenId = val.toUpperCase().startsWith('BEN') ||
        val.toUpperCase().startsWith('ABH') ||
        val.startsWith('user_');

    if (isEmail) {
      if (RegExp(r'^[\w\.\-]+@[\w\-]+\.[\w\.\-]+$').hasMatch(val)) {
        return '✅ Valid email format';
      }
      return null;
    }

    if (isBenId) {
      if (val.length >= 6) {
        return '✅ Valid Beneficiary ID format';
      }
      return null;
    }

    final hasLetters = RegExp(r'[a-zA-Z]').hasMatch(val);
    final isPureDigits = RegExp(r'^\d+$').hasMatch(val);

    if (!hasLetters && isPureDigits) {
      if (_selectedCountry.code == '+91') {
        if (val.length == 10) {
          return '✅ Valid 10-digit mobile number';
        }
      } else {
        if (val.length >= 7 && val.length <= 15) {
          return '✅ Valid mobile number';
        }
      }
    }
    return null;
  }

  String? get _phoneErrorText {
    final val = _phone.text.trim();
    if (val.isEmpty) return null;

    final isEmail = val.contains('@');
    final isBenId = val.toUpperCase().startsWith('BEN') ||
        val.toUpperCase().startsWith('ABH') ||
        val.startsWith('user_');

    if (isEmail || isBenId) return null;

    final hasLetters = RegExp(r'[a-zA-Z]').hasMatch(val);
    if (hasLetters) {
      return '⚠️ Mobile number cannot contain letters or symbols';
    }

    final isPureDigits = RegExp(r'^\d+$').hasMatch(val);
    if (!isPureDigits) {
      return '⚠️ Enter a valid 10-digit mobile number';
    }

    if (_selectedCountry.code == '+91') {
      if (val.length < 10) {
        return '⚠️ Mobile number must be 10 digits (${val.length}/10)';
      }
      if (val.length > 10) {
        return '⚠️ Mobile number must be exactly 10 digits';
      }
    } else {
      if (val.length < 7) {
        return '⚠️ Enter a valid mobile number';
      }
    }

    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
    AuthService.signOut();
    WidgetsBinding.instance.addObserver(this);
    // 1. Synchronous localStorage recovery on web so screen 0 never loses OTP mode when switching apps
    final pending = WebResetStorage.getPendingReset();
    if (pending != null) {
      _isForgotMode = true;
      _otpSent = true;
      _resetEmailCtrl.text = pending['email'] ?? '';
      _maskedEmail = pending['masked'] ?? _resetEmailCtrl.text;
    }
    // 2. Window focus listener for returning from Gmail/browser app switch
    _windowFocusSub = WebResetStorage.onWindowFocus(() {
      _checkPendingPasswordReset();
    });
    // 3. Fallback async check via SharedPreferences
    _checkPendingPasswordReset();
  }

  @override
  void dispose() {
    try {
      _windowFocusSub?.cancel();
    } catch (_) {}
    WidgetsBinding.instance.removeObserver(this);
    _phone.dispose();
    _password.dispose();
    _resetEmailCtrl.dispose();
    _otpCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingPasswordReset();
    }
  }

  Future<void> _checkPendingPasswordReset() async {
    // Check synchronous storage first
    final pending = WebResetStorage.getPendingReset();
    if (pending != null) {
      if (mounted) {
        setState(() {
          _isForgotMode = true;
          _otpSent = true;
          if (_resetEmailCtrl.text.isEmpty) {
            _resetEmailCtrl.text = pending['email'] ?? '';
          }
          _maskedEmail = pending['masked'] ?? _resetEmailCtrl.text;
          _dialogError = null;
        });
      }
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString('abhayam_pending_reset_email');
      final masked = prefs.getString('abhayam_pending_reset_masked_email');
      final ts = prefs.getInt('abhayam_pending_reset_timestamp');
      if (email != null && email.isNotEmpty && ts != null) {
        final diffMinutes = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts)).inMinutes;
        // If within 25 minutes, automatically resume the OTP screen!
        if (diffMinutes < 25) {
          if (mounted) {
            setState(() {
              _isForgotMode = true;
              _otpSent = true;
              _resetEmailCtrl.text = email;
              _maskedEmail = (masked != null && masked.isNotEmpty) ? masked : email;
              _dialogError = null;
            });
          }
          return;
        } else {
          // Expired
          await _clearPendingResetPrefs();
        }
      }
    } catch (_) {}
  }

  Future<void> _savePendingResetPrefs(String email, String masked) async {
    WebResetStorage.savePendingReset(email, masked);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('abhayam_pending_reset_email', email);
      await prefs.setString('abhayam_pending_reset_masked_email', masked);
      await prefs.setInt('abhayam_pending_reset_timestamp', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<void> _clearPendingResetPrefs() async {
    WebResetStorage.clearPendingReset();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('abhayam_pending_reset_email');
      await prefs.remove('abhayam_pending_reset_masked_email');
      await prefs.remove('abhayam_pending_reset_timestamp');
    } catch (_) {}
  }

  void _startForgotMode() {
    final currentInput = _phone.text.trim();
    if (currentInput.contains('@') && currentInput.contains('.')) {
      _resetEmailCtrl.text = currentInput;
    }
    setState(() {
      _isForgotMode = true;
      _dialogError = null;
    });
  }

  void _cancelForgotMode() {
    _clearPendingResetPrefs();
    setState(() {
      _isForgotMode = false;
      _otpSent = false;
      _dialogError = null;
      _otpCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
    });
  }

  Future<void> _sendResetOtp() async {
    final input = _resetEmailCtrl.text.trim();
    if (input.isEmpty || !input.contains('@') || !input.contains('.')) {
      setState(() => _dialogError = 'Please enter a valid registered Email Address.');
      return;
    }
    setState(() {
      _isResetting = true;
      _dialogError = null;
    });
    try {
      final target = await AuthService.requestPasswordResetOtp(
        input,
        email: input,
      );
      await _savePendingResetPrefs(input, target);
      if (mounted) {
        setState(() {
          _otpSent = true;
          _maskedEmail = target;
          _isResetting = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _dialogError = _parseFriendlyError(e);
          _isResetting = false;
        });
      }
    }
  }

  Future<void> _confirmResetPassword() async {
    final otp = _otpCtrl.text.trim();
    final newPass = _newPassCtrl.text.trim();
    final confirmPass = _confirmPassCtrl.text.trim();
    final email = _resetEmailCtrl.text.trim();

    if (otp.length < 6) {
      setState(() => _dialogError = 'Please enter the 6-digit OTP code received in your email.');
      return;
    }
    if (newPass.isEmpty) {
      setState(() => _dialogError = 'Please enter a new password.');
      return;
    }
    if (newPass.length < 6) {
      setState(() => _dialogError = 'Password must be at least 6 characters.');
      return;
    }
    if (newPass != confirmPass) {
      setState(() => _dialogError = 'Passwords do not match. Please re-enter.');
      return;
    }

    setState(() {
      _isResetting = true;
      _dialogError = null;
    });

    try {
      await AuthService.resetPasswordWithOtp(
        phoneOrEmail: email,
        email: email,
        otp: otp,
        newPassword: newPass,
      );
      await _clearPendingResetPrefs();
      if (mounted) {
        setState(() {
          _isResetting = false;
          _isForgotMode = false;
          _otpSent = false;
          _password.text = newPass;
          _otpCtrl.clear();
          _newPassCtrl.clear();
          _confirmPassCtrl.clear();
        });
        _snack('✅ Password reset successfully! Please login with your new password.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _dialogError = _parseFriendlyError(e);
          _isResetting = false;
        });
      }
    }
  }

  Future<void> _login() async {
    if (_busy) return;
    final rawInput = _phone.text.trim();
    if (rawInput.isEmpty) {
      _snack('⚠️ Please enter your mobile number or Beneficiary ID');
      return;
    }
    final cleanPassword = _password.text.trim();
    if (cleanPassword.isEmpty) {
      _snack('⚠️ Please enter your password');
      return;
    }

    String identifierToUse;
    final isEmail = rawInput.contains('@');
    final isBenId = rawInput.toUpperCase().startsWith('BEN') ||
        rawInput.toUpperCase().startsWith('ABH') ||
        rawInput.startsWith('user_');
    final isUsername = RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(rawInput) &&
        RegExp(r'[a-zA-Z]').hasMatch(rawInput);

    if (isEmail || isBenId || isUsername) {
      identifierToUse = rawInput;
    } else {
      if (RegExp(r'[a-zA-Z]').hasMatch(rawInput)) {
        _snack('⚠️ Mobile number cannot contain letters or symbols');
        return;
      }
      var cleanPhone = rawInput.replaceAll(RegExp(r'\D'), '');
      if (cleanPhone.length == 12 && cleanPhone.startsWith('91')) {
        cleanPhone = cleanPhone.substring(2);
      } else if (cleanPhone.length == 11 && cleanPhone.startsWith('0')) {
        cleanPhone = cleanPhone.substring(1);
      } else if (cleanPhone.length > 10) {
        cleanPhone = cleanPhone.substring(0, 10);
      } else if (cleanPhone.length == 10 && cleanPhone.startsWith('0')) {
        cleanPhone = cleanPhone.substring(1);
      }
      if (cleanPhone.length != 10) {
        _snack('⚠️ Mobile number must be exactly 10 digits (you entered ${cleanPhone.length} digits)');
        return;
      }
      identifierToUse = cleanPhone;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      await AuthService.signIn(identifierToUse, cleanPassword);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RoleRouter()),
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      _snack(_parseFriendlyError(e));
      setState(() => _busy = false);
    }
  }

  String _parseFriendlyError(dynamic e) {
    var clean = e.toString().replaceAll('Exception:', '').trim();
    clean = clean.replaceFirst(RegExp(r'^HTTP\s*\d+:\s*'), '').trim();
    if (clean.contains('{') && clean.contains('}')) {
      try {
        final start = clean.indexOf('{');
        final end = clean.lastIndexOf('}');
        final parsed = jsonDecode(clean.substring(start, end + 1));
        if (parsed is Map) {
          if (parsed['error'] != null && parsed['error'].toString().trim().isNotEmpty) {
            clean = parsed['error'].toString().trim();
          } else if (parsed['message'] != null && parsed['message'].toString().trim().isNotEmpty) {
            clean = parsed['message'].toString().trim();
          }
        }
      } catch (_) {}
    }
    clean = clean.replaceAll(r'\u26a0\ufe0f', '⚠️').replaceAll(r'\u26a0', '⚠️');
    return clean.isEmpty ? 'An error occurred. Please try again.' : clean;
  }

  void _showForgotPasswordDialog() => _startForgotMode();

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Widget _buildResetPasswordCard(TextTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.navy.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.lock_reset_rounded, color: AppColors.navy, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reset Password',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                  Text(
                    _otpSent ? 'Step 2: Enter OTP & New Password' : 'Step 1: Verify Email Address',
                    style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, color: AppColors.textGrey, size: 20),
              onPressed: _cancelForgotMode,
              tooltip: 'Back to Login',
            ),
          ],
        ),
        if (_dialogError != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _dialogError!.startsWith('⚠️') ? _dialogError!.replaceFirst('⚠️', '').trim() : _dialogError!,
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (!_otpSent) ...[
          const Text(
            'Enter your registered Email Address to receive a 6-digit verification code.',
            style: TextStyle(fontSize: 13, color: AppColors.textGrey, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _resetEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            decoration: const InputDecoration(
              labelText: 'Registered Email Address *',
              hintText: 'e.g. name@email.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isResetting ? null : _sendResetOtp,
              child: _isResetting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: AppProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                    )
                  : const Text('Send Reset OTP', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: _cancelForgotMode,
              icon: const Icon(Icons.arrow_back_rounded, size: 16, color: AppColors.navy),
              label: const Text('Back to Login', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.mark_email_read_rounded, color: Color(0xFF059669), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'OTP sent to $_maskedEmail',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF065F46), fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '💡 You can safely switch to your Gmail app to check the code. When you switch back, this screen will stay ready for you.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF047857), height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold, color: AppColors.navy),
            decoration: const InputDecoration(
              labelText: '6-Digit OTP Code *',
              hintText: '• • • • • •',
              counterText: '',
              prefixIcon: Icon(Icons.pin_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _newPassCtrl,
            obscureText: _hideNewPass,
            decoration: InputDecoration(
              labelText: 'New Password *',
              hintText: 'At least 6 characters',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                icon: Icon(_hideNewPass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _hideNewPass = !_hideNewPass),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _confirmPassCtrl,
            obscureText: _hideConfirmPass,
            decoration: InputDecoration(
              labelText: 'Confirm New Password *',
              hintText: 'Re-enter same password',
              prefixIcon: const Icon(Icons.check_circle_outline_rounded),
              suffixIcon: IconButton(
                icon: Icon(_hideConfirmPass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _hideConfirmPass = !_hideConfirmPass),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.green,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isResetting ? null : _confirmResetPassword,
              child: _isResetting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: AppProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                    )
                  : const Text('Confirm & Save New Password', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _isResetting ? null : _sendResetOtp,
                child: const Text('Resend OTP', style: TextStyle(color: AppColors.navy, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _otpSent = false;
                  _dialogError = null;
                }),
                child: const Text('Change Email', style: TextStyle(color: AppColors.navy, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: _cancelForgotMode,
                child: const Text('Back to Login', style: TextStyle(color: AppColors.textGrey, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 485),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.cream,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(children: [
              // Navy dome arch behind the logo (matches design)
              const Stack(alignment: Alignment.topCenter, children: [
                TopArch(height: 88),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Column(children: [
                      BrandLogo(size: 130),
                      SizedBox(height: 6),
                      LoveSupportService(),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: InfoCard(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOutCubic,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: child,
                      ),
                      child: _isForgotMode
                          ? KeyedSubtree(
                              key: const ValueKey('forgot_mode'),
                              child: _buildResetPasswordCard(t),
                            )
                          : KeyedSubtree(
                              key: const ValueKey('login_mode'),
                              child: Column(children: [
                    const Text(
                      'Welcome Back!',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Login to your ABHAYAM account',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textGrey,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                      inputFormatters: [
                        _SmartPhoneInputFormatter(getCountryCode: () => _selectedCountry.code),
                      ],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Mobile Number',
                        counterText: '',
                        prefixIcon: CountryCodePicker(
                          selected: _selectedCountry,
                          onChanged: (val) => setState(() => _selectedCountry = val),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        helperText: _phoneHelperText,
                        helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.bold, fontSize: 11.5),
                        helperMaxLines: 2,
                        errorText: _phoneErrorText,
                        errorMaxLines: 2,
                        errorStyle: const TextStyle(color: AppColors.red, fontSize: 11.5, height: 1.25),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _password,
                      obscureText: _hide,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _login(),
                      decoration: InputDecoration(
                        hintText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                              _hide ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        focusNode: FocusNode(skipTraversal: true),
                        onPressed: _startForgotMode,
                        child: const Text('Forgot Password?',
                            style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.red,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _busy ? null : _login,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 150),
                          child: _busy
                            ? const Row(key: ValueKey('signing_in'),
                                mainAxisSize: MainAxisSize.min, children: [
                                  SizedBox.square(dimension: 18, child: AppProgressIndicator(
                                    color: AppColors.navy, strokeWidth: 2)),
                                  SizedBox(width: 10),
                                  Text('Signing in…', style: TextStyle(color: AppColors.navy)),
                                ])
                            : const Text('Login', key: ValueKey('login'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text("Don't have an account? ", style: t.bodyMedium),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const RegisterScreen()),
                            );
                          },
                          child: const Text(
                            'Register Now',
                            style: TextStyle(
                              color: AppColors.red,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
              const SizedBox(height: 20),

              const SizedBox(height: 24),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 26),
                child: Row(children: [
                  _TrustBadge(Icons.verified_user, Color(0xFFFFEBEE), AppColors.red,
                      'Secure Data', 'Encrypted & Protected'),
                  _TrustBadge(Icons.headset_mic, Color(0xFFE8EAF6), AppColors.navy,
                      'Care Support', 'Assistance When Needed'),
                  _TrustBadge(Icons.diversity_3, Color(0xFFE8F5E9), AppColors.green,
                      'Trusted Care', 'Compassionate & Reliable'),
                ]),
              ),
              const SizedBox(height: 20),
              Text('Version 1.0.0',
                  style: t.bodyMedium!.copyWith(fontSize: 12.5)),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TrustBadge extends StatelessWidget {
  final IconData icon;
  final Color bg, fg;
  final String title, sub;
  const _TrustBadge(this.icon, this.bg, this.fg, this.title, this.sub);
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Column(children: [
        CircleAvatar(radius: 22, backgroundColor: bg, child: Icon(icon, color: fg, size: 22)),
        const SizedBox(height: 6),
        Text(title,
            style: t.bodyLarge!
                .copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
        Text(sub,
            textAlign: TextAlign.center,
            style: t.bodyMedium!.copyWith(fontSize: 11)),
      ]),
    );
  }
}
