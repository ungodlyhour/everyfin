package org.everyfin

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Names the question about the microphone among those that a page asks. */
private const val QUESTION = 2

/** Where Android keeps which of them people have chosen. [SpeechRecognizer] looks there too. */
private const val CHOSEN = "voice_recognition_service"

/** What somebody says can be more than one title. */
private const val GUESSES = 5

/** Nobody was understood, or nobody said a word. Both happen, and nothing is broken. */
private val SILENCE = setOf(SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT)

/**
 * Has an app of the device write down what somebody says. The microphone is that app's from "listen" to its answer. The names are
 * those of `host_voice_input.dart`.
 */
class VoiceInput(private val app: Context, private val front: Front, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, RecognitionListener {
    private val channel = MethodChannel(messenger, "client/voice").also { it.setMethodCallHandler(this) }
    private val access = Access(app, front, Manifest.permission.RECORD_AUDIO, QUESTION)
    private var recogniser: SpeechRecognizer? = null

    /** The page has said that this one listens. So nobody else does, whoever people have chosen since. */
    private var named: ServiceInfo? = null

    /** Who waits for what is said. */
    private var asker: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "find" -> {
                named = find()
                result.success(named?.let { mapOf("way" to "handedOn", "name" to nameOf(it)) })
            }
            "ask" -> access.ask(result)
            "openSettings" -> {
                access.openSettings()
                result.success(null)
            }
            "listen" -> listen(result)
            "finish" -> {
                recogniser?.stopListening()
                result.success(null)
            }
            "stop" -> {
                close()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onAnswer(page: Activity, question: Int) = access.onAnswer(page, question)

    /**
     * The one that people have chosen, or else the first. A Fire TV keeps the microphone in its remote to itself, and in a car nobody
     * is to look for a film by voice.
     */
    private fun find(): ServiceInfo? {
        if (isFireTv(app) || front.isInCar || app.isCarApp) {
            return null
        }

        val there = app.packageManager.queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0).map { it.serviceInfo }
        val chosen = Settings.Secure.getString(app.contentResolver, CHOSEN)?.let(ComponentName::unflattenFromString)
        return there.firstOrNull { it.component == chosen } ?: there.firstOrNull()
    }

    /** Google's is called "Speech Recognition and Synthesis" on a TV, which does not tell anybody who listens. */
    private fun nameOf(service: ServiceInfo) =
        if (service.packageName.startsWith("com.google.")) "Google" else service.loadLabel(app.packageManager).toString()

    private val ServiceInfo.component get() = ComponentName(packageName, name)

    private fun listen(result: MethodChannel.Result) {
        close()
        val service = named ?: return result.error("voice", "Nobody here can do that", null)
        asker = result
        recogniser = SpeechRecognizer.createSpeechRecognizer(app, service.component).also {
            it.setRecognitionListener(this)
            it.startListening(
                Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_WEB_SEARCH)
                    .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, GUESSES),
            )
        }
    }

    fun close() = answer { it.success(emptyList<String>()) }

    private fun answer(tell: (MethodChannel.Result) -> Unit) {
        recogniser?.destroy()
        recogniser = null
        asker?.let(tell)
        asker = null
    }

    private fun read(results: Bundle?) =
        results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty().filter { it.isNotBlank() }

    override fun onPartialResults(results: Bundle?) {
        read(results).firstOrNull()?.takeIf { asker != null }?.let { channel.invokeMethod("text", it) }
    }

    override fun onResults(results: Bundle?) = answer { it.success(read(results)) }

    override fun onError(error: Int) = if (error in SILENCE) close() else answer { it.error("voice", "SpeechRecognizer says $error", null) }

    override fun onReadyForSpeech(how: Bundle?) = Unit

    override fun onBeginningOfSpeech() = Unit

    override fun onRmsChanged(loudness: Float) = Unit

    override fun onBufferReceived(sound: ByteArray?) = Unit

    override fun onEndOfSpeech() = Unit

    override fun onEvent(event: Int, facts: Bundle?) = Unit
}
