import 'razorpay_web_stub.dart'
    if (dart.library.html) 'razorpay_web_impl.dart';

export 'razorpay_web_stub.dart';

void openRazorpayWeb({
  required Map<String, dynamic> options,
  required RazorpaySuccessCb onSuccess,
  required RazorpayErrorCb onError,
}) {
  openRazorpayWebPlatform(
    options: options,
    onSuccess: onSuccess,
    onError: onError,
  );
}
