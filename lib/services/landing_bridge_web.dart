import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Web: listens for `waha-screen:<query>` messages posted by the landing page
/// iframe (see `webLinkScript`) and hands the query string to [onLink].
/// Returns a disposer that removes the listener.
void Function() listenForLandingLinks(void Function(String query) onLink) {
  final listener = ((web.Event e) {
    final data = (e as web.MessageEvent).data;
    if (data.isA<JSString>()) {
      final s = (data as JSString).toDart;
      if (s.startsWith('waha-screen:')) onLink(s.substring('waha-screen:'.length));
    }
  }).toJS;
  web.window.addEventListener('message', listener);
  return () => web.window.removeEventListener('message', listener);
}
