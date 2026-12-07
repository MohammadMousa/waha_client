import 'package:flutter/material.dart';

import '../router/app_router.dart';
import '../state/browsing_mode_service.dart';

/// The destinations of the app's main navigation: bottom tabs on a phone,
/// the top bar on a wide screen. Categories is only in the top bar.
enum BottomNavTab { home, search, cart, orders, account, categories }

/// Width from which the top bar replaces the bottom tabs.
const wideBreakpoint = 900.0;

/// Shopping mode keeps its two tabs at any width.
bool isWideLayout(BuildContext context) =>
    browsingModeService.mode == BrowsingMode.normal &&
    MediaQuery.sizeOf(context).width >= wideBreakpoint;

void openMainTab(BuildContext context, BottomNavTab tab) {
  final navigator = Navigator.of(context);
  final route = switch (tab) {
    BottomNavTab.home => Routes.landing,
    BottomNavTab.search => Routes.search,
    BottomNavTab.cart => Routes.cart,
    BottomNavTab.orders => Routes.orders,
    BottomNavTab.account => Routes.settings,
    BottomNavTab.categories => Routes.categories,
  };
  if (route == Routes.landing) {
    // Pop to root without pushing another landing on top.
    navigator.popUntil((r) => r.isFirst);
  } else {
    // Keep landing at the bottom of the stack so back always has somewhere
    // to go — only remove routes above it.
    navigator.pushNamedAndRemoveUntil(
        route, ModalRoute.withName(Routes.landing));
  }
}
