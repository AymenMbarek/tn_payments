# tn_payments example

A complete runnable demo (Flutter app + merchant backend + local mock
gateway) lives in the repository:
<https://github.com/AymenMbarek/tn_payments/tree/main/example>.

Minimal app-side code:

```dart
import 'package:flutter/material.dart';
import 'package:tn_payments/tn_payments.dart';

Future<void> checkout(
  BuildContext context,
  Future<Map<String, Object?>> Function() createOnBackend,
  Future<PaymentResult> Function(String id) verifyOnBackend,
) async {
  final session = PaymentSession.fromJson(await createOnBackend());
  final result = await TnPayments.pay(
    context,
    session: session,
    verify: verifyOnBackend,
  );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(result.isPaid ? 'Paid' : result.status.name)),
  );
}
```
