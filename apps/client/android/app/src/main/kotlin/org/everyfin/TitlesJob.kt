package org.everyfin

import android.app.job.JobParameters
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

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
