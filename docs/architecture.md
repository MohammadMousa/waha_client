# Architecture

Flutter shopping app for the Waha backend (Android, web, Linux).

| Path | Content |
|---|---|
| `lib/main.dart` | startup |
| `lib/router/app_router.dart` | routes, shopping-mode guard, wide layout |
| `lib/screens/`, `lib/widgets/` | UI |
| `lib/state/` | session, store, cart and order flow, theme, language, mode |
| `lib/services/api_client.dart` | all backend calls |
| `lib/l10n/` | English and Arabic |

## Modes
- **Normal:** landing page, browse, cart, checkout (pickup or delivery), invoice, orders, account.
- **Shopping:** inside the store: scan into the cart, then "Buy & Pay".

## Flow
```mermaid
flowchart LR
  L[Landing] --> B[Browse / search / scan] --> C[Cart] --> K[Checkout] --> I[Invoice and payment]
```
The server prices every cart (`/api/orders/quote`). Redirect payments open in an in-app web view (a browser tab on web) while the invoice polls the order.

The cart is kept in memory and there is no offline mode.

See also [landing-page-rendering.md](landing-page-rendering.md).
