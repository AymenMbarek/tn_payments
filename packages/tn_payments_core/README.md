# tn_payments_core

[![pub package](https://img.shields.io/pub/v/tn_payments_core.svg?label=tn_payments_core)](https://pub.dev/packages/tn_payments_core)

Pure Dart core of [tn_payments](https://github.com/AymenMbarek/tn_payments):
typed payment models and **server-side** clients for Tunisian payment
gateways, plus Tunisian money helpers. No Flutter dependency.

> ⚠️ Tested against a documentation-based mock
> ([mock_gateway](https://github.com/AymenMbarek/tn_payments/tree/main/packages/mock_gateway)),
> not against the real gateways. Sandbox reports welcome — see
> [CONTRIBUTING](https://github.com/AymenMbarek/tn_payments/blob/main/CONTRIBUTING.md).

## Features

- `PaymentGateway` interface; `PaymentRequest`, `PaymentSession`,
  `PaymentResult`, `PaymentStatus`; sealed `TnPaymentException` hierarchy.
- `FlouciGateway` — Flouci API v2 (`generate_payment`, `verify_payment`).
- `KonnectGateway` — Konnect API v2 (`init-payment`, `GET /payments/:id`),
  sandbox or production, `paymentRefFromWebhook`.
- `FlouciWebhookVerifier` — `X-Flouci-Signature` (HMAC-SHA256) for webhook
  v1 and v2, 300 s replay window, constant-time comparison.
- `Money` — TND in integer millimes (ISO 4217: `TND`, 788, 3 decimals),
  parsing (`12,500`, `1 234,5 DT`) and formatting.
- `AmountInWords` — French (traditional or 1990 spelling) and Arabic.
- `TunisianIban` — ISO 13616 mod-97 validation, RIB → IBAN.
- `VatRate`, `TunisianInvoice` — HT → TVA → timbre → total, without any
  built-in rate (see limitations).

## Server usage

```dart
import 'package:tn_payments_core/tn_payments_core.dart';

final flouci = FlouciGateway(
  credentials: FlouciCredentials(
    publicKey: env['FLOUCI_PUBLIC_KEY']!,   // from .env, never committed
    privateKey: env['FLOUCI_PRIVATE_KEY']!,
  ),
  acceptCard: true,
  webhookVersion: FlouciWebhookVersion.v2,
);

final session = await flouci.createPayment(PaymentRequest(
  amount: Money.parse('40,300'),
  successUrl: Uri.parse('https://shop.tn/pay/success'),
  failUrl: Uri.parse('https://shop.tn/pay/fail'),
  orderId: 'A-1042',
  webhookUrl: Uri.parse('https://api.shop.tn/webhooks/flouci'),
));
// Send session.toJson() to the app.

final result = await flouci.verifyPayment(session.paymentId);
if (result.isPaid) { /* deliver */ }
```

### Webhooks

```dart
final verifier = FlouciWebhookVerifier(privateKey: env['FLOUCI_PRIVATE_KEY']!);

// v2: POST, verify the RAW body bytes (do not re-encode the JSON)
final ok = verifier.verifyV2(
  signature: request.headers['x-flouci-signature'],
  rawBody: rawBytes,
);
// Then call verifyPayment before delivering, as the Flouci docs advise.
```

### Konnect

```dart
final konnect = KonnectGateway(
  credentials: KonnectCredentials(
    apiKey: env['KONNECT_API_KEY']!,          // x-api-key, never committed
    receiverWalletId: env['KONNECT_WALLET_ID']!,
  ),
  environment: KonnectEnvironment.sandbox,
  silentWebhook: true, // successUrl/failUrl are ignored for non-silent webhooks
);

// Webhook: Konnect calls GET <webhook>?payment_ref=<id>. No signature is
// documented, so always confirm with verifyPayment.
final ref = KonnectGateway.paymentRefFromWebhook(request.requestedUri);
if (ref != null) {
  final result = await konnect.verifyPayment(ref);
}
```

## Known limitations

Undocumented gateway behaviour and unconfirmed legal values are marked
`TODO(doc)` in the code and listed in the
[repository README](https://github.com/AymenMbarek/tn_payments#limites-connues).
In short: Flouci redirect parameters and the meaning of `PREAUTH_SUCCESS` /
`SYSTEM_FAILURE` are undocumented; Konnect's `pending` covers both "failed"
and "not attempted yet", its redirect parameters and webhook signature are
undocumented; VAT rates and the invoice stamp amount
must be passed explicitly; the Tunisian IBAN layout and Arabic wording need
confirmation.

## License

MIT
