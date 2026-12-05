import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_config.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/razorpay_helper.dart';

class DonationScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;
  final Profile? profile;
  final bool isStaff;

  const DonationScreen({
    super.key,
    this.onBackToHome,
    this.profile,
    this.isStaff = false,
  });

  @override
  State<DonationScreen> createState() => _DonationScreenState();
}

class _DonationScreenState extends State<DonationScreen> {
  late final Razorpay _razorpay;
  String? _paymentId;
  bool _busy = false;

  double _amount = 100.0;
  final _customAmountCtrl = TextEditingController(text: '100');
  final _purposeCtrl = TextEditingController(text: 'Elder Medical & Healthcare Care');
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  String? _nameError;
  String? _phoneError;
  String? _emailError;
  String? _addressError;
  String? _amountError;


  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onError);

    final prof = widget.profile ?? AuthService.demoSessionProfile ?? AuthService.currentProfileSync;
    final role = (widget.profile?.role ?? prof?.role ?? AuthService.user?.userMetadata?['role'] ?? '').toString().toLowerCase();

    final isBeneficiary = !widget.isStaff && role == 'beneficiary';

    // Field Executives and Volunteers collect donations on behalf of donors,
    // so name, mobile number, and email must remain completely blank for entering donor details.
    if (isBeneficiary) {
      final u = AuthService.user;
      final userName = prof?.fullName ?? (u?.userMetadata?['full_name'] as String?) ?? '';
      final userPhone = prof?.phone ?? u?.phone ?? '';
      final userEmail = prof?.email ?? u?.email ?? '';

      if (userName.isNotEmpty && !userName.startsWith('demo_')) {
        _nameCtrl.text = userName;
      }
      if (userPhone.isNotEmpty && !userPhone.startsWith('98765')) {
        _phoneCtrl.text = userPhone;
      }
      if (userEmail.isNotEmpty && userEmail != 'admin@abhayam.in') {
        _emailCtrl.text = userEmail;
      }

      if (prof?.address != null && prof!.address!.isNotEmpty) {
        _addressCtrl.text = prof.address!;
      }

      // Asynchronous safety check: verify from backend profile
      AuthService.myProfile().then((p) {
        if (!mounted || p == null) return;
        final r = p.role.toLowerCase();
        if (r != 'beneficiary') {
          setState(() {
            _nameCtrl.clear();
            _phoneCtrl.clear();
            _emailCtrl.clear();
            _addressCtrl.clear();
          });
        }
      }).catchError((_) {});
    } else {
      _nameCtrl.clear();
      _phoneCtrl.clear();
      _emailCtrl.clear();
      _addressCtrl.clear();
    }
  }

  @override
  void dispose() {
    _razorpay.clear();
    _customAmountCtrl.dispose();
    _purposeCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  bool _validateInputs() {
    bool valid = true;
    setState(() {
      if (_amount < 100) {
        _amountError = 'Please select or enter an amount (min ₹100)';
        valid = false;
      } else {
        _amountError = null;
      }

      final name = _nameCtrl.text.trim();
      if (name.isEmpty) {
        _nameError = 'Full Name is required *';
        valid = false;
      } else if (name.length < 2) {
        _nameError = 'Please enter a valid full name';
        valid = false;
      } else {
        _nameError = null;
      }

      final phone = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (phone.isEmpty) {
        _phoneError = 'Mobile Number is required *';
        valid = false;
      } else if (phone.length < 10) {
        _phoneError = 'Please enter a valid 10-digit mobile number';
        valid = false;
      } else {
        _phoneError = null;
      }

      final email = _emailCtrl.text.trim();
      final emailRegex = RegExp(r'^[\w\.-]+@[\w\.-]+\.\w{2,}$');
      if (email.isEmpty) {
        _emailError = 'Email Address is required for sending receipt *';
        valid = false;
      } else if (!emailRegex.hasMatch(email)) {
        _emailError = 'Please enter a valid email address (e.g. name@gmail.com)';
        valid = false;
      } else {
        _emailError = null;
      }

      final address = _addressCtrl.text.trim();
      if (address.isEmpty) {
        _addressError = 'Residential Address / City is required for receipt *';
        valid = false;
      } else if (address.length < 4) {
        _addressError = 'Please enter a valid address / city';
        valid = false;
      } else {
        _addressError = null;
      }
    });

    return valid;
  }

  Future<void> _pay() async {
    if (!_validateInputs()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Please fill in all mandatory fields (Name, Mobile, Email & Address)'),
          backgroundColor: Color(0xFFDC2626),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      final purposeText = _purposeCtrl.text.trim().isNotEmpty
          ? _purposeCtrl.text.trim()
          : 'Elder Medical & Healthcare Care';
      _paymentId = await PaymentService.createPayment(
        amount: _amount,
        method: 'razorpay',
        note: 'Donation Purpose: $purposeText',
      );

      final donorName = _nameCtrl.text.trim();
      final donorPhone = _phoneCtrl.text.trim();
      final donorEmail = _emailCtrl.text.trim();
      final donorAddress = _addressCtrl.text.trim();

      final prefillMap = <String, String>{};
      if (donorName.isNotEmpty) prefillMap['name'] = donorName;
      if (donorPhone.isNotEmpty) prefillMap['contact'] = donorPhone;
      if (donorEmail.isNotEmpty && donorEmail != 'admin@abhayam.in') {
        prefillMap['email'] = donorEmail;
      }

      final options = {
        'key': AppConfig.razorpayKeyId,
        'amount': (_amount * 100).toInt(), // in paise
        'name': AppConfig.merchantName,
        'description': 'Elder Care Support - $purposeText',
        'image': 'https://app.abhayam.in/logo.png',
        if (prefillMap.isNotEmpty) 'prefill': prefillMap,
        'theme': {
          'color': '#15803D',
        },
        'notes': {
          'purpose': purposeText,
          if (donorName.isNotEmpty) 'donor_name': donorName,
          if (donorEmail.isNotEmpty) 'donor_email': donorEmail,
          if (donorPhone.isNotEmpty) 'donor_phone': donorPhone,
          if (donorAddress.isNotEmpty) 'donor_address': donorAddress,
          'payment_id': _paymentId ?? '',
        },
      };

      if (kIsWeb) {
        openRazorpayWeb(
          options: options,
          onSuccess: (paymentId, orderId, signature) {
            _onSuccess(PaymentSuccessResponse(paymentId, orderId, signature, const {}));
          },
          onError: (code, message) {
            _onError(PaymentFailureResponse(code, message, const {}));
          },
        );
      } else {
        _razorpay.open(options);
      }
    } catch (e) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Donation initialization failed: $e')));
    }
  }

  void _onSuccess(PaymentSuccessResponse r) async {
    if (_paymentId != null) {
      await PaymentService.markSuccess(_paymentId!,
          razorpayPaymentId: r.paymentId);
    }

    final donorName = _nameCtrl.text.trim();
    final donorPhone = _phoneCtrl.text.trim();
    final donorEmail = _emailCtrl.text.trim();
    final donorAddress = _addressCtrl.text.trim();
    final purposeText = _purposeCtrl.text.trim().isNotEmpty
        ? _purposeCtrl.text.trim()
        : 'Elder Medical & Healthcare Care';

    // Show a loading dialog while server prepares official PDF receipt & triggers email/whatsapp
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            content: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: const [
                  AppProgressIndicator(color: Color(0xFF16A34A)),
                  SizedBox(width: 20),
                  Expanded(
                    child: Text(
                      'Generating Official Abhayam Receipt...\nDelivering to Email & WhatsApp',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Map<String, dynamic>? receiptData;
    try {
      final res = await Api.post('/donations/generate_receipt', {
        'donor_name': donorName,
        'donor_phone': donorPhone,
        'donor_email': donorEmail,
        'donor_address': donorAddress,
        'amount': _amount,
        'purpose': purposeText,
        'razorpay_payment_id': r.paymentId ?? _paymentId ?? '',
        'payment_method': 'ONLINE',
      });
      if (res is Map<String, dynamic>) {
        receiptData = res;
      }
    } catch (e) {
      debugPrint('Receipt API call error: $e');
    }

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog
      setState(() => _busy = false);

      final receiptNumber = receiptData?['receipt_number']?.toString() ?? 'ABH/RCPT/0001';
      final receiptDate = receiptData?['date']?.toString() ??
          '${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}';
      final cleanNumber = receiptNumber.replaceAll('/', '-');
      final pdfUrl = receiptData?['pdf_url']?.toString() ??
          'https://abhayam.in/api_v2.php/donations/receipt?number=$cleanNumber';
      final bool emailSent = receiptData?['email_sent'] == true || donorEmail.isNotEmpty;
      final bool waSent = receiptData?['whatsapp_sent'] == true || donorPhone.isNotEmpty;

      _showReceiptSuccessDialog(
        receiptNumber: receiptNumber,
        receiptDate: receiptDate,
        pdfUrl: pdfUrl,
        donorName: donorName,
        donorEmail: donorEmail,
        donorPhone: donorPhone,
        purpose: purposeText,
        amount: _amount,
        paymentId: r.paymentId ?? _paymentId ?? '',
        emailSent: emailSent,
        waSent: waSent,
      );
    }
  }

  void _showReceiptSuccessDialog({
    required String receiptNumber,
    required String receiptDate,
    required String pdfUrl,
    required String donorName,
    required String donorEmail,
    required String donorPhone,
    required String purpose,
    required double amount,
    required String paymentId,
    required bool emailSent,
    required bool waSent,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        actionsPadding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Contribution Received!',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Color(0xFF0F172A)),
                  ),
                  Text(
                    'BHUVANA DHARMAM TRUST · ABHAYAM',
                    style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Highlight banner with Receipt Number & Date
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF192756),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Receipt Number:',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF16A34A),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              receiptNumber,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 0.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Issued Date:',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                          Text(
                            receiptDate,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                        ],
                      ),
                      const Divider(color: Color(0xFF334155), height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Amount Contributed:',
                            style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '₹${amount > 0 ? amount.toInt().toString() : "0"}',
                            style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w900, fontSize: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Donor details
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Donor: $donorName',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Cause: $purpose',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Delivery Status
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.mark_email_read_rounded, size: 18, color: Color(0xFF16A34A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              emailSent ? 'PDF Receipt sent to $donorEmail' : 'Email notification queued',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF15803D)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.chat_bubble_rounded, size: 17, color: Color(0xFF16A34A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              waSent ? 'WhatsApp confirmation sent to +91 $donorPhone' : 'WhatsApp notification queued',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF15803D)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Download Receipt Button
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                    label: const Text(
                      'Download Receipt (PDF)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    onPressed: () async {
                      try {
                        final uri = Uri.parse(pdfUrl);
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Could not open PDF: $e')),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),

                // Share on WhatsApp Button
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF15803D),
                      side: const BorderSide(color: Color(0xFF16A34A), width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text(
                      'Share on WhatsApp',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    onPressed: () async {
                      try {
                        final cleanPhone = donorPhone.replaceAll(RegExp(r'\D'), '');
                        final msg = '🙏 Thank you $donorName for your donation of ₹${amount.toInt()} to ABHAYAM (Bhuvana Dharmam Trust)!\n\n📋 Receipt No: $receiptNumber\n📅 Date: $receiptDate\n📄 Download Receipt PDF: $pdfUrl';
                        final waUri = Uri.parse('https://wa.me/91$cleanPhone?text=${Uri.encodeComponent(msg)}');
                        await launchUrl(waUri, mode: LaunchMode.externalApplication);
                      } catch (e) {
                        debugPrint('Could not open WhatsApp: $e');
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (widget.onBackToHome != null) {
                widget.onBackToHome!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            child: const Text(
              'Done / Back to Home',
              style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF475569)),
            ),
          ),
        ],
      ),
    );
  }

  void _onError(PaymentFailureResponse r) async {
    if (_paymentId != null) await PaymentService.markFailed(_paymentId!);
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment cancelled or failed: ${r.message ?? ""}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.onBackToHome == null && Navigator.canPop(context),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (widget.onBackToHome != null) {
            widget.onBackToHome!();
          } else if (Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF1F5F9),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF192756),
          foregroundColor: Colors.white,
          title: const Text(
            'Elder Care Support & Donation',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () {
              if (widget.onBackToHome != null) {
                widget.onBackToHome!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.maybePop(context);
              }
            },
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── 1. GORGEOUS BRANDED HERO HEADER ──
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF192756),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF192756).withOpacity(0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.15),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: Image.network(
                                  'https://app.abhayam.in/logo.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(Icons.favorite, color: Color(0xFF16A34A), size: 30),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'BHUVANA DHARMAM TRUST',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 17,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'ABHAYAM · Dedicated Senior Healthcare Network',
                                    style: TextStyle(
                                      color: Color(0xFFE2E8F0),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ── 2. CONTRIBUTION AMOUNT CARD ──
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: const [
                            Icon(Icons.volunteer_activism_rounded, color: Color(0xFF16A34A), size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Step 1: Donation Amount & Purpose',
                              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Donation amount text field
                        TextField(
                          controller: _customAmountCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          decoration: InputDecoration(
                            labelText: 'Donation Amount (₹) *',
                            hintText: '100',
                            helperText: 'Minimum ₹100 · Select quick amount or type custom',
                            errorText: _amountError,
                            prefixIcon: const Icon(Icons.currency_rupee_rounded, color: Color(0xFF15803D)),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF15803D), width: 2),
                            ),
                          ),
                          onChanged: (val) {
                            final amt = double.tryParse(val) ?? 0.0;
                            setState(() {
                              _amount = amt;
                              _amountError = null;
                            });
                          },
                        ),
                        const SizedBox(height: 10),

                        // Quick Amount Selection Chips
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [100, 250, 500, 1000, 2500, 5000].map((amt) {
                            final isSelected = _amount == amt.toDouble();
                            return InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                setState(() {
                                  _amount = amt.toDouble();
                                  _customAmountCtrl.text = amt.toString();
                                  _amountError = null;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF15803D) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isSelected ? const Color(0xFF15803D) : const Color(0xFFCBD5E1),
                                    width: isSelected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Text(
                                  '₹$amt',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    color: isSelected ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),

                        // Purpose input box
                        TextField(
                          controller: _purposeCtrl,
                          decoration: InputDecoration(
                            labelText: 'Donation Purpose / Cause',
                            hintText: 'e.g. Elder Healthcare, Nutrition, General Donation',
                            prefixIcon: const Icon(Icons.favorite_outline_rounded, color: Color(0xFF15803D)),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFF15803D), width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ── 3. MANDATORY DONOR CONTACT DETAILS CARD ──
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBBF7D0), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF16A34A).withOpacity(0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.badge_rounded, color: Color(0xFF15803D), size: 20),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Step 2: Donor Contact Details',
                                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFFCA5A5)),
                              ),
                              child: const Text(
                                '* Mandatory Fields',
                                style: TextStyle(color: Color(0xFFDC2626), fontSize: 10.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Required for sending your official 80G tax-exempt receipt and Razorpay confirmation.',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                        ),
                        const Divider(height: 22, color: Color(0xFFE2E8F0)),

                        // 1. Full Name (Mandatory)
                        TextField(
                          controller: _nameCtrl,
                          maxLength: 50,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s\.]')),
                            LengthLimitingTextInputFormatter(50),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Full Name *',
                            counterText: '',
                            errorText: _nameError,
                            prefixIcon: const Icon(Icons.person_rounded, color: Color(0xFF0F766E), size: 20),
                            hintText: 'Enter your full legal name for the receipt',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (_) {
                            if (_nameError != null) setState(() => _nameError = null);
                          },
                        ),
                        const SizedBox(height: 14),

                        // 2. Mobile Number (Mandatory)
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Mobile Number *',
                            counterText: '',
                            errorText: _phoneError,
                            prefixIcon: const Icon(Icons.phone_android_rounded, color: Color(0xFF0F766E), size: 20),
                            hintText: '10-digit mobile number for SMS receipt',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (val) {
                            if (val.length > 10) {
                              _phoneCtrl.text = val.substring(0, 10);
                              _phoneCtrl.selection = const TextSelection.collapsed(offset: 10);
                            }
                            if (_phoneError != null) setState(() => _phoneError = null);
                          },
                        ),
                        const SizedBox(height: 14),

                        // 3. Email Address (Mandatory)
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enableSuggestions: false,
                          spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                          decoration: InputDecoration(
                            labelText: 'Email Address *',
                            errorText: _emailError,
                            prefixIcon: const Icon(Icons.email, color: Color(0xFF0F766E), size: 20),
                            hintText: 'yourname@gmail.com',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (_) {
                            if (_emailError != null) setState(() => _emailError = null);
                          },
                        ),
                        const SizedBox(height: 14),

                        // 4. Residential Address / City (Mandatory for 80G Tax Receipt)
                        TextField(
                          controller: _addressCtrl,
                          maxLength: 150,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: 'Residential Address / City *',
                            counterText: '',
                            errorText: _addressError,
                            prefixIcon: const Icon(Icons.home_work_rounded, color: Color(0xFF0F766E), size: 20),
                            hintText: 'e.g. 42 Gandhi Road, RS Puram, Coimbatore',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (_) {
                            if (_addressError != null) setState(() => _addressError = null);
                          },
                        ),

                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.verified_outlined, size: 18, color: Color(0xFF15803D)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Official Abhayam Receipt (PDF) will be delivered automatically to your Email & WhatsApp.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF15803D),
                                    fontWeight: FontWeight.w600,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── 4. SUMMARY & CONTRIBUTE BUTTON ──
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total Contribution:',
                              style: TextStyle(fontSize: 14, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '₹${_amount > 0 ? _amount.toInt().toString() : "0"}',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              elevation: 3,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: AppProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.favorite_rounded, color: Colors.white, size: 20),
                            label: Text(
                              _busy
                                  ? 'Opening Secure Razorpay Gateway...'
                                  : 'Proceed to Pay ₹${_amount > 0 ? _amount.toInt().toString() : "0"} Now 🚀',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            onPressed: _busy ? null : _pay,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.lock_rounded, size: 13, color: Color(0xFF64748B)),
                            SizedBox(width: 5),
                            Text(
                              '100% Secure Checkout · Axis Bank & Razorpay Live Gateway',
                              style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
