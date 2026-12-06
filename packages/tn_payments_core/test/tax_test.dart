import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  group('VatRate', () {
    test('percent to basis points', () {
      expect(VatRate.percent(19).basisPoints, 1900);
      expect(VatRate.percent(7.5).basisPoints, 750);
      expect(VatRate.percent(19).toString(), '19 %');
      expect(VatRate.percent(7.5).toString(), '7,50 %');
      expect(
        () => VatRate.percent(101),
        throwsA(isA<PaymentValidationException>()),
      );
      expect(
        () => VatRate.percent(1.234),
        throwsA(isA<PaymentValidationException>()),
      );
    });

    test('vatOn rounds to the nearest millime', () {
      final rate = VatRate.percent(19);
      expect(rate.vatOn(Money.dinars(100)), Money.dinars(19));
      expect(rate.vatOn(const Money.millimes(1)), Money.zero); // 0.19
      expect(
        rate.vatOn(const Money.millimes(3)),
        const Money.millimes(1),
      ); // 0.57
      expect(rate.vatOn(const Money.millimes(-3)), const Money.millimes(-1));
    });
  });

  group('TunisianInvoice.compute', () {
    test('groups VAT by rate and adds the stamp duty', () {
      final a = VatRate.percent(19);
      final b = VatRate.percent(7);
      final totals = TunisianInvoice.compute(
        lines: [
          InvoiceLine(amountExcludingVat: Money.dinars(100), vatRate: a),
          InvoiceLine(amountExcludingVat: Money.parse('0,003'), vatRate: a),
          InvoiceLine(amountExcludingVat: Money.dinars(50), vatRate: b),
        ],
        stampDuty: const Money.millimes(500),
      );
      expect(totals.totalExcludingVat, Money.parse('150,003'));
      expect(totals.vatByRate[a], Money.parse('19,001'));
      expect(totals.vatByRate[b], Money.parse('3,500'));
      expect(totals.totalVat, Money.parse('22,501'));
      expect(totals.totalToPay, Money.parse('173,004'));
    });

    test('validates input', () {
      expect(
        () => TunisianInvoice.compute(lines: [], stampDuty: Money.zero),
        throwsA(isA<PaymentValidationException>()),
      );
      expect(
        () => TunisianInvoice.compute(
          lines: [
            InvoiceLine(
              amountExcludingVat: Money.dinars(1),
              vatRate: VatRate.percent(19),
            ),
          ],
          stampDuty: const Money.millimes(-1),
        ),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });
}
