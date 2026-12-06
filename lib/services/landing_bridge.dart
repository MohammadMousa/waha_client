/// Landing-page link bridge for the web build.
///
/// webview_flutter_web renders the landing HTML in an iframe and has no
/// navigation delegate, so a click on `/screen?name=…` cannot be intercepted
/// the way it is on Android/iOS. Instead the page gets a small script
/// ([webLinkScript]) that posts the link to the parent window, and the app
/// listens for it here. On mobile the listener is a no-op.
library;

export 'landing_bridge_stub.dart'
    if (dart.library.js_interop) 'landing_bridge_web.dart';

/// Injected into the landing HTML on web: turns clicks on in-app `/screen`
/// links into a `waha-screen:<query>` message for the host app.
const String webLinkScript = r'''
<script>
document.addEventListener('click', function (e) {
  var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
  if (!a) return;
  var h = a.getAttribute('href') || '';
  var i = h.indexOf('/screen?');
  if (i < 0) return;
  e.preventDefault();
  parent.postMessage('waha-screen:' + h.substring(i + 8), '*');
}, true);
</script>
''';
