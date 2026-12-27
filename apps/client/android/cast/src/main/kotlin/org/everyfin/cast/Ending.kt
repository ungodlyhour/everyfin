package org.everyfin.cast

import com.google.android.gms.cast.CastStatusCodes

/** Those that say something of the way to the device, and nothing of its page. */
private val LOST = setOf(
    CastStatusCodes.NETWORK_ERROR,
    CastStatusCodes.TIMEOUT,
    CastStatusCodes.INTERNAL_ERROR,
    CastStatusCodes.DEVICE_CONNECTION_SUSPENDED,
)

/** What it means that a session has ended without us, by the words of `CastChange` in Dart. */
fun describeEnd(code: Int): String = if (code in LOST) "lost" else "cleared"
