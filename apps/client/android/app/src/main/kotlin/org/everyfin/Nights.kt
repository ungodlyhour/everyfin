package org.everyfin

import android.app.AlarmManager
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

/** The least that Android allows. */
private const val CLOCK_WINDOW_MS = 10 * 60_000L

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

/** How long a job has to wait. Before Android 10 there may be none without any condition, so it is told of no wait as well. */
fun findWait(at: Long, now: Long) = (at - now).coerceAtLeast(0)

/** A clock may already be on its way when its job begins. Android can still have that job while it hears that it ended. */
class NightClocks(private val tell: (Int, Long?) -> Unit) {
    private val stopped = mutableSetOf<Int>()

    fun set(id: Int, at: Long, now: Long) {
        if (at > now) {
            stopped.remove(id)
            tell(id, at)
        } else {
            stop(id)
        }
    }

    fun stop(id: Int) {
        stopped.add(id)
        tell(id, null)
    }

    fun take(id: Int, at: Long, kept: Long, now: Long) = at == kept && at in 1..now && stopped.add(id)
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
 *
 * Android may leave a job that has waited for its time alone for more than an hour, until something else happens on the phone. One that
 * has nothing to wait for when it is told begins at once. So a clock tells the same job anew at its time.
 */
class Nights(private val app: Context, private val begin: () -> Unit, private val onEnd: () -> Unit) {
    private val jobs = app.getSystemService(JobScheduler::class.java)
    private val alarms = app.getSystemService(AlarmManager::class.java)
    private val clocks = NightClocks { id, at ->
        val intent = TitlesClock.newIntent(app, id, at ?: 0)
        if (at == null) alarms.cancel(intent) else alarms.setWindow(AlarmManager.RTC_WAKEUP, at, CLOCK_WINDOW_MS, intent)
    }
    private val notices = app.getSystemService(NotificationManager::class.java)
    private var job: Pair<TitlesJob, JobParameters>? = null
    private val patience = Handler(Looper.getMainLooper()) {
        finish(isMissing = true)
        onEnd()
        true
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
            if (!wasBusy) cancel(JOB_NIGHT)
        } else {
            val known = jobs.getPendingJob(JOB_NIGHT)?.let { NightOrder.recall(it.extras) }
            nextNight(known, now, isBusy)?.let(::order)
        }
        if (now?.isRunning == true) {
            patience.removeMessages(JOB_NIGHT)
        } else if (isBusy && !patience.hasMessages(JOB_NIGHT)) {
            patience.sendEmptyMessageDelayed(JOB_NIGHT, TITLES_PATIENCE_MS)
        }
        if (wasBusy && !isBusy) {
            onEnd()
        }
    }

    private fun order(next: NightOrder) {
        val order = newTitlesJob(app, JOB_NIGHT, next.mayCost).setRequiresCharging(true).setExtras(next.keep())
        schedule(order, next.at)
    }

    private fun schedule(order: JobInfo.Builder, at: Long) {
        val now = System.currentTimeMillis()
        val job = order.setMinimumLatency(findWait(at, now)).build()
        if (jobs.schedule(job) == JobScheduler.RESULT_SUCCESS) clocks.set(job.id, at, now)
    }

    private fun cancel(id: Int) {
        jobs.cancel(id)
        clocks.stop(id)
    }

    /** Android keeps the jobs across a restart, but loses the clocks. An older version had only the jobs. */
    fun restoreClocks() {
        val now = System.currentTimeMillis()
        for (id in listOf(JOB_NIGHT, JOB_ARRIVED)) {
            val kept = jobs.getPendingJob(id)?.extras ?: continue
            clocks.set(id, kept.getLong("at"), now)
        }
    }

    /** Android has not begun it by itself. Telling a job anew ends it where it runs already. */
    fun onTime(id: Int, at: Long) {
        val kept = jobs.getPendingJob(id)?.extras ?: return
        if (!clocks.take(id, at, kept.getLong("at"), System.currentTimeMillis())) return
        if (id == JOB_ARRIVED) {
            cancel(id)
            say(kept)
        } else if (id == JOB_NIGHT && !isBusy) {
            order(NightOrder.recall(kept).copy(at = 0))
        }
    }

    /** Android tries it again later when something [isMissing]. */
    private fun finish(isMissing: Boolean) {
        patience.removeMessages(JOB_NIGHT)
        val (job, params) = job ?: return
        this.job = null
        job.jobFinished(params, isMissing)
    }

    /** Returns whether it goes on after this. */
    fun onJob(job: TitlesJob, params: JobParameters): Boolean {
        val kept = jobs.getPendingJob(params.jobId)?.extras ?: return false
        if (NightOrder.recall(kept) != NightOrder.recall(params.extras)) return false
        clocks.stop(params.jobId)
        if (params.jobId == JOB_ARRIVED) {
            say(kept)
            return false
        }

        this.job = job to params
        patience.sendEmptyMessageDelayed(JOB_NIGHT, TITLES_PATIENCE_MS)
        begin()
        return true
    }

    /** There is no power or no network any more, or Android wants the room for others. Returns whether something is left. */
    fun onJobEnd(params: JobParameters): Boolean {
        if (params.jobId != JOB_NIGHT) {
            return false
        }

        val isMissing = isBusy
        patience.removeMessages(JOB_NIGHT)
        job = null
        onEnd()
        return isMissing
    }

    /** What has come while nobody looked, and when to say so. Null once somebody looks. */
    fun hearArrived(news: Map<String, Any?>?) {
        notices.cancel(ARRIVED_NOTICE)
        if (news == null) {
            return cancel(JOB_ARRIVED)
        }

        val words = PersistableBundle().apply { listOf("title", "detail", "kind").forEach { putString(it, news[it] as String) } }
        orderArrived(words, (news["at"] as Number).toLong())
    }

    private fun orderArrived(words: PersistableBundle, at: Long) {
        val order = JobInfo.Builder(JOB_ARRIVED, ComponentName(app, TitlesJob::class.java))
            .setPersisted(true)
            .setExtras(words.apply { putLong("at", at) })
        schedule(order, at)
    }

    private fun say(words: PersistableBundle) {
        val morning = findMorning(Calendar.getInstance())
        if (morning == null) show(words) else orderArrived(words, morning)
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
