import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../state/browsing_mode_service.dart';
import '../state/order_flow_controller.dart';
import 'main_nav.dart';

export 'main_nav.dart' show BottomNavTab;

/// Bottom tabs. Draws nothing on a wide screen, where the top bar takes over.
class WahaBottomNav extends StatelessWidget {
  final BottomNavTab current;
  const WahaBottomNav({super.key, required this.current});

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<BrowsingModeService>().mode;
    if (isWideLayout(context)) return const SizedBox.shrink();
    final isRestricted =
        mode == BrowsingMode.kiosk || mode == BrowsingMode.shopping;
    final flow = context.watch<OrderFlowController>();
    final cartCount = flow.cart.fold<int>(0, (sum, c) => sum + c.quantity);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    BottomNavigationBarItem item(
            IconData icon, IconData activeIcon, String label) =>
        BottomNavigationBarItem(
            icon: Icon(icon), activeIcon: Icon(activeIcon), label: label);
    Widget badged(IconData icon) => Badge(
          label: Text('$cartCount'),
          isLabelVisible: cartCount > 0,
          child: Icon(icon),
        );

    final tabs = <(BottomNavTab, BottomNavigationBarItem)>[
      (
        BottomNavTab.home,
        item(Icons.home_outlined, Icons.home, l10n.navHome)
      ),
      if (!isRestricted)
        (
          BottomNavTab.search,
          item(Icons.search_outlined, Icons.search, l10n.navSearch)
        ),
      (
        BottomNavTab.cart,
        BottomNavigationBarItem(
          icon: badged(Icons.shopping_cart_outlined),
          activeIcon: badged(Icons.shopping_cart),
          label: l10n.navCart,
        ),
      ),
      if (!isRestricted)
        (
          BottomNavTab.orders,
          item(Icons.receipt_long_outlined, Icons.receipt_long, l10n.navOrders)
        ),
      if (!isRestricted)
        (
          BottomNavTab.account,
          item(Icons.person_outline, Icons.person, l10n.navAccount)
        ),
    ];

    final currentIndex =
        tabs.indexWhere((t) => t.$1 == current).clamp(0, tabs.length - 1);

    return BottomNavigationBar(
      currentIndex: currentIndex,
      onTap: (i) {
        final tab = tabs[i].$1;
        if (tab != current) openMainTab(context, tab);
      },
      items: tabs.map((t) => t.$2).toList(),
      type: BottomNavigationBarType.fixed,
      selectedItemColor: scheme.primary,
      unselectedItemColor: scheme.outline,
      backgroundColor: scheme.surfaceContainerLowest,
      elevation: 8,
    );
  }
}
