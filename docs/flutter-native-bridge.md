# Flutter ↔ Native Bridge

> **Status:** implemented and tested on Android (Pixel 8); experimental on iOS.

The native side only finds tags and moves bytes. It knows nothing about any device protocol.

- **Dart:** `lib/data/nfc/`
- **Android:** `android/app/src/main/kotlin/io/github/olyadowgal/inkbeam/`
- **iOS:** `ios/Runner/NfcBridge.swift`

## Channels

| Channel | Type | Purpose |
|---|---|---|
| `io.github.olyadowgal.inkbeam/nfc` | MethodChannel | `transceive`, `setTimeout`, `close`, `state`, `keepScreenOn` |
| `io.github.olyadowgal.inkbeam/nfc_events` | EventChannel | Tag discovered, NFC switched on or off |

| Method | Arguments | Returns |
|---|---|---|
| `state` | | `unsupported`, `off` or `on` |
| `transceive` | `tagId`, `apdu` bytes | reply bytes |
| `setTimeout` | `tagId`, milliseconds | |
| `close` | `tagId` | |
| `keepScreenOn` | `on` boolean | |

Events are maps:

| `type` | Other keys | Sent when |
|---|---|---|
| `tag` | `tagId` | An `IsoDep` tag is discovered |
| `notIsoDep` | | Any other tag is discovered |
| `availability` | `value`, as returned by `state` | The activity resumes or the adapter state changes |

`tagId` is a counter set at each discovery, so a late call for a lost tag cannot reach a new one.

Errors are `PlatformException` with code `tag_lost` (also used when Android has already dropped the tag) or `no_tag`.

## Android

- Reader mode while the activity is resumed, flags `NFC_A | NFC_B | SKIP_NDEF_CHECK`, **extras `null`**. A presence-check delay stops the display being rediscovered and uploads fail.
- Connect `IsoDep` on discovery and set the timeout to 3000 ms on every new connection. A failed connect is still reported as a tag; its first `transceive` fails with `tag_lost`.
- Pausing disables reader mode, closes the open tag and clears keep-screen-on.
- `transceive` blocks, so all `IsoDep` calls run on one background thread; replies and events are sent on the main thread.
- A `BroadcastReceiver` for adapter state changes re-arms reader mode.
- Only the NFC permission.

## iOS

**Experimental, not yet tried with a device.** Same channel contract, in `ios/Runner/NfcBridge.swift` with Core NFC.

- A reader session starts when the app becomes active. iOS shows its own scan sheet, and a cancelled or timed-out session only restarts the next time the app becomes active.
- Known problem with the in-app camera: the scan sheet can open over the camera screen (for example after the permission dialog), and a tag seen there ends the session until the app is reopened. The bridge should only start a session when the upload screen asks for one.
- `setTimeout` does nothing: Core NFC has no per-tag timeout.
- The application identifier in `Info.plist` is a placeholder until tested.
- Open questions: whether iOS connects to the display at all, and whether a send (about 30 seconds) fits in one session.

### Signing

NFC tag reading needs a paid Apple Developer account. `ios/Runner/Runner.entitlements` is not linked into the build; add the NFC Tag Reading capability in Xcode once you have such an account.

Put your team ID in `ios/Flutter/Signing.xcconfig` (git-ignored):

```
DEVELOPMENT_TEAM = YOURTEAMID
```
