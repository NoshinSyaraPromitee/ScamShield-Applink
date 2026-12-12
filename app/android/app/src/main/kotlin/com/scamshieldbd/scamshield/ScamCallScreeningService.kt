package com.scamshieldbd.scamshield

import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.telecom.Call
import android.telecom.CallScreeningService
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.concurrent.thread

/**
 * Incoming-call warning (Android 10+). Every call is allowed to ring as normal:
 * we answer Android at once, then look the number up on the backend and, if 3+
 * different people reported it in the last 30 days, show a warning notification.
 * Never blocks, rejects or records a call. Hidden numbers are skipped.
 */
@TargetApi(29)
class ScamCallScreeningService : CallScreeningService() {

    override fun onScreenCall(details: Call.Details) {
        respondToCall(details, CallResponse.Builder().build())
        if (details.callDirection != Call.Details.DIRECTION_INCOMING) return
        val number = normalize(details.handle?.schemeSpecificPart ?: return) ?: return

        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.calls.enabled", false)) return
        val base = prefs.getString("flutter.calls.apiUrl", null) ?: return
        val device = prefs.getString("flutter.app.deviceId", null) ?: "call-screening"
        val bn = (prefs.getString("flutter.settings.locale", "bn") ?: "bn") == "bn"
        val app = applicationContext

        thread {
            val count = lookup(base, number, device)
            if (count >= 3) warn(app, number, count, bn)
        }
    }

    private fun normalize(raw: String): String? {
        var d = raw.filter { it.isDigit() }
        if (d.startsWith("880") && d.length == 13) d = "0" + d.substring(3)
        if (d.length == 10 && d.startsWith("1")) d = "0$d"
        return if (Regex("^01[3-9][0-9]{8}$").matches(d)) d else null
    }

    private fun lookup(base: String, number: String, device: String): Int = try {
        val url = URL(base.trimEnd('/') + "/lookup?number=" + URLEncoder.encode(number, "UTF-8"))
        val c = url.openConnection() as HttpURLConnection
        c.connectTimeout = 4000
        c.readTimeout = 4000
        c.setRequestProperty("X-Device-Id", device)
        c.setRequestProperty("X-Client", "scamshield-call-screening")
        c.setRequestProperty("ngrok-skip-browser-warning", "true")
        try {
            if (c.responseCode != 200) 0
            else JSONObject(c.inputStream.bufferedReader().use { it.readText() }).optInt("reports", 0)
        } finally {
            c.disconnect()
        }
    } catch (e: Exception) {
        0 // offline or backend down: never guess a warning
    }

    private fun warn(context: Context, number: String, count: Int, bn: Boolean) {
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val channelId = "scam_calls"
        nm.createNotificationChannel(
            NotificationChannel(
                channelId,
                if (bn) "\u09B8\u09A8\u09CD\u09A6\u09C7\u09B9\u099C\u09A8\u0995 \u0995\u09B2" else "Possible scam calls",
                NotificationManager.IMPORTANCE_HIGH,
            ),
        )
        val title = if (bn) "\u09B8\u09BE\u09AC\u09A7\u09BE\u09A8: \u09B8\u09AE\u09CD\u09AD\u09BE\u09AC\u09CD\u09AF \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u0995 \u0995\u09B2" else "Careful: possible scam call"
        val body = if (bn) "$number \u09A8\u09AE\u09CD\u09AC\u09B0\u099F\u09BF $count \u099C\u09A8 \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE \u09B9\u09BF\u09B8\u09C7\u09AC\u09C7 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8\u0964 \u0995\u09CB\u09A8\u09CB \u0995\u09CB\u09A1 \u09A6\u09C7\u09AC\u09C7\u09A8 \u09A8\u09BE, \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09AC\u09C7\u09A8 \u09A8\u09BE\u0964"
        else "$number was reported as a scam by $count people. Don't share any code or send money."
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val n = Notification.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.stat_sys_warning)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_CALL)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(number.hashCode(), n)
    }
}