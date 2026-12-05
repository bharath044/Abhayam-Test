import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'role_router.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _sent = false, _busy = false;

  Future<void> _send() async {
    if (_phone.text.trim().length < 10) return _snack('Enter a valid mobile number');
    setState(() => _busy = true);
    try {
      await AuthService.sendOtp(_phone.text.trim());
      setState(() => _sent = true);
      _snack('OTP sent to +91 ${_phone.text.trim()}');
    } catch (e) {
      _snack('Could not send OTP. SMS provider may not be configured.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    try {
      await AuthService.verifyOtp(_phone.text.trim(), _otp.text.trim());
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const RoleRouter()), (_) => false);
    } catch (e) {
      _snack('Invalid OTP. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Login with OTP')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(children: [
          const SizedBox(height: 10),
          const BrandLogo(size: 150),
          const SizedBox(height: 24),
          InfoCard(
            child: Column(children: [
              Text(_sent ? 'Enter the OTP' : 'No password needed',
                  style: t.titleLarge),
              const SizedBox(height: 6),
              Text(
                  _sent
                      ? 'We sent a 6-digit code to +91 ${_phone.text.trim()}'
                      : 'We will send a one-time code to your mobile number.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium),
              const SizedBox(height: 20),
              if (!_sent)
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: const InputDecoration(
                    hintText: 'Mobile Number (10 digits)',
                    prefixIcon: Icon(Icons.smartphone),
                    prefixText: '+91 ',
                    counterText: '',
                  ),
                )
              else
                TextField(
                  controller: _otp,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: t.headlineMedium!.copyWith(letterSpacing: 10),
                  decoration: const InputDecoration(counterText: ''),
                ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: _busy ? null : (_sent ? _verify : _send),
                child: Text(_sent ? 'Verify & Login' : 'Send OTP'),
              ),
              if (_sent)
                TextButton(
                    onPressed: _busy ? null : _send,
                    child: const Text('Resend OTP',
                        style: TextStyle(color: AppColors.navy))),
            ]),
          ),
        ]),
      ),
    );
  }
}
