import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  group('frenchNumber (traditional spelling)', () {
    const cases = {
      0: 'zéro',
      1: 'un',
      16: 'seize',
      17: 'dix-sept',
      21: 'vingt et un',
      22: 'vingt-deux',
      61: 'soixante et un',
      70: 'soixante-dix',
      71: 'soixante et onze',
      72: 'soixante-douze',
      77: 'soixante-dix-sept',
      80: 'quatre-vingts',
      81: 'quatre-vingt-un',
      90: 'quatre-vingt-dix',
      91: 'quatre-vingt-onze',
      99: 'quatre-vingt-dix-neuf',
      100: 'cent',
      101: 'cent un',
      200: 'deux cents',
      201: 'deux cent un',
      280: 'deux cent quatre-vingts',
      1000: 'mille',
      1001: 'mille un',
      2000: 'deux mille',
      21000: 'vingt et un mille',
      80000: 'quatre-vingt mille',
      200000: 'deux cent mille',
      1000000: 'un million',
      2000000: 'deux millions',
      80000000: 'quatre-vingts millions',
      200000000: 'deux cents millions',
      1000000000: 'un milliard',
      1234567:
          'un million deux cent trente-quatre mille cinq cent soixante-sept',
    };
    cases.forEach((n, words) {
      test('$n', () => expect(AmountInWords.frenchNumber(n), words));
    });

    test('1990 rectified spelling', () {
      expect(AmountInWords.frenchNumber(21, rectified: true), 'vingt-et-un');
      expect(
        AmountInWords.frenchNumber(1280, rectified: true),
        'mille-deux-cent-quatre-vingts',
      );
    });

    test('range', () {
      expect(() => AmountInWords.frenchNumber(-1), throwsRangeError);
    });
  });

  group('AmountInWords.french', () {
    test('dinars and millimes', () {
      expect(
        AmountInWords.french(Money.parse('1 280,500')),
        'mille deux cent quatre-vingts dinars et cinq cents millimes',
      );
      expect(AmountInWords.french(Money.dinars(1)), 'un dinar');
      expect(AmountInWords.french(const Money.millimes(1)), 'un millime');
      expect(
        AmountInWords.french(const Money.millimes(500)),
        'cinq cents millimes',
      );
      expect(AmountInWords.french(Money.zero), 'zéro dinar');
      expect(
        AmountInWords.french(Money.dinars(2000000)),
        'deux millions de dinars',
      );
      expect(AmountInWords.french(Money.dinars(-3)), 'moins trois dinars');
    });
  });

  group('AmountInWords.arabic', () {
    const cases = {
      1: 'دينار واحد',
      2: 'ديناران',
      3: 'ثلاثة دنانير',
      10: 'عشرة دنانير',
      11: 'أحد عشر دينارا',
      12: 'اثنا عشر دينارا',
      25: 'خمسة وعشرون دينارا',
      100: 'مائة دينار',
      200: 'مائتا دينار',
      1000: 'ألف دينار',
      2000: 'ألفا دينار',
      3000: 'ثلاثة آلاف دينار',
      1500: 'ألف وخمسمائة دينار',
    };
    cases.forEach((dinars, words) {
      test('$dinars DT', () {
        expect(AmountInWords.arabic(Money.dinars(dinars)), words);
      });
    });

    test('dinars and millimes', () {
      expect(
        AmountInWords.arabic(Money.parse('12,500')),
        'اثنا عشر دينارا وخمسمائة مليم',
      );
      expect(AmountInWords.arabic(const Money.millimes(5)), 'خمسة مليمات');
      expect(AmountInWords.arabic(Money.zero), 'صفر دينار');
    });
  });
}
