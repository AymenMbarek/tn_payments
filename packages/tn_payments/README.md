# tn_payments

[![pub package](https://img.shields.io/pub/v/tn_payments.svg?label=tn_payments)](https://pub.dev/packages/tn_payments)

Flutter SDK for Tunisian payment gateways (Flouci and Konnect today;
ClicToPay planned). Your backend creates the payment, the app opens it in a
WebView, detects the success/fail redirect and returns a typed
`PaymentResult`. **No secret key in the app.**

> ⚠️ Tested against a documentation-based mock
> ([mock_gateway](https://github.com/AymenMbarek/tn_payments/tree/main/packages/mock_gateway)),
> not against the real gateways. Sandbox reports welcome — see
> [CONTRIBUTING](https://github.com/AymenMbarek/tn_payments/blob/main/CONTRIBUTING.md).

## Usage

```dart
import 'package:tn_payments/tn_payments.dart';

// 1. Your backend creates the payment (see tn_payments_core) and returns
//    PaymentSession JSON.
final session = PaymentSession.fromJson(await myBackend.createPayment(40300));

// 2. Open it. verify() must call YOUR backend, which calls verifyPayment.
final result = await TnPayments.pay(
  context,
  session: session,
  verify: myBackend.verifyPayment,
);

if (result.isPaid) {
  // success verified by the server
}
```

- Without `verify`, the result is **unverified** (`verified: false`): use it
  for UI only.
- Closing the page (close button or Android back button) gives
  `PaymentStatus.cancelled`; if the server still reports `pending`, the
  result stays `cancelled`.

## Your own page (Material, Cupertino...)

The package only depends on `package:flutter/widgets.dart`, so it works
with `MaterialApp`, `CupertinoApp` or a plain `WidgetsApp`. The default page
is a simple top bar (title and close button) above the payment page, with a
thin loading bar. `title` and `closeLabel` change its texts.

To use your design system, pass a `pageBuilder`. It receives the payment
view to place in your page, and a `close` callback that cancels the payment:

```dart
final result = await TnPayments.pay(
  context,
  session: session,
  verify: myBackend.verifyPayment,
  pageBuilder: (context, paymentView, close) => Scaffold(
    appBar: AppBar(
      title: const Text('Paiement'),
      leading: CloseButton(onPressed: close),
    ),
    body: paymentView,
  ),
);
```

The Android back button still cancels the payment with a custom page.
For full control (your own route, a bottom sheet, a tab...), put the
`TnPaymentView` widget anywhere: it calls `onResult` with the unverified
result, then verify it on your backend.

## Platform setup

Uses [`webview_flutter`](https://pub.dev/packages/webview_flutter):
Android, iOS, macOS.

- Android: the `INTERNET` permission in `AndroidManifest.xml`.
- Plain HTTP (local mock) needs `usesCleartextTraffic` on Android and
  `NSAllowsLocalNetworking` on iOS — **debug builds only**, see the
  [example app](https://github.com/AymenMbarek/tn_payments/tree/main/example/app).

## Known limitations

The redirect detection matches scheme, host, port and path of your
success/fail URLs and ignores extra query parameters, because Flouci does not
document which ones it appends. Full list in the
[repository README](https://github.com/AymenMbarek/tn_payments#limites-connues).

## License

MIT
