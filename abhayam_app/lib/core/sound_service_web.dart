// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:js' as js;
import 'dart:html' as html;

void playAlertTonePlatform() {
  try {
    if (js.context.hasProperty('playAbhayamChime')) {
      js.context.callMethod('playAbhayamChime');
      return;
    }
  } catch (_) {}

  try {
    final script = html.ScriptElement();
    script.text = '''(function(){ 
      try { 
        var AudioCtx = window.AudioContext || window.webkitAudioContext; 
        if (!AudioCtx) return; 
        var ctx = window._abhayamAudioCtx || new AudioCtx(); 
        window._abhayamAudioCtx = ctx; 
        if (ctx.state === 'suspended') { ctx.resume(); } 
        var now = ctx.currentTime; 
        for (var i = 0; i < 4; i++) { 
          var t = now + (i * 0.85); 
          var o1 = ctx.createOscillator(); 
          var g1 = ctx.createGain(); 
          o1.type = 'sine'; 
          o1.frequency.setValueAtTime(880, t); 
          g1.gain.setValueAtTime(0.6, t); 
          g1.gain.exponentialRampToValueAtTime(0.001, t + 0.25); 
          o1.connect(g1); 
          g1.connect(ctx.destination); 
          o1.start(t); 
          o1.stop(t + 0.25); 
          
          var o2 = ctx.createOscillator(); 
          var g2 = ctx.createGain(); 
          o2.type = 'triangle'; 
          o2.frequency.setValueAtTime(659.25, t + 0.22); 
          g2.gain.setValueAtTime(0.6, t + 0.22); 
          g2.gain.exponentialRampToValueAtTime(0.001, t + 0.50); 
          o2.connect(g2); 
          g2.connect(ctx.destination); 
          o2.start(t + 0.22); 
          o2.stop(t + 0.50); 

          var o3 = ctx.createOscillator(); 
          var g3 = ctx.createGain(); 
          o3.type = 'sine'; 
          o3.frequency.setValueAtTime(1046.5, t + 0.48); 
          g3.gain.setValueAtTime(0.55, t + 0.48); 
          g3.gain.exponentialRampToValueAtTime(0.001, t + 0.80); 
          o3.connect(g3); 
          g3.connect(ctx.destination); 
          o3.start(t + 0.48); 
          o3.stop(t + 0.80); 
        } 
      } catch(e) {} 
    })();''';
    html.document.body?.append(script);
    script.remove();
  } catch (_) {}
}

void playUpdateTonePlatform() {
  try {
    if (js.context.hasProperty('playAbhayamUpdateChime')) {
      js.context.callMethod('playAbhayamUpdateChime');
      return;
    }
  } catch (_) {}

  try {
    final script = html.ScriptElement();
    script.text = '''(function(){ 
      try { 
        var AudioCtx = window.AudioContext || window.webkitAudioContext; 
        if (!AudioCtx) return; 
        var ctx = window._abhayamAudioCtx || new AudioCtx(); 
        window._abhayamAudioCtx = ctx; 
        if (ctx.state === 'suspended') { ctx.resume(); } 
        var now = ctx.currentTime; 
        
        // Note 1: C5 (523.25 Hz)
        var o1 = ctx.createOscillator();
        var g1 = ctx.createGain();
        o1.type = 'sine';
        o1.frequency.setValueAtTime(523.25, now);
        g1.gain.setValueAtTime(0.45, now);
        g1.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
        o1.connect(g1);
        g1.connect(ctx.destination);
        o1.start(now);
        o1.stop(now + 0.22);

        // Note 2: E5 (659.25 Hz)
        var o2 = ctx.createOscillator();
        var g2 = ctx.createGain();
        o2.type = 'sine';
        o2.frequency.setValueAtTime(659.25, now + 0.18);
        g2.gain.setValueAtTime(0.45, now + 0.18);
        g2.gain.exponentialRampToValueAtTime(0.001, now + 0.42);
        o2.connect(g2);
        g2.connect(ctx.destination);
        o2.start(now + 0.18);
        o2.stop(now + 0.42);

        // Note 3: G5 (783.99 Hz)
        var o3 = ctx.createOscillator();
        var g3 = ctx.createGain();
        o3.type = 'triangle';
        o3.frequency.setValueAtTime(783.99, now + 0.38);
        g3.gain.setValueAtTime(0.5, now + 0.38);
        g3.gain.exponentialRampToValueAtTime(0.001, now + 0.85);
        o3.connect(g3);
        g3.connect(ctx.destination);
        o3.start(now + 0.38);
        o3.stop(now + 0.85);
      } catch(e) {} 
    })();''';
    html.document.body?.append(script);
    script.remove();
  } catch (_) {}
}

void showBrowserPushNotificationPlatform(String title, String body) {
  try {
    final script = html.ScriptElement();
    final safeTitle = title.replaceAll("'", "\\'").replaceAll('"', '\\"').replaceAll('\n', ' ');
    final safeBody = body.replaceAll("'", "\\'").replaceAll('"', '\\"').replaceAll('\n', ' ');
    script.text = '''(function(){ 
      try { 
        if (window.Notification && Notification.permission === "granted") {
          new Notification("$safeTitle", {
            body: "$safeBody",
            icon: "/favicon.png",
            badge: "/favicon.png",
            requireInteraction: true
          });
        } else if (window.Notification && Notification.permission !== "denied") {
          Notification.requestPermission().then(function(perm) {
            if (perm === "granted") {
              new Notification("$safeTitle", {
                body: "$safeBody",
                icon: "/favicon.png"
              });
            }
          });
        }
      } catch(e) {} 
    })();''';
    html.document.body?.append(script);
    script.remove();
  } catch (_) {}
}

void requestNotificationPermissionPlatform() {
  try {
    final script = html.ScriptElement();
    script.text = '''(function(){ 
      try { 
        if (window.Notification && Notification.permission === "default") {
          Notification.requestPermission();
        }
        var AudioCtx = window.AudioContext || window.webkitAudioContext; 
        if (AudioCtx) {
          var ctx = window._abhayamAudioCtx || new AudioCtx();
          window._abhayamAudioCtx = ctx;
          if (ctx.state === 'suspended') { ctx.resume(); }
        }
      } catch(e) {} 
    })();''';
    html.document.body?.append(script);
    script.remove();
  } catch (_) {}
}

