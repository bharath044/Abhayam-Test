// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;

class WebSessionStorage {
  static bool get isSupported => true;

  static bool hasActiveSession() {
    try {
      final s = html.window.sessionStorage['abhayam_active_session'];
      return s != null && s.isNotEmpty;
    } catch (_) {
      return true;
    }
  }

  static void setActiveSession(String token) {
    try {
      html.window.sessionStorage['abhayam_active_session'] = token;
    } catch (_) {}
  }

  static void clearActiveSession() {
    try {
      html.window.sessionStorage.remove('abhayam_active_session');
    } catch (_) {}
  }
}

class WebResetStorage {
  static bool get isSupported => true;

  static Map<String, dynamic>? getPendingReset() {
    try {
      final email = html.window.localStorage['abhayam_pending_reset_email'];
      final masked = html.window.localStorage['abhayam_pending_reset_masked_email'];
      final tsStr = html.window.localStorage['abhayam_pending_reset_timestamp'];
      if (email != null && email.isNotEmpty && tsStr != null) {
        final ts = int.tryParse(tsStr);
        if (ts != null) {
          final diffMinutes = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts)).inMinutes;
          if (diffMinutes < 30) {
            return {'email': email, 'masked': (masked != null && masked.isNotEmpty) ? masked : email, 'ts': ts};
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static void savePendingReset(String email, String masked) {
    try {
      html.window.localStorage['abhayam_pending_reset_email'] = email;
      html.window.localStorage['abhayam_pending_reset_masked_email'] = masked;
      html.window.localStorage['abhayam_pending_reset_timestamp'] = DateTime.now().millisecondsSinceEpoch.toString();
    } catch (_) {}
  }

  static void clearPendingReset() {
    try {
      html.window.localStorage.remove('abhayam_pending_reset_email');
      html.window.localStorage.remove('abhayam_pending_reset_masked_email');
      html.window.localStorage.remove('abhayam_pending_reset_timestamp');
    } catch (_) {}
  }

  static dynamic onWindowFocus(void Function() callback) {
    try {
      return html.window.onFocus.listen((_) => callback());
    } catch (_) {
      return null;
    }
  }
}
