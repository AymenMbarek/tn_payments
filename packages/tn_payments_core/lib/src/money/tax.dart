import 'package:meta/meta.dart';

import '../exceptions.dart';
import 'money.dart';

/// A VAT (TVA) rate, stored in basis points (1 % = 100 bp) to stay exact.
///
/// **No rate is built in on purpose.** The applicable rates are set by the
/// Code de la TVA (Loi n° 88-61 du 2 juin 1988) as amended by the yearly
/// finance laws, and they change over time. The only official text read
/// while writing this library is the 2017 edition of the code published by
/// the Ministry of Finance
/// (https://www.finances.gov.tn/sites/default/files/CODE%20TVA%202017%20FR.pdf),
/// which still mentions a 6 % rate and is therefore out of date.
///
/// TODO(doc): cite the rates in force (Code de la TVA, art. 7, as amended by
/// the latest Loi de finances) once confirmed from an official source.
/// Until then, pass the rate your accountant gives you:
/// `VatRate.percent(19)`.
@immutable
final class VatRate {
  /// Creates a rate from basis points (`1900` = 19 %).
  const VatRate.basisPoints(this.basisPoints)
    : assert(basisPoints >= 0 && basisPoints <= 10000);

  /// Creates a rate from a percentage with at most 2 decimals
  /// (`VatRate.percent(19)`, `VatRate.percent(7.5)`).
  factory VatRate.percent(num percent) {
    final bp = (percent * 100).round();
    if (bp < 0 || bp > 10000 || (percent * 100 - bp).abs() > 1e-9) {
      throw PaymentValidationException(
        'VAT rate must be between 0 and 100 with at most 2 decimals, '
        'got $percent',
      );
    }
    return VatRate.basisPoints(bp);
  }

  /// The rate in basis points.
  final int basisPoints;

  /// VAT due on an amount excluding VAT, rounded to the nearest millime
  /// (half away from zero).
  ///
  /// TODO(doc): the official rounding rule (per line or per invoice, half
  /// up) was not found in an official text; this is an assumption.
  Money vatOn(Money amountExcludingVat) => Money.millimes(
    _roundDiv(amountExcludingVat.millimes * basisPoints, 10000),
  );

  @override
  bool operator ==(Object other) =>
      other is VatRate && other.basisPoints == basisPoints;

  @override
  int get hashCode => basisPoints.hashCode;

  @override
  String toString() {
    final whole = basisPoints ~/ 100;
    final cents = basisPoints % 100;
    return cents == 0
        ? '$whole %'
        : '$whole,${cents.toString().padLeft(2, '0')} %';
  }
}

/// One invoice line, excluding VAT.
@immutable
final class InvoiceLine {
  /// Creates a line.
  const InvoiceLine({
    required this.amountExcludingVat,
    required this.vatRate,
    this.label,
  });

  /// Line total excluding VAT (HT).
  final Money amountExcludingVat;

  /// VAT rate of the line.
  final VatRate vatRate;

  /// Optional description.
  final String? label;
}

/// Totals of an invoice.
@immutable
final class InvoiceTotals {
  /// Creates totals; prefer [TunisianInvoice.compute].
  const InvoiceTotals({
    required this.totalExcludingVat,
    required this.vatByRate,
    required this.stampDuty,
  });

  /// Total excluding VAT (total HT).
  final Money totalExcludingVat;

  /// VAT per rate, each rounded once on the base of that rate.
  final Map<VatRate, Money> vatByRate;

  /// Stamp duty (droit de timbre) added to the invoice.
  final Money stampDuty;

  /// Total VAT.
  Money get totalVat => vatByRate.values.fold(Money.zero, (a, b) => a + b);

  /// Total to pay: HT + VAT + stamp duty (TTC).
  Money get totalToPay => totalExcludingVat + totalVat + stampDuty;
}

/// Invoice arithmetic: HT → VAT → stamp duty → total.
abstract final class TunisianInvoice {
  /// Computes the totals of an invoice.
  ///
  /// [stampDuty] is the droit de timbre on invoices. It is **required**
  /// because its amount is set by law and changes:
  /// - Code des droits d'enregistrement et de timbre (Loi n° 93-53 du
  ///   17 mai 1993), article 117, I. 6°: "Les factures ... 0,500 par
  ///   facture" — 2017 edition published by the Ministry of Finance
  ///   (https://www.finances.gov.tn/sites/default/files/Code%20des%20droits%20d'enregistrement%20et%20de%20timbre%202017.pdf,
  ///   page 75).
  /// - TODO(doc): later finance laws may have changed this amount and could
  ///   not be read; confirm the amount in force before use.
  ///   Article 117 also lists invoices that are exempt (e.g. export
  ///   invoices) — pass `Money.zero` for them.
  static InvoiceTotals compute({
    required List<InvoiceLine> lines,
    required Money stampDuty,
  }) {
    if (lines.isEmpty) {
      throw const PaymentValidationException('An invoice needs lines');
    }
    if (stampDuty.isNegative) {
      throw const PaymentValidationException('Stamp duty cannot be negative');
    }
    final baseByRate = <VatRate, Money>{};
    var totalHt = Money.zero;
    for (final line in lines) {
      totalHt += line.amountExcludingVat;
      baseByRate.update(
        line.vatRate,
        (base) => base + line.amountExcludingVat,
        ifAbsent: () => line.amountExcludingVat,
      );
    }
    return InvoiceTotals(
      totalExcludingVat: totalHt,
      vatByRate: {
        for (final MapEntry(key: rate, value: base) in baseByRate.entries)
          rate: rate.vatOn(base),
      },
      stampDuty: stampDuty,
    );
  }
}

int _roundDiv(int numerator, int denominator) {
  final half = denominator ~/ 2;
  return numerator >= 0
      ? (numerator + half) ~/ denominator
      : -((-numerator + half) ~/ denominator);
}
