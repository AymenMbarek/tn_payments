# Changelog

All notable changes to this repository are documented here. Each published
package also keeps its own `CHANGELOG.md`.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the packages use [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Monorepo scaffold (pub workspace), MIT license, community files, CI.
- `tn_payments_core` 0.1.0: models, `PaymentGateway`, Flouci client and
  webhook verifier, `Money`, `AmountInWords` (FR/AR), `TunisianIban`, VAT
  and stamp duty helpers.
- `tn_payments` 0.1.0: `TnPayments.pay`, `TnPaymentView`.
- `mock_gateway`: documentation-based Flouci + Konnect mock, Dockerfile.
- `example/`: merchant backend, Flutter app, end-to-end tests.

### Not yet
- Konnect client (mock only), ClicToPay (no official documentation).
