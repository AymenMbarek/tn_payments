# tn_payments_example (app)

Flutter demo of `tn_payments`: enter an amount, choose Flouci or Konnect, pay
through the mock gateway page, see the result verified by `example/backend`.

```bash
flutter run                                     # Android emulator / iOS simulator
flutter run --dart-define=BACKEND_URL=http://192.168.1.10:8080   # physical device
```

Start the mock gateway and the backend first: see [../README.md](../README.md).

Plain HTTP to the host is allowed only for this example: `usesCleartextTraffic`
in the Android **debug** manifest and `NSAllowsLocalNetworking` on iOS.
