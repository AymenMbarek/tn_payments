## 0.1.1

- No more Material dependency: the package only imports
  `package:flutter/widgets.dart`, which removes the `material.dart`
  deprecation infos reported by Flutter 3.47+ (pub.dev static analysis).
- New default payment page: top bar with title and close button, thin
  loading bar; the Android back button cancels the payment as before.
- `TnPayments.pay`: new `pageBuilder` parameter to wrap the payment view in
  your own page (e.g. a Material `Scaffold`), and `closeLabel`.
- `TnPaymentView`: new `progressColor` parameter.
- The default page no longer has a Material `AppBar`; use `pageBuilder`
  to keep a Material look.

## 0.1.0

- `TnPayments.pay`: opens a backend-created `PaymentSession` in a full-screen
  WebView and returns a `PaymentResult`, optionally verified by the backend.
- `TnPaymentView` widget and `RedirectMatcher`.
- Re-exports `tn_payments_core`.
- Tested only against a documentation-based mock; see "Known limitations".
