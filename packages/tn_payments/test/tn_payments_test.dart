import 'package:flutter/material.dart'
    show AppBar, CloseButton, MaterialApp, Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tn_payments/tn_payments.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_webview_platform.dart';

void main() {
  late FakeWebViewPlatform platform;

  final session = PaymentSession(
    gateway: TnGateway.flouci,
    paymentId: 'pay_1',
    paymentUrl: Uri.parse('https://checkout.example/pay_1'),
    successUrl: Uri.parse('https://shop.example/success'),
    failUrl: Uri.parse('https://shop.example/fail'),
  );

  PaymentResult serverSays(PaymentStatus status) => PaymentResult(
    gateway: TnGateway.flouci,
    paymentId: 'pay_1',
    status: status,
    verified: true,
    rawStatus: status.name.toUpperCase(),
  );

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
  });

  group('TnPaymentView', () {
    testWidgets('loads the payment URL with JavaScript enabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: (_) {})),
      );
      expect(platform.controller!.loaded, [session.paymentUrl]);
      expect(platform.controller!.javaScriptMode, JavaScriptMode.unrestricted);
      expect(find.byKey(const ValueKey('fake-webview')), findsOneWidget);
    });

    testWidgets('gateway pages navigate, success URL is intercepted once', (
      tester,
    ) async {
      final results = <PaymentResult>[];
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: results.add)),
      );
      final delegate = platform.delegate!;

      expect(
        await delegate.navigate('https://checkout.example/pay_1/otp'),
        NavigationDecision.navigate,
      );
      expect(results, isEmpty);

      expect(
        await delegate.navigate('https://shop.example/success?payment_id=x'),
        NavigationDecision.prevent,
      );
      delegate.onPageStarted!('https://shop.example/success');
      delegate.onUrlChange!(
        const UrlChange(url: 'https://shop.example/success'),
      );

      expect(results, hasLength(1));
      expect(results.single.status, PaymentStatus.success);
      expect(results.single.verified, isFalse);
      expect(results.single.paymentId, 'pay_1');
    });

    testWidgets('fail URL detected through onPageStarted fallback', (
      tester,
    ) async {
      final results = <PaymentResult>[];
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: results.add)),
      );
      platform.delegate!.onPageStarted!('https://shop.example/fail');
      expect(results.single.status, PaymentStatus.failed);
    });

    testWidgets('main-frame load error shows retry, which reloads', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: (_) {})),
      );
      platform.delegate!.onWebResourceError!(
        const WebResourceError(
          errorCode: -2,
          description: 'net::ERR_NAME_NOT_RESOLVED',
          isForMainFrame: true,
        ),
      );
      await tester.pump();
      expect(find.text('net::ERR_NAME_NOT_RESOLVED'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(platform.controller!.loaded, hasLength(2));
      expect(find.byKey(const ValueKey('fake-webview')), findsOneWidget);
    });

    testWidgets('loading bar follows progress and hides at 100 %', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: (_) {})),
      );
      const bar = ValueKey('tn-payments-progress');
      expect(find.byKey(bar), findsOneWidget);
      platform.delegate!.onProgress!(60);
      await tester.pump();
      expect(
        tester.widget<FractionallySizedBox>(find.byKey(bar)).widthFactor,
        0.6,
      );
      platform.delegate!.onProgress!(100);
      await tester.pump();
      expect(find.byKey(bar), findsNothing);
    });

    testWidgets('sub-resource errors are ignored', (tester) async {
      await tester.pumpWidget(
        host(TnPaymentView(session: session, onResult: (_) {})),
      );
      platform.delegate!.onWebResourceError!(
        const WebResourceError(
          errorCode: -1,
          description: 'favicon failed',
          isForMainFrame: false,
        ),
      );
      await tester.pump();
      expect(find.text('favicon failed'), findsNothing);
    });
  });

  group('TnPayments.pay', () {
    Future<Future<PaymentResult>> openPay(
      WidgetTester tester, {
      PaymentVerifier? verify,
      TnPaymentPageBuilder? pageBuilder,
    }) async {
      late Future<PaymentResult> future;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => GestureDetector(
              onTap: () => future = TnPayments.pay(
                context,
                session: session,
                verify: verify,
                title: 'Paiement',
                pageBuilder: pageBuilder,
              ),
              child: const Text('Pay'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Pay'));
      await settle(tester);
      return future;
    }

    testWidgets('unverified success without verify callback', (tester) async {
      final future = await openPay(tester);
      await platform.delegate!.navigate('https://shop.example/success');
      await settle(tester);
      final result = await future;
      expect(result.status, PaymentStatus.success);
      expect(result.verified, isFalse);
      expect(result.isPaid, isFalse);
    });

    testWidgets('server verification wins over the redirect', (tester) async {
      final asked = <String>[];
      final future = await openPay(
        tester,
        verify: (id) async {
          asked.add(id);
          return serverSays(PaymentStatus.failed);
        },
      );
      await platform.delegate!.navigate('https://shop.example/success');
      await settle(tester);
      final result = await future;
      expect(asked, ['pay_1']);
      expect(result.status, PaymentStatus.failed);
      expect(result.verified, isTrue);
    });

    testWidgets('verified success is paid', (tester) async {
      final future = await openPay(
        tester,
        verify: (_) async => serverSays(PaymentStatus.success),
      );
      await platform.delegate!.navigate('https://shop.example/success');
      await settle(tester);
      expect((await future).isPaid, isTrue);
    });

    testWidgets('closing the page gives cancelled', (tester) async {
      final future = await openPay(tester);
      await tester.tap(find.byKey(const ValueKey('tn-payments-close')));
      await settle(tester);
      final result = await future;
      expect(result.status, PaymentStatus.cancelled);
      expect(result.verified, isFalse);
    });

    testWidgets('closing then server pending stays cancelled (verified)', (
      tester,
    ) async {
      final future = await openPay(
        tester,
        verify: (_) async => serverSays(PaymentStatus.pending),
      );
      await tester.tap(find.byKey(const ValueKey('tn-payments-close')));
      await settle(tester);
      final result = await future;
      expect(result.status, PaymentStatus.cancelled);
      expect(result.verified, isTrue);
    });

    testWidgets('closing but server says success: paid', (tester) async {
      final future = await openPay(
        tester,
        verify: (_) async => serverSays(PaymentStatus.success),
      );
      await tester.tap(find.byKey(const ValueKey('tn-payments-close')));
      await settle(tester);
      expect((await future).isPaid, isTrue);
    });

    testWidgets('default page: title, close button, no Material needed', (
      tester,
    ) async {
      await openPay(tester);
      expect(find.text('Paiement'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      expect(find.byKey(const ValueKey('fake-webview')), findsOneWidget);
    });

    testWidgets('system back button (Android) gives cancelled', (tester) async {
      final future = await openPay(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      final result = await future;
      expect(result.status, PaymentStatus.cancelled);
      expect(find.byKey(const ValueKey('fake-webview')), findsNothing);
    });

    testWidgets('pageBuilder: Material wrapper with its own close button', (
      tester,
    ) async {
      late Future<PaymentResult> future;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => GestureDetector(
              onTap: () => future = TnPayments.pay(
                context,
                session: session,
                pageBuilder: (context, paymentView, close) => Scaffold(
                  appBar: AppBar(
                    title: const Text('Material'),
                    leading: CloseButton(onPressed: close),
                  ),
                  body: paymentView,
                ),
              ),
              child: const Text('Pay'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Pay'));
      await settle(tester);
      expect(find.text('Material'), findsOneWidget);
      expect(find.byKey(const ValueKey('tn-payments-close')), findsNothing);

      await tester.tap(find.byType(CloseButton));
      await settle(tester);
      expect((await future).status, PaymentStatus.cancelled);
    });

    testWidgets('verify errors propagate', (tester) async {
      final future = await openPay(
        tester,
        verify: (_) async =>
            throw const PaymentNetworkException('backend down'),
      );
      // Listen before the error happens, or it is reported as unhandled.
      final expectation = expectLater(
        future,
        throwsA(isA<PaymentNetworkException>()),
      );
      await platform.delegate!.navigate('https://shop.example/fail');
      await settle(tester);
      await expectation;
    });
  });
}

/// Hosts [home] in a plain [WidgetsApp]: the package must not need Material.
Widget host(Widget home) => WidgetsApp(
  color: const Color(0xFF1A73E8),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: home,
);

/// Pumps long enough for the route transitions.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}
