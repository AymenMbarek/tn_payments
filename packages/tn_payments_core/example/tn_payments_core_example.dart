// Server-side example. By default it targets the local mock gateway:
//   cd packages/mock_gateway && dart run bin/mock_gateway.dart
//   dart run example/tn_payments_core_example.dart
import 'dart:io';

import 'package:tn_payments_core/tn_payments_core.dart';

Future<void> main() async {
  final env = Platform.environment;
  final flouci = FlouciGateway(
    credentials: FlouciCredentials(
      publicKey: env['FLOUCI_PUBLIC_KEY'] ?? 'mock_public',
      privateKey: env['FLOUCI_PRIVATE_KEY'] ?? 'mock_private',
    ),
    baseUrl: Uri.parse(
      env['FLOUCI_BASE_URL'] ?? 'http://localhost:8090/flouci',
    ),
    acceptCard: true,
  );

  final amount = Money.parse('40,300');
  print('${amount.format()} — ${AmountInWords.french(amount)}');

  try {
    final session = await flouci.createPayment(
      PaymentRequest(
        amount: amount,
        successUrl: Uri.parse('https://shop.example/pay/success'),
        failUrl: Uri.parse('https://shop.example/pay/fail'),
        orderId: 'A-1042',
      ),
    );
    print('Open in a browser: ${session.paymentUrl}');

    final result = await flouci.verifyPayment(session.paymentId);
    print('Status: ${result.status.name} (raw: ${result.rawStatus})');
  } on TnPaymentException catch (e) {
    print('Payment error: $e');
  } finally {
    flouci.close();
  }
}
