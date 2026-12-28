package org.everyfin

import android.app.NotificationManager
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import java.util.Calendar

/** To ask servers what they have made and to load it, and to say once what has come of that. */
private const val JOB_NIGHT = 5
private const val JOB_ARRIVED = 6
private const val ARRIVED_NOTICE = 2003

/** From when on and until when people hear what has come. The first is `arrivalHour` in Dart. */
private const val MORNING_HOUR = 7
private const val NIGHT_HOUR = 22

/**
 * What servers make for this phone while nobody watches, or when to see whether the next episodes of a series are to come, as
 * `NightNews` in Dart says it. The time is in milliseconds.
 */
data class NightNews(val next: Long?, val isLoading: Boolean, val isRunning: Boolean, val mayCost: Boolean) {
    companion object {
        fun read(said: Map<String, Any?>) = NightNews(
            next = (said["next"] as Number?)?.toLong(),
            isLoading = said["isLoading"] as Boolean,
            isRunning = said["isRunning"] as Boolean,
            mayCost = said["mayCost"] as Boolean,
        )
    }
}

/** What Android was told: to begin not before [at], or as soon as it can when that is 0. */
data class NightOrder(val at: Long, val mayCost: Boolean) {
    fun keep() = PersistableBundle().apply {
        putLong("at", at)
        putBoolean("mayCost", mayCost)
    }

    companion object {
        fun recall(kept: PersistableBundle) = NightOrder(kept.getLong("at"), kept.getBoolean("mayCost"))
    }
}

/**
 * What to tell Android now, or null when it knows all it needs. Telling it once more ends what runs, and what waits longer each time
 * because nothing came of it would begin anew.
 */
fun nextNight(known: NightOrder?, now: NightNews, isRunning: Boolean): NightOrder? {
    val next = NightOrder(at = if (now.isLoading) 0 else now.next ?: 0, mayCost = now.mayCost)
    return if (isRunning || next == known) null else next
}

/**
 * When to say what has come, or null for [now]. That was to be in the morning, but the phone may be in another part of the world by then,
 * or was off until the next night.
 */
fun findMorning(now: Calendar): Long? {
    val hour = now.get(Calendar.HOUR_OF_DAY)
    if (hour in MORNING_HOUR until NIGHT_HOUR) {
        return null
    }

    return (now.clone() as Calendar).run {
        if (hour >= NIGHT_HOUR) add(Calendar.DATE, 1)
        set(get(Calendar.YEAR), get(Calendar.MONTH), get(Calendar.DATE), MORNING_HOUR, 0, 0)
        set(Calendar.MILLISECOND, 0)
        timeInMillis
    }
}

/**
 * What servers make for this phone while nobody watches. Android begins the program for it at about the time that a film should be
 * ready, on power and with a network, and lets it go on for some minutes at a time until all of it is here. So it is an ordinary job
 * on every Android: nobody has begun it by hand, and there is no line for it, as people sleep. In the morning one says what has come.
 */
class Nights(private val app: Context, private val begin: () -> Unit, private val onEnd: () -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private val jobs = app.getSystemService(JobScheduler::class.java)
    private val notices = app.getSystemService(NotificationManager::class.java)
    private var job: Pair<TitlesJob, JobParameters>? = null
    private val giveUp = Runnable {
        finish(isMissing = true)
        onEnd()
    }

    /** Whether the program has to stay for it. */
    val isBusy get() = job != null

    fun owns(params: JobParameters) = params.jobId == JOB_NIGHT || params.jobId == JOB_ARRIVED

    /** Dart has asked the servers, or something is on its way since or is here. */
    fun hear(now: NightNews?) {
        val wasBusy = isBusy
        if (now?.isLoading != true) {
            finish(isMissing = false)
        }
        if (now == null) {
            // One that has just ended needs no cancelling.
            if (!wasBusy) jobs.cancel(JOB_NIGHT)
        } else {
            val known = jobs.getPendingJob(JOB_NIGHT)?.let { NightOrder.recall(it.extras) }
            nextNight(known, now, isBusy)?.let(::order)
        }
        if (now?.isRunning == true) {
            main.removeCallbacks(giveUp)
        } else if (isBusy && !main.hasCallbacks(giveUp)) {
            main.postDelayed(giveUp, TITLES_PATIENCE_MS)
        }
        if (wasBusy && !isBusy) {
            onEnd()
        }
    }

    private fun order(next: NightOrder) {
        val order = newTitlesJob(app, JOB_NIGHT, next.mayCost).setRequiresCharging(true).setExtras(next.keep())
        if (next.at > 0) {
            order.setMinimumLatency(findDelay(next.at))
        }
        jobs.schedule(order.build())
    }

    private fun findDelay(at: Long) = (at - System.currentTimeMillis()).coerceAtLeast(0)

    /** Android tries it again later when something [isMissing]. */
    private fun finish(isMissing: Boolean) {
        main.removeCallbacks(giveUp)
        val (job, params) = job ?: return
        this.job = null
        job.jobFinished(params, isMissing)
    }

    /** Returns whether it goes on after this. */
    fun onJob(job: TitlesJob, params: JobParameters): Boolean {
        if (params.jobId == JOB_ARRIVED) {
            val morning = findMorning(Calendar.getInstance())
            if (morning == null) show(params.extras) else orderArrived(params.extras, morning)
            return false
        }

        this.job = job to params
        main.postDelayed(giveUp, TITLES_PATIENCE_MS)
        begin()
        return true
    }

    /** There is no power or no network any more, or Android wants the room for others. Returns whether something is left. */
    fun onJobEnd(params: JobParameters): Boolean {
        if (params.jobId != JOB_NIGHT) {
            return false
        }

        val isMissing = isBusy
        main.removeCallbacks(giveUp)
        job = null
        onEnd()
        return isMissing
    }

    /** What has come while nobody looked, and when to say so. Null once somebody looks. */
    fun hearArrived(news: Map<String, Any?>?) {
        notices.cancel(ARRIVED_NOTICE)
        if (news == null) {
            return jobs.cancel(JOB_ARRIVED)
        }

        val words = PersistableBundle().apply { listOf("title", "detail", "kind").forEach { putString(it, news[it] as String) } }
        orderArrived(words, (news["at"] as Number).toLong())
    }

    private fun orderArrived(words: PersistableBundle, at: Long) {
        val order = JobInfo.Builder(JOB_ARRIVED, ComponentName(app, TitlesJob::class.java))
            .setPersisted(true)
            .setMinimumLatency(findDelay(at))
            .setExtras(words)
        jobs.schedule(order.build())
    }

    /** In the line for downloads, which makes no sound. Whoever wants none of it turns that off, or all of the app's. */
    private fun show(words: PersistableBundle) {
        val notice = newTitlesNotice(app, words.getString("kind").orEmpty())
            .setContentTitle(words.getString("title"))
            .setContentText(words.getString("detail"))
            .setAutoCancel(true)
        notices.notify(ARRIVED_NOTICE, notice.build())
    }
}
