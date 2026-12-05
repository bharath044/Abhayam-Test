/// ABHAYAM · App configuration
/// Fill in your own keys before running.
class AppConfig {
  // ── VPS Live MySQL Backend REST API (V2) ──
  static const String apiBaseUrl = 'https://app.abhayam.in/api_v2.php';

  // ── Official Doctor Google Meet Room ──
  static const String doctorGoogleMeetUrl = 'https://meet.google.com/cmc-opvv-ndz';

  // ── Razorpay Live Credentials for BHUVANA DHARMAM TRUST ──
  static const String razorpayKeyId = 'rzp_live_TYF28SlC7a5zvD';
  static const String merchantName = 'Bhuvana Dharmam Trust';

  // ── Trust details ──
  static const String helplineNumber = '+91 95146 92026'; // Abhayam helpline
  static const String trustUpiId = 'abhayam@upi'; // for volunteer QR collection
  static const String websiteUrl = 'https://abhayam.in';

  // ── Outpatient support charge (Phase 1: ₹500–1000) ──
  static const double sosCharge = 500.0;
  static const double membershipCharge = 1000.0;
}
