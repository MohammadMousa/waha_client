import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/browsing_mode_service.dart';
import 'main_nav.dart';
import 'waha_top_bar.dart';

/// On a wide screen puts the top bar above a page and keeps the page to a
/// readable width. On a phone it is just the page. The tree shape never
/// changes, so resizing the window does not rebuild the page's state.
class WideShell extends StatelessWidget {
  final BottomNavTab? current;
  final double? maxWidth;
  final Widget child;

  const WideShell({
    super.key,
    required this.child,
    this.current,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<BrowsingModeService>();
    final wide = isWideLayout(context);
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          wide ? WahaTopBar(current: current) : const SizedBox.shrink(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth:
                        wide ? maxWidth ?? double.infinity : double.infinity),
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: wide, // the top bar already took it
                  child: child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
