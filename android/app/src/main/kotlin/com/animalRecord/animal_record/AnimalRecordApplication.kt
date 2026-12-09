package com.animalRecord.animal_record

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build

class AnimalRecordApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val transfers = NotificationChannel(
                getString(R.string.animal_transfers_channel_id),
                getString(R.string.animal_transfers_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            )
            val genealogy = NotificationChannel(
                getString(R.string.animal_genealogy_channel_id),
                getString(R.string.animal_genealogy_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            )
            val vaccination = NotificationChannel(
                getString(R.string.animal_vaccination_channel_id),
                getString(R.string.animal_vaccination_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            )
            val calendar = NotificationChannel(
                getString(R.string.animal_calendar_channel_id),
                getString(R.string.animal_calendar_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            )
            val downloads = NotificationChannel(
                getString(R.string.animal_downloads_channel_id),
                getString(R.string.animal_downloads_channel_name),
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            getSystemService(NotificationManager::class.java)
                .createNotificationChannels(listOf(transfers, genealogy, vaccination, calendar, downloads))
        }
    }
}
