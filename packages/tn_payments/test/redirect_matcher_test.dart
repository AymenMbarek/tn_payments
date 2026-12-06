import 'package:flutter_test/flutter_test.dart';
import 'package:tn_payments/tn_payments.dart';

void main() {
  final matcher = RedirectMatcher(
    successUrl: Uri.parse('https://shop.example/pay/success?order=42'),
    failUrl: Uri.parse('https://shop.example/pay/fail?order=42'),
  );

  RedirectOutcome m(String url) => matcher.match(Uri.parse(url));

  test('exact URLs', () {
    expect(
      m('https://shop.example/pay/success?order=42'),
      RedirectOutcome.success,
    );
    expect(
      m('https://shop.example/pay/fail?order=42'),
      RedirectOutcome.failure,
    );
  });

  test('extra query parameters, fragment, trailing slash and case', () {
    expect(
      m('HTTPS://Shop.Example/pay/success/?payment_id=abc&order=42#x'),
      RedirectOutcome.success,
    );
  });

  test('gateway pages do not match', () {
    expect(m('https://checkout.flouci.com/company/abc'), RedirectOutcome.none);
    expect(
      m('https://shop.example/pay/success-page?order=42'),
      RedirectOutcome.none,
    );
    expect(
      m('https://shop.example/pay/success'),
      RedirectOutcome.none,
    ); // missing order
    expect(
      m('https://shop.example/pay/success?order=43'),
      RedirectOutcome.none,
    );
    expect(m('http://shop.example/pay/success?order=42'), RedirectOutcome.none);
    expect(
      m('https://shop.example:8443/pay/success?order=42'),
      RedirectOutcome.none,
    );
    expect(
      m('https://evil.example/pay/success?order=42'),
      RedirectOutcome.none,
    );
  });

  test('matchString tolerates null and garbage', () {
    expect(matcher.matchString(null), RedirectOutcome.none);
    expect(matcher.matchString('::not a url'), RedirectOutcome.none);
  });

  test('success and fail must differ', () {
    expect(
      () => RedirectMatcher(
        successUrl: Uri.parse('https://a.example/x'),
        failUrl: Uri.parse('https://a.example/x/'),
      ),
      throwsArgumentError,
    );
  });
}
