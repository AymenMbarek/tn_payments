import 'package:meta/meta.dart';

import '../exceptions.dart';

/// A validated Tunisian IBAN.
///
/// What is checked, and where it comes from:
/// - **Check digits (mod 97)**: the generic IBAN algorithm of ISO 13616
///   (rearrange, convert letters A=10..Z=35, remainder mod 97 must be 1).
///   It is the same for every country.
/// - **Tunisian structure**: `TN` + 2 check digits + 20 digits, i.e. 24
///   characters, split as bank code (2), branch code (3), account number
///   (13) and RIB key (2).
///
/// TODO(doc): the Tunisian structure above comes from the SWIFT IBAN
/// Registry, which could not be re-read automatically when this code was
/// written (HTTP 403). Confirm length and BBAN layout against
/// https://www.swift.com/standards/data-standards/iban-international-bank-account-number
/// before relying on [bankCode], [branchCode], [accountNumber] and [ribKey].
///
/// TODO(doc): the national RIB key algorithm is not verified here: only the
/// IBAN mod-97 check is applied. IBANs observed in practice start with
/// `TN59`, but no official text confirming that this is always the case was
/// found, so `TN59` is not required.
@immutable
final class TunisianIban {
  const TunisianIban._(this.value);

  /// Parses and validates an IBAN. Spaces, dashes and lower case are
  /// accepted (`tn59 1000 6035 ...`).
  ///
  /// Throws [PaymentValidationException] with the reason when invalid.
  factory TunisianIban.parse(String input) {
    final value = normalize(input);
    final error = _validate(value);
    if (error != null) throw PaymentValidationException(error);
    return TunisianIban._(value);
  }

  /// Builds the IBAN of a 20-digit Tunisian RIB by computing its ISO 13616
  /// check digits.
  factory TunisianIban.fromRib(String rib) {
    final bban = rib.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^\d{20}$').hasMatch(bban)) {
      throw const PaymentValidationException('A RIB must contain 20 digits');
    }
    final remainder = _mod97('${bban}TN00');
    final check = (98 - remainder).toString().padLeft(2, '0');
    return TunisianIban._('TN$check$bban');
  }

  /// Like [TunisianIban.parse] but returns `null` when invalid.
  static TunisianIban? tryParse(String input) {
    final value = normalize(input);
    return _validate(value) == null ? TunisianIban._(value) : null;
  }

  /// Whether [input] is a valid Tunisian IBAN.
  static bool isValid(String input) => tryParse(input) != null;

  /// Removes spaces and dashes and upper-cases [input].
  static String normalize(String input) =>
      input.replaceAll(RegExp(r'[\s -]'), '').toUpperCase();

  /// ISO 3166-1 country code.
  static const String countryCode = 'TN';

  /// Length of a Tunisian IBAN (see the TODO on this class).
  static const int length = 24;

  /// Electronic format, without spaces (`TN59...`).
  final String value;

  /// The two ISO 13616 check digits.
  String get checkDigits => value.substring(2, 4);

  /// The 20-digit national account identifier (RIB).
  String get rib => value.substring(4);

  /// Bank code (2 digits).
  String get bankCode => value.substring(4, 6);

  /// Branch code (3 digits).
  String get branchCode => value.substring(6, 9);

  /// Account number (13 digits).
  String get accountNumber => value.substring(9, 22);

  /// RIB key (2 digits).
  String get ribKey => value.substring(22, 24);

  /// Print format: groups of 4 characters (`TN59 1000 6035 ...`).
  String format() {
    final buffer = StringBuffer();
    for (var i = 0; i < value.length; i += 4) {
      if (i > 0) buffer.write(' ');
      buffer.write(value.substring(i, i + 4 > value.length ? null : i + 4));
    }
    return buffer.toString();
  }

  static String? _validate(String value) {
    if (!value.startsWith(countryCode)) {
      return 'A Tunisian IBAN must start with "$countryCode"';
    }
    if (value.length != length) {
      return 'A Tunisian IBAN has $length characters, got ${value.length}';
    }
    if (!RegExp(r'^TN\d{22}$').hasMatch(value)) {
      return 'A Tunisian IBAN contains only digits after "TN"';
    }
    if (_mod97(value.substring(4) + value.substring(0, 4)) != 1) {
      return 'Invalid IBAN check digits';
    }
    return null;
  }

  /// ISO 13616 / ISO 7064 MOD 97-10 remainder of an already rearranged
  /// string, letters being converted to 10..35.
  static int _mod97(String rearranged) {
    var remainder = 0;
    for (final code in rearranged.codeUnits) {
      if (code >= 0x30 && code <= 0x39) {
        remainder = (remainder * 10 + (code - 0x30)) % 97;
      } else {
        final number = code - 0x41 + 10; // 'A' = 10
        remainder = (remainder * 100 + number) % 97;
      }
    }
    return remainder;
  }

  @override
  bool operator ==(Object other) =>
      other is TunisianIban && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => format();
}
