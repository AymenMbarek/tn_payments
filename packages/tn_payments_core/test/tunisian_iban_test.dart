import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  // Generated with the ISO 13616 algorithm from an arbitrary 20-digit RIB;
  // it is a syntactically valid test value, not a real account.
  const rib = '10006035183598478831';

  group('TunisianIban', () {
    test('fromRib computes ISO 13616 check digits', () {
      final iban = TunisianIban.fromRib(rib);
      expect(iban.value, hasLength(24));
      expect(iban.value, startsWith('TN'));
      expect(TunisianIban.isValid(iban.value), isTrue);
      expect(iban.rib, rib);
    });

    test('parse normalizes spaces, dashes and case', () {
      final value = TunisianIban.fromRib(rib).value;
      final messy =
          '${value.substring(0, 4).toLowerCase()} '
          '${value.substring(4, 12)}-${value.substring(12)}';
      expect(TunisianIban.parse(messy).value, value);
    });

    test('splits the RIB fields', () {
      final iban = TunisianIban.fromRib(rib);
      expect(iban.bankCode, '10');
      expect(iban.branchCode, '006');
      expect(iban.accountNumber, '0351835984788');
      expect(iban.ribKey, '31');
    });

    test('format groups by 4', () {
      final iban = TunisianIban.fromRib(rib);
      expect(iban.format().split(' '), hasLength(6));
      expect(iban.format().replaceAll(' ', ''), iban.value);
    });

    test('detects a single wrong digit', () {
      final value = TunisianIban.fromRib(rib).value;
      final last = int.parse(value[23]);
      final altered = value.substring(0, 23) + ((last + 1) % 10).toString();
      expect(TunisianIban.isValid(altered), isFalse);
    });

    test('detects swapped digits', () {
      final value = TunisianIban.fromRib(rib).value;
      final swapped =
          value.substring(0, 10) + value[11] + value[10] + value.substring(12);
      if (value[10] != value[11]) {
        expect(TunisianIban.isValid(swapped), isFalse);
      }
    });

    test('rejects wrong country, length and characters with a reason', () {
      expect(
        () => TunisianIban.parse('FR7630006000011234567890189'),
        throwsA(
          isA<PaymentValidationException>().having(
            (e) => e.message,
            'message',
            contains('TN'),
          ),
        ),
      );
      expect(
        () => TunisianIban.parse('TN59 1000'),
        throwsA(
          isA<PaymentValidationException>().having(
            (e) => e.message,
            'message',
            contains('24'),
          ),
        ),
      );
      expect(TunisianIban.tryParse('TN59A0006035183598478831'), isNull);
      expect(
        () => TunisianIban.fromRib('123'),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });
}
