# tn_payments

[![CI](https://github.com/AymenMbarek/tn_payments/actions/workflows/ci.yml/badge.svg)](https://github.com/AymenMbarek/tn_payments/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/tn_payments_core.svg?label=tn_payments_core)](https://pub.dev/packages/tn_payments_core)
[![pub package](https://img.shields.io/pub/v/tn_payments.svg?label=tn_payments)](https://pub.dev/packages/tn_payments)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**[Français](#français) · [English](#english)**

> ⚠️ **Testé contre un mock, pas contre les vraies passerelles.**
> Le mainteneur n'a pas de compte marchand Flouci ou Konnect. Toute la
> bibliothèque est testée contre [`packages/mock_gateway`](packages/mock_gateway),
> un faux serveur construit à partir de la documentation officielle. Les
> tests réels sur sandbox sont les bienvenus : voir [CONTRIBUTING](CONTRIBUTING.md).
>
> ⚠️ **Tested against a mock, not the real gateways.** The maintainer has no
> Flouci or Konnect merchant account. Real sandbox reports are welcome: see
> [CONTRIBUTING](CONTRIBUTING.md).

---

## Français

SDK Dart/Flutter open source qui unifie les passerelles de paiement
tunisiennes derrière une seule API.

| Passerelle | Statut |
|---|---|
| Flouci | ✅ client serveur, WebView, webhooks signés (testé contre le mock) |
| Konnect | ✅ client serveur, WebView, webhook `GET ?payment_ref=` (testé contre le mock ; voir limites 3 à 6) |
| ClicToPay | ⛔ en attente : aucune documentation officielle accessible |

### Packages

| Package | Pour | Contenu |
|---|---|---|
| [`tn_payments_core`](packages/tn_payments_core) | Dart pur (backend) | modèles typés, `FlouciGateway`, `KonnectGateway`, vérification des webhooks, `Money`, IBAN, montant en lettres, TVA/timbre |
| [`tn_payments`](packages/tn_payments) | Flutter (app) | `TnPayments.pay`, `TnPaymentView`, ré-exporte le core |
| [`mock_gateway`](packages/mock_gateway) | tests | faux Flouci + Konnect (shelf), Dockerfile |
| [`example/`](example) | démo | backend marchand + app Flutter |

### Installation

Les deux paquets sont publiés sur pub.dev :

```bash
dart pub add tn_payments_core     # backend Dart (clés secrètes, webhooks)
flutter pub add tn_payments       # app Flutter (WebView ; ré-exporte le core)
```

| Paquet | pub.dev |
|---|---|
| `tn_payments_core` | [pub.dev/packages/tn_payments_core](https://pub.dev/packages/tn_payments_core) |
| `tn_payments` | [pub.dev/packages/tn_payments](https://pub.dev/packages/tn_payments) |

### Principe : aucune clé dans l'app

```
 App Flutter                Votre backend                 Passerelle
     │  POST /payments  ──────►  FlouciGateway.createPayment ──►  generate_payment
     │  ◄── PaymentSession ────  (clés secrètes ici, .env)
     │
     │  TnPayments.pay(session)  ── WebView ──►  page de paiement
     │  détecte success_link / fail_link
     │
     │  GET /payments/<id>  ───►  FlouciGateway.verifyPayment ──►  verify_payment
     │  ◄── PaymentResult (verified: true)
                                ◄── webhook signé (X-Flouci-Signature)
```

Une redirection ne prouve rien : **ne livrez que si
`result.isPaid`** (statut `success` **vérifié par le serveur**).

### Démarrage rapide (sans compte, sans réseau)

```bash
flutter pub get

# 1. Le mock gateway (Flouci + Konnect)
cd packages/mock_gateway && dart pub get
dart run bin/mock_gateway.dart --public-url http://10.0.2.2:8090
#   ou : docker build -t tn-payments-mock packages/mock_gateway
#        docker run --rm -p 8090:8090 -e PUBLIC_URL=http://10.0.2.2:8090 tn-payments-mock

# 2. Le backend marchand d'exemple (utilise le mock par défaut)
cd example/backend
PUBLIC_URL=http://10.0.2.2:8080 dart run bin/server.dart

# 3. L'app (émulateur Android ; simulateur iOS : remplacez 10.0.2.2 par localhost)
cd example/app && flutter run
```

Saisissez un montant, appuyez sur **Payer avec Flouci**, puis sur **Payer**
ou **Échouer** dans la page du mock : l'app affiche le résultat vérifié par le
backend, et le backend journalise le webhook signé.

### Côté serveur (Dart)

```dart
final flouci = FlouciGateway(
  credentials: FlouciCredentials(publicKey: env['FLOUCI_PUBLIC_KEY']!,
                                 privateKey: env['FLOUCI_PRIVATE_KEY']!),
  acceptCard: true,
);
final session = await flouci.createPayment(PaymentRequest(
  amount: Money.parse('40,300'),             // 40 300 millimes
  successUrl: Uri.parse('https://shop.tn/pay/success'),
  failUrl: Uri.parse('https://shop.tn/pay/fail'),
  orderId: 'A-1042',
  webhookUrl: Uri.parse('https://api.shop.tn/webhooks/flouci'),
));
// → renvoyez session.toJson() à l'app
final result = await flouci.verifyPayment(session.paymentId);
```

Konnect s'utilise de la même façon (même interface `PaymentGateway`) :

```dart
final konnect = KonnectGateway(
  credentials: KonnectCredentials(apiKey: env['KONNECT_API_KEY']!,
                                  receiverWalletId: env['KONNECT_WALLET_ID']!),
  environment: KonnectEnvironment.sandbox,   // obligatoire : jamais de prod par accident
  silentWebhook: true,                       // sinon successUrl/failUrl sont ignorés (limite 3)
);
// Webhook Konnect : GET https://api.shop.tn/webhooks/konnect?payment_ref=…
final ref = KonnectGateway.paymentRefFromWebhook(request.requestedUri);
if (ref != null) await konnect.verifyPayment(ref); // pas de signature : vérifier (limite 6)
```

### Côté app (Flutter)

```dart
final result = await TnPayments.pay(
  context,
  session: PaymentSession.fromJson(jsonFromMyBackend),
  verify: myBackend.verifyPayment, // appelle VOTRE backend
);
if (result.isPaid) { /* commande payée */ }
```

`tn_payments` ne dépend pas de Material : pour un style Material (ou
Cupertino), passez un `pageBuilder` — voir le
[README du paquet](packages/tn_payments/README.md#your-own-page-material-cupertino).

### Utilitaires tunisiens (`tn_payments_core`)

```dart
Money.parse('1 234,5').format();          // 1 234,500 DT
AmountInWords.french(Money.parse('1280,5'));
// mille deux cent quatre-vingts dinars et cinq cents millimes
AmountInWords.arabic(Money.dinars(25));    // خمسة وعشرون دينارا
TunisianIban.tryParse(saisieClient);       // null si invalide (ISO 13616 mod 97)
TunisianInvoice.compute(
  lines: [InvoiceLine(amountExcludingVat: Money.dinars(100),
                      vatRate: tauxDonneParVotreComptable)],
  stampDuty: timbreEnVigueur,              // à confirmer : limites 9 et 10
);
```

### Limites connues

Tout ce qui n'est pas documenté officiellement reste un TODO visible ici et
dans le code (`TODO(doc)`). Chaque point peut être levé par un rapport de
test sandbox.

| # | Sujet | Limite |
|---|---|---|
| 1 | Flouci | Les paramètres ajoutés à `success_link`/`fail_link` lors de la redirection ne sont pas documentés. Le SDK détecte la redirection par schéma + hôte + port + chemin et n'utilise aucun paramètre ; le `payment_id` vient du backend. |
| 2 | Flouci | `PREAUTH_SUCCESS` et `SYSTEM_FAILURE` sont listés sans signification : ils donnent `PaymentStatus.unknown` (valeur brute dans `rawStatus`). |
| 3 | Konnect | `successUrl`/`failUrl` sont **dépréciés** et ignorés si un webhook non silencieux est actif ; les paramètres de retour ne sont pas documentés. La détection WebView est donc incertaine. |
| 4 | Konnect | La page « get payment details » ne nomme pas le header d'authentification (`x-api-key` supposé). |
| 5 | Konnect | `pending` signifie « échoué **ou** pas encore tenté » : un échec ne se distingue pas d'une attente. |
| 6 | Konnect | Aucune signature de webhook documentée : seul l'appel à get-payment fait foi. |
| 7 | Flouci | Le code HTTP renvoyé pour des clés invalides n'est pas documenté (401/403 supposés). |
| 8 | ClicToPay | Aucune documentation officielle accessible (site injoignable, hôtes de test vides). Non implémenté. |
| 9 | TVA | Aucun taux intégré : seule l'édition 2017 du Code de la TVA a pu être lue et elle est dépassée. Règle d'arrondi (au millime, demi supérieur, par taux) supposée. |
| 10 | Timbre | Article 117, I.6° du Code des droits d'enregistrement et de timbre (édition 2017) : 0,500 DT par facture. Les lois de finances ultérieures n'ont pas pu être lues : montant **obligatoire en paramètre**. |
| 11 | IBAN | Structure TN (24 caractères, banque 2 / agence 3 / compte 13 / clé 2) issue du registre SWIFT, non relu (accès refusé). Clé RIB non vérifiée ; `TN59` non exigé. |
| 12 | Arabe | Le montant en lettres arabe suit les règles courantes mais doit être relu par un locuteur natif (cas 101/102, tanwin). |
| 13 | Plateformes | La WebView repose sur `webview_flutter` : Android, iOS, macOS. |
| 14 | Mock | Les comportements non documentés du mock sont marqués `MOCK CHOICE` dans le code (ex. : une seule tentative de webhook au lieu de 5, corps d'erreur Konnect, `settlement_status` initial). |

### Sécurité

- Les clés vivent dans le `.env` du backend (ignoré par git), jamais dans l'app.
- Vérifiez la signature des webhooks Flouci (`FlouciWebhookVerifier`, fenêtre
  anti-rejeu de 300 s), puis appelez `verifyPayment` avant de livrer.
- Signalez les failles en privé :
  [security advisory](https://github.com/AymenMbarek/tn_payments/security/advisories/new).

### Contribuer

Les contributions sont les bienvenues, surtout les **tests sur un vrai
sandbox** (le mainteneur n'a pas de compte marchand).

- Guide : [CONTRIBUTING.md](CONTRIBUTING.md) ;
  [code de conduite](CODE_OF_CONDUCT.md).
- Par où commencer : les issues
  [good first issue](https://github.com/AymenMbarek/tn_payments/labels/good%20first%20issue)
  et [help wanted](https://github.com/AymenMbarek/tn_payments/labels/help%20wanted),
  ou [toutes les issues](https://github.com/AymenMbarek/tn_payments/issues).
- Questions et idées : [Discussions](https://github.com/AymenMbarek/tn_payments/discussions).

Licence [MIT](LICENSE).

---

## English

Open-source Dart/Flutter SDK that puts Tunisian payment gateways behind one
API.

| Gateway | Status |
|---|---|
| Flouci | ✅ server client, WebView, signed webhooks (tested against the mock) |
| Konnect | ✅ server client, WebView, `GET ?payment_ref=` webhook (tested against the mock; see limitations 3–6) |
| ClicToPay | ⛔ on hold: no official documentation available |

### Packages

- [`tn_payments_core`](packages/tn_payments_core) — pure Dart, for your
  backend: typed models, `FlouciGateway`, `KonnectGateway`, webhook
  verification, `Money`,
  IBAN, amounts in words, VAT/stamp duty.
- [`tn_payments`](packages/tn_payments) — Flutter: `TnPayments.pay`,
  `TnPaymentView`; re-exports the core.
- [`mock_gateway`](packages/mock_gateway) — fake Flouci + Konnect server
  (shelf) with a Dockerfile.
- [`example/`](example) — merchant backend + Flutter app.

### Installation

Both packages are on pub.dev:
[`tn_payments_core`](https://pub.dev/packages/tn_payments_core) and
[`tn_payments`](https://pub.dev/packages/tn_payments).

```bash
dart pub add tn_payments_core     # Dart backend (secret keys, webhooks)
flutter pub add tn_payments       # Flutter app (WebView; re-exports the core)
```

### How it works: no keys in the app

1. Your backend creates the payment with `FlouciGateway.createPayment` or
   `KonnectGateway.createPayment` (secret keys in its `.env`) and sends the `PaymentSession` JSON to the app.
2. `TnPayments.pay(context, session: ...)` opens the payment page in a WebView
   and detects the success/fail redirect.
3. The app asks **your** backend to verify (`verifyPayment`); the gateway's
   signed webhook reaches the backend as well.

A redirect proves nothing: **only deliver when `result.isPaid`** (a success
**verified on the server**).

### Quick start (no account, no network)

```bash
flutter pub get
cd packages/mock_gateway && dart pub get
dart run bin/mock_gateway.dart --public-url http://10.0.2.2:8090   # or Docker
cd example/backend && PUBLIC_URL=http://10.0.2.2:8080 dart run bin/server.dart
cd example/app && flutter run     # iOS simulator: use localhost instead of 10.0.2.2
```

See the French section above for server and app code samples (the code is
the same).

### Known limitations

Everything the official documentation does not cover stays a visible TODO
(here and as `TODO(doc)` in the code):

1. **Flouci** — query parameters appended to `success_link`/`fail_link` are
   undocumented; detection ignores them and the payment id comes from the
   backend.
2. **Flouci** — `PREAUTH_SUCCESS` and `SYSTEM_FAILURE` have no documented
   meaning → `PaymentStatus.unknown` (raw value kept).
3. **Konnect** — `successUrl`/`failUrl` are deprecated and ignored when a
   non-silent webhook is set; redirect parameters undocumented.
4. **Konnect** — the auth header of "get payment details" is not named
   (`x-api-key` assumed).
5. **Konnect** — `pending` means "failed or not attempted yet".
6. **Konnect** — no documented webhook signature.
7. **Flouci** — HTTP status for invalid keys undocumented (401/403 assumed).
8. **ClicToPay** — no official documentation reachable; not implemented.
9. **VAT** — no built-in rate (only the outdated 2017 code could be read);
   rounding rule assumed.
10. **Stamp duty** — 0.500 DT per invoice in the 2017 edition (art. 117,
    I.6°); later finance laws unread, so the amount is a required parameter.
11. **IBAN** — Tunisian layout from the SWIFT registry, not re-read; RIB key
    not checked; `TN59` not required.
12. **Arabic words** — need review by a native speaker.
13. **Platforms** — `webview_flutter`: Android, iOS, macOS.
14. **Mock** — undocumented mock behaviour is marked `MOCK CHOICE` in code.

### Contributing

Contributions are welcome, especially **real sandbox test reports** (the
maintainer has no merchant account).

- Guide: [CONTRIBUTING.md](CONTRIBUTING.md);
  [code of conduct](CODE_OF_CONDUCT.md).
- Where to start:
  [good first issue](https://github.com/AymenMbarek/tn_payments/labels/good%20first%20issue)
  and [help wanted](https://github.com/AymenMbarek/tn_payments/labels/help%20wanted)
  issues, or [all issues](https://github.com/AymenMbarek/tn_payments/issues).
- Questions and ideas: [Discussions](https://github.com/AymenMbarek/tn_payments/discussions).

License: [MIT](LICENSE).
