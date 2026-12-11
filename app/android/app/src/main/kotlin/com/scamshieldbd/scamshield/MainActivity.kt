package com.scamshieldbd.scamshield

import android.Manifest
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Incoming-call warning: see ScamCallScreeningService and lib/features/calls.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scamshield/calls")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(callStatus())
                    "enable" -> requestCallRole(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun callStatus(): Map<String, Boolean> {
        if (Build.VERSION.SDK_INT < 29) return mapOf("supported" to false, "enabled" to false)
        val rm = getSystemService(RoleManager::class.java)
            ?: return mapOf("supported" to false, "enabled" to false)
        return mapOf(
            "supported" to rm.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING),
            "enabled" to rm.isRoleHeld(RoleManager.ROLE_CALL_SCREENING),
        )
    }

    private fun requestCallRole(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29) {
            result.success(callStatus())
            return
        }
        val rm = getSystemService(RoleManager::class.java)
        if (rm == null || !rm.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(callStatus())
            return
        }
        if (rm.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            askNotificationPermission()
            result.success(callStatus())
            return
        }
        pending?.success(callStatus())
        pending = result
        startActivityForResult(rm.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING), REQ_CALL_ROLE)
    }

    private fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CALL_ROLE) {
            askNotificationPermission()
            pending?.success(callStatus())
            pending = null
        }
    }

    companion object {
        private const val REQ_CALL_ROLE = 42
        private const val REQ_NOTIFICATIONS = 43
    }
}