# InkBeam

Put a photo on a battery-free NFC e-paper device from your phone. No account, no network.

Choose a photo and crop it, or take one in the app and send it as framed.

Pick a look (Auto, Original, Vivid or B&W) and adjust the brightness and contrast sliders; the preview shows what will be sent.

Supported: 400x400 four-colour NFC e-paper displays. InkBeam is an unofficial project, not affiliated with any display maker.

## Documentation

| Doc | Description |
|---|---|
| [Getting Started](docs/getting-started.md) | Environment and project setup |
| [Architecture](docs/architecture.md) | Decisions, folders, layers, device drivers |
| [State Management](docs/state-management.md) | Cubit and SideEffects |
| [Adding a Feature](docs/adding-a-feature.md) | Steps for a new screen |
| [Flutter ↔ Native Bridge](docs/flutter-native-bridge.md) | NFC channels |
| [Coding Style](docs/ai-instructions.md) | Rules for people and AI assistants |

## Status

The Android app has been tested on a Pixel 8 with a 400x400 four-colour display. The iOS app builds and launches, but NFC there needs a paid Apple Developer account and is untested ([details](docs/flutter-native-bridge.md#ios)). The in-app camera has not been run on an iOS device, so capture there, including mirroring of front-camera shots, is untested.

## Run

With an NFC phone connected and USB debugging on:

```bash
flutter run --release
```

## License

[MIT](LICENSE)
