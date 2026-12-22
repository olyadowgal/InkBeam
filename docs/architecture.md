# Architecture

InkBeam puts a photo on a battery-free NFC e-paper device. It is fully offline: no account, no backend, no network permission in release builds, no flavors, no dart-defines.

## Decisions

| Topic | Decision |
|---|---|
| NFC | Our own small platform bridge; protocol and image processing in Dart |
| State | Cubit with SideEffects |
| Devices | One driver per device family; a 400x400 four-colour display is the first |
| Platforms | Android first. iOS experimental, not yet proven to work with the display; its camera, including front mirroring, is untested on a device |
| Camera | An in-app screen with the `camera` package, so the viewfinder is square and the app stays in front |
| Application id | `io.github.olyadowgal.inkbeam` |

Rejected: a third-party NFC plugin (we need exact control of tag rediscovery), and Flutter screens over the Kotlin protocol (it would have to be rewritten in Swift).

## Entry Point

`lib/main.dart` creates the shared services, provides them with `RepositoryProvider`, and runs `MaterialApp.router`. `lib/router.dart` holds the `go_router` routes: `/` (upload) and `/camera`. The camera screen pops with the shot, or with nothing.

## Folder Structure

```
lib/
├── main.dart
├── router.dart
├── app_theme.dart
├── widgets/                # Shared widgets: the app logo
├── features/
│   ├── camera/             # Viewfinder screen, takes one photo
│   └── upload/
│       ├── cubit/          # UploadCubit + State + SideEffect
│       ├── resources/      # UploadStrings
│       ├── view/           # UploadPage (provides Cubit) + UploadView (UI)
│       └── widgets/        # Crop view and other private widgets
├── domain/                 # Pure Dart, no Flutter imports
│   ├── models/             # CapturedPhoto, DeviceInfo, InkColor, ScreenSize
│   ├── imaging/            # Picture adjustments, dithering, crop math, test pattern
│   └── devices/
│       ├── eink_driver.dart     # Driver interface
│       ├── tag_connection.dart  # transceive + timeout
│       └── quad_color/          # QuadColorDriver, protocol, chunker, pixel packer
├── data/
│   ├── nfc/                # Dart side of the platform bridge
│   ├── camera_repository.dart   # Open, preview, capture
│   ├── photo_repository.dart    # Pick, decode, downscale
│   └── settings_repository.dart # Last seen screen size
└── arch/                   # SideEffect plumbing
```

## Layers

```
View  →  Cubit  →  repositories / NfcService  →  platform
               →  EinkDriver (domain)  →  TagConnection
```

`domain/` depends on nothing outside itself. `data/nfc/` implements `TagConnection`. Tests drive the protocol with a fake `TagConnection`, with no phone.

## Device Drivers

```dart
abstract interface class TagConnection {
  Future<Uint8List> transceive(Uint8List apdu);
  Future<void> setTimeout(Duration timeout);
}

abstract interface class EinkDriver {
  /// Read-only: what is this device?
  Future<DeviceInfo> probe(TagConnection tag);

  /// Turns dithered colours into the bytes this device expects.
  Uint8List encode(List<InkColor> pixels, ScreenSize size);

  Future<void> send(
    TagConnection tag,
    Uint8List image, {
    required void Function(double progress) onProgress,
    required void Function() onRefreshing,
  });
}
```

Colour palette and row order belong to the driver: other devices will differ. Do not generalise further until a second device exists to test against. List a device as supported only after it has worked on real hardware.

## Safety Rules

- A driver sends only commands documented for its device. No firmware, lock or password commands, ever.
- No traffic to any server.

## Behaviour to Preserve

Learned on real hardware.

- Wait 600 ms after discovery before the first command.
- A missed first command is normal. Do not set a presence-check delay, so a held device is rediscovered quickly.
- At width 400, rows are sent right to left.
- After a success, ignore rediscovery for 8 seconds.
- Keep the screen on while sending; ask the user to keep holding during the screen refresh.
- React to NFC being switched on or off while the app is open.
- Ignore tags while the camera is open, and tell `UploadCubit` it closed on every way out.
- Release the camera while the app is hidden.

## Naming

- Files and folders `snake_case`, types `UpperCamelCase`, variables `lowerCamelCase`
- Cubit public methods: `onSomethingHappened`
- Service and repository methods describe the action, no `on` prefix

See also [state-management.md](state-management.md), [flutter-native-bridge.md](flutter-native-bridge.md), [adding-a-feature.md](adding-a-feature.md) and [ai-instructions.md](ai-instructions.md).
