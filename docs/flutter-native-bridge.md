# Flutter ↔ Native Bridge

> **Status:** implemented on Android, not yet tried on hardware.

The native side only finds tags and moves bytes. It knows nothing about any device protocol.

- **Dart:** `lib/data/nfc/`
- **Android:** `android/app/src/main/kotlin/io/github/olyadowgal/inkbeam/`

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

## iOS (later)

Same channel contract, implemented with Core NFC. Open questions, to be answered on a real iPhone before any iOS work: whether iOS will connect to the display at all, and whether a send (about 30 seconds) fits reliably in one NFC session. Needs a paid Apple Developer account.
