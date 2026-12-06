/// Mobile: links are intercepted by the WebView navigation delegate, so there
/// is nothing to listen for. Returns a no-op disposer.
void Function() listenForLandingLinks(void Function(String query) onLink) =>
    () {};
