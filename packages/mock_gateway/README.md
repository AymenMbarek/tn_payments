# mock_gateway

A local, **fake** Flouci + Konnect server (Dart, shelf) built from the
gateways' public documentation. It lets you test the whole tn_payments flow
— backend, WebView, redirects, signed webhooks, verification — without a
merchant account or network access.

**Never use it to take real payments.** Every page shows a "MOCK" banner.

## Run

```bash
dart pub get
dart run bin/mock_gateway.dart --port 8090 --public-url http://10.0.2.2:8090
```

or with Docker:

```bash
docker build -t tn-payments-mock packages/mock_gateway
docker run --rm -p 8090:8090 -e PUBLIC_URL=http://10.0.2.2:8090 tn-payments-mock
```

`--public-url` / `PUBLIC_URL` is the address the **payer's device** uses
(`http://10.0.2.2:8090` from an Android emulator, `http://localhost:8090`
from an iOS simulator or a desktop browser).

| Option | Env | Default |
|---|---|---|
| `--port` | `PORT` | `8090` |
| `--public-url` | `PUBLIC_URL` | `http://localhost:<port>` |
| `--flouci-public-key` | `FLOUCI_PUBLIC_KEY` | `mock_public` |
| `--flouci-private-key` | `FLOUCI_PRIVATE_KEY` | `mock_private` |
| `--konnect-api-key` | `KONNECT_API_KEY` | `mock_konnect_key` |

## Endpoints

**Flouci** (base URL `http://localhost:8090/flouci`, from
docs.flouci.com):

- `POST /flouci/api/v2/generate_payment` — `Authorization: Bearer <public>:<private>`
- `GET /flouci/api/v2/verify_payment/{payment_id}`
- `GET /flouci/checkout/{id}` — HTML page with **Payer** / **Échouer**
- webhooks v1 (`GET ?payment_id=&success=True|False`) and v2 (`POST` JSON),
  both signed with `X-Flouci-Signature`

**Konnect** (base URL `http://localhost:8090/konnect/api/v2`, from
docs.konnect.network):

- `POST /konnect/api/v2/payments/init-payment` — `x-api-key`
- `GET /konnect/api/v2/payments/{paymentRef}`
- `GET /konnect/pay?payment_ref=...` — HTML page with **Payer** / **Échouer**
- webhook `GET <webhook>?payment_ref=...`

## Undocumented behaviour

Where the documentation is silent, the mock makes a choice marked
`MOCK CHOICE` in the code, for example: 401 body for wrong Flouci keys,
initial `settlement_status`, a single webhook attempt (Flouci retries 5
times), Konnect error bodies, the failed-transaction status, no expiry when
Konnect `lifespan` is absent, and no query parameter added to redirect URLs.
A real gateway may differ: please report differences.
