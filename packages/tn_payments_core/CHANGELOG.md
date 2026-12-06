## 0.1.0 (unreleased)

- `PaymentGateway` interface and typed models: `PaymentRequest`,
  `PaymentSession`, `PaymentResult`, `PaymentStatus`, `TnGateway`.
- Sealed `TnPaymentException` hierarchy.
- `FlouciGateway`: Flouci API v2 `generate_payment` and `verify_payment`.
- `FlouciWebhookVerifier` and `FlouciWebhookEvent` (webhook v1/v2).
- `Money` (millimes), `AmountInWords` (FR/AR), `TunisianIban`, `VatRate`,
  `TunisianInvoice`.
- Tested only against a documentation-based mock; see "Known limitations".
