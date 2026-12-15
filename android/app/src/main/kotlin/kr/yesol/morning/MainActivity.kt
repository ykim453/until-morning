package kr.yesol.morning

import android.Manifest
import android.app.NotificationManager
import android.content.*
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.*
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

private fun Context.store() = getSharedPreferences("nights", Context.MODE_PRIVATE)

private fun Context.battery(): Pair<Int, Boolean> {
    val i = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
    val value = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
    val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
    val percent = if (value < 0 || scale <= 0) -1 else (100 * value / scale).coerceIn(0, 100)
    return percent to ((i?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) > 0)
}

private val lock = Any()

/** The service can run even if Flutter has been evicted overnight. */
internal fun recordWake(context: Context, at: Long) {
    synchronized(lock) {
        val store = context.store()
        val log = JSONObject(store.getString("active", null) ?: return)
        if (log.getLong("at") != at) return
        val (actual, connected) = context.battery()
        if (actual < 0) return
        log.put("actual", actual)
        log.put("connected", connected || log.getBoolean("connected"))
        val before = JSONArray(store.getString("history", "[]"))
        val history = JSONArray().put(log)
        for (i in 0 until minOf(29, before.length())) history.put(before.get(i))
        store.edit().putString("history", history.toString()).remove("active").commit()
    }
}

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val update = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            channel?.invokeMethod("refresh", null)
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (Alarms.scheduledAt(this) > System.currentTimeMillis()) Alarms.restore(this)
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter(Intent.ACTION_BATTERY_CHANGED).apply { addAction(Alarms.REFRESH) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(update, filter, RECEIVER_NOT_EXPORTED)
        else @Suppress("DEPRECATION") registerReceiver(update, filter)
    }

    override fun onStop() {
        unregisterReceiver(update)
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private val notifications get() = getSystemService(NOTIFICATION_SERVICE) as NotificationManager

    private fun enabled() = notifications.areNotificationsEnabled() &&
        notifications.getNotificationChannel(RingService.CHANNEL_ID)?.importance != NotificationManager.IMPORTANCE_NONE

    private fun state(): Map<String, Any> {
        val (level, connected) = battery()
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        return mapOf(
            "level" to level, "connected" to connected, "exact" to Alarms.canSchedule(this),
            "notify" to enabled(), "full" to (Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()),
            "muted" to (audio.getStreamVolume(AudioManager.STREAM_ALARM) == 0),
            "ringing" to Alarms.isRinging, "at" to Alarms.scheduledAt(this),
            "active" to (store().getString("active", "{}") ?: "{}"),
            "history" to (store().getString("history", "[]") ?: "[]"),
            "lastHour" to store().getInt("hour", 7), "lastMinute" to store().getInt("minute", 0),
            "lastPlan" to store().getInt("plan", -1)
        )
    }

    private fun save(call: MethodCall): Boolean {
        if (!enabled() || Alarms.isRinging) return false
        val at = requireNotNull(call.argument<Number>("at")).toLong()
        val (level, plugged) = battery()
        if (level < 0) return false
        val now = System.currentTimeMillis()
        val info = JSONObject().put("at", at).put("start", now)
            .put("level", level).put("connected", plugged)
            .put("video", call.argument<Int>("video"))
            .put("expected", call.argument<Int>("expected"))
        synchronized(lock) {
            if (!Alarms.schedule(this, at)) return false
            store().edit().putString("active", info.toString())
                .putInt("hour", requireNotNull(call.argument<Int>("hour")))
                .putInt("minute", requireNotNull(call.argument<Int>("minute")))
                .putInt("plan", requireNotNull(call.argument<Int>("plan"))).apply()
        }
        return true
    }

    private fun openSettings(kind: String) {
        val uri = Uri.parse("package:$packageName")
        val intent = when {
            kind == "exact" && Build.VERSION.SDK_INT >= 31 ->
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, uri)
            kind == "full" && Build.VERSION.SDK_INT >= 34 ->
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, uri)
            kind == "sound" -> Intent(Settings.ACTION_SOUND_SETTINGS)
            kind == "notify" && Build.VERSION.SDK_INT >= 33 &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                !store().getBoolean("asked", false) -> {
                    store().edit().putBoolean("asked", true).apply()
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 107)
                    return
                }
            else -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        try { startActivity(intent) }
        catch (_: ActivityNotFoundException) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "morning/alarm").apply {
            setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "state" -> result.success(state())
                        "save" -> result.success(save(call))
                        "settings" -> { openSettings(call.arguments as String); result.success(null) }
                        "dismiss" -> { Alarms.dismiss(this@MainActivity); result.success(null) }
                        "cancel" -> {
                            Alarms.cancel(this@MainActivity)
                            store().edit().remove("active").apply()
                            result.success(null)
                        }
                        "clear" -> {
                            synchronized(lock) { store().edit().remove("history").apply() }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("android", e.javaClass.simpleName, null)
                }
            }
        }
    }
}
