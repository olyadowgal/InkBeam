package io.github.olyadowgal.inkbeam

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.IsoDep
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

/**
 * Finds tags and moves bytes; see docs/flutter-native-bridge.md.
 *
 * The open tag belongs to [executor]: only that thread reads or replaces it, so a discovery
 * waits for a running transceive. Channel replies and events are sent on the main thread.
 */
class NfcBridge(private val activity: Activity, messenger: BinaryMessenger) :
    NfcAdapter.ReaderCallback, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private class Connection(val id: Int, val isoDep: IsoDep)

    private val adapter: NfcAdapter? = NfcAdapter.getDefaultAdapter(activity)
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val methods = MethodChannel(messenger, "io.github.olyadowgal.inkbeam/nfc")
    private val events = EventChannel(messenger, "io.github.olyadowgal.inkbeam/nfc_events")

    /** Main thread only. */
    private var sink: EventChannel.EventSink? = null

    /** Executor only. */
    private var current: Connection? = null
    private var lastTagId = 0

    @Volatile private var resumed = false

    /** NFC can be switched from quick settings without pausing the activity. */
    private val stateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = arm()
    }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    fun onResume() {
        resumed = true
        val filter = IntentFilter(NfcAdapter.ACTION_ADAPTER_STATE_CHANGED)
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(stateReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            activity.registerReceiver(stateReceiver, filter)
        }
        arm()
    }

    fun onPause() {
        resumed = false
        activity.unregisterReceiver(stateReceiver)
        adapter?.disableReaderMode(activity)
        executor.execute { closeCurrent() }
        keepScreenOn(false)
    }

    fun dispose() {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        sink = null
        // Not shutdownNow: queued calls still have to be answered.
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(state())
            "keepScreenOn" -> {
                keepScreenOn(call.argument<Boolean>("on") == true)
                result.success(null)
            }
            "transceive" -> {
                val apdu = call.argument<ByteArray>("apdu")!!
                onTag(call, result) { it.isoDep.transceive(apdu) }
            }
            "setTimeout" -> {
                val milliseconds = call.argument<Number>("milliseconds")!!.toInt()
                onTag(call, result) {
                    it.isoDep.timeout = milliseconds
                    null
                }
            }
            "close" -> onTag(call, result) {
                closeCurrent()
                null
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** Called on a binder thread. */
    override fun onTagDiscovered(tag: Tag) {
        try {
            executor.execute { open(tag) }
        } catch (e: RejectedExecutionException) {
            Log.w(TAG, "Tag discovered after dispose", e)
        }
    }

    private fun open(tag: Tag) {
        if (!resumed) return
        val isoDep = IsoDep.get(tag) ?: return emit(mapOf("type" to "notIsoDep"))
        // Before connecting: closing a tag also resets the NFC service's timeouts.
        closeCurrent()
        val connection = Connection(++lastTagId, isoDep)
        current = connection
        try {
            isoDep.connect()
            // Every time: the driver raises it for the refresh and never lowers it.
            isoDep.timeout = TIMEOUT_MS
        } catch (e: IOException) {
            // Still reported: the first transceive fails with tag_lost.
            Log.w(TAG, "connect failed", e)
        } catch (e: SecurityException) {
            Log.w(TAG, "connect failed", e)
        }
        emit(mapOf("type" to "tag", "tagId" to connection.id))
    }

    private fun closeCurrent() {
        val connection = current ?: return
        current = null
        try {
            connection.isoDep.close()
        } catch (e: IOException) {
            Log.w(TAG, "close failed", e)
        } catch (e: SecurityException) {
            Log.w(TAG, "close failed", e)
        }
    }

    /** Runs [action] on the executor if the call's tag is still the open one, and replies once. */
    private fun onTag(call: MethodCall, result: MethodChannel.Result, action: (Connection) -> Any?) {
        val tagId = call.argument<Number>("tagId")!!.toInt()
        executor.execute {
            val connection = current
            if (connection == null || connection.id != tagId) {
                main.post { result.error("no_tag", "That tag is no longer open", null) }
                return@execute
            }
            try {
                val value = action(connection)
                main.post { result.success(value) }
            } catch (e: IOException) {
                tagLost(result, e)
            } catch (e: SecurityException) {
                // Thrown when Android has already dropped the tag.
                tagLost(result, e)
            } catch (e: IllegalStateException) {
                // Thrown when connect() failed on discovery.
                tagLost(result, e)
            }
        }
    }

    private fun tagLost(result: MethodChannel.Result, e: Exception) {
        Log.w(TAG, "tag lost", e)
        main.post { result.error("tag_lost", e.message, null) }
    }

    /** Starts listening for tags and reports the NFC state. */
    private fun arm() {
        // Extras stay null. No presence-check delay: after a missed command Android must
        // rediscover the held display quickly.
        adapter?.enableReaderMode(
            activity, this,
            NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or
                NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK,
            null,
        )
        emit(mapOf("type" to "availability", "value" to state()))
    }

    private fun state(): String = when {
        adapter == null -> "unsupported"
        !adapter.isEnabled -> "off"
        else -> "on"
    }

    private fun emit(event: Map<String, Any>) {
        main.post { sink?.success(event) }
    }

    private fun keepScreenOn(on: Boolean) {
        if (on) {
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private companion object {
        const val TAG = "NfcBridge"
        const val TIMEOUT_MS = 3000
    }
}
