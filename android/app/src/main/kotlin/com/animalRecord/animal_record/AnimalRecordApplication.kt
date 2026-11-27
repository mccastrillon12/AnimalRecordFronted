package com.animalRecord.animal_record

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build

class AnimalRecordApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                getString(R.string.animal_transfers_channel_id),
                getString(R.string.animal_transfers_channel_name),
                NotificationManager.IMPORTANCE_HIGH,
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
