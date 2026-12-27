package org.everyfin.cast

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.mediarouter.media.MediaRouteSelector
import androidx.mediarouter.media.MediaRouter
import com.google.android.gms.cast.Cast
import com.google.android.gms.cast.CastDevice
import com.google.android.gms.cast.framework.CastContext
import com.google.android.gms.cast.framework.CastSession
import com.google.android.gms.cast.framework.SessionManagerListener
import java.io.IOException
import java.util.concurrent.Executors

private const val TAG = "Google"

/** What tells Google how casting went. The manifest has them switched off, and Android remembers what is said here. */
private val TELLING = listOf(
    "backends.TransportBackendDiscovery",
    "scheduling.jobscheduling.JobInfoSchedulerService",
    "scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver",
).map { "com.google.android.datatransport.runtime.$it" }

/** A device on which Google has found our page to be known. */
data class Found(
    val id: String,
    val name: String,
    val model: String,
    val address: String?,
    val port: Int,
    val hasPicture: Boolean,
)

/** How loud a device is, from 0 to 1. */
data class Loudness(val level: Double, val isMuted: Boolean)

/** Our page on a device, with somebody at this end. The loudness is null as long as nobody knows it. */
data class Begun(val wasThere: Boolean, val loudness: Loudness?)

/** Hears what becomes of the session that was asked for last. */
interface Onlooker {
    fun onSaid(namespace: String, words: String)

    fun onLoudness(loudness: Loudness)

    /** By the words of `CastChange` in Dart. */
    fun onChange(change: String)
}

/**
 * Google's code for casting, awake. Whoever makes this loads it, so nobody does before somebody has opened the list of devices.
 * All of it is for the main thread. Our own [page] is the only one that it ever leads to, and is heard in its [namespaces].
 */
class Google(
    private val app: Context,
    page: String,
    private val namespaces: List<String>,
    private val onlooker: Onlooker,
) {
    private val main = Handler(Looper.getMainLooper())
    private val searches = mutableSetOf<Search>()
    private var cast: CastContext? = null
    private var isClosed = false

    /** Those that wait until Google's code is there, or known not to be. */
    private var waiting: MutableList<(CastContext?) -> Unit>? = null

    private val sessions = Sessions<CastSession>(
        isFree = { cast?.sessionManager?.currentSession == null },
        end = { withPage -> cast?.sessionManager?.endCurrentSession(withPage) },
        later = { delay, work -> main.postDelayed(work, delay) },
        tell = onlooker::onChange,
    )

    init {
        Options.page = page
        TELLING.forEach { allow(it, isAllowed = true) }
    }

    /** Has [use] know Google's code, or null where that does not get anywhere on this phone. */
    private fun wake(use: (CastContext?) -> Unit) {
        cast?.let { return use(it) }
        waiting?.let {
            it += use
            return
        }

        waiting = mutableListOf(use)
        val worker = Executors.newSingleThreadExecutor()
        CastContext.getSharedInstance(app, worker).addOnCompleteListener { task ->
            worker.shutdown()
            when {
                isClosed -> Unit
                task.isSuccessful ->
                    cast = task.result.also { it.sessionManager.addSessionManagerListener(listener, CastSession::class.java) }
                else -> Log.w(TAG, "Google does not cast from here: ${task.exception}")
            }
            waiting.orEmpty().toList().also { waiting = null }.forEach { it(cast) }
        }
    }

    /** Has [tell] know all devices that there are by now, and once more with each change, until what this returns is called. */
    fun search(tell: (List<Found>) -> Unit): () -> Unit {
        val search = Search { tell(it.mapNotNull { route -> read(route) }) }
        searches += search
        wake { search.begin(it) }
        return search::end
    }

    /** Says whether Google has found the device with this [id] before [limitMs] are over. */
    fun find(id: String, limitMs: Long, done: (Boolean) -> Unit) {
        var answer: ((Boolean) -> Unit)? = done
        var search: Search? = null
        fun close(isFound: Boolean) {
            search?.end()
            answer?.also { answer = null }?.invoke(isFound)
        }
        wake { cast ->
            if (cast == null || answer == null) close(false) else search = seek(cast, id) { close(true) }
        }
        main.postDelayed({ close(false) }, limitMs)
    }

    /** Has [use] know the way to the device with this [id], once and as soon as Google has found that. */
    private fun seek(cast: CastContext, id: String, use: (MediaRouter.RouteInfo) -> Unit): Search {
        lateinit var search: Search
        search = Search { routes ->
            routes.firstOrNull { read(it)?.id == id }?.let {
                search.end()
                use(it)
            }
        }
        searches += search
        search.begin(cast)
        return search
    }

    /**
     * Gets to our page on the device with this [id], and has it put there if it is not. Null when that has come to nothing after
     * [limitMs]. Google forgets every device once nobody looks for any, so this looks for it first.
     */
    fun start(id: String, limitMs: Long, done: (Begun?) -> Unit) = wake { cast ->
        if (cast == null) {
            return@wake done(null)
        }

        val router = MediaRouter.getInstance(app)
        var search: Search? = null
        sessions.want(
            id,
            limitMs,
            reach = { search = seek(cast, id, router::selectRoute) },
            // Any other reason than this ends what is on there, whoever has it on.
            giveUp = { router.unselect(MediaRouter.UNSELECT_REASON_DISCONNECTED) },
        ) { wasThere ->
            search?.end()
            val session = sessions.current
            if (wasThere == null || session == null) {
                return@want done(null)
            }

            listen(session)
            session.addCastListener(object : Cast.Listener() {
                override fun onVolumeChanged() {
                    if (session === sessions.current) {
                        read(session)?.let(onlooker::onLoudness)
                    }
                }
            })
            done(Begun(wasThere, read(session)))
        }
    }

    fun say(namespace: String, words: String, done: (Boolean) -> Unit) {
        val sent = sessions.current?.sendMessage(namespace, words) ?: return done(false)
        sent.setResultCallback { done(it.isSuccess) }
    }

    fun setVolume(level: Double): Boolean = ask { it.volume = level }

    fun setMuted(isMuted: Boolean): Boolean = ask { it.isMute = isMuted }

    private fun ask(work: (CastSession) -> Unit): Boolean = try {
        sessions.current?.also(work) != null
    } catch (no: IOException) {
        Log.w(TAG, "The device does not hear it: $no")
        false
    } catch (no: IllegalStateException) {
        Log.w(TAG, "The device does not hear it now: $no")
        false
    }

    /** Ends our page with whatever it has on. */
    fun end(done: (Boolean) -> Unit) = sessions.stop(done)

    /** Lets go of the device with a goodbye. What plays there plays on. */
    fun leave() = sessions.leave()

    /** Nobody wants any of it any more. What Google's code would do later by itself, it does not do then. */
    fun quit() {
        close()
        TELLING.forEach { allow(it, isAllowed = false) }
    }

    fun close() {
        isClosed = true
        searches.toList().forEach(Search::end)
        leave()
        cast?.sessionManager?.removeSessionManagerListener(listener, CastSession::class.java)
        cast = null
    }

    private fun allow(part: String, isAllowed: Boolean) {
        val name = ComponentName(app.packageName, part)
        val state =
            if (isAllowed) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
        if (app.packageManager.getComponentEnabledSetting(name) != state) {
            app.packageManager.setComponentEnabledSetting(name, state, PackageManager.DONT_KILL_APP)
        }
    }

    private fun read(route: MediaRouter.RouteInfo): Found? = CastDevice.getFromBundle(route.extras)?.let {
        Found(
            id = it.deviceId,
            name = it.friendlyName.orEmpty(),
            model = it.modelName.orEmpty(),
            address = it.inetAddress?.hostAddress,
            port = it.servicePort,
            hasPicture = it.hasCapability(CastDevice.CAPABILITY_VIDEO_OUT),
        )
    }

    /** Has Google look for as long as somebody wants to know, and tells of the routes that are for our page. */
    private inner class Search(private val tell: (List<MediaRouter.RouteInfo>) -> Unit) : MediaRouter.Callback() {
        private var selector: MediaRouteSelector? = null

        fun begin(cast: CastContext?) {
            val selector = cast?.mergedSelector
            if (selector == null || this !in searches) {
                return
            }

            this.selector = selector
            MediaRouter.getInstance(app).addCallback(selector, this, MediaRouter.CALLBACK_FLAG_PERFORM_ACTIVE_SCAN)
            report()
        }

        fun end() {
            searches -= this
            if (selector != null) {
                selector = null
                MediaRouter.getInstance(app).removeCallback(this)
            }
        }

        private fun report() {
            val selector = selector ?: return
            tell(MediaRouter.getInstance(app).routes.filter { it.matchesSelector(selector) })
        }

        override fun onRouteAdded(router: MediaRouter, route: MediaRouter.RouteInfo) = report()

        override fun onRouteChanged(router: MediaRouter, route: MediaRouter.RouteInfo) = report()

        override fun onRouteRemoved(router: MediaRouter, route: MediaRouter.RouteInfo) = report()
    }

    private val listener = object : SessionManagerListener<CastSession> {
        override fun onSessionStarting(session: CastSession) = Unit

        override fun onSessionStarted(session: CastSession, id: String) = sessions.onStarted(
            session,
            session.castDevice?.deviceId,
            wasThere = session.applicationConnectionResult?.wasLaunched == false,
        )

        override fun onSessionStartFailed(session: CastSession, code: Int) {
            Log.w(TAG, "Google does not get there: $code")
            sessions.onStartFailed()
        }

        override fun onSessionSuspended(session: CastSession, why: Int) = sessions.onSuspended(session)

        override fun onSessionResuming(session: CastSession, id: String) = Unit

        override fun onSessionResumed(session: CastSession, wasSuspended: Boolean) {
            listen(session)
            sessions.onResumed(session)
        }

        override fun onSessionResumeFailed(session: CastSession, code: Int) = sessions.onEnded(session, "lost")

        override fun onSessionEnding(session: CastSession) = Unit

        override fun onSessionEnded(session: CastSession, code: Int) {
            Log.i(TAG, "The session is over: $code")
            sessions.onEnded(session, describeEnd(code))
        }
    }

    private fun listen(session: CastSession) = namespaces.forEach {
        try {
            session.setMessageReceivedCallbacks(it) { _, namespace, words ->
                if (session === sessions.current) {
                    onlooker.onSaid(namespace, words)
                }
            }
        } catch (no: IOException) {
            Log.w(TAG, "The page is not heard: $no")
        }
    }

    private fun read(session: CastSession) = try {
        Loudness(session.volume, session.isMute)
    } catch (no: IllegalStateException) {
        Log.w(TAG, "The device does not say how loud it is: $no")
        null
    }
}
