package org.everyfin

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import org.everyfin.cast.Begun
import org.everyfin.cast.Google
import org.everyfin.cast.Loudness
import org.everyfin.cast.Onlooker
import org.everyfin.cast.Reports

private const val PLAY_SERVICES = "com.google.android.gms"

/** Makes every tablet with Fire OS, and none with Google Play services. */
private const val AMAZON = "Amazon"

/** Whether Google's code may run here. */
fun hasGoogleCast(app: Context) = hasGoogleCast(Build.MANUFACTURER, hasPlayServices(app))

/** Some people add Play services to a tablet from Amazon. It casts by itself all the same. */
fun hasGoogleCast(maker: String, hasPlayServices: Boolean) = maker != AMAZON && hasPlayServices

private fun hasPlayServices(app: Context) = try {
    app.packageManager.getApplicationInfo(PLAY_SERVICES, 0).enabled
} catch (_: PackageManager.NameNotFoundException) {
    false
}

/**
 * Between Dart and Google's code for casting. The names are those of `host_google_cast.dart`. Nothing of Google's is loaded
 * before Dart asks for it, which it does once somebody has opened the list of devices.
 */
class GoogleLine(
    private val app: Context,
    messenger: BinaryMessenger,
    newReports: () -> Reports = { Reports(app) },
    isThere: () -> Boolean = { hasGoogleCast(app) },
    beside: (() -> Unit) -> Unit = { thread(block = it) },
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val channel = MethodChannel(messenger, "client/google_cast").also { it.setMethodCallHandler(this) }
    private val reports by lazy(newReports)
    private var google: Google? = null
    private var stopSearch: (() -> Unit)? = null

    init {
        EventChannel(messenger, "client/google_cast_search").setStreamHandler(this)
        // Somebody may have switched Play services off since the last cast. Then nobody asks for any of this again, not even to
        // end what tells Google of that cast.
        beside {
            if (!isThere()) {
                reports.forbid()
            }
        }
    }

    private fun wake(page: Any?): Google = google ?: page.let {
        val (id, namespaces) = it as List<*>
        reports.allow()
        Google.of(app, id as String, (namespaces as List<*>).map { name -> name as String }, Listener())
    }.also { google = it }

    override fun onListen(page: Any?, events: EventChannel.EventSink) {
        stopSearch?.invoke()
        stopSearch = wake(page).search { devices ->
            events.success(
                devices.map {
                    mapOf(
                        "id" to it.id,
                        "name" to it.name,
                        "model" to it.model,
                        "address" to it.address,
                        "port" to it.port,
                        "hasPicture" to it.hasPicture,
                    )
                },
            )
        }
    }

    override fun onCancel(page: Any?) {
        stopSearch?.invoke()
        stopSearch = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "find" -> wake(call.argument("page")).find(call.argument("id")!!, call.argument<Int>("limit")!!.toLong(), result::success)
            "start" -> {
                val google = google ?: return result.success(null)
                google.start(call.argument("id")!!, call.argument<Int>("limit")!!.toLong()) { result.success(it?.let(::describe)) }
            }
            "say" -> google?.say(call.argument("namespace")!!, call.argument("words")!!, result::success) ?: result.success(false)
            "setVolume" -> result.success(google?.setVolume(call.arguments()!!) ?: false)
            "setMuted" -> result.success(google?.setMuted(call.arguments()!!) ?: false)
            "end" -> google?.end(result::success) ?: result.success(false)
            "leave" -> {
                google?.leave()
                result.success(null)
            }
            "quit" -> {
                close()
                reports.forbid()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun describe(begun: Begun) =
        mapOf("wasThere" to begun.wasThere, "loudness" to begun.loudness?.let(::describe))

    private fun describe(loudness: Loudness) = mapOf("level" to loudness.level, "isMuted" to loudness.isMuted)

    fun close() {
        google?.rest()
        google = null
    }

    /** Apart from the line, so that this is loaded without the module. */
    private inner class Listener : Onlooker {
        override fun onSaid(namespace: String, words: String) =
            channel.invokeMethod("said", mapOf("namespace" to namespace, "words" to words))

        override fun onLoudness(loudness: Loudness) = channel.invokeMethod("loudness", describe(loudness))

        override fun onChange(change: String) = channel.invokeMethod("change", change)
    }
}
