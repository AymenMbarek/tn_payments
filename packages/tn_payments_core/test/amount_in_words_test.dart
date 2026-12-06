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

    // Additional test cases for numbers beyond 100, 1000 (issue #1 review)
    // These cases cover 101/102, 1001/2002 patterns that need native speaker validation
    const edgeCases = {
      // 101, 102: setelah 100 -> واو dengan bentuk independen
      101: 'مائة وواحد دينار',
      102: 'مائة واثنان دينار',
      201: 'مائتان وواحد دينار',
      202: 'مائتان واثنان دينار',
      // 1001, 1002: dopo 1000 -> واو
      1001: 'ألف وواحد دينار',
      1002: 'ألف واثنان دينار',
      2001: 'ألفان وواحد دينار',
      2002: 'ألفان واثنان دينار',
      // After 20,000+ scales
      10001: 'عشرة آلاف وواحد دينار',
      20001: 'عشرون ألفا وواحد دينار',  // dual construct after 20000
      100001: 'مائة ألف وواحد دينار',
      // 200001: dual harus Construct State
      200001: 'مائتان ألف وواحد دينار',  // dual followed by noun
      1000001: 'مليون وواحد دينار',
      1010101: 'مليون وعشرة آلاف ومائة وواحد دينار',
    };
    edgeCases.forEach((dinars, words) {
      test('edge case: $dinars DT', () {
        expect(AmountInWords.arabic(Money.dinars(dinars)), words);
      });
    });

    // Test mixed dinars and millimes
    const millimeCases = {
      '0,500': 'خمسمائة مليم',
      '0,050': 'خمسون مليما',
      '0,005': 'خمسة مليمات',
      '1,001': 'دينار واحد ومليم واحد',
      '1,010': 'دينار واحد وعشرة مليمات',  //plural after 10
      '10,101': 'عشرة دنانير ومائة وواحد مليم',
      '100,202': 'مائة دينار ومائتان واثنان مليم',
    };
    millimeCases.forEach((amount, words) {
      test('$amount DT', () {
        expect(AmountInWords.arabic(Money.parse(amount)), words);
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
