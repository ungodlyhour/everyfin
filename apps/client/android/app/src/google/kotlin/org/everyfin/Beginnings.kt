package org.everyfin

import android.app.Application
import android.app.Service
import android.app.job.JobParameters
import android.app.job.JobService
import android.content.Context
import android.content.Intent
import androidx.annotation.RequiresApi
import androidx.core.app.CoreComponentFactory
import org.everyfin.cast.SENDING

/** Android can have several [Beginnings] in one program, and asks only the first for the app. */
private lateinit var app: Context

/**
 * Android asks this for each part of the app that it begins. What tells Google of a cast begins later, also when the app has
 * ended, and Play services may be gone by then. Before Android 9 nobody is asked, so there [GoogleLine] takes it back when the
 * app opens.
 */
@RequiresApi(28)
class Beginnings : CoreComponentFactory() {
    override fun instantiateApplication(loader: ClassLoader, name: String): Application =
        super.instantiateApplication(loader, name).also { app = it }

    override fun instantiateService(loader: ClassLoader, name: String, intent: Intent?): Service =
        if (isUnwanted(name) { hasGoogleCast(app) }) NoReport() else super.instantiateService(loader, name, intent)
}

fun isUnwanted(part: String, hasGoogleCast: () -> Boolean) = part == SENDING && !hasGoogleCast()

/** Is done at once, and none of Google's code is loaded for it. */
class NoReport : JobService() {
    override fun onStartJob(job: JobParameters) = false

    override fun onStopJob(job: JobParameters) = false
}
