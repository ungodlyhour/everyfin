package org.everyfin

import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.view.SurfaceHolder
import android.view.SurfaceView
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** How often to look for the picture. A main thread that has much to do looks late, and so waits for longer. */
private const val LOOK_MS = 250L

/**
 * After so many looks it will not come any more. On a TV with too much to do it was there after 160 ms at most. Android waits for five
 * seconds after a key until it ends an app that shows nothing, and by then the next engine has to draw.
 */
private const val LOOKS = 12

/** How long Dart has to put away what is on, and to tell the server. */
private const val PUT_AWAY_MS = 1_500L

/**
 * Notices that Flutter draws nothing for somebody who comes back. How long it takes at a start says nothing, because there is much
 * more to do then. So this only holds for what has shown something before.
 */
class FirstSight {
    private var hasShown = false
    private var hasSurface = false
    private var looks = 0

    /** Whether there is a picture on what there is to draw on. */
    var isShown = false
        private set

    /** Whether there is something to draw on and nothing on it yet. */
    var isDue = false
        private set

    /** Whether nothing came the last time. Then nothing will the next time either. */
    var isLost = false
        private set

    fun begin() {
        hasSurface = true
        isDue = hasShown
        isShown = false
        looks = 0
    }

    fun onPicture() {
        hasShown = true
        // The news of a picture may come after what it was drawn on has gone.
        isShown = hasSurface
        isDue = false
        isLost = false
    }

    fun end() {
        hasSurface = false
        isDue = false
        isShown = false
    }

    /** To be asked every [LOOK_MS]. Is true once. */
    fun isMissing(): Boolean {
        looks++
        if (!isDue || looks < LOOKS) {
            return false
        }

        isDue = false
        isLost = true
        return true
    }
}

/** Looks after the picture on each surface that Flutter gets, and tells when none comes. */
class SightWatch(messenger: BinaryMessenger) : FlutterUiDisplayListener {
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "client/sight")
    private val sight = FirstSight()

    /** See [FirstSight.isLost]. */
    val isLost get() = sight.isLost

    /** What somebody came with, as long as nothing has been drawn since. Dart only gets to that once it draws. */
    var opened: Intent? = null
        private set

    fun open(intent: Intent) {
        opened = intent.takeUnless { sight.isShown || it.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0 }
    }

    override fun onFlutterUiDisplayed() {
        opened = null
        sight.onPicture()
    }

    override fun onFlutterUiNoLongerDisplayed() = Unit

    /** Has Dart put away what is on, as before a computer sleeps, and then tells what Dart was waiting for. */
    fun putAway(then: (why: String) -> Unit) {
        var why = "Dart says nothing"
        var isOver = false
        fun end() {
            if (!isOver) {
                isOver = true
                then(why)
            }
        }

        main.postDelayed(::end, PUT_AWAY_MS)
        // Asked for by itself, because a slow server may take all the time there is for the rest.
        ask("explain") { why = it }
        ask("putAway") { end() }
    }

    /** The app goes on after all. */
    fun goOn() = channel.invokeMethod("goOn", null)

    private fun ask(what: String, hear: (String) -> Unit) = channel.invokeMethod(
        what,
        null,
        object : MethodChannel.Result {
            override fun success(result: Any?) = hear(result.toString())

            override fun error(code: String, message: String?, details: Any?) = hear("$code, $message")

            override fun notImplemented() = hear("Dart was not ready")
        },
    )

    fun follow(view: SurfaceView, onMissing: () -> Unit) = view.holder.addCallback(
        object : SurfaceHolder.Callback {
            private val nextLook = Runnable(::look)

            override fun surfaceCreated(holder: SurfaceHolder) {
                sight.begin()
                lookLater()
            }

            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

            override fun surfaceDestroyed(holder: SurfaceHolder) {
                sight.end()
                main.removeCallbacks(nextLook)
            }

            private fun look() = if (sight.isMissing()) onMissing() else lookLater()

            private fun lookLater() {
                if (sight.isDue) {
                    main.postDelayed(nextLook, LOOK_MS)
                }
            }
        },
    )
}

/** Nothing comes on any surface but the first, as with an engine that waits for ever. For tool/test_android_sight.sh. */
class OneSightOnly(private val view: FlutterSurfaceView) : SurfaceHolder.Callback {
    override fun surfaceCreated(holder: SurfaceHolder) = Unit

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

    override fun surfaceDestroyed(holder: SurfaceHolder) = view.pause()
}
