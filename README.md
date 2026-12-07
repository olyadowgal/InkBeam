# display Uploader

Android app that puts a photo on a four-colour display (400x400, four-colour NFC e-ink magnet) without the official app. No account, no network.

## Install
Phone connected with USB debugging on:

    JAVA_HOME=$(/usr/libexec/java_home -v 17) ./gradlew installDebug

## Use
1. Choose a photo; drag and pinch to crop.
2. Hold the display against the back of the phone. If it says "No answer yet", keep holding and slide it slightly.
3. Keep holding until "Done" (about 30 seconds).

## Notes
Protocol and hardware findings: `docs/research-notes.md`.
