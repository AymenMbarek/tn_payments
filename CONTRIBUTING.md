# Contributing to tn_payments

*Français ci-dessous.*

Thanks for helping! This project unifies Tunisian payment gateways
(Flouci, Konnect, ClicToPay) for Dart and Flutter.

## Ground rules

1. **Never invent an API.** Every endpoint, field, header and status code must
   come from the gateway's official documentation. Put the URL of the page in
   the code comment or the PR. If something is not documented, leave a
   `TODO(doc)` and list it under "Known limitations" in the README.
2. **No secrets in the repository or in the mobile app.** Keys belong to your
   backend, in a `.env` file that is git-ignored.
3. **Amounts are integers in millimes** (1 TND = 1000 millimes, ISO 4217
   minor unit 3). Never use `double` for money.

## Development

```bash
flutter pub get                     # resolves the whole workspace
dart format .
flutter analyze
cd packages/tn_payments_core && dart test
cd packages/tn_payments && flutter test
```

All tests run offline: HTTP calls are mocked with `package:http/testing.dart`,
and end-to-end flows run against `packages/mock_gateway`.

## Testing against a real sandbox (very welcome!)

The maintainers do not have merchant accounts, so the library is tested
**only against a mock that follows the official documentation**. If you have
sandbox keys:

1. Copy `.env.example` to `.env` and fill in your keys (never commit it).
2. Point the example backend at the real sandbox instead of the mock.
3. Run the flow and open an issue with the template "Sandbox test report":
   what worked, what differed from the mock (redirect query parameters,
   error bodies, status values...). Remove every key, token and personal data
   from logs before posting.

These reports are the only way to close the "Known limitations" TODOs.

## Pull requests

- One topic per PR, with tests.
- Follow [Conventional Commits](https://www.conventionalcommits.org/)
  (`feat:`, `fix:`, `docs:`...).
- Update the relevant `CHANGELOG.md`.
- CI (`dart format`, `flutter analyze`, tests) must pass.

---

## Contribuer (FR)

Merci de votre aide ! Règles essentielles :

1. **N'inventez aucune API** : chaque endpoint ou champ doit venir de la doc
   officielle (citez l'URL). Sinon, `TODO(doc)` + section « Limites connues »
   du README.
2. **Aucun secret** dans le dépôt ni dans l'app mobile.
3. **Montants en millimes entiers**, jamais en `double`.

Les tests tournent hors ligne (mocks HTTP + `packages/mock_gateway`).
**Les tests réels sur sandbox sont les bienvenus** : utilisez un `.env` local,
puis ouvrez une issue « Sandbox test report » en retirant toute clé ou donnée
personnelle des logs.
