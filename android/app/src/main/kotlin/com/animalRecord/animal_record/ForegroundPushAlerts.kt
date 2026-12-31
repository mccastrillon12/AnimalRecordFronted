package com.animalRecord.animal_record

import android.Manifest
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class ForegroundPushAlerts(private val activity: MainActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.animalrecord/push_alerts")
    private val linkAdded = "ANIMAL_GENEALOGY_LINK_ADDED"
    private val genealogyTypes = setOf(
        linkAdded,
        "ANIMAL_GENEALOGY_REQUEST_RECEIVED",
        "ANIMAL_GENEALOGY_ACCEPTED",
        "ANIMAL_GENEALOGY_REJECTED"
    )
    private val vaccinationType = "ANIMAL_VACCINATION_REMINDER"
    private val dewormingType = "ANIMAL_DEWORMING_REMINDER"
    private val calendarType = "CALENDAR_EVENT_REMINDER"
    private fun routingFields(type: String?) =
        listOf("schemaVersion", "type", "notificationId") + when (type) {
            linkAdded -> listOf("animalId")
            in genealogyTypes -> listOf("genealogyRequestId")
            vaccinationType -> listOf("animalId", "documentId", "vaccinationId")
            dewormingType -> listOf("animalId", "dewormingRecordId")
            calendarType -> listOf("calendarEventId")
            else -> listOf("transferId")
        }
    private val openAction = "com.animalrecord.OPEN_FOREGROUND_PUSH"
    private var pendingOpen: Map<String, String>? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "openSettings" -> {
                    val opened = runCatching {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            activity.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName))
                        } else {
                            activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:${activity.packageName}")))
                        }
                    }
                    result.success(opened.isSuccess)
                }
                "show" -> {
                    show(call.argument<Map<String, String>>("data").orEmpty(),
                        call.argument<String>("title").orEmpty(),
                        call.argument<String>("body").orEmpty())
                    result.success(null)
                }
                "takeOpened" -> {
                    val open = pendingOpen
                    pendingOpen = null
                    result.success(open)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun receiveIntent(intent: Intent, notifyFlutter: Boolean) {
        if (intent.action != openAction) return
        val routingFields = routingFields(intent.getStringExtra("type"))
        val data = routingFields.mapNotNull { key -> intent.getStringExtra(key)?.let { key to it } }.toMap()
        if (data.size != routingFields.size) return
        pendingOpen = data
        intent.action = null
        if (notifyFlutter) channel.invokeMethod("notificationOpened", null)
    }

    fun dispose() = channel.setMethodCallHandler(null)

    private fun show(data: Map<String, String>, title: String, body: String) {
        val id = data["notificationId"] ?: return
        val type = data["type"]
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(activity, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val manager = NotificationManagerCompat.from(activity)
        if (!manager.areNotificationsEnabled()) return
        val intent = Intent(activity, MainActivity::class.java).apply {
            action = openAction
            setData(Uri.fromParts("animalrecord-push", id, null))
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            routingFields(type).forEach { key -> putExtra(key, data[key]) }
        }
        val tap = PendingIntent.getActivity(activity, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val channelId = when (type) {
            in genealogyTypes -> R.string.animal_genealogy_channel_id
            vaccinationType, dewormingType -> R.string.animal_vaccination_channel_id
            calendarType -> R.string.animal_calendar_channel_id
            else -> R.string.animal_transfers_channel_id
        }
        val notification = NotificationCompat.Builder(activity, activity.getString(channelId))
            .setSmallIcon(R.drawable.ic_push_notification)
            .setColor(ContextCompat.getColor(activity, R.color.push_brand_blue))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_SOUND)
            .setContentIntent(tap)
            .setAutoCancel(true)
        manager.notify(id, 0, notification.build())
    }
}
