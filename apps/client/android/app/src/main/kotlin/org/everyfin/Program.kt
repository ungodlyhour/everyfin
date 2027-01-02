package org.everyfin

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.WindowManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineGroup
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint

/** Where the app has always kept which decoders show nothing. It was the page that did so. */
private const val PREFERENCES = "MainActivity"

/** Why the process before this one gave up, see [Program.beginAnew]. */
private const val MISSED = "missed"

/**
 * Everything that needs no page: the app itself in its engine, the players, the sound, and what others are told about them. There
 * is one per process. A page borrows the engine and brings the window.
 */
class Program private constructor(
    private val app: Context,
    flags: List<String> = emptyList(),
    isComingBack: Boolean = false,
    /** What Dart begins with when nobody will ever see a page of it. */
    private val work: String? = null,
) {
    private val kind = findKind(app)
    private val isInHand = kind != Kind.TV
    val front = Front(app)
    val picture = Picture()
    val engine: FlutterEngine = FlutterEngineGroup(app, (findEngineFlags(Build.MANUFACTURER) + flags).toTypedArray())
        .createAndRunEngine(
            FlutterEngineGroup.Options(app).setAutomaticallyRegisterPlugins(false).setDartEntrypointArgs(listOfNotNull(kind.word, "car".takeIf { app.isCarApp }))
                .setDartEntrypoint(findStart(work)),
        )
    private val messenger = engine.dartExecutor.binaryMessenger

    /** Every page borrows the same engine, and whether that has ever drawn belongs to it. */
    val sight = SightWatch(messenger).also(engine.renderer::addIsDisplayingFlutterUiListener)
    val gamepads = Gamepads(app, messenger)
    private val sound = Sound(app, messenger)
    private val controls = if (isInHand) null else Controls(app, messenger)

    /** Null on a TV. */
    private val outside = if (isInHand) Outside.of(app) else null

    /** Null on a TV. */
    private val titles = if (isInHand) Titles.of(app) else null

    /** Null on everything but a TV, and on one without a start page that apps have something on. */
    private val startPage = if (!isInHand && hasStartPage(app)) StartPage.of(app) else null
    private val notes = findNotes(app)
    private val blind = BlindDecoders(notes)
    private val receiver = findReceiver(app)
    private val abilities = Abilities(app, front, messenger, blind, receiver, isInHand)
    private val screen = DeviceScreen(app, front, isInHand)
    private val videos = Videos(app, front, screen, picture, blind, receiver, messenger)
    private val installer = Installer(app, front, messenger)
    private val links = Links(messenger)
    private val castSearch = CastSearch(app, messenger)

    /** Null on a TV. */
    private val sibling = if (isInHand) Sibling(app, front, messenger) else null
    private val voiceInput = VoiceInput(app, front, messenger)

    /** Null on a TV. A car says itself whether it is parked, and a phone that brings the app to one has to find that out. */
    private val car: CarNews? = when {
        front.isInCar -> CarWatch(app, messenger) { videos.maySee = it }
        isInHand -> CarScreen(app, front, messenger, onPlace = { hand?.onChange() }) { videos.maySee = it }
        else -> null
    }

    /** Null on a TV. */
    val hand = if (isInHand) Hand(app, front, picture, engine.renderer, messenger) else null

    private var isInFront = false

    /** Whether Dart is putting away what is on, see [beginAnew]. */
    private var isEnding = false
    private var isBackAgain = false

    init {
        val missed = if (work == null) takeMissed() else null
        Device(app, front, AppIcons(app, front), car, isComingBack || missed != null, missed).answerOn(messenger)
        if (!isInHand) {
            // Not every box at a TV says that it is one, and those that do not have their theme from a tablet.
            front.want("room") { it.window.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN) }
        }
        outside?.take(this, messenger)
        titles?.take(this, messenger)
        startPage?.take(messenger)
    }

    /** Whether the app itself wants the next Back. On a TV it always does: that may just put the screensaver away. */
    var handlesBack = hand == null
        set(value) {
            field = value || hand == null
        }

    /** From now on [page] is the one that people see. */
    fun show(page: Activity) {
        picture.putBelow(page)
        front.take(page)
        hand?.onPage()
        outside?.onPage()
    }

    /** What the page was opened with. */
    fun open(intent: Intent) {
        if (!app.isCarApp) {
            links.open(intent)
        }
        sibling?.open(intent)
        titles?.open(intent)
        sight.open(intent)
    }

    /**
     * Nothing comes on the screen any more, see [FirstSight]. What was on is there once more, as after Android has ended the app. For
     * somebody who has left meanwhile that waits until they are back: what an app opens from behind comes seconds later, over what they
     * have gone to, or never, and Android says neither.
     */
    fun beginAnew() {
        if (isEnding) {
            isBackAgain = true
            return
        }

        isEnding = true
        sight.putAway { why ->
            isEnding = false
            // To Dart somebody has come back meanwhile, so nothing is put away any more.
            if (isBackAgain) {
                isBackAgain = false
                return@putAway beginAnew()
            }

            val isLeft = isInFront && sight.isLost && front.open(Again.of(app, why, sight.opened))
            if (!isLeft) {
                sight.goOn()
            }
        }
    }

    private fun takeMissed() = notes.getString(MISSED, null)?.also { notes.edit().remove(MISSED).apply() }

    /** Something is about to cover the page, or it already does. In a car, Dart has to know of that before it hears it from Flutter. */
    fun onCover() {
        isInFront = false
        car?.onSight(isSeen = false)
    }

    /** Somebody has said whether the app may use something of the device. */
    fun onAnswer(page: Activity, question: Int) {
        voiceInput.onAnswer(page, question)
        hand?.onAnswer(page, question)
    }

    /** Somebody sees the page, also in the small window. */
    fun onStart() = videos.onPage()

    fun onResume() {
        isInFront = true
        if (sight.isLost) {
            beginAnew()
        }
        titles?.onSight(isSeen = true)
        car?.onSight(isSeen = true)
        hand?.onResume()
    }

    /** The device or the screen is another one than before. */
    fun onChange() {
        car?.onChange()
        hand?.onChange()
    }

    /** Out of sight of a TV nothing plays, and nobody is left to wait for the end of a call. */
    fun hide(page: Activity) {
        if (front.page !== page) {
            return
        }

        titles?.onSight(isSeen = false)
        if (hand == null) {
            sound.giveBack()
        } else {
            videos.onNoPage()
        }
    }

    /**
     * The [page] is over, unless another one has taken its place already. The app goes with it on a TV, where nothing goes on
     * without one. On a phone it does when somebody has put it away and no music plays. What Android takes from a phone for want
     * of room comes back as it was. A car can take the page along when it goes, and what plays is still there for the phone.
     */
    fun leave(page: Activity) {
        if (front.page !== page) {
            return
        }

        front.drop()
        if (hand == null) {
            return end()
        }

        picture.takeAway()
        hand.onPage()
        if (page.isFinishing && car?.takesPage != true) {
            outside?.putAway()
        }
    }

    fun end() {
        now = null
        hand?.close()
        gamepads.close()
        castSearch.close()
        car?.close()
        videos.close()
        abilities.close()
        controls?.end()
        outside?.leave()
        titles?.leave()
        startPage?.leave()
        sound.giveBack()
        installer.close()
        voiceInput.close()
        engine.destroy()
    }

    companion object {
        /** The one of this process. */
        private var now: Program? = null

        /** The [flags] are for the engine and count, like [isComingBack], only when this is what begins it. */
        fun begin(context: Context, flags: List<String>, isComingBack: Boolean): Program {
            endUnseen()
            return now ?: Program(context.applicationContext, flags, isComingBack).also { now = it }
        }

        /** Dart does this [work] and nothing else, until [endUnseen] or until somebody wants to see the app. */
        fun beginUnseen(context: Context, work: String) {
            now = now ?: Program(context.applicationContext, work = work)
        }

        fun endUnseen() {
            now?.takeIf { it.work != null }?.end()
        }

        /** Tells the next process why the one before it gave up. Only for when neither runs. */
        fun noteMissed(app: Context, why: String) = findNotes(app).edit().putString(MISSED, why).commit()

        private fun findNotes(app: Context) = app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

        private fun findStart(work: String?) = when (work) {
            null -> DartEntrypoint.createDefault()
            else -> DartEntrypoint(FlutterInjector.instance().flutterLoader().findAppBundlePath(), work)
        }
    }
}
