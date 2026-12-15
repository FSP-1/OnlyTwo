package com.fsp.onlytwo

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class LocalNotificationBridge(
    private val activity: Activity,
    messenger: BinaryMessenger
) {
    private val channel = MethodChannel(messenger, "onlytwo/local_notifications")
    private val reminders = LocalNotificationStore(activity.applicationContext)
    private var permissionResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "permission" -> requestPermission(result)
                    "time" -> result.success(reminders.time(key(call.arguments as Map<*, *>)))
                    "cancel" -> {
                        reminders.cancel(key(call.arguments as Map<*, *>))
                        result.success(null)
                    }
                    "schedule" -> {
                        val args = call.arguments as Map<*, *>
                        val id = key(args)
                        val revision = (args["revision"] as Number).toInt()
                        val time = (args["time"] as Number).toLong()
                        require(time > System.currentTimeMillis())
                        check(canNotify(activity))
                        reminders.schedule(id, Reminder(revision, time, args["english"] == true))
                        result.success(null)
                    }
                    "reconcile" -> {
                        val args = call.arguments as Map<*, *>
                        val source = scope(args["scope"])
                        val revisions = (args["revisions"] as Map<*, *>).entries.associate {
                            notificationKey(source, eventId(it.key)) to (it.value as Number).toInt()
                        }
                        reminders.reconcile(source, revisions)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("reminder", "Calendar reminder operation failed.", null)
            }
        }
    }

    private fun key(args: Map<*, *>): String =
        notificationKey(scope(args["scope"]), eventId(args["id"]))

    private fun requestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        ) {
            result.success(canNotify(activity))
        } else if (permissionResult != null) {
            result.success(false)
        } else {
            permissionResult = result
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
        }
    }

    fun onPermissionsResult() {
        val result = permissionResult
        permissionResult = null
        result?.success(canNotify(activity))
    }

    fun close() {
        permissionResult?.success(false)
        permissionResult = null
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val REQUEST = 104

        private val SCOPE = Regex("[a-z][a-z0-9_-]{0,31}")
        private val UUID = Regex("[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")

        private fun scope(value: Any?): String {
            require(value is String && SCOPE.matches(value))
            return value
        }

        private fun eventId(value: Any?): String {
            require(value is String && UUID.matches(value))
            return value
        }
    }
}

// Preserve existing calendar keys so alarms from the previous build still match.
private fun notificationKey(scope: String, id: String): String =
    if (scope == "calendar") id else "$scope:$id"

private fun notificationScope(key: String): String =
    if (':' in key) key.substringBefore(':') else "calendar"

private data class Reminder(val revision: Int, val time: Long, val english: Boolean) {
    fun encode(): String = "$revision,$time,$english"

    companion object {
        fun decode(raw: String?): Reminder? {
            val fields = raw?.split(',') ?: return null
            if (fields.size != 3) return null
            val revision = fields[0].toIntOrNull() ?: return null
            val time = fields[1].toLongOrNull() ?: return null
            return Reminder(revision, time, fields[2] == "true")
        }
    }
}

private const val CHANNEL_ID = "calendar_reminders"
private const val ALARM_ACTION = "com.fsp.onlytwo.CALENDAR_REMINDER"

private fun canNotify(context: Context): Boolean {
    if (Build.VERSION.SDK_INT >= 33 &&
        context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
    ) return false
    val notifications = context.getSystemService(NotificationManager::class.java)
    if (!notifications.areNotificationsEnabled()) return false
    return Build.VERSION.SDK_INT < 26 ||
        notifications.getNotificationChannel(CHANNEL_ID)?.importance !=
            NotificationManager.IMPORTANCE_NONE
}

private class LocalNotificationStore(private val context: Context) {
    private val settings = context.getSharedPreferences(CHANNEL_ID, Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)

    fun time(id: String): Long? = read(id)?.time

    private fun read(id: String): Reminder? = Reminder.decode(settings.getString(id, null))

    fun schedule(id: String, reminder: Reminder) {
        check(settings.edit().putString(id, reminder.encode()).commit())
        arm(id, reminder)
    }

    private fun arm(id: String, reminder: Reminder) {
        val intent = alarm(id).putExtra("time", reminder.time)
        val pending = PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.time, pending)
    }

    fun cancel(id: String) {
        check(settings.edit().remove(id).commit())
        PendingIntent.getBroadcast(
            context, 0, alarm(id), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )?.let {
            alarms.cancel(it)
            it.cancel()
        }
    }

    fun reconcile(scope: String, revisions: Map<String, Int>) {
        for (id in settings.all.keys.filter { notificationScope(it) == scope }) {
            val reminder = read(id)
            if (reminder == null || reminder.revision != revisions[id]) cancel(id)
        }
    }

    fun restore() {
        for (id in settings.all.keys) {
            val reminder = read(id)
            if (reminder != null && reminder.time > System.currentTimeMillis()) {
                arm(id, reminder)
            } else {
                cancel(id)
            }
        }
    }

    fun deliver(id: String, expectedTime: Long) {
        val reminder = read(id) ?: return
        if (reminder.time != expectedTime) return
        cancel(id)
        if (!canNotify(context)) return

        val notifications = context.getSystemService(NotificationManager::class.java)
        val title = if (reminder.english) "OnlyTwo reminder" else "Recordatorio de OnlyTwo"
        val body = if (reminder.english) "Open OnlyTwo to see the reminder." else "Abre OnlyTwo para ver el recordatorio."
        val notification = if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, title, NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        notifications.notify(
            id, 0, notification
                .setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle(title)
                .setContentText(body)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun alarm(id: String): Intent = Intent(context, CalendarReminderReceiver::class.java)
        .setAction(ALARM_ACTION)
        .setData(Uri.Builder().scheme("onlytwo").authority("reminder").appendPath(id).build())
}

class CalendarReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = LocalNotificationStore(context)
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED -> reminders.restore()
            ALARM_ACTION -> intent.data?.lastPathSegment?.let { id ->
                reminders.deliver(id, intent.getLongExtra("time", -1))
            }
        }
    }
}
