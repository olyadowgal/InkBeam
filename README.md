# InkBeam

Put a photo on a battery-free NFC e-ink device from your phone. No account, no network.

Supported: four-colour display (400x400, four colours). InkBeam is unofficial and not affiliated with the vendor.

## Documentation

| Doc | Description |
|---|---|
| [Getting Started](docs/getting-started.md) | Environment and project setup |
| [Architecture](docs/architecture.md) | Decisions, folders, layers, device drivers |
| [State Management](docs/state-management.md) | Cubit and SideEffects |
| [Adding a Feature](docs/adding-a-feature.md) | Steps for a new screen |
| [Flutter ↔ Native Bridge](docs/flutter-native-bridge.md) | NFC channels |
| [Coding Style](docs/ai-instructions.md) | Rules for people and AI assistants |

## Current App (Kotlin, before the Flutter migration)

Install, with the phone connected and USB debugging on:

    JAVA_HOME=$(/usr/libexec/java_home -v 17) ./gradlew installDebug

1. Choose a photo; drag and pinch to crop.
2. Hold the display against the back of the phone. If it says "No answer yet", keep holding and slide it slightly.
3. Keep holding until "Done" (about 30 seconds).
