package org.everyfin.cast

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

private const val RUNTIME = "com.google.android.datatransport.runtime"

/** Android begins this one by itself, as much as a day after a cast. */
const val SENDING = "$RUNTIME.scheduling.jobscheduling.JobInfoSchedulerService"

/** The manifest has them switched off. */
private val PARTS = listOf(
    "$RUNTIME.backends.TransportBackendDiscovery",
    SENDING,
    "$RUNTIME.scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver",
)

/**
 * What tells Google how casting went. Android remembers what is said of it here, also once the app has ended. So this loads
 * nothing of Google's, and takes it back in an app that has not woken any of that.
 */
class Reports(private val read: (part: String) -> Int, private val write: (part: String, state: Int) -> Unit) {
    constructor(app: Context) : this(
        read = { app.packageManager.getComponentEnabledSetting(ComponentName(app.packageName, it)) },
        write = { part, state ->
            val name = ComponentName(app.packageName, part)
            app.packageManager.setComponentEnabledSetting(name, state, PackageManager.DONT_KILL_APP)
        },
    )

    fun allow() = put(PackageManager.COMPONENT_ENABLED_STATE_ENABLED)

    fun forbid() = put(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)

    private fun put(state: Int) = PARTS.filter { read(it) != state }.forEach { write(it, state) }
}
