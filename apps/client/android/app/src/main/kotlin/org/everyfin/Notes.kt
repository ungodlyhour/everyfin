package org.everyfin

import android.content.Context
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import java.io.File
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/**
 * When Android began the program and why it ended that, for a night with a real phone. Only a copy for development has the file, in
 * which Dart writes down what came of it, see `night_notes.dart`.
 */
fun noteForNight(app: Context, what: String) {
    val file = File(app.filesDir, "night.txt")
    if (Build.VERSION.SDK_INT < 26 || !file.exists()) {
        return
    }

    val hasPower = app.getSystemService(BatteryManager::class.java).isCharging
    val isDozing = app.getSystemService(PowerManager::class.java).isDeviceIdleMode
    val time = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"))
    file.appendText("$time Android: $what, ${if (hasPower) "charging" else "on battery"}${if (isDozing) ", dozing" else ""}\n")
}
