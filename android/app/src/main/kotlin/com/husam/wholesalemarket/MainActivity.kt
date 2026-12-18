package com.husam.wholesalemarket

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.telephony.SmsManager
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// يوفّر معرّف Android ويدعم إعادة تشغيل التطبيق بعد تثبيت تحديث OTA.
class MainActivity : FlutterFragmentActivity() {
    private var smsPermissionResult: MethodChannel.Result? = null
    private val smsPermissionRequestCode = 4401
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
        
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.husam.wholesalemarket/sms"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestSmsPermission" -> requestSmsPermission(result)
                "sendSms" -> sendSms(
                    call.argument<String>("phone"),
                    call.argument<String>("message"),
                    result
                )
                else -> result.notImplemented()
            }
        }
    }

    /// يطلب صلاحية إرسال الرسائل عند الحاجة فقط.
    private fun requestSmsPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (smsPermissionResult != null) {
            result.error("SMS_PERMISSION_PENDING", "SMS permission request is already pending", null)
            return
        }
        smsPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.SEND_SMS),
            smsPermissionRequestCode
        )
    }

    /// يرسل الرسالة عبر مدير الرسائل الافتراضي لشريحة الجهاز.
    private fun sendSms(phone: String?, message: String?, result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            result.error("SMS_PERMISSION_DENIED", "SMS permission has not been granted", null)
            return
        }
        if (phone.isNullOrBlank() || message.isNullOrBlank()) {
            result.error("SMS_INVALID_ARGUMENT", "Phone and message are required", null)
            return
        }
        try {
            SmsManager.getDefault().sendTextMessage(phone.trim(), null, message, null, null)
            result.success(true)
        } catch (error: Exception) {
            result.error("SMS_SEND_FAILED", error.message ?: "Unable to submit SMS", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == smsPermissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            smsPermissionResult?.success(granted)
            smsPermissionResult = null
        }
    }

    /// يفتح النشاط الرئيسي من جديد ثم ينهي العملية الحالية لتفعيل نسخة Shorebird الجديدة.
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

        result.success(true)
        startActivity(launchIntent)

        Handler(Looper.getMainLooper()).postDelayed({
            Process.killProcess(Process.myPid())
        }, 200)
    }
}
