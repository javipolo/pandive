package org.drslump.pandive

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

// Hands a downloaded update APK to the system package installer.
object UpdateInstaller {
    // "started" when the installer opened; "needsPermission" when the user must
    // first allow PanDive to install apps (that settings screen is opened).
    fun install(activity: Activity, path: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !activity.packageManager.canRequestPackageInstalls()
        ) {
            activity.startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}"),
                )
            )
            return "needsPermission"
        }
        val uri = FileProvider.getUriForFile(
            activity, "${activity.packageName}.updates", File(path))
        activity.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
        return "started"
    }
}
