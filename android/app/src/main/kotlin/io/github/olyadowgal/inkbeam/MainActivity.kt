package io.github.olyadowgal.inkbeam

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var nfc: NfcBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nfc = NfcBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onResume() {
        super.onResume()
        nfc?.onResume()
    }

    override fun onPause() {
        super.onPause()
        nfc?.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nfc?.dispose()
        nfc = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
