package com.lokara.studio

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Offline-first local Android notification channels & runtime permission helper.
 * Zero Firebase / cloud dependency — provides live progress bars, pause/cancel
 * notification actions, completion/failure alerts, and tap-to-open navigation.
 */
object LokaraNotificationManager {
    const val CHANNEL_DOWNLOADS = "lokara_downloads"
    const val CHANNEL_RENDER_JOBS = "lokara_render_jobs"
    const val CHANNEL_ALERTS = "lokara_alerts"
    const val REQ_POST_NOTIFICATIONS = 9104

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val downloads = NotificationChannel(
            CHANNEL_DOWNLOADS,
            "Model Downloads & Transfers",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Live progress for AI model downloads, imports and exports."
            setShowBadge(false)
        }
        val renders = NotificationChannel(
            CHANNEL_RENDER_JOBS,
            "World & Render Background Jobs",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Live progress for world generation, animation and video rendering."
            setShowBadge(false)
        }
        val alerts = NotificationChannel(
            CHANNEL_ALERTS,
            "Completion & Safety Alerts",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Alerts when downloads, renders or exports finish or need attention."
        }
        nm.createNotificationChannel(downloads)
        nm.createNotificationChannel(renders)
        nm.createNotificationChannel(alerts)
    }

    fun isPermissionGranted(context: Context): Boolean {
        val systemEnabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
        if (!systemEnabled) return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun requestPermission(activity: Activity): Boolean {
        ensureChannels(activity)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return isPermissionGranted(activity)
        }
        if (isPermissionGranted(activity)) return true
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQ_POST_NOTIFICATIONS
        )
        return false
    }

    fun openSystemSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = android.net.Uri.parse("package:${context.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        }
        context.startActivity(intent)
    }

    private fun launchAppPendingIntent(context: Context): PendingIntent {
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun buildProgressNotification(
        context: Context,
        channelId: String,
        title: String,
        text: String,
        progressPct: Int,
        indeterminate: Boolean = false,
        pauseIntent: PendingIntent? = null,
        cancelIntent: PendingIntent? = null
    ): Notification {
        ensureChannels(context)
        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(launchAppPendingIntent(context))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setProgress(100, progressPct.coerceIn(0, 100), indeterminate)

        if (pauseIntent != null) {
            builder.addAction(0, "Pause", pauseIntent)
        }
        if (cancelIntent != null) {
            builder.addAction(0, "Cancel", cancelIntent)
        }
        return builder.build()
    }

    fun postAlert(context: Context, notificationId: Int, title: String, text: String) {
        if (!isPermissionGranted(context)) return
        ensureChannels(context)
        val notif = NotificationCompat.Builder(context, CHANNEL_ALERTS)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setContentIntent(launchAppPendingIntent(context))
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(notificationId, notif)
        } catch (_: SecurityException) {
        }
    }
}
