package org.everyfin

import android.graphics.Color
import android.graphics.PorterDuff
import android.os.Build
import android.os.Parcel
import android.util.Log
import android.view.Surface
import android.view.SurfaceControl
import android.view.SurfaceHolder
import android.view.SurfaceView
import androidx.annotation.RequiresApi

/** On no screen, and neither is what hangs on it. */
@get:RequiresApi(Build.VERSION_CODES.Q)
private val nowhere by lazy { SurfaceControl.Builder().setName("nowhere").build() }

/**
 * Takes the layer of this view off the screen as soon as nothing draws on it any more. Android does that too. But while a window
 * leaves the screen, versions before 12 ignore everybody who wants to remove a layer of it. An app that was too slow to do so
 * before, on a TV that is busy with the next one, finds it there when it comes back: above the window, with its last picture, to
 * be seen wherever the app leaves a hole for a video.
 */
fun SurfaceView.leavesNoLayer() {
    when (Build.VERSION.SDK_INT) {
        in Build.VERSION_CODES.Q..Build.VERSION_CODES.R -> holder.addCallback(Moving(this))
        in Build.VERSION_CODES.O..Build.VERSION_CODES.P -> holder.addCallback(Wiping())
    }
}

/** To hang a layer on another one is not ignored. */
@RequiresApi(Build.VERSION_CODES.Q)
private class Moving(private val view: SurfaceView) : SurfaceHolder.Callback {
    /** What the view names as its layer may be the next one already when it says that this one has gone. */
    private var layer: SurfaceControl? = null

    override fun surfaceCreated(holder: SurfaceHolder) {
        layer = view.surfaceControl
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        layer?.takeIf { it.isValid }?.let { SurfaceControl.Transaction().reparent(it, nowhere).apply() }
        layer = null
    }
}

/**
 * Before Android 10 an app cannot get hold of its layer, only of what is drawn on it. So one that is still there when the app
 * comes back stays, but there is nothing to be seen of it any more. Before that it may still be part of how the window leaves.
 */
private class Wiping : SurfaceHolder.Callback {
    private var before: Surface? = null

    override fun surfaceCreated(holder: SurfaceHolder) {
        before?.let(::wipe)
        before = null
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

    /** The view lets go of its own one after this. */
    override fun surfaceDestroyed(holder: SurfaceHolder) {
        val parcel = Parcel.obtain()
        holder.surface.writeToParcel(parcel, 0)
        parcel.setDataPosition(0)
        before = Surface.CREATOR.createFromParcel(parcel)
        parcel.recycle()
    }

    private fun wipe(surface: Surface) {
        try {
            val canvas = surface.lockCanvas(null)
            canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
            surface.unlockCanvasAndPost(canvas)
        } catch (error: RuntimeException) {
            // Android has taken it off the screen, as it should, or has no memory for it. The new one must get ready either way.
            Log.d("OldLayers", "Not wiped: $error")
        } finally {
            surface.release()
        }
    }
}
