# Example: full payment flow against the mock

```
example/app  ──►  example/backend  ──►  packages/mock_gateway (fake Flouci)
 (Flutter)         (Dart, holds keys)
```

1. Mock gateway: `cd packages/mock_gateway && dart run bin/mock_gateway.dart --public-url http://10.0.2.2:8090`
2. Backend: `cd example/backend && PUBLIC_URL=http://10.0.2.2:8080 dart run bin/server.dart`
   (settings in `.env`, see `.env.example`)
3. App: `cd example/app && flutter run`
   (`--dart-define=BACKEND_URL=http://<host>:8080` for a physical device)

For an iOS simulator, use `localhost` instead of `10.0.2.2`.

`example/backend/test/end_to_end_test.dart` runs the same flow
automatically over loopback HTTP: create → payment page → "Payer"/"Échouer"
→ redirect → signed webhook (v1 and v2) → verification.
