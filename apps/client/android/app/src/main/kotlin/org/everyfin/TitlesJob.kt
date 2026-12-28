package org.everyfin

import android.app.PendingIntent
import android.app.job.JobParameters
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

private const val CLOCK_JOB = "job"

/** Has the program there while titles come. See [Titles]. */
class TitlesJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        noteForNight(this, "job ${params.jobId} begins")
        return Titles.of(this).onJob(this, params)
    }

    /** The network is gone, or Android wants the room for others. */
    override fun onStopJob(params: JobParameters): Boolean {
        noteForNight(this, "job ${params.jobId} has to end, reason ${if (Build.VERSION.SDK_INT >= 31) params.stopReason else "unknown"}")
        return Titles.of(this).onJobEnd(params)
    }
}

/** "Pause" on the notice. */
class TitlesPause : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Titles.of(context).pause()
}

/** The time has come for a job that waited for it. See [Nights]. */
class TitlesClock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            return Titles.of(context).restoreClocks()
        }
        val id = intent.getIntExtra(CLOCK_JOB, 0)
        noteForNight(context, "it is time for job $id")
        Titles.of(context).onTime(id, intent.getLongExtra("at", 0))
    }

    companion object {
        fun newIntent(app: Context, id: Int, at: Long): PendingIntent {
            val intent = Intent(app, TitlesClock::class.java).putExtra(CLOCK_JOB, id).putExtra("at", at)
            return PendingIntent.getBroadcast(app, id, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
    }
}
