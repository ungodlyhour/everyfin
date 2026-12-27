package org.everyfin

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger

@Suppress("UNUSED_PARAMETER")
fun hasGoogleCast(app: Context) = false

/** Nothing of Google's is in this copy, and Dart asks for none of it. */
@Suppress("UNUSED_PARAMETER")
class GoogleLine(app: Context, messenger: BinaryMessenger) {
    fun close() = Unit
}
