import 'package:meta/meta.dart';

import '../exceptions.dart';

/// An amount of Tunisian dinars, stored as an integer number of millimes.
///
/// Sources:
/// - ISO 4217 list one (maintenance agency SIX, list of 2026-09-17), entry
///   "TUNISIA": `Tunisian Dinar`, code `TND`, numeric `788`, minor unit `3`
///   (https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-one.xml).
///   A minor unit of 3 means 1 TND = 1000 millimes.
///
/// Money never uses floating point: every operation works on [millimes].
@immutable
final class Money implements Comparable<Money> {
  /// Creates an amount from a number of millimes (may be negative).
  const Money.millimes(this.millimes);

  /// Creates an amount from whole dinars plus optional millimes
  /// (`Money.dinars(12, 500)` is 12,500 DT).
  factory Money.dinars(int dinars, [int millimes = 0]) {
    if (millimes < 0 || millimes >= millimesPerDinar) {
      throw PaymentValidationException(
        'millimes must be between 0 and 999, got $millimes',
      );
    }
    final sign = dinars < 0 ? -1 : 1;
    return Money.millimes(dinars * millimesPerDinar + sign * millimes);
  }

  /// Parses a decimal amount in dinars, such as `12,500`, `12.5`,
  /// `1 234,500 DT` or `TND 3`.
  ///
  /// Accepts `,` or `.` as decimal separator, spaces (including no-break
  /// spaces) as thousands separators, and an optional `DT`/`TND` marker.
  /// At most 3 decimals are allowed: anything finer than a millime is
  /// rejected instead of being rounded.
  factory Money.parse(String input) {
    var text = input
        .replaceAll(RegExp(r'[\s  ]'), '')
        .replaceAll(RegExp(r'(?:TND|DT)', caseSensitive: false), '');
    var negative = false;
    if (text.startsWith('-')) {
      negative = true;
      text = text.substring(1);
    }
    final match = RegExp(r'^(\d+)(?:[.,](\d{1,3}))?$').firstMatch(text);
    if (match == null) {
      throw PaymentValidationException('Invalid TND amount: "$input"');
    }
    final dinars = int.parse(match.group(1)!);
    final fraction = (match.group(2) ?? '').padRight(3, '0');
    final value = dinars * millimesPerDinar + int.parse(fraction);
    return Money.millimes(negative ? -value : value);
  }

  /// Zero dinars.
  static const Money zero = Money.millimes(0);

  /// ISO 4217 alphabetic code.
  static const String currencyCode = 'TND';

  /// ISO 4217 numeric code.
  static const int currencyNumericCode = 788;

  /// ISO 4217 minor unit (number of decimals).
  static const int minorUnits = 3;

  /// Number of millimes in one dinar.
  static const int millimesPerDinar = 1000;

  /// The amount in millimes.
  final int millimes;

  /// Whole dinars of the absolute amount (`12` for 12,500 DT).
  int get dinarsPart => millimes.abs() ~/ millimesPerDinar;

  /// Millimes below one dinar of the absolute amount (`500` for 12,500 DT).
  int get millimesPart => millimes.abs() % millimesPerDinar;

  /// Whether the amount is strictly negative.
  bool get isNegative => millimes < 0;

  /// Whether the amount is strictly positive.
  bool get isPositive => millimes > 0;

  /// Whether the amount is zero.
  bool get isZero => millimes == 0;

  /// Sum of two amounts.
  Money operator +(Money other) => Money.millimes(millimes + other.millimes);

  /// Difference of two amounts.
  Money operator -(Money other) => Money.millimes(millimes - other.millimes);

  /// Negated amount.
  Money operator -() => Money.millimes(-millimes);

  /// Amount multiplied by an integer quantity.
  Money operator *(int quantity) => Money.millimes(millimes * quantity);

  /// Whether this amount is smaller than [other].
  bool operator <(Money other) => millimes < other.millimes;

  /// Whether this amount is smaller than or equal to [other].
  bool operator <=(Money other) => millimes <= other.millimes;

  /// Whether this amount is greater than [other].
  bool operator >(Money other) => millimes > other.millimes;

  /// Whether this amount is greater than or equal to [other].
  bool operator >=(Money other) => millimes >= other.millimes;

  /// Formats the amount, by default as `1 234,500 DT`.
  ///
  /// "DT" is the usual abbreviation of the dinar; ISO 4217 only defines
  /// `TND`, so pass `symbol: 'TND'` when an unambiguous code is needed.
  /// The default separators follow common Tunisian/French practice and are
  /// configurable.
  String format({
    String decimalSeparator = ',',
    String thousandsSeparator = ' ',
    String symbol = 'DT',
    bool symbolBefore = false,
    bool alwaysShowMillimes = true,
  }) {
    final digits = dinarsPart.toString();
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        grouped.write(thousandsSeparator);
      }
      grouped.write(digits[i]);
    }
    var number = grouped.toString();
    if (alwaysShowMillimes || millimesPart != 0) {
      number += decimalSeparator + millimesPart.toString().padLeft(3, '0');
    }
    if (isNegative) number = '-$number';
    if (symbol.isEmpty) return number;
    return symbolBefore ? '$symbol $number' : '$number $symbol';
  }

  /// The amount as a decimal string with a dot and 3 decimals (`12.500`),
  /// useful for APIs and logs.
  String toDecimalString() =>
      format(decimalSeparator: '.', thousandsSeparator: '', symbol: '');

  @override
  int compareTo(Money other) => millimes.compareTo(other.millimes);

  @override
  bool operator ==(Object other) =>
      other is Money && other.millimes == millimes;

  @override
  int get hashCode => millimes.hashCode;

  @override
  String toString() => 'Money(${toDecimalString()} TND)';
}
