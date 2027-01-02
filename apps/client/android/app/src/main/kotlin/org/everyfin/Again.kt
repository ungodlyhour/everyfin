package org.everyfin

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Process
import kotlin.system.exitProcess

private const val FORMER = "former"
private const val WHY = "why"
private const val PLACE = "place"

/**
 * Ends the app and opens it once more. What a process has lost for good, such as the beat of the screen, only another one gets
 * again. So this page is in a process of its own, which is over as well once the app is open.
 */
class Again : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Process.killProcess(intent.getIntExtra(FORMER, Process.myPid()))
        // Not before this page is there, because Android may refuse to open it. Whoever closes the app then wants nothing of it back.
        Program.noteMissed(this, intent.getStringExtra(WHY)!!)
        val place = Intent(intent).setClassName(this, intent.getStringExtra(PLACE)!!)
        listOf(FORMER, WHY, PLACE).forEach(place::removeExtra)
        // Android may hear only later that the former process is gone, and would bring its page to the front.
        startActivity(place.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        finish()
        exitProcess(0)
    }

    companion object {
        /** What somebody [opened] the app with is still to come, such as a title from the start page of a TV. */
        fun of(app: Context, why: String, opened: Intent?): Intent {
            val place = opened?.takeIf { it.component != null } ?: Intent(app, MainActivity::class.java)
            return Intent(place)
                .setClass(app, Again::class.java)
                .setFlags(0)
                .putExtra(FORMER, Process.myPid())
                .putExtra(WHY, why)
                .putExtra(PLACE, place.component!!.className)
        }
    }
}
