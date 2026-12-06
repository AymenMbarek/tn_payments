# Changelog

All notable changes to this repository are documented here. Each published
package also keeps its own `CHANGELOG.md`.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the packages use [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed
- `tn_payments` 0.1.1: no Material dependency (`package:flutter/widgets.dart`
  only), `pageBuilder` for a custom page (e.g. Material), simpler default
  page. The example app wraps the view in a Material `Scaffold`.

## [0.1.0] - 2026-12-06

### Added
- Monorepo scaffold (pub workspace), MIT license, community files, CI.
- `tn_payments_core` 0.1.0: models, `PaymentGateway`, Flouci client and
  webhook verifier, Konnect client (`KonnectGateway`: init-payment,
  get-payment-details, `payment_ref` webhook helper), `Money`,
  `AmountInWords` (FR/AR), `TunisianIban`, VAT and stamp duty helpers.
- `tn_payments` 0.1.0: `TnPayments.pay`, `TnPaymentView`.
- `mock_gateway`: documentation-based Flouci + Konnect mock, Dockerfile.
- `example/`: merchant backend (Flouci + Konnect), Flutter app with a
  gateway selector, end-to-end tests against the mock.

### Not yet
- ClicToPay (no official documentation).
- Tests against the real Flouci / Konnect sandboxes (contributions welcome).

[Unreleased]: https://github.com/AymenMbarek/tn_payments/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/AymenMbarek/tn_payments/releases/tag/v0.1.0
