package org.everyfin

import android.content.ContextWrapper
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import org.everyfin.cast.Reports
import org.junit.Assert.assertEquals
import org.junit.Test

private const val ON = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
private const val AS_IN_MANIFEST = PackageManager.COMPONENT_ENABLED_STATE_DEFAULT

class GoogleLineTest {
    /** What Android knows of parts of the app, also once that has ended. */
    private val parts = mutableMapOf<String, Int>()
    private val answers = mutableListOf<Any?>()

    private fun newReports() = Reports(read = { parts[it] ?: AS_IN_MANIFEST }, write = parts::set)

    private fun newLine(isThere: Boolean = true) =
        GoogleLine(ContextWrapper(null), Silence, ::newReports, isThere = { isThere }, beside = { it() })

    private fun ask(what: String) = newLine().onMethodCall(MethodCall(what, null), Answer())

    @Test
    fun `switching casting off in an app that has not cast since its start takes back what the last one has allowed`() {
        newReports().allow()
        assertEquals(listOf(ON, ON, ON), parts.values.toList())

        ask("quit")

        assertEquals(listOf(AS_IN_MANIFEST, AS_IN_MANIFEST, AS_IN_MANIFEST), parts.values.toList())
        assertEquals(listOf(null), answers)
    }

    @Test
    fun `a phone that has lost its Play services since the last cast tells nothing of that any more`() {
        newReports().allow()

        newLine()
        assertEquals(listOf(ON, ON, ON), parts.values.toList())

        newLine(isThere = false)
        assertEquals(listOf(AS_IN_MANIFEST, AS_IN_MANIFEST, AS_IN_MANIFEST), parts.values.toList())
    }

    @Test
    fun `nothing but that is said where it was never allowed`() {
        ask("quit")
        ask("leave")
        ask("end")

        assertEquals(emptyMap<String, Int>(), parts)
        assertEquals(listOf(null, null, false), answers)
    }

    @Test
    fun `Google's code runs with Play services, and never on a tablet from Amazon`() {
        assertEquals(true, hasGoogleCast("Google", hasPlayServices = true))
        assertEquals(false, hasGoogleCast("Google", hasPlayServices = false))
        assertEquals(false, hasGoogleCast("Amazon", hasPlayServices = false))
        assertEquals(false, hasGoogleCast("Amazon", hasPlayServices = true))
    }

    private inner class Answer : MethodChannel.Result {
        override fun success(result: Any?) {
            answers += result
        }

        override fun error(code: String, message: String?, details: Any?) = throw AssertionError(code)

        override fun notImplemented() = throw AssertionError("Not known")
    }

    private object Silence : BinaryMessenger {
        override fun send(channel: String, message: ByteBuffer?) = Unit

        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) = Unit

        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) = Unit
    }
}
