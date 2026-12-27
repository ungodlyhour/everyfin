package org.everyfin.cast

import android.content.Context
import com.google.android.gms.cast.LaunchOptions
import com.google.android.gms.cast.framework.CastOptions
import com.google.android.gms.cast.framework.OptionsProvider
import com.google.android.gms.cast.framework.SessionProvider
import com.google.android.gms.cast.framework.media.CastMediaOptions

/**
 * Google's code makes this by its name in the manifest. The notice, the controls of the system and the way back to a film are
 * our own, so all of that is off here.
 */
class Options : OptionsProvider {
    override fun getCastOptions(context: Context): CastOptions = CastOptions.Builder()
        .setReceiverApplicationId(page)
        .setLaunchOptions(LaunchOptions.Builder().setRelaunchIfRunning(false).build())
        .setStopReceiverApplicationWhenEndingSession(false)
        .setResumeSavedSession(false)
        .setEnableReconnectionService(false)
        .setRemoteToLocalEnabled(false)
        .setSessionTransferEnabled(false)
        .setCastMediaOptions(
            CastMediaOptions.Builder().setNotificationOptions(null).setMediaSessionEnabled(false).build(),
        )
        .build()

    override fun getAdditionalSessionProviders(context: Context): List<SessionProvider>? = null

    companion object {
        /** The ID of our own page. Dart knows it, and says it before anything is asked of Google. */
        lateinit var page: String
    }
}
