import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tn_payments_example/backend_client.dart';
import 'package:tn_payments_example/main.dart';

void main() {
  testWidgets('shows the amount in figures and words', (tester) async {
    await tester.pumpWidget(
      ExampleApp(backend: BackendClient(Uri.parse('http://localhost:1'))),
    );
    expect(find.text('Payer avec Flouci'), findsOneWidget);
    expect(
      find.text('quarante dinars et trois cents millimes'),
      findsOneWidget,
    );

    await tester.tap(find.text('Konnect'));
    await tester.pump();
    expect(find.text('Payer avec Konnect'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
