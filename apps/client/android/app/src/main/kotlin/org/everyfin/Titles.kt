package org.everyfin

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

private const val TAG = "Titles"
private const val JOB = 1

/** To tell servers what they have missed: at once with the first network, and then again and again. */
private const val JOB_TO_TELL = 2
private const val JOB_TO_TELL_LATER = 3
private val JOBS_TO_TELL = listOf(JOB_TO_TELL, JOB_TO_TELL_LATER)
private const val JOB_UNASKED = 4
private const val QUESTION = 7
private const val CHANNEL = "titles"
const val TITLES_NOTICE = 2001
private const val UNASKED_NOTICE = 2002

/** What the page is opened with from the notice. */
private const val OPEN = "titles"

/** How long the program stays for titles that only wait, or until Dart has begun and says how it stands. */
const val TITLES_PATIENCE_MS = 60_000L

/**
 * How long a line stays that nothing renews. Before Android 14 it does not go with a job: when somebody swipes the app away, Android
 * ends a program that has only an ordinary one, and nobody is left to take the line back.
 */
private const val NOTICE_MS = 2 * 60_000L

/** How much longer each time it is until a server is tried again that did not answer although there was a network. */
private const val TELL_AGAIN_MS = 10 * 60_000L

/** What Dart says of both kinds, see `TitleKeeping.tell` there. */
data class AllTitlesNews(val asked: TitlesNews?, val unasked: TitlesNews?) {
    companion object {
        fun read(said: Map<String, Map<String, Any?>?>) =
            AllTitlesNews(asked = said["asked"]?.let(TitlesNews::read), unasked = said["unasked"]?.let(TitlesNews::read))
    }
}

/** What is on its way, as `DownloadNews` in Dart says it. */
data class TitlesNews(
    val title: String,
    val detail: String?,
    val kind: String,
    val pause: String?,
    val percent: Int?,
    val isRunning: Boolean,
    val mayCost: Boolean,
) {
    /** For the first moment of a program that Android begins for it. */
    fun keep() = PersistableBundle().apply {
        putString("title", title)
        putString("kind", kind)
        putString("pause", pause)
    }

    companion object {
        fun read(said: Map<String, Any?>) = TitlesNews(
            title = said["title"] as String,
            detail = said["detail"] as String?,
            kind = said["kind"] as String,
            pause = said["pause"] as String?,
            percent = (said["share"] as Double?)?.let { (it * 100).toInt().coerceIn(0, 100) },
            isRunning = said["isRunning"] as Boolean,
            mayCost = said["mayCost"] as Boolean,
        )

        fun recall(kept: PersistableBundle): TitlesNews {
            val kind = kept.getString("kind").orEmpty()
            return TitlesNews(kept.getString("title") ?: kind, null, kind, kept.getString("pause"), null, isRunning = true, mayCost = false)
        }
    }
}

/** What Android was told before, of which it has one at a time. */
data class TitlesOrder(val mayCost: Boolean, val isByHand: Boolean)

/**
 * What to tell Android now, or null when it knows all it needs. Telling it once more ends what runs, so that is only done for another
 * network, or where a job that somebody has started takes the place of one that waits. Only while they look may there be such a one.
 *
 * Each time that nothing came of a job, Android waits twice as long before the next, up to five hours. It [isLate] when Dart fetches
 * already and Android still waits. Then the same job is told anew, which begins at once.
 */
fun nextOrder(known: TitlesOrder?, mayCost: Boolean, isRunning: Boolean, canBeByHand: Boolean, isLate: Boolean) = when {
    known == null || known.mayCost != mayCost -> TitlesOrder(mayCost, canBeByHand)
    isRunning -> null
    canBeByHand && (isLate || !known.isByHand) -> TitlesOrder(mayCost, isByHand = true)
    isLate && !known.isByHand -> known
    else -> null
}

/** For as soon as there is a network, also after a restart of the phone. */
fun newTitlesJob(app: Context, id: Int, mayCost: Boolean): JobInfo.Builder =
    JobInfo.Builder(id, ComponentName(app, TitlesJob::class.java)).setPersisted(true).apply {
        if (Build.VERSION.SDK_INT >= 28) {
            // A server at home is there also where the internet is not, and behind a VPN.
            val way = NetworkRequest.Builder().removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            if (!mayCost) {
                way.addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }
            setRequiredNetwork(way.build())
        } else {
            setRequiredNetworkType(if (mayCost) JobInfo.NETWORK_TYPE_ANY else JobInfo.NETWORK_TYPE_UNMETERED)
        }
    }

/** What leads to the titles on this phone. Makes no sound. */
@Suppress("DEPRECATION") // Before Android 8 there were no channels.
fun newTitlesNotice(app: Context, kind: String): Notification.Builder {
    val open = Intent(app, MainActivity::class.java).setAction(OPEN)
    val page = PendingIntent.getActivity(app, 0, open, PendingIntent.FLAG_IMMUTABLE)
    val builder = if (Build.VERSION.SDK_INT >= 26) {
        // Android takes none without a name.
        val name = kind.ifEmpty { app.applicationInfo.loadLabel(app.packageManager) }
        val channel = NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_LOW)
        app.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        Notification.Builder(app, CHANNEL)
    } else {
        Notification.Builder(app).setPriority(Notification.PRIORITY_LOW)
    }
    return builder.setSmallIcon(R.drawable.notice).setContentIntent(page)
}

/**
 * Titles that are on their way to this phone. Dart fetches them. This keeps the program for that when there is no page, begins it again
 * for the rest, and shows how far it is. There is one per process of a phone.
 *
 * For what somebody pressed for, that is a job which somebody has started, from Android 14 on. It may take as long as it takes, and
 * Android begins it again by itself, also after a restart of the phone. Before that it is a service in front, and beside it an ordinary
 * job that brings the program back once there is a network again.
 *
 * What the app fetches by itself has no more than an ordinary job on every Android. That ends after some minutes, and Android decides
 * when it goes on. Without that job it only comes while somebody looks.
 */
class Titles private constructor(private val app: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val jobs = app.getSystemService(JobScheduler::class.java)
    private val notices = app.getSystemService(NotificationManager::class.java)
    private val hasJobsByHand = Build.VERSION.SDK_INT >= 34
    private var program: Program? = null
    private var channel: MethodChannel? = null
    private var disk: TitlesDisk? = null
    private val asked = Errand(JOB, TITLES_NOTICE, isAsked = true)
    private val unasked = Errand(JOB_UNASKED, UNASKED_NOTICE, isAsked = false)
    private val errands = listOf(asked, unasked)
    private val nights = Nights(app, begin = ::beginNight, onEnd = ::endNight)

    /** For what somebody pressed for. */
    private var service: TitlesService? = null

    /** Whether somebody has pressed the notice, from before Dart has asked. */
    private var isAskedFor = false

    /** Whether somebody has the app in front of them. */
    private var isSeen = false
    private var isHeard = false

    /** Android has a network, and Dart tells servers what somebody did without them. */
    private var telling: Pair<TitlesJob, JobParameters>? = null
    private val giveUpTelling = Runnable { hearWaiting(isWaiting = true) }

    /** Whether the program has to stay. */
    val isBusy get() = telling != null || nights.isBusy || errands.any { it.isFetching }

    /** What Android is told of what somebody pressed for, or of what comes by itself. */
    private inner class Errand(val id: Int, val notice: Int, val isAsked: Boolean) {
        var news: TitlesNews? = null

        /** Whether Dart has said that nothing is left. A program that Android has begun may end before it could say anything. */
        var isOver = false
        var job: Pair<TitlesJob, JobParameters>? = null

        /** Whether Android was told of the job since the last one ended, so that it begins it as soon as it can. */
        var isOrdered = false
        val giveUp = Runnable { release(this, isMissing = !isOver) }

        /** Whether something is on its way that the program has to stay for. */
        val isFetching get() = job != null || (isAsked && service != null)

        /** What to show before Dart has said anything as well. */
        val shown get() = news ?: job?.let { (_, params) -> TitlesNews.recall(params.extras) }
    }

    fun take(program: Program, messenger: BinaryMessenger) {
        this.program = program
        channel = MethodChannel(messenger, "client/titles").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "tell" -> hear(AllTitlesNews.read(call.arguments()!!))
                    "ask" -> ask()
                    "waiting" -> hearWaiting(call.arguments()!!)
                    "night" -> nights.hear(call.arguments<Map<String, Any?>>()?.let(NightNews::read))
                    "arrived" -> nights.hearArrived(call.arguments())
                    "begin" -> {
                        isHeard = true
                        hold()
                        return@setMethodCallHandler result.success(isAskedFor.also { isAskedFor = false })
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
        }
        disk = TitlesDisk(app, messenger) { channel?.invokeMethod("places", null) }
    }

    /** The program is over. What is left to come it begins again for. */
    fun leave() {
        program = null
        channel = null
        isHeard = false
        disk?.close()
        disk = null
        errands.forEach { main.removeCallbacks(it.giveUp) }
    }

    /** The page may have been opened by the notice. */
    fun open(page: Intent) {
        if (page.action != OPEN || page.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) {
            return
        }

        if (isHeard) channel?.invokeMethod("open", null) else isAskedFor = true
    }

    /** Somebody has the app in front of them, or not any more. */
    fun onSight(isSeen: Boolean) {
        this.isSeen = isSeen
        hold()
    }

    /** Has what comes by itself wait while there is no time for it, and what came of a night while there is no power either. */
    private fun hold() {
        val held = mapOf("unasked" to (!isSeen && unasked.job == null), "unseen" to (!isSeen && !nights.isBusy))
        channel?.invokeMethod("hold", held)
    }

    /** From Android 13 on. Whatever they say, titles come. */
    private fun ask() {
        if (Build.VERSION.SDK_INT >= 33) {
            program?.front?.page?.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), QUESTION)
        }
    }

    private fun hear(now: AllTitlesNews) {
        asked.news = now.asked
        unasked.news = now.unasked
        // What is over goes last, or nothing would keep the program for the rest.
        errands.sortedBy { it.news == null }.forEach(::follow)
        show()
    }

    private fun follow(errand: Errand) {
        val wasOver = errand.isOver
        val now = errand.news
        errand.isOver = now == null
        if (now == null) {
            if (!wasOver) {
                jobs.cancel(errand.id)
                release(errand, isMissing = false)
            }
            return
        }

        order(errand, now)
        if (now.isRunning) {
            main.removeCallbacks(errand.giveUp)
            if (errand.isAsked) {
                stand()
            }
        } else if (errand.isFetching && !main.hasCallbacks(errand.giveUp)) {
            main.postDelayed(errand.giveUp, TITLES_PATIENCE_MS)
        }
    }

    /** Dart has tried, or somebody has just done something else that a server [isWaiting] for. Any network will do for so little. */
    private fun hearWaiting(isWaiting: Boolean) {
        val (job, params) = telling ?: (null to null)
        if (job != null && params != null) {
            val comesAgain = stopTelling(params, isWaiting)
            job.jobFinished(params, comesAgain)
        } else if (!isWaiting) {
            JOBS_TO_TELL.forEach(jobs::cancel)
        } else if (JOBS_TO_TELL.all { jobs.getPendingJob(it) == null }) {
            tellAtOnce()
        }
    }

    /** An ordinary job may be kept for hours until the phone is on Wi-Fi or charges. */
    private fun tellAtOnce() {
        if (Build.VERSION.SDK_INT >= 31) {
            jobs.schedule(newTitlesJob(app, JOB_TO_TELL, mayCost = true).setExpedited(true).build())
        } else {
            tellLater(delay = 0)
        }
    }

    private fun tellLater(delay: Long) {
        val order = newTitlesJob(app, JOB_TO_TELL_LATER, mayCost = true)
            .setMinimumLatency(delay)
            .setBackoffCriteria(TELL_AGAIN_MS, JobInfo.BACKOFF_POLICY_LINEAR)
        jobs.schedule(order.build())
    }

    /**
     * Returns whether Android is to begin this same job again. Not one that was to come at once: after a restart of the phone Android 16
     * cannot read one that has been tried before, and forgets it.
     */
    private fun stopTelling(params: JobParameters, isWaiting: Boolean): Boolean {
        main.removeCallbacks(giveUpTelling)
        telling = null
        val isFirst = params.jobId == JOB_TO_TELL
        if (isFirst && isWaiting) {
            tellLater(TELL_AGAIN_MS)
        }
        Outside.of(app).onTitles()
        return isWaiting && !isFirst
    }

    private fun order(errand: Errand, now: TitlesNews) {
        val known = jobs.getPendingJob(errand.id)?.let {
            TitlesOrder(it.extras.getBoolean("mayCost"), isByHand = hasJobsByHand && it.isUserInitiated)
        }
        fun orderAs(isByHand: Boolean): Boolean {
            val isLate = now.isRunning && !errand.isOrdered && (errand.isAsked || isSeen)
            val next = nextOrder(known, now.mayCost, isRunning = errand.job != null, isByHand, isLate) ?: return true
            val isTaken = jobs.schedule(build(errand, now, next)) == JobScheduler.RESULT_SUCCESS
            errand.isOrdered = errand.isOrdered || isTaken
            return isTaken
        }
        val canBeByHand = errand.isAsked && hasJobsByHand && program?.front?.page != null
        if (!orderAs(canBeByHand) && canBeByHand) {
            // Nobody looks any more, although the page is still there.
            orderAs(isByHand = false)
        }
    }

    private fun build(errand: Errand, now: TitlesNews, order: TitlesOrder): JobInfo = newTitlesJob(app, errand.id, order.mayCost)
        .setExtras(now.keep().apply { putBoolean("mayCost", order.mayCost) })
        .apply {
            if (hasJobsByHand && order.isByHand) {
                setUserInitiated(true)
            }
        }
        .build()

    /** Before Android 14 the service has to begin while somebody looks. From there on it may not begin at all, see the manifest. */
    private fun stand() {
        if (hasJobsByHand || service != null) {
            return
        }

        val intent = Intent(app, TitlesService::class.java)
        try {
            if (Build.VERSION.SDK_INT >= 26) app.startForegroundService(intent) else app.startService(intent)
        } catch (why: IllegalStateException) {
            Log.w(TAG, "The job has to do without the service", why)
        }
    }

    /** Lets the program go, unless it is there for something else. Android begins it again when something [isMissing]. */
    private fun release(errand: Errand, isMissing: Boolean) {
        main.removeCallbacks(errand.giveUp)
        val (job, params) = errand.job ?: (null to null)
        errand.job = null
        errand.isOrdered = false
        job?.jobFinished(params, isMissing)
        if (errand.isAsked) {
            service?.end()
            service = null
        }
        onLess(errand)
    }

    private fun onLess(errand: Errand) {
        if (!errand.isFetching) {
            hold()
            notices.cancel(errand.notice)
            show()
            Outside.of(app).onTitles()
        }
    }

    /** One line is enough. Android wants one for what somebody pressed for. */
    private fun show() {
        if (asked.isFetching && unasked.isFetching) {
            notices.cancel(UNASKED_NOTICE)
        }
        val errand = errands.firstOrNull { it.isFetching } ?: return
        val now = errand.shown ?: return
        val (job, params) = errand.job ?: (null to null)
        if (Build.VERSION.SDK_INT >= 34 && job != null && params != null) {
            // It goes with the job, however that ends.
            job.setNotification(params, errand.notice, draw(now), JobService.JOB_END_NOTIFICATION_POLICY_REMOVE)
        } else {
            val isWithService = errand.isAsked && service != null
            notices.notify(errand.notice, if (isWithService) draw(now) else draw(now, lastsMs = NOTICE_MS))
        }
    }

    fun restoreClocks() = nights.restoreClocks()

    fun onTime(id: Int, at: Long) = nights.onTime(id, at)

    /** Android has a network for it. Returns whether it goes on after this. */
    fun onJob(job: TitlesJob, params: JobParameters): Boolean {
        if (nights.owns(params)) {
            return nights.onJob(job, params)
        }

        val errand = errands.find { it.id == params.jobId }
        if (errand == null) {
            onJobToTell(job, params)
        } else {
            errand.job = job to params
            hold()
            show()
            begin(errand)
        }
        return true
    }

    private fun onJobToTell(job: TitlesJob, params: JobParameters) {
        telling = job to params
        main.postDelayed(giveUpTelling, TITLES_PATIENCE_MS)
        wake()
    }

    private fun beginNight() {
        hold()
        wake()
    }

    private fun endNight() {
        hold()
        Outside.of(app).onTitles()
    }

    /** Dart tells and asks everything by itself when it begins. */
    private fun wake() {
        val isThere = program != null
        Program.begin(app, emptyList(), isComingBack = false)
        if (isThere) {
            channel?.invokeMethod("wake", null)
        }
    }

    /** Returns whether something is left. */
    fun onJobEnd(params: JobParameters): Boolean {
        if (nights.owns(params)) {
            return nights.onJobEnd(params)
        }

        val errand = errands.find { it.id == params.jobId } ?: return stopTelling(params, isWaiting = true)
        errand.job = null
        errand.isOrdered = false
        onLess(errand)
        return !errand.isOver
    }

    fun onService(service: TitlesService) {
        this.service = service
        // All of it may have come before Android had the service there.
        if (asked.isOver) release(asked, isMissing = false) else begin(asked)
    }

    fun onServiceEnd() {
        service = null
        Outside.of(app).onTitles()
    }

    fun drawNow() = draw(asked.news)

    /** Dart goes on by itself once it has begun. One that is there already may wait for its next try. */
    private fun begin(errand: Errand) {
        val isThere = program != null
        Program.begin(app, emptyList(), isComingBack = false)
        if (isThere) {
            channel?.invokeMethod("go", null)
        }
        if (errand.news?.isRunning != true) {
            main.postDelayed(errand.giveUp, TITLES_PATIENCE_MS)
        }
    }

    fun pause() {
        channel?.invokeMethod("pause", null)
    }

    /** Zero [lastsMs] is for as long as it is wanted. */
    private fun draw(now: TitlesNews?, lastsMs: Long = 0): Notification {
        val builder = newTitlesNotice(app, now?.kind.orEmpty())
            .setContentTitle(now?.title)
            .setContentText(now?.detail)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setProgress(100, now?.percent ?: 0, now?.percent == null)
        now?.pause?.let {
            val pause = PendingIntent.getBroadcast(app, 0, Intent(app, TitlesPause::class.java), PendingIntent.FLAG_IMMUTABLE)
            builder.addAction(Notification.Action.Builder(null, it, pause).build())
        }
        if (Build.VERSION.SDK_INT >= 26) {
            builder.setTimeoutAfter(lastsMs)
        }
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    companion object {
        private var now: Titles? = null

        fun of(context: Context) = now ?: Titles(context.applicationContext).also { now = it }
    }
}
