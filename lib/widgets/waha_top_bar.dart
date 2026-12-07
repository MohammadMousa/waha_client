import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../router/app_router.dart';
import '../state/order_flow_controller.dart';
import '../state/store_config_service.dart';
import '../utils/locale_name.dart';
import 'main_nav.dart';

/// The wide-screen header: brand, product search and the main destinations.
class WahaTopBar extends StatefulWidget implements PreferredSizeWidget {
  /// The destination to highlight; null on a page that is none of them.
  final BottomNavTab? current;
  const WahaTopBar({super.key, this.current});

  static const height = 64.0;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  State<WahaTopBar> createState() => _WahaTopBarState();
}

class _WahaTopBarState extends State<WahaTopBar> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _query.clear();
    Navigator.of(context).pushNamedAndRemoveUntil(
      Routes.browse,
      ModalRoute.withName(Routes.landing),
      arguments: {'searchQuery': q, 'title': q},
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final config = context.watch<StoreConfigService>();
    final cartCount = context
        .watch<OrderFlowController>()
        .cart
        .fold<int>(0, (sum, c) => sum + c.quantity);
    final lang = Localizations.localeOf(context).languageCode;
    final storeName = config.storeDisplayName == null
        ? ''
        : localeName(config.storeDisplayName!, lang);
    final brand = storeName.isEmpty ? l10n.appTitle : storeName;

    Widget link(BottomNavTab tab, String label) {
      final on = widget.current == tab;
      return TextButton(
        onPressed: () => openMainTab(context, tab),
        style: TextButton.styleFrom(
          foregroundColor: on ? scheme.primary : scheme.onSurfaceVariant,
          backgroundColor: on ? scheme.primaryContainer : null,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(label),
      );
    }

    return Material(
      color: scheme.surfaceContainerLowest,
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: WahaTopBar.height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                InkWell(
                  onTap: () => openMainTab(context, BottomNavTab.home),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset('assets/images/logo.png',
                            width: 40, height: 40),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          brand,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                              color: scheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: TextField(
                        controller: _query,
                        textInputAction: TextInputAction.search,
                        onSubmitted: _search,
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l10n.homeSearchHint,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          filled: true,
                          fillColor: scheme.surface,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide:
                                BorderSide(color: scheme.outlineVariant),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide(color: scheme.primary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                link(BottomNavTab.home, l10n.navHome),
                link(BottomNavTab.categories, l10n.navCategories),
                link(BottomNavTab.orders, l10n.navOrders),
                link(
                    BottomNavTab.cart,
                    cartCount > 0
                        ? '${l10n.navCart} ($cartCount)'
                        : l10n.navCart),
                link(BottomNavTab.account, l10n.navAccount),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
