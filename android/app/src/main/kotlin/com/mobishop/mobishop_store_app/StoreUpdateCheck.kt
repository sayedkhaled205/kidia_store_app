package com.mobishop.mobishop_store_app

import android.content.Context
import android.os.Build
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal object StoreUpdateCheck {
    @Suppress("DEPRECATION")
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "app.woomobile/store_update").setMethodCallHandler { call, result ->
            if (call.method != "check" && call.method != "installedBuild") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            // Play evaluates this device, account, track and staged rollout. An
            // uploaded version code alone says nothing about its availability.
            try {
                val id = context.packageName
                val installed = context.packageManager.getPackageInfo(id, 0)
                val code = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode
                           else installed.versionCode.toLong()
                if (call.method == "installedBuild") {
                    result.success("android:$id:$code")
                    return@setMethodCallHandler
                }
                AppUpdateManagerFactory.create(context).appUpdateInfo.addOnCompleteListener { task ->
                    val info = if (task.isSuccessful) task.result else null
                    val data = when {
                        info == null || info.packageName() != id -> null
                        info.updateAvailability() == UpdateAvailability.UPDATE_NOT_AVAILABLE ->
                            mapOf("available" to false)
                        info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE ->
                            mapOf("available" to true, "package" to id, "installed" to code,
                                "offered" to info.availableVersionCode())
                        else -> null
                    }
                    result.success(data)
                }
            } catch (_: Exception) {
                // Play may be absent, signed out or temporarily unavailable.
                result.success(null)
            }
        }
    }
}
