import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/generated/app_localizations.dart';

/// The provider's hosted payment page (Stripe, MyFatoorah, ...) inside a
/// sheet over the invoice, so the customer never leaves the app. Mobile only:
/// those pages refuse to load inside the iframe the web build would use, so
/// the web build keeps opening the provider's page in the browser.
///
/// The sheet only shows the page. The invoice keeps polling the order, and
/// closes this sheet itself (`Navigator.pop`) once the order is PAID.
Future<void> showPaymentSheet(BuildContext context, Uri url) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    enableDrag: false,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: _PaymentSheet(url: url),
    ),
  );
}

class _PaymentSheet extends StatefulWidget {
  final Uri url;
  const _PaymentSheet({required this.url});

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.paymentSheetTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: WebViewWidget(controller: _controller)),
      ],
    );
  }
}
