{{flutter_js}}
{{flutter_build_config}}

(function() {
  // 1. Unregister all service workers immediately
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.getRegistrations().then(function(registrations) {
      for (var r of registrations) {
        r.unregister();
      }
    });
  }

  // 2. Clear all browser cache storage
  if ('caches' in window) {
    caches.keys().then(function(names) {
      for (var name of names) {
        caches.delete(name);
      }
    });
  }

  // 3. Append timestamp query parameter to mainJsPath for total HTTP cache busting
  var bTag = Date.now().toString();
  if (typeof _flutter !== 'undefined' && _flutter.buildConfig && _flutter.buildConfig.builds) {
    _flutter.buildConfig.builds.forEach(function(b) {
      if (b.mainJsPath && b.mainJsPath.indexOf('?v=') === -1) {
        b.mainJsPath = b.mainJsPath + '?v=' + bTag;
      }
    });
  }

  // 4. Initialize Flutter without service worker
  _flutter.loader.load({
    serviceWorkerSettings: null
  });
})();
