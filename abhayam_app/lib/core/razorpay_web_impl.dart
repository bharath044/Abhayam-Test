// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'razorpay_web_stub.dart';
export 'razorpay_web_stub.dart';

void openRazorpayWebPlatform({
  required Map<String, dynamic> options,
  required RazorpaySuccessCb onSuccess,
  required RazorpayErrorCb onError,
}) {
  try {
    final jsonStr = jsonEncode(options);

    StreamSubscription? successSub;
    StreamSubscription? errorSub;

    successSub = html.window.on['razorpay_payment_success'].listen((html.Event event) {
      successSub?.cancel();
      errorSub?.cancel();
      if (event is html.CustomEvent && event.detail != null) {
        final detail = event.detail;
        final pId = detail['paymentId']?.toString() ?? '';
        final oId = detail['orderId']?.toString() ?? '';
        final sig = detail['signature']?.toString() ?? '';
        onSuccess(pId, oId, sig);
      } else {
        onSuccess('', '', '');
      }
    });

    errorSub = html.window.on['razorpay_payment_error'].listen((html.Event event) {
      successSub?.cancel();
      errorSub?.cancel();
      if (event is html.CustomEvent && event.detail != null) {
        final detail = event.detail;
        final code = int.tryParse(detail['code']?.toString() ?? '1') ?? 1;
        final msg = detail['message']?.toString() ?? 'Payment cancelled or failed';
        onError(code, msg);
      } else {
        onError(1, 'Payment cancelled or failed');
      }
    });

    // Invoke openRazorpayWebCheckout via JS or script injection
    final script = html.ScriptElement()
      ..text = 'if (window.openRazorpayWebCheckout) { window.openRazorpayWebCheckout(${jsonEncode(jsonStr)}); }';
    html.document.body?.children.add(script);
    script.remove();
  } catch (e) {
    onError(1, e.toString());
  }
}
