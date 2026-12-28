package org.everyfin

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

private const val DOOR = "org.everyfin.SiblingDoor"
private const val WORD = "word"

/** In the manifest of a copy that takes the place of one with the screen of a car in it, see `src/formerCar`. */
private const val FORMER_CAR = "org.everyfin.formerCar"

/** The name of the app for the screen of a car beside the usual one that is called [name], and the other way round. */
fun findSibling(name: String) = if (name.endsWith(CAR_APP)) name.removeSuffix(CAR_APP) else name + CAR_APP

/**
 * The other one of our two apps on this phone, that for the screen of a car or the usual one. Each of them has a door for the other
 * in its manifest. Android lets nobody through it but an app with the same key, and this side speaks to no other either. What they
 * say is for Dart to know. The names are those of `android_sibling.dart`.
 */
class Sibling(private val app: Context, private val front: Front, messenger: BinaryMessenger) {
    private val name = findSibling(app.packageName)
    private val packages = app.packageManager
    private val channel = MethodChannel(messenger, "client/sibling")

    /** From before Dart has asked. */
    private var first: String? = null
    private var isHeard = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "begin" -> {
                    isHeard = true
                    result.success(first)
                    first = null
                }
                "find" -> result.success(find())
                "say" -> result.success(say(call.arguments as String))
                "isMissed" -> result.success(isMissed())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Everybody may open the page itself, and give it any word along. So only what has come by the door counts. Whoever comes back
     * through the list of open apps brings along what the app was opened with long ago.
     */
    fun open(intent: Intent) {
        if (intent.component?.className != DOOR || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) {
            return
        }

        val word = intent.getStringExtra(WORD) ?: return
        if (isHeard) channel.invokeMethod("hear", word) else first = word
    }

    /** By the names of `SiblingState` in Dart. */
    private fun find() = when {
        packages.checkSignatures(app.packageName, name) != PackageManager.SIGNATURE_MATCH -> "none"
        packages.resolveActivity(newWay(), 0) == null -> "old"
        else -> "ready"
    }

    private fun newWay() = Intent().setComponent(ComponentName(name, DOOR))

    private fun isMissed(): Boolean {
        val own = packages.getApplicationInfo(app.packageName, PackageManager.GET_META_DATA).metaData
        return own?.getBoolean(FORMER_CAR) == true && find() == "none"
    }

    /** Returns whether it is there to hear that. */
    private fun say(word: String) = find() == "ready" && front.open(newWay().putExtra(WORD, word))
}
