import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  group('Money', () {
    test('ISO 4217 constants', () {
      expect(Money.currencyCode, 'TND');
      expect(Money.currencyNumericCode, 788);
      expect(Money.minorUnits, 3);
    });

    test('dinars + millimes', () {
      expect(Money.dinars(12, 500).millimes, 12500);
      expect(Money.dinars(-12, 500).millimes, -12500);
      expect(
        () => Money.dinars(1, 1000),
        throwsA(isA<PaymentValidationException>()),
      );
    });

    test('parts', () {
      const m = Money.millimes(-12345);
      expect(m.dinarsPart, 12);
      expect(m.millimesPart, 345);
      expect(m.isNegative, isTrue);
    });

    test('parse accepts common notations', () {
      expect(Money.parse('12,500').millimes, 12500);
      expect(Money.parse('12.5').millimes, 12500);
      expect(Money.parse('1 234,500 DT').millimes, 1234500);
      expect(Money.parse('TND 3').millimes, 3000);
      expect(Money.parse('1 000,001').millimes, 1000001);
      expect(Money.parse('-0,250').millimes, -250);
    });

    test('parse rejects sub-millime precision and garbage', () {
      for (final bad in ['1,2345', 'abc', '', '1,2,3', '12.']) {
        expect(
          () => Money.parse(bad),
          throwsA(isA<PaymentValidationException>()),
          reason: bad,
        );
      }
    });

    test('format', () {
      expect(Money.parse('1234,5').format(), '1 234,500 DT');
      expect(
        Money.parse('1234567').format(thousandsSeparator: ' '),
        '1 234 567,000 DT',
      );
      expect(
        Money.dinars(7).format(alwaysShowMillimes: false, symbol: ''),
        '7',
      );
      expect(
        const Money.millimes(-50).format(symbol: 'TND', symbolBefore: true),
        'TND -0,050',
      );
      expect(const Money.millimes(40300).toDecimalString(), '40.300');
    });

    test('arithmetic and comparison', () {
      final a = Money.dinars(10);
      final b = Money.parse('2,500');
      expect((a + b).millimes, 12500);
      expect((a - b).millimes, 7500);
      expect((b * 3).millimes, 7500);
      expect((-a).millimes, -10000);
      expect(a > b, isTrue);
      expect(b <= b, isTrue);
      expect([a, b]..sort(), [b, a]);
      expect(Money.parse('10'), a);
    });
  });
}
