package kr.yesol.morning

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.UserManager
import android.util.Log
import kotlin.concurrent.thread

/** One absolute wake time. Only its timestamp is needed before the first unlock. */
internal object Alarms {
    const val REFRESH = "kr.yesol.morning.REFRESH"
    const val STOPPED = "kr.yesol.morning.STOPPED"
    const val FIRE = "kr.yesol.morning.FIRE"
    const val DISMISS = "kr.yesol.morning.DISMISS"
    private const val LATE_LIMIT = 10 * 60_000L
    private const val AT = "wake_at"

    @Volatile var isRinging = false

    private fun state(context: Context) = context.createDeviceProtectedStorageContext()
        .getSharedPreferences("morning_alarm", Context.MODE_PRIVATE)

    private fun manager(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun scheduledAt(context: Context): Long = state(context).getLong(AT, 0L)

    fun canSchedule(context: Context): Boolean =
        Build.VERSION.SDK_INT < 31 || manager(context).canScheduleExactAlarms()

    // The timestamp is part of the PendingIntent identity. Replacing a wake time
    // cannot change the payload of an older delivery already in the system queue.
    private fun operation(context: Context, at: Long): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, AlarmReceiver::class.java)
            .setAction(FIRE)
            .setData(Uri.parse("morning://wake/$at"))
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
        PendingIntent.FLAG_IMMUTABLE
    )

    private fun arm(context: Context, at: Long): Boolean {
        if (!canSchedule(context)) return false
        return try {
            val show = PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE
            )
            manager(context).setAlarmClock(AlarmManager.AlarmClockInfo(at, show), operation(context, at))
            true
        } catch (e: RuntimeException) {
            // Exact-alarm access can be revoked between the check and the call.
            Log.w("Alarms", "Unable to schedule wake time", e)
            false
        }
    }

    private fun disarm(context: Context, at: Long) {
        if (at == 0L) return
        try {
            manager(context).cancel(operation(context, at))
        } catch (e: RuntimeException) {
            // A straggling broadcast must also pass consume() before it may ring.
            Log.w("Alarms", "Could not remove the old alarm", e)
        }
    }

    @Synchronized
    fun schedule(context: Context, at: Long): Boolean {
        val old = scheduledAt(context)
        if (at <= System.currentTimeMillis() || !arm(context, at)) return false
        if (old == at) return true
        if (!state(context).edit().putLong(AT, at).commit()) {
            state(context).edit().putLong(AT, old).apply()
            disarm(context, at)
            return false
        }
        disarm(context, old)
        return true
    }

    @Synchronized
    fun cancel(context: Context) {
        val at = scheduledAt(context)
        state(context).edit().remove(AT).commit()
        disarm(context, at)
    }

    @Synchronized
    fun restore(context: Context) {
        val at = scheduledAt(context)
        if (at == 0L) return
        if (System.currentTimeMillis() - at > LATE_LIMIT) cancel(context)
        else arm(context, at)
    }

    @Synchronized
    fun consume(context: Context, at: Long): Boolean {
        if (at <= 0 || at != scheduledAt(context)) return false
        val late = System.currentTimeMillis() - at
        if (late < 0) {
            // A clock adjustment may have moved the wake time into the future.
            arm(context, at)
            return false
        }
        state(context).edit().remove(AT).commit()
        return late <= LATE_LIMIT
    }

    fun dismiss(context: Context) {
        context.stopService(Intent(context, RingService::class.java))
    }

    fun refresh(context: Context) {
        context.sendBroadcast(Intent(REFRESH).setPackage(context.packageName))
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Alarms.DISMISS -> Alarms.dismiss(context)
            Alarms.FIRE -> {
                val at = intent.data?.lastPathSegment?.toLongOrNull() ?: return
                if (!Alarms.consume(context, at)) return
                val app = context.applicationContext
                RingService.start(app)
                if (app.getSystemService(UserManager::class.java)?.isUserUnlocked != true) return

                // Logging must never delay the sound or depend on a running Flutter engine.
                val result = goAsync()
                thread(name = "RecordWake") {
                    try {
                        recordWake(app, at)
                    } catch (e: Exception) {
                        Log.w("Alarms", "Wake reading unavailable", e)
                    } finally {
                        result.finish()
                        Alarms.refresh(app)
                    }
                }
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> {
                Alarms.restore(context)
                Alarms.refresh(context)
            }
        }
    }
}
