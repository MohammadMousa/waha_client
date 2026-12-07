import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../models/order.dart';
import '../services/app_messenger.dart';
import '../state/order_flow_controller.dart';
import '../utils/locale_name.dart';
import 'main_nav.dart';

void _snack(String text) => rootScaffoldMessengerKey.currentState
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Adds a past order's items to the cart and opens the cart, after naming any
/// item that is no longer available.
class BuyAgainButton extends StatefulWidget {
  final WahaOrder order;
  const BuyAgainButton({super.key, required this.order});

  @override
  State<BuyAgainButton> createState() => _BuyAgainButtonState();
}

class _BuyAgainButtonState extends State<BuyAgainButton> {
  bool _busy = false;

  Future<void> _buyAgain() async {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final flow = context.read<OrderFlowController>();
    setState(() => _busy = true);
    try {
      final skipped = await flow.addFromOrder(widget.order);
      if (!mounted) return;
      final added = skipped.length < widget.order.items.length;
      if (skipped.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(added ? l10n.buyAgainSomeMissing : l10n.buyAgainNone),
            content: SingleChildScrollView(
              child: Text(skipped
                  .map((l) => '• ${localeName(l.name, lang)}')
                  .join('\n')),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
              ),
            ],
          ),
        );
      }
      if (added && mounted) openMainTab(context, BottomNavTab.cart);
    } catch (_) {
      _snack(l10n.buyAgainFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.tonalIcon(
        onPressed: _busy ? null : _buyAgain,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.replay),
        label: Text(l10n.buyAgain),
      ),
    );
  }
}
