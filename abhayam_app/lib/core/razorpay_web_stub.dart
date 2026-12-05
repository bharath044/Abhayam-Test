typedef RazorpaySuccessCb = void Function(String paymentId, String orderId, String signature);
typedef RazorpayErrorCb = void Function(int code, String message);

void openRazorpayWebPlatform({
  required Map<String, dynamic> options,
  required RazorpaySuccessCb onSuccess,
  required RazorpayErrorCb onError,
}) {
  // Mobile platforms use native razorpay_flutter plugin
}
