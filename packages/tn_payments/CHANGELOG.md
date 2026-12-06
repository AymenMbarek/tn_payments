## 0.1.0 (unreleased)

- `TnPayments.pay`: opens a backend-created `PaymentSession` in a full-screen
  WebView and returns a `PaymentResult`, optionally verified by the backend.
- `TnPaymentView` widget and `RedirectMatcher`.
- Re-exports `tn_payments_core`.
- Tested only against a documentation-based mock; see "Known limitations".
