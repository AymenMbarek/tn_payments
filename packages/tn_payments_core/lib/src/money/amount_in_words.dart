import '../exceptions.dart';
import 'money.dart';

/// Writes amounts in words, as required on some invoices and cheques.
///
/// Supports amounts up to 999 999 999 999,999 DT.
abstract final class AmountInWords {
  static const int _max = 999999999999;

  /// French, traditional spelling (hyphens only below one hundred, `et` in
  /// 21, 31... 71, `vingt`/`cent` plural rules).
  ///
  /// Reference: Académie française, "Questions de langue" — section
  /// "Nombres (écriture, lecture, accord)"
  /// (https://www.academie-francaise.fr/questions-de-langue).
  /// The 1990 "rectifications" (hyphens everywhere) are also accepted
  /// French; pass [rectified] `true` to use them.
  ///
  /// ```dart
  /// AmountInWords.french(Money.parse('1 280,500'));
  /// // mille deux cent quatre-vingts dinars et cinq cents millimes
  /// ```
  static String french(Money amount, {bool rectified = false}) {
    _checkRange(amount);
    final d = amount.dinarsPart;
    final m = amount.millimesPart;
    final parts = <String>[];
    if (d > 0 || m == 0) {
      final exactMillions = d >= 1000000 && d % 1000000 == 0;
      final unit = d > 1 ? 'dinars' : 'dinar';
      parts.add(
        '${frenchNumber(d, rectified: rectified)} '
        '${exactMillions ? 'de $unit' : unit}',
      );
    }
    if (m > 0) {
      parts.add(
        '${frenchNumber(m, rectified: rectified)} '
        '${m > 1 ? 'millimes' : 'millime'}',
      );
    }
    final text = parts.join(' et ');
    return amount.isNegative ? 'moins $text' : text;
  }

  /// Arabic (Modern Standard Arabic, nominative case).
  ///
  /// Reference: Arabic grammar rules for number agreement (gender polarity
  /// for 3–10, `دنانير` for 3–10, accusative singular `دينارا` for 11–99,
  /// singular after 100, 1000, dual construct state for 200, 2000...).
  /// After 100/1000, numbers 1 and 2 use independent forms (وواحد, واثنان).
  ///
  /// ```dart
  /// AmountInWords.arabic(Money.dinars(25));
  /// // خمسة وعشرون دينارا
  /// ```
  static String arabic(Money amount) {
    _checkRange(amount);
    final d = amount.dinarsPart;
    final m = amount.millimesPart;
    final parts = <String>[];
    if (d > 0 || m == 0) {
      parts.add(_arCounted(d, _dinarForms));
    }
    if (m > 0) parts.add(_arCounted(m, _millimeForms));
    final text = parts.join(' و');
    return amount.isNegative ? 'سالب $text' : text;
  }

  static void _checkRange(Money amount) {
    if (amount.dinarsPart > _max) {
      throw const PaymentValidationException(
        'Amount too large to be written in words',
      );
    }
  }

  // ---------------------------------------------------------------- French

  static const _frUnits = [
    'zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', //
    'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize',
  ];
  static const _frTens = [
    '', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante', //
  ];

  /// Writes a non-negative integer in French words.
  static String frenchNumber(int n, {bool rectified = false}) {
    if (n < 0 || n > _max) {
      throw RangeError.range(n, 0, _max, 'n');
    }
    if (n == 0) return 'zéro';
    final sep = rectified ? '-' : ' ';
    final words = <String>[];
    final milliards = n ~/ 1000000000;
    final millions = n ~/ 1000000 % 1000;
    final thousands = n ~/ 1000 % 1000;
    final rest = n % 1000;
    if (milliards > 0) {
      words.add(
        '${_frBelow1000(milliards, true, sep)}$sep'
        'milliard${milliards > 1 ? 's' : ''}',
      );
    }
    if (millions > 0) {
      words.add(
        '${_frBelow1000(millions, true, sep)}$sep'
        'million${millions > 1 ? 's' : ''}',
      );
    }
    if (thousands > 0) {
      // "mille" is invariable and never preceded by "un"; vingt and cent
      // stay singular before it ("quatre-vingt mille", "deux cent mille").
      words.add(
        thousands == 1
            ? 'mille'
            : '${_frBelow1000(thousands, false, sep)}${sep}mille',
      );
    }
    if (rest > 0) words.add(_frBelow1000(rest, true, sep));
    return words.join(sep);
  }

  static String _frBelow1000(int n, bool pluralize, String sep) {
    final hundreds = n ~/ 100;
    final rest = n % 100;
    if (hundreds == 0) return _frBelow100(rest, pluralize, sep);
    final cent = hundreds == 1 ? 'cent' : '${_frUnits[hundreds]}${sep}cent';
    if (rest == 0) return hundreds > 1 && pluralize ? '${cent}s' : cent;
    return '$cent$sep${_frBelow100(rest, pluralize, sep)}';
  }

  static String _frBelow100(int n, bool pluralize, String sep) {
    if (n <= 16) return _frUnits[n];
    if (n < 20) return 'dix-${_frUnits[n - 10]}';
    final tens = n ~/ 10;
    final unit = n % 10;
    final et = sep == '-' ? '-et-' : ' et ';
    switch (tens) {
      case 7:
        return unit == 1
            ? 'soixante${et}onze'
            : 'soixante-${_frBelow100(10 + unit, pluralize, sep)}';
      case 8:
        if (unit == 0) return pluralize ? 'quatre-vingts' : 'quatre-vingt';
        return 'quatre-vingt-${_frUnits[unit]}';
      case 9:
        return 'quatre-vingt-${_frBelow100(10 + unit, pluralize, sep)}';
      default:
        if (unit == 0) return _frTens[tens];
        if (unit == 1) return '${_frTens[tens]}${et}un';
        return '${_frTens[tens]}-${_frUnits[unit]}';
    }
  }

  // ---------------------------------------------------------------- Arabic

  static const _arOnes = [
    '', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', 'ثمانية', //
    'تسعة',
  ];
  static const _arTens = [
    '', 'عشرة', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', //
    'ثمانون', 'تسعون',
  ];
  static const _arHundreds = [
    '', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', //
    'سبعمائة', 'ثمانمائة', 'تسعمائة',
  ];

  /// Singular, dual, plural (3–10), accusative singular (11–99).
  static const _dinarForms = ('دينار', 'ديناران', 'دنانير', 'دينارا');
  static const _millimeForms = ('مليم', 'مليمان', 'مليمات', 'مليما');
  static const _thousandForms = ('ألف', 'ألفان', 'آلاف', 'ألفا');
  static const _millionForms = ('مليون', 'مليونان', 'ملايين', 'مليونا');
  static const _milliardForms = ('مليار', 'ملياران', 'مليارات', 'مليارا');

  /// Writes a non-negative integer in Arabic words (masculine counted noun).
  static String arabicNumber(int n) {
    if (n < 0 || n > _max) throw RangeError.range(n, 0, _max, 'n');
    if (n == 0) return 'صفر';
    final parts = <String>[];
    final milliards = n ~/ 1000000000;
    final millions = n ~/ 1000000 % 1000;
    final thousands = n ~/ 1000 % 1000;
    final rest = n % 1000;
    if (milliards > 0) parts.add(_arScale(milliards, _milliardForms));
    if (millions > 0) parts.add(_arScale(millions, _millionForms));
    if (thousands > 0) parts.add(_arScale(thousands, _thousandForms));
    if (rest > 0) parts.add(_arBelow1000(rest));
    return parts.join(' و');
  }

  static String _arScale(int count, (String, String, String, String) forms) {
    if (count == 1) return forms.$1;
    if (count == 2) return forms.$2;
    return '${_arBelow1000(count)} ${_arNounForm(count, forms)}';
  }

  static String _arCounted(int n, (String, String, String, String) forms) {
    if (n == 0) return 'صفر ${forms.$1}';
    if (n == 1) return '${forms.$1} واحد';
    if (n == 2) return forms.$2;
    var words = arabicNumber(n);
    // A dual directly followed by the counted noun loses its final nun
    // (construct state): مائتان → مائتا دينار, ألفان → ألفا دينار.
    if (n % 100 == 0 && words.endsWith('ان')) {
      words = words.substring(0, words.length - 1);
    }
    return '$words ${_arNounForm(n, forms)}';
  }

  static String _arNounForm(int n, (String, String, String, String) forms) {
    final lastTwo = n % 100;
    if (lastTwo >= 3 && lastTwo <= 10) return forms.$3;
    if (lastTwo >= 11) return forms.$4;
    return forms.$1;
  }

  static String _arBelow1000(int n) {
    final hundreds = n ~/ 100;
    final rest = n % 100;
    if (hundreds == 0) return _arBelow100(rest);
    final hundredsWord = _arHundreds[hundreds];
    // After 100 (مائة), 1 and 2 use independent forms: ومائة وواحد, وليس ومائة وواحد
    if (rest == 0) return hundredsWord;
    if (rest >= 1 && rest <= 2) {
      return '$hundredsWord و${_arOnes[rest]}';  // Use وواحد/واثنان after 100
    }
    return '$hundredsWord و${_arBelow100(rest)}';
  }

  static String _arBelow100(int n) {
    if (n < 10) return _arOnes[n];
    if (n == 10) return _arTens[1];
    if (n == 11) return 'أحد عشر';
    if (n == 12) return 'اثنا عشر';
    if (n < 20) return '${_arOnes[n - 10]} عشر';
    final unit = n % 10;
    final tens = _arTens[n ~/ 10];
    return unit == 0 ? tens : '${_arOnes[unit]} و$tens';
  }
}
