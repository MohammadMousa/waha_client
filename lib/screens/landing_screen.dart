import 'dart:io' show Platform;
import 'dart:math' show max;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'dart:async';

import '../theme/app_theme.dart';
import '../models/category.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/product.dart';
import '../router/app_router.dart';
import '../services/api_client.dart';
import '../services/landing_bridge.dart';
import '../services/landing_cache.dart';
import '../services/local_prefs.dart';
import '../services/trace_log.dart';
import '../state/auth_service.dart';
import '../state/locale_service.dart';
import '../state/browsing_mode_service.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import '../utils/scan_actions.dart';
import '../widgets/product_detail_sheet.dart';
import '../widgets/product_image.dart';
import '../widgets/waha_app_bar.dart';
import '../widgets/main_nav.dart' show isWideLayout;
import '../widgets/waha_bottom_nav.dart';
import '../widgets/waha_top_bar.dart';
import '../config/app_config.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  String? _html;      // HTML string loaded from cache (or freshly downloaded)
  String? _shownKey;  // which page key is currently displayed
  String? _shownScope; // whose page it is (see LandingCache.fits)
  bool _cacheChecked = false; // true once local file I/O is done

  // ── update gate ──────────────────────────────────────────────────────────
  // _updateDispatched prevents redundant back-to-back fetches within the same
  // "session" (same token + same store). It resets whenever the token or store
  // changes, so a re-login (expired token → fresh token) or a store switch
  // triggers a new update check. This gives pages an implicit expiry: a kiosk
  // that re-authenticates mid-day will always pull the latest version rather
  // than serving a stale cache indefinitely.
  bool _updateDispatched = false;
  int?    _lastStoreId;   // detects store switches   → re-check
  String? _lastToken;     // detects token refresh    → re-check

  // ── periodic re-check ────────────────────────────────────────────────────
  // A kiosk can sit on this very screen instance for a whole session with
  // none of the events above ever firing (no re-login, no store switch) — see
  // the "no polling for commands" decision: this is a deliberate, narrow
  // exception, just for content freshness, on an org-configurable interval.
  // One self-rescheduling Timer, not Timer.periodic, so a changed interval
  // takes effect on the very next tick instead of only after a restart.
  static const _fallbackIntervalMinutes = 30; // used until the server says otherwise
  bool _periodicStarted = false;
  int _intervalMinutes = _fallbackIntervalMinutes;
  Timer? _periodicTimer;

  // ── Dev logging ───────────────────────────────────────────────────────────
  static const _tag = '[LandingUpdate]';

  void _log(String msg) {
    debugPrint('$_tag $msg');
    if (LocalPrefs.devToolsUnlocked && mounted) _showDevToast(msg);
  }

  OverlayEntry? _toastEntry;
  void _showDevToast(String message) {
    _toastEntry?.remove();
    _toastEntry = null;
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        top: 48,
        right: 12,
        child: _DevToast(message: message),
      ),
    );
    _toastEntry = entry;
    Overlay.of(context).insert(entry);
    Future.delayed(const Duration(seconds: 5), () {
      if (_toastEntry == entry) {
        entry.remove();
        _toastEntry = null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Diagnostic-only: confirms LandingScreen was actually reached after a
    // KioskIdleGuard redirect — see that class's own trace calls. If this
    // line never appears after "redirect call returned", the freeze is
    // inside Navigator's own transition, not in Landing's build.
    TraceLog.log('LandingScreen: initState');
    _loadFromCache();
    authService.addListener(_onConfigChanged);
    storeConfigService.addListener(_onConfigChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Eagerly check — fires background update if auth+store already ready,
      // without waiting for a state change notification.
      _onConfigChanged();
    });
  }

  @override
  void dispose() {
    _toastEntry?.remove();
    _toastEntry = null;
    _periodicTimer?.cancel();
    authService.removeListener(_onConfigChanged);
    storeConfigService.removeListener(_onConfigChanged);
    super.dispose();
  }

  // ── page-key resolution ───────────────────────────────────────────────────

  /// One page per mode. Every Normal-mode user, staff included, gets the
  /// client page.
  String _pageKey(BrowsingMode mode) => switch (mode) {
    BrowsingMode.kiosk    => 'KIOSK_LANDING',
    BrowsingMode.shopping => 'SHOPPING_LANDING',
    BrowsingMode.normal   => 'CLIENT_LANDING',
  };

  // ── startup: read local cache ─────────────────────────────────────────────

  Future<void> _loadFromCache() async {
    final mode = browsingModeService.mode;
    final pageKey = _pageKey(mode);
    final saved = await LandingCache.readHtml(pageKey);
    if (!mounted) return;
    // A newer answer from the server may already be on screen.
    if (_html != null) return;
    // Normal mode: only a copy that belongs to the selected branch.
    final scope = LocalPrefs.landingScope(pageKey);
    final usable = mode != BrowsingMode.normal ||
        LandingCache.fits(pageKey, scope, storeConfigService.storeId);
    final html = usable ? saved : null;
    setState(() {
      _html = html;
      _shownKey = html != null ? pageKey : null;
      _shownScope = html != null ? scope : null;
      _cacheChecked = true;
    });
  }

  /// Normal mode, after the store changed: drop a page that belongs
  /// elsewhere, and show the saved copy if it fits the new store.
  void _followStore() {
    final mode = browsingModeService.mode;
    if (mode != BrowsingMode.normal) return;
    final keep = _html != null &&
        LandingCache.fits(
            _pageKey(mode), _shownScope, storeConfigService.storeId);
    setState(() {
      // The rebuild also reloads the built-in home for the new store.
      if (!keep) _dropPage();
    });
    if (!keep) _loadFromCache();
  }

  void _dropPage() {
    _html = null;
    _shownKey = null;
    _shownScope = null;
  }

  // ── background update ────────────────────────────────────────────────────
  // Fires whenever auth or store config changes. The gate (_updateDispatched)
  // resets on any meaningful identity change — new token (re-login / expiry)
  // or store switch — so the page is always re-validated after those events.

  void _onConfigChanged() {
    if (!mounted) return;
    final currentStore = storeConfigService.storeId;
    final currentToken = authService.token;

    // Store switched → re-check (different store may have a different page).
    if (currentStore != _lastStoreId) {
      _lastStoreId = currentStore;
      _updateDispatched = false;
      _followStore();
      _log('🔄 Store changed → scheduling re-fetch');
    }

    // Token changed (fresh login, logout, expiry + re-auth) → re-check.
    // This is the main guard against serving a stale cache indefinitely:
    // whenever the kiosk has to re-authenticate, it will pull the latest page.
    if (currentToken != _lastToken) {
      _lastToken = currentToken;
      _updateDispatched = false;
      _log('🔄 Token changed → scheduling re-fetch');
    }

    if (!_updateDispatched) {
      final hasToken = currentToken != null;
      final hasStore = currentStore != null;
      // Anyone may see the Normal-mode page; kiosk and shopping devices work
      // only with a session.
      final needsToken = browsingModeService.mode != BrowsingMode.normal;
      if (hasStore && (hasToken || !needsToken)) {
        _updateDispatched = true;
        _backgroundUpdateLanding();
        _startPeriodicCheck();
      } else {
        _log('⏳ Waiting — token=${hasToken ? "ready" : "missing"}'
            '  store=${hasStore ? "ready" : "missing"}');
      }
    }
  }

  // Started once per screen instance (which, per the router, normally lives
  // for the whole kiosk session — other routes push on top of it rather than
  // replacing it) — so this keeps ticking even while the customer is on
  // Scan/Cart/Settings, not only while Landing itself is on screen.
  // A short, fixed first delay — NOT _intervalMinutes' fallback default.
  // Otherwise a fresh app/session would wait out the 30-minute fallback
  // before ever asking the server what the real interval is, even if the
  // admin had set it to 1 minute (exactly the bug this comment replaced).
  static const _firstCheckDelay = Duration(seconds: 30);

  void _startPeriodicCheck() {
    if (_periodicStarted) return;
    _periodicStarted = true;
    _periodicTimer?.cancel();
    _periodicTimer = Timer(_firstCheckDelay, _periodicCheck);
  }

  void _schedulePeriodicCheck() {
    _periodicTimer?.cancel();
    _periodicTimer =
        Timer(Duration(minutes: _intervalMinutes), _periodicCheck);
  }

  Future<void> _periodicCheck() async {
    if (!mounted) return;
    final api = context.read<ApiClient>();
    try {
      final config =
          await api.getConfig(orgId: authService.organizationId);
      final rawInterval = config['check_landing_page_interval_minutes'];
      final parsed = int.tryParse(rawInterval ?? '');
      if (parsed != null) {
        // Defense in depth — the backend already caps this too. 1440 = 24h,
        // a round worst case: even untouched, a change is noticed within a day.
        _intervalMinutes = parsed.clamp(1, 1440);
      }

      // Same seed-only rule as the startup application in auth_service.dart
      // (shared, not duplicated) — this just keeps it self-healing if the
      // org's default changes later, while this device still has no local
      // language choice.
      applyLanguageSeed(config);
    } catch (_) {
      // Network hiccup — keep the previous interval, try again next tick.
    }

    // Bypasses _updateDispatched on purpose: that gate is "once per
    // login/store", this is "periodically, regardless".
    if (mounted) await _backgroundUpdateLanding();
    if (mounted) _schedulePeriodicCheck();
  }

  Future<void> _backgroundUpdateLanding() async {
    final mode = browsingModeService.mode;
    final pageKey = _pageKey(mode);
    // The Normal-mode page depends on the selected store alone, so it is asked
    // for without the login.
    final normal = mode == BrowsingMode.normal;
    final session = authService.token;
    final token = normal ? null : session;
    final storeId = storeConfigService.storeId;
    if (!mounted || (normal && storeId == null)) return;
    // An answer for an earlier login or store must not replace a newer one.
    bool outdated() =>
        !mounted ||
        session != authService.token ||
        storeId != storeConfigService.storeId;

    _log('▶ Fetching $pageKey from server…');

    final api = context.read<ApiClient>();
    try {
      final info = await api.getLandingPage(pageKey, token,
          storeId: normal ? storeId : null);
      if (outdated()) return;

      if (info == null) {
        _log('⚠ $pageKey — no page configured on server (404)');
        if (normal) {
          // Nothing for this store: forget a saved copy that claimed to fit,
          // and show the built-in home.
          if (LandingCache.fits(
              pageKey, LocalPrefs.landingScope(pageKey), storeId)) {
            await LocalPrefs.setLandingScope(pageKey, null);
          }
          if (!outdated() && _html != null) setState(_dropPage);
        } else if (_shownKey != null && _shownKey != pageKey) {
          // No page configured — clear stale state if showing a different key.
          setState(_dropPage);
        }
        return;
      }

      await LocalPrefs.setLandingResourceUrl(pageKey, info.resourceUrl);
      final scope = normal
          ? await LandingCache.learnPage(pageKey, storeId!,
              own: info.scope == 'local', resourceUrl: info.resourceUrl)
          : null;
      if (outdated()) return;

      final savedHash = LandingCache.cachedHash(pageKey);
      final keyChanged = _shownKey != pageKey;
      final hashChanged = info.contentHash != savedHash;

      _log('↕ $pageKey — server hash: ${info.contentHash.substring(0, 8)}…'
          '  cached: ${savedHash?.substring(0, 8) ?? 'none'}'
          '  keyChanged=$keyChanged hashChanged=$hashChanged');

      if (!keyChanged && !hashChanged) {
        _log('✓ $pageKey — already up to date, keeping cached version');
        _shownScope = scope;
        await LocalPrefs.setLandingScope(pageKey, scope);
        return;
      }

      var html = hashChanged ? '' : await LandingCache.readHtml(pageKey) ?? '';
      if (html.isEmpty) {
        _log('⬇ $pageKey — downloading HTML…');
        html = await api.fetchResourceContent(info.resourceUrl, token);
        if (outdated()) return;
        await LandingCache.writeHtml(pageKey, html, info.contentHash,
            scope: scope);
        _log('✅ $pageKey — saved (${html.length} chars), updating display');
      } else {
        await LocalPrefs.setLandingScope(pageKey, scope);
      }

      if (!outdated()) {
        setState(() {
          _html = html;
          _shownKey = pageKey;
          _shownScope = scope;
        });
      }
    } catch (e) {
      // A network failure keeps what is on screen, which fits this store.
      _log('❌ $pageKey — background update failed: $e');
    }
  }

  // WebView supported on web (iframe), Android, and iOS.
  // Not available on Linux/Windows/Mac desktop.
  static bool get _supportsWebView =>
      kIsWeb || Platform.isAndroid || Platform.isIOS;

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<BrowsingModeService>().mode;

    if (!_cacheChecked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final html = _html;
    if (html != null && _supportsWebView) {
      final lang = Localizations.localeOf(context).languageCode;
      final modeM = RegExp(r'<meta name="waha-mode" content="([^"]+)"').firstMatch(html);
      final isFullscreen = modeM?.group(1) == 'fullscreen';
      return _WebViewLanding(
        htmlContent: html,
        baseUrl: AppConfig.apiBaseUrl,
        lang: lang,
        fullscreen: isFullscreen,
      );
    }

    return switch (mode) {
      BrowsingMode.normal =>
        _NormalLanding(key: ValueKey(storeConfigService.storeId)),
      _                   => const _ScanLanding(),
    };
  }
}

// ── Dynamic landing page via WebView ─────────────────────────────────────────

class _WebViewLanding extends StatefulWidget {
  final String htmlContent;
  final String baseUrl;
  final String lang;
  final bool fullscreen;
  const _WebViewLanding({
    required this.htmlContent,
    required this.baseUrl,
    required this.lang,
    this.fullscreen = false,
  });

  @override
  State<_WebViewLanding> createState() => _WebViewLandingState();
}

class _WebViewLandingState extends State<_WebViewLanding> {
  late final WebViewController _controller;
  bool _loaded = false;
  bool _errored = false;
  OrderFlowController? _flow;
  void Function()? _disposeBridge;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController();
    if (kIsWeb) {
      // webview_flutter_web has no navigation delegate (setting one throws
      // UnimplementedError and blanks the screen). Page links reach the app
      // through the postMessage bridge instead; see landing_bridge.dart.
      _disposeBridge = listenForLandingLinks(
          (query) => _handleScreenLink(Uri.splitQueryString(query)));
    } else {
      _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      _controller.setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          _applyLang(widget.lang);
          if (mounted) setState(() { _loaded = true; _errored = false; });
        },
        onWebResourceError: (e) {
          // Only treat main-frame errors as fatal (sub-resource failures are normal)
          if (e.isForMainFrame == true && mounted) {
            setState(() => _errored = true);
          }
        },
        onNavigationRequest: (req) {
          final uri = Uri.tryParse(req.url);
          if (uri != null && uri.path == '/screen') {
            _handleScreenLink(uri.queryParameters);
          }
          return NavigationDecision.prevent;
        },
      ));
    }

    // Defer loading until after the WebView platform view is attached.
    // Loading synchronously in initState() can cause a black surface on
    // Android because the SurfaceProducer / EGL context isn't ready yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadHtml();
    });
  }

  /// Loads the landing HTML into the WebView. On web there is no
  /// onPageFinished / runJavaScript, so the language is baked into the
  /// `<html>` tag and the link bridge script is added before loading.
  void _loadHtml() {
    var resolved =
        LandingCache.resolveAbsolutePaths(widget.htmlContent, widget.baseUrl);
    if (kIsWeb) {
      final dir = widget.lang == 'ar' ? 'rtl' : 'ltr';
      resolved = resolved
          .replaceFirst(RegExp(r'<html[^>]*>'),
              '<html lang="${widget.lang}" dir="$dir">')
          .replaceFirst('</body>', '$webLinkScript</body>');
      if (mounted) setState(() => _loaded = true);
    }
    _controller.loadHtmlString(resolved, baseUrl: widget.baseUrl);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Wire up the OrderFlowController listener once context is ready.
    // didChangeDependencies is called before the first build, so this is safe.
    final newFlow = context.read<OrderFlowController>();
    if (_flow != newFlow) {
      _flow?.removeListener(_onFlowChanged);
      _flow = newFlow;
      _flow!.addListener(_onFlowChanged);
    }
  }

  @override
  void dispose() {
    _disposeBridge?.call();
    _flow?.removeListener(_onFlowChanged);
    super.dispose();
  }

  bool _dismissing = false;

  // Dismiss to cart as soon as an item is added — scan or simulator.
  // _dismissing guards against a double-push while the transition to Cart is
  // still in flight (the Navigator assertion that fires if this runs twice
  // before the first push settles). It used to reset only once the cart went
  // empty again — but tapping Back on Cart doesn't empty the cart, it just
  // returns here with the same items, so that latch stayed stuck forever
  // after the very first redirect and every later add silently did nothing.
  // Instead: it's "busy" only for the actual duration of the push, and clears
  // the moment we're back on Landing for any reason (Back, checkout, reset).
  Future<void> _onFlowChanged() async {
    if (!mounted || _dismissing) return;
    if (_flow!.cart.isNotEmpty) {
      _dismissing = true;
      await Navigator.of(context).pushNamed(Routes.cart);
      if (mounted) _dismissing = false;
    }
  }

  @override
  void didUpdateWidget(_WebViewLanding old) {
    super.didUpdateWidget(old);
    if (old.htmlContent != widget.htmlContent) {
      setState(() { _loaded = false; _errored = false; });
      _loadHtml();
    } else if (old.lang != widget.lang) {
      if (kIsWeb) {
        _loadHtml(); // web can't run JS in the page; reload with the new lang
      } else {
        _applyLang(widget.lang);
      }
    }
  }

  // Inject JS that re-applies the Flutter locale into the HTML's i18n system.
  void _applyLang(String lang) {
    final dir = lang == 'ar' ? 'rtl' : 'ltr';
    _controller.runJavaScript("""
(function() {
  var lang = '$lang';
  var dir  = '$dir';
  document.documentElement.setAttribute('lang', lang);
  document.documentElement.setAttribute('dir',  dir);
  var btn = document.getElementById('langBtn');
  if (btn && typeof translations !== 'undefined') {
    btn.textContent = (translations[lang] || {}).lang_btn || '';
    document.querySelectorAll('[data-i18n]').forEach(function(el) {
      var key = el.getAttribute('data-i18n');
      var t   = (translations[lang] || {})[key];
      if (t) el.textContent = t;
    });
  }
})();
""");
  }

  // Intercept /screen?name=browse_screen&tag=Desserts → navigate in Flutter.
  void _handleScreenLink(Map<String, String> params) {
    final screen = params['name'];
    final tag = params['tag'];
    if (!mounted) return;
    switch (screen) {
      case 'browse_screen':
        // `category=<id>` opens that category (optionally with `title=`);
        // `tag=<text>` runs a product search for the text.
        final categoryId = int.tryParse(params['category'] ?? '');
        Navigator.of(context).pushNamed(
          Routes.browse,
          arguments: categoryId != null
              ? {
                  'categoryId': categoryId,
                  if ((params['title'] ?? tag) != null)
                    'title': params['title'] ?? tag,
                }
              : {
                  if (tag != null) 'searchQuery': tag,
                  if (tag != null) 'title': tag,
                },
        );
      case 'categories_screen':
        Navigator.of(context).pushNamed(Routes.categories);
      case 'search_screen':
        Navigator.of(context).pushNamed(
          Routes.search,
          arguments: tag != null ? {'query': tag} : null,
        );
      case 'cart_screen':
        Navigator.of(context).pushNamed(Routes.cart);
      case 'scan_screen':
        // Landing-page "Start scanning" button: open the camera scanner and
        // add whatever is scanned to the cart (same action as the coded CTA).
        openCameraAndAddToCart(context);
      case 'orders_screen':
        Navigator.of(context).pushNamed(Routes.orders);
      case 'settings_screen':
        // The route guard decides (Shopping mode needs developer options).
        Navigator.of(context).pushNamed(Routes.settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fullscreen) {
      return Scaffold(
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (!_loaded && !_errored)
              const ColoredBox(
                color: Colors.black,
                child: Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              ),
            if (_errored)
              ColoredBox(
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.broken_image_outlined,
                          color: Colors.white54, size: 64),
                      const SizedBox(height: 16),
                      const Text('Could not load page',
                          style: TextStyle(color: Colors.white54)),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () {
                          setState(() { _loaded = false; _errored = false; });
                          final resolved = LandingCache.resolveAbsolutePaths(
                              widget.htmlContent, widget.baseUrl);
                          _controller.loadHtmlString(resolved, baseUrl: widget.baseUrl);
                        },
                        child: const Text('Retry',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final storeConfig = context.watch<StoreConfigService>();
    final l10n = AppLocalizations.of(context)!;
    final title = LandingCache.parseHtmlTitle(widget.htmlContent, widget.lang)
        ?? _resolveAppTitle(storeConfig, widget.lang, l10n);

    return Scaffold(
      appBar: isWideLayout(context)
          ? const WahaTopBar(current: BottomNavTab.home)
          : WahaAppBar(title: title) as PreferredSizeWidget,
      bottomNavigationBar: const WahaBottomNav(current: BottomNavTab.home),
      body: WebViewWidget(controller: _controller),
    );
  }
}

// ── Normal mode: home page ────────────────────────────────────────────────────

class _NormalLanding extends StatefulWidget {
  const _NormalLanding({super.key});

  @override
  State<_NormalLanding> createState() => _NormalLandingState();
}

class _NormalLandingState extends State<_NormalLanding> {
  List<Product>? _recentProducts;
  List<Category> _categories = const [];
  bool _loadingRecent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRecent();
      _loadCategories();
    });
  }

  Future<void> _loadRecent() async {
    final storeId = storeConfigService.storeId;
    if (storeId == null) return;
    if (!mounted) return;
    setState(() => _loadingRecent = true);
    try {
      final page = await context
          .read<ApiClient>()
          .getProducts(storeId: storeId, page: 0, size: 8, sort: 'createdAt,desc');
      if (mounted) setState(() => _recentProducts = page.products);
    } catch (_) {
      // Non-fatal — section just stays empty
    } finally {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  Future<void> _loadCategories() async {
    final storeId = authService.sessionStoreId ?? storeConfigService.storeId;
    if (storeId == null || !mounted) return;
    try {
      final all =
          await context.read<ApiClient>().getCategories(storeId: storeId);
      final top = all.where((c) => c.parentId == null).toList();
      if (mounted) setState(() => _categories = top);
    } catch (_) {
      // Non-fatal — "See all" still opens the categories screen.
    }
  }

  void _openCategory(Category c, String name) => Navigator.of(context)
      .pushNamed(Routes.browse, arguments: {'categoryId': c.id, 'title': name});

  Widget _sectionTitle(String title, VoidCallback onSeeAll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            TextButton(
              onPressed: onSeeAll,
              child: Text(AppLocalizations.of(context)!.seeAll),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final flow = context.watch<OrderFlowController>();
    final hasCart = flow.cart.isNotEmpty;
    final total = flow.quote?.total;
    final storeConfig = context.watch<StoreConfigService>();
    final currency = storeConfig.storeCurrency ?? flow.order?.currency;
    final lang = Localizations.localeOf(context).languageCode;
    final appTitle = _resolveAppTitle(storeConfig, lang, l10n);

    final wide = isWideLayout(context);

    final products = CustomScrollView(
      slivers: [
        // Search and category tiles: the wide layout has the top bar and the
        // sidebar instead.
        if (!wide) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                shape: StadiumBorder(
                    side: BorderSide(color: scheme.outlineVariant)),
                child: ListTile(
                  leading: Icon(Icons.search, color: scheme.onSurfaceVariant),
                  title: Text(l10n.homeSearchHint,
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 14)),
                  onTap: () => Navigator.of(context).pushNamed(Routes.search),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _sectionTitle(l10n.homeShopByCategory,
                () => Navigator.of(context).pushNamed(Routes.categories)),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverLayoutBuilder(
              builder: (context, box) {
                final columns = max(3, box.crossAxisExtent ~/ 150);
                return SliverGrid.count(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1,
                  children: [
                    for (final c in _categories.take(columns * 2))
                      _CategoryTile(
                        category: c,
                        name: localeName(c.name, lang),
                        onTap: () =>
                            _openCategory(c, localeName(c.name, lang)),
                      ),
                  ],
                );
              },
            ),
          ),
        ],

        SliverToBoxAdapter(
          child: _sectionTitle(l10n.recentlyAdded,
              () => Navigator.of(context).pushNamed(Routes.browse)),
        ),
        if (_loadingRecent)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          )
        else if (_recentProducts == null || _recentProducts!.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(l10n.browseEmpty,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverLayoutBuilder(
              builder: (context, box) => SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: max(2, box.crossAxisExtent ~/ 190),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent:
                      124 + MediaQuery.textScalerOf(context).scale(62),
                ),
                itemCount: _recentProducts!.length,
                itemBuilder: (context, i) => _RecentProductCard(
                  product: _recentProducts![i],
                  currency: currency,
                ),
              ),
            ),
          ),

        // Bottom padding so content clears the View Cart bar
        SliverToBoxAdapter(child: SizedBox(height: hasCart ? 80 : 16)),
      ],
    );

    return Scaffold(
      appBar: wide
          ? const WahaTopBar(current: BottomNavTab.home)
          : WahaAppBar(title: appTitle) as PreferredSizeWidget,
      bottomNavigationBar: const WahaBottomNav(current: BottomNavTab.home),
      body: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (wide)
                    SizedBox(
                      width: 230,
                      child: _CategorySidebar(
                        categories: _categories,
                        lang: lang,
                        onAll: () =>
                            Navigator.of(context).pushNamed(Routes.browse),
                        onCategory: _openCategory,
                      ),
                    ),
                  Expanded(child: products),
                ],
              ),
            ),
          ),

          // View Cart bar — pinned at bottom
          if (hasCart)
            Positioned(
              bottom: 0,
              left: 16,
              right: 16,
              child: _ViewCartBar(total: total, currency: currency),
            ),
        ],
      ),
    );
  }
}

class _CategorySidebar extends StatelessWidget {
  final List<Category> categories;
  final String lang;
  final VoidCallback onAll;
  final void Function(Category, String) onCategory;

  const _CategorySidebar({
    required this.categories,
    required this.lang,
    required this.onAll,
    required this.onCategory,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget row(IconData icon, String label, VoidCallback onTap) => ListTile(
          dense: true,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
          leading: Icon(icon, size: 20, color: scheme.primary),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: onTap,
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 16, 4, 16),
      children: [
        row(Icons.grid_view_rounded, AppLocalizations.of(context)!.homeAll,
            onAll),
        for (final c in categories)
          row(Icons.label_outline, localeName(c.name, lang),
              () => onCategory(c, localeName(c.name, lang))),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Category category;
  final String name;
  final VoidCallback onTap;

  const _CategoryTile(
      {required this.category, required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: category.imageResourceId != null
                  ? ProductImage(
                      imageResourceId: category.imageResourceId,
                      width: double.infinity,
                    )
                  : Icon(Icons.category_outlined,
                      size: 30, color: scheme.primary),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentProductCard extends StatelessWidget {
  final Product product;
  final String? currency;

  const _RecentProductCard({required this.product, this.currency});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lang = Localizations.localeOf(context).languageCode;
    final name = localeName(product.name, lang);

    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ProductDetailSheet(product: product),
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product image
            ProductImage(
              imageResourceId: product.imageResourceId,
              height: 100,
              width: double.infinity,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              // Always two lines tall, so cards in a row line up whether the
              // name takes one line or two.
              child: SizedBox(
                height: MediaQuery.textScalerOf(context).scale(12 * 1.3) * 2,
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500, height: 1.3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                _formatPrice(product.price, currency),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewCartBar extends StatelessWidget {
  final double? total;
  final String? currency;
  const _ViewCartBar({this.total, this.currency});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = total != null
        ? _formatPrice(total!, currency)
        : l10n.viewCart;

    return GestureDetector(
      onTap: () => Navigator.of(context).pushNamed(Routes.cart),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.deepGreen,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            const Icon(Icons.shopping_cart_outlined, color: Colors.white),
            const SizedBox(width: 12),
            Text(
              l10n.viewCart,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_ios,
                size: 14, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

// ── Kiosk / Shopping mode: scan-first landing ─────────────────────────────────

class _ScanLanding extends StatefulWidget {
  const _ScanLanding();

  @override
  State<_ScanLanding> createState() => _ScanLandingState();
}

class _ScanLandingState extends State<_ScanLanding> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mode = context.watch<BrowsingModeService>().mode;
    final isShopping = mode == BrowsingMode.shopping;
    final l10n = AppLocalizations.of(context)!;

    final storeConfig = context.watch<StoreConfigService>();
    final lang = Localizations.localeOf(context).languageCode;
    final appTitle = _resolveAppTitle(storeConfig, lang, l10n);

    return Scaffold(
      appBar: isWideLayout(context)
          ? const WahaTopBar(current: BottomNavTab.home)
          : WahaAppBar(title: appTitle) as PreferredSizeWidget,
      bottomNavigationBar: const WahaBottomNav(current: BottomNavTab.home),
      body: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.primaryContainer,
                      boxShadow: [
                        BoxShadow(
                          color: scheme.primary.withOpacity(0.2),
                          blurRadius: 32,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(Icons.qr_code_scanner,
                        size: 68, color: scheme.primary),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    l10n.landingHeadline,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.landingSubtitle,
                    style: TextStyle(color: scheme.outline),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () {
                        if (isShopping) {
                          openCameraAndAddToCart(context);
                        } else {
                          Navigator.of(context).pushNamed(Routes.browse);
                        }
                      },
                      child: Text(
                        isShopping ? l10n.ctaStartScanning : l10n.navBrowse,
                        style: const TextStyle(fontSize: 17),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Store name (bilingual) once configured, then app_name system property, then l10n default.
String _resolveAppTitle(StoreConfigService cfg, String lang, AppLocalizations l10n) {
  if (cfg.storeId != null) {
    if (cfg.storeDisplayName != null) {
      final name = localeName(cfg.storeDisplayName!, lang);
      if (name.isNotEmpty) return name;
    }
    if (cfg.storeName != null && cfg.storeName!.isNotEmpty) return cfg.storeName!;
  }
  if (cfg.appName != null) {
    final name = localeName(cfg.appName!, lang);
    if (name.isNotEmpty) return name;
  }
  return l10n.appTitle;
}

String _formatPrice(double amount, String? currency) {
  final formatted = amount.toStringAsFixed(2);
  if (currency == null) return formatted;
  final upper = currency.toUpperCase();
  if (upper == 'SAR') return '$formatted ﷼';
  if (upper == 'USD') return '\$$formatted';
  if (upper == 'EUR') return '€$formatted';
  return '$formatted $currency';
}

// ── Dev-mode overlay toast ─────────────────────────────────────────────────────

class _DevToast extends StatefulWidget {
  final String message;
  const _DevToast({required this.message});

  @override
  State<_DevToast> createState() => _DevToastState();
}

class _DevToastState extends State<_DevToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
    // Fade out at 4 s
    Future.delayed(const Duration(milliseconds: 3500), () {
      if (mounted) _ctrl.reverse();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xDD1A1A2E),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF5C6BC0), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.bug_report_outlined,
                  size: 14, color: Color(0xFF7986CB)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.message,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 11, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
