import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../models/store.dart';
import 'local_prefs.dart';

/// Persists landing page HTML to a local file so the WebView can be shown
/// instantly on cold start, independent of network or auth state.
///
/// Files live at: <appSupportDir>/landing/{pageKey}.html
/// Content hashes live in LocalPrefs under waha.landing_hash.{pageKey}.
///
/// One entry per page key: KIOSK_LANDING, SHOPPING_LANDING,
/// CLIENT_LANDING.
class LandingCache {
  LandingCache._();

  static Future<File?> _file(String pageKey) async {
    if (kIsWeb) return null;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/landing');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$pageKey.html');
  }

  /// Returns cached HTML for [pageKey], or null if never downloaded.
  static Future<String?> readHtml(String pageKey) async {
    try {
      final file = await _file(pageKey);
      if (file == null || !await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  /// Saves [html] to disk and records [hash] in LocalPrefs.
  /// [scope] says whose page it is (see [fits]); without it the copy is not
  /// shown in Normal mode until the server confirms it.
  static Future<void> writeHtml(String pageKey, String html, String hash,
      {String? scope}) async {
    try {
      final file = await _file(pageKey);
      if (file == null) return;
      await file.writeAsString(html);
      await LocalPrefs.setLandingHash(pageKey, hash);
      await LocalPrefs.setLandingScope(pageKey, scope);
    } catch (_) {}
  }

  /// Remembers which organization each listed branch belongs to, so the
  /// organization's page can show at once on a branch not visited before.
  static void learnStores(Iterable<Store> stores) {
    for (final s in stores) {
      final slug = s.orgSlug;
      if (slug != null) unawaited(LocalPrefs.setStoreOrgSlug(s.id, slug));
    }
  }

  /// Records the server's answer for [storeId] and returns the page's scope.
  static Future<String> learnPage(String pageKey, int storeId,
      {required bool own, required String resourceUrl}) async {
    // /resource/{organization}[/{branch}]/pages/{name}
    final parts = Uri.parse(resourceUrl).pathSegments;
    final slug = parts.length > 1 ? parts[1] : '';
    await LocalPrefs.setStoreOrgSlug(storeId, slug);
    await LocalPrefs.setOwnLandingPage(pageKey, storeId, own);
    return own ? 'store:$storeId' : 'org:$slug';
  }

  /// Whether a page of [scope] may be shown for [storeId]: a branch's own
  /// page only there; the organization's page on any of its branches that has
  /// none of its own.
  static bool fits(String pageKey, String? scope, int? storeId) {
    if (scope == null || storeId == null) return false;
    if (scope == 'store:$storeId') return true;
    return scope == 'org:${LocalPrefs.storeOrgSlug(storeId)}' &&
        !LocalPrefs.hasOwnLandingPage(pageKey, storeId);
  }

  /// Last persisted content hash for [pageKey]; null if never downloaded.
  static String? cachedHash(String pageKey) => LocalPrefs.landingHash(pageKey);

  /// Parses a bilingual title declaration near the top of an HTML landing page.
  ///
  /// Format anywhere in the first 1500 chars: title{ar=الرئيسية, en=Home}
  /// Returns the value for [lang], falling back to 'en', then any first value.
  static String? parseHtmlTitle(String html, String lang) {
    final snippet = html.length > 1500 ? html.substring(0, 1500) : html;
    final match = RegExp(r'title\{([^}]*)\}').firstMatch(snippet);
    if (match == null) return null;
    final map = <String, String>{};
    for (final part in match.group(1)!.split(',')) {
      final idx = part.indexOf('=');
      if (idx < 1) continue;
      map[part.substring(0, idx).trim()] = part.substring(idx + 1).trim();
    }
    if (map.isEmpty) return null;
    return map[lang] ?? map['en'] ?? map.values.first;
  }

  /// Rewrites relative src/href/url() references in [html] to full URLs so
  /// that WebView's loadHtmlString correctly loads images and stylesheets.
  /// Used as a fallback for platforms (e.g. Flutter Web) where loadHtmlString
  /// ignores its baseUrl parameter and never gets a real document origin.
  ///
  /// e.g. src="/resource/waha/..."  → src="http://host:8081/resource/waha/..."
  ///      src="resource/waha/..."   → src="http://host:8081/resource/waha/..."
  ///      src="//host/resource/..." → left untouched (already a full,
  ///        protocol-relative URL — prefixing it would double the host).
  ///
  /// Must be called before loadHtmlString every time — the raw HTML stored on
  /// disk keeps the original relative paths so it stays portable across server
  /// IP changes (the base URL is resolved fresh at display time).
  static String resolveAbsolutePaths(String html, String baseUrl) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    // Values that are already fully-resolvable and must not be touched:
    // absolute URLs (http/https), protocol-relative (//host/...), data URIs,
    // mailto/tel links, and same-page anchors.
    bool isAlreadyResolvable(String value) => RegExp(
          r'^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|//|#)',
        ).hasMatch(value);

    String rewrite(String value) {
      if (isAlreadyResolvable(value)) return value;
      final path = value.startsWith('/') ? value : '/$value';
      return '$base$path';
    }

    return html
        // src="...", href="...", action="..." (relative or absolute path)
        .replaceAllMapped(
          RegExp(r'''((?:src|href|action)\s*=\s*["'])([^"']+)(["'])'''),
          (m) => '${m[1]}${rewrite(m[2]!)}${m[3]}',
        )
        // url('...') or url("...") or url(...) in CSS
        .replaceAllMapped(
          RegExp(r'''(url\s*\(\s*["']?)([^"')]+)(["']?\s*\))'''),
          (m) => '${m[1]}${rewrite(m[2]!)}${m[3]}',
        );
  }
}
