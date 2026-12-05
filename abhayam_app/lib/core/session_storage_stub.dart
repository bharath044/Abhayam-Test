class WebSessionStorage {
  static bool get isSupported => false;
  static bool hasActiveSession() => true;
  static void setActiveSession(String token) {}
  static void clearActiveSession() {}
}

class WebResetStorage {
  static bool get isSupported => false;
  static Map<String, dynamic>? getPendingReset() => null;
  static void savePendingReset(String email, String masked) {}
  static void clearPendingReset() {}
  static dynamic onWindowFocus(void Function() callback) => null;
}
