package com.husam.wholesalemarket

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// يوفّر معرّف Android ويدعم إعادة تشغيل التطبيق بعد تثبيت تحديث OTA.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.husam.wholesalemarket/device"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAndroidId" -> {
                    val androidId = Settings.Secure.getString(
                        contentResolver,
                        Settings.Secure.ANDROID_ID
                    )
                    if (androidId.isNullOrBlank()) {
                        result.error(
                            "ANDROID_ID_UNAVAILABLE",
                            "Android ID is unavailable on this device",
                            null
                        )
                    } else {
                        result.success(androidId)
                    }
                }
                "restartApp" -> restartApplication(result)
                else -> result.notImplemented()
            }
        }
    }

    /// يجدول فتح التطبيق مجدداً ثم ينهي العملية الحالية لتفعيل نسخة Shorebird الجديدة.
    private fun restartApplication(result: MethodChannel.Result) {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent == null) {
            result.error(
                "APP_LAUNCH_INTENT_UNAVAILABLE",
                "Unable to find the application launch activity",
                null
            )
            return
        }

        launchIntent.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        )

        val restartPendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.set(
            AlarmManager.ELAPSED_REALTIME,
            SystemClock.elapsedRealtime() + 500,
            restartPendingIntent
        )

        result.success(true)
        finishAffinity()
        Process.killProcess(Process.myPid())
    }
}
