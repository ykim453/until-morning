package kr.yesol.morning

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log

/** Runs independently of Flutter, including while the device is still locked after a reboot. */
class RingService : Service() {
    companion object {
        const val CHANNEL_ID = "morning_wake"
        private const val NOTIFICATION_ID = 701
        private const val LIMIT_MS = 5 * 60_000L
        private val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        private val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        private var wakeLock: PowerManager.WakeLock? = null

        private fun keepAwake(context: Context, timeout: Long) {
            val power = context.getSystemService(PowerManager::class.java) ?: return
            val lock = wakeLock ?: power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Morning:Ring")
                .also { it.setReferenceCounted(false) }
            wakeLock = lock
            lock.acquire(timeout)
        }

        private fun releaseLock() {
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = null
        }

        fun start(context: Context) {
            // Bridge the interval between BroadcastReceiver return and service startup.
            if (!Alarms.isRinging) keepAwake(context, 15_000)
            try {
                checkNotNull(context.startForegroundService(Intent(context, RingService::class.java)))
            } catch (e: RuntimeException) {
                releaseLock()
                postFallback(context, e)
            }
        }

        // A restricted device may reject a foreground service. Let Android play a
        // notification on a separate audible channel if this happens.
        private fun postFallback(context: Context, cause: Exception) {
            Log.w("RingService", "Falling back to a system alarm notification", cause)
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val channel = NotificationChannel("morning_backup", "기상 알림", NotificationManager.IMPORTANCE_HIGH)
                .apply {
                    setSound(alarmUri, attributes)
                    enableVibration(true)
                }
            try {
                manager.createNotificationChannel(channel)
                val notification = Notification.Builder(context, channel.id)
                    .setSmallIcon(R.drawable.ic_alarm)
                    .setContentTitle("일어날 시간이에요")
                    .setContentText("기상 알람을 켤 수 없어 알림으로 알려드려요.")
                    .setCategory(Notification.CATEGORY_ALARM)
                    .setContentIntent(PendingIntent.getActivity(
                        context, 1, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
                    ))
                    .setTimeoutAfter(60_000)
                    .setAutoCancel(true)
                    .build()
                manager.notify(NOTIFICATION_ID + 1, notification)
            } catch (e: RuntimeException) {
                Log.w("RingService", "Unable to post alarm notification", e)
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        .setAudioAttributes(attributes)
        .build()
    private var player: MediaPlayer? = null
    private var beeper: ToneGenerator? = null
    private var vibrator: Vibrator? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Alarms.isRinging) return START_NOT_STICKY
        try {
            startForeground(NOTIFICATION_ID, notification())
        } catch (e: RuntimeException) {
            postFallback(this, e)
            stopSelf()
            return START_NOT_STICKY
        }
        Alarms.isRinging = true
        keepAwake(this, LIMIT_MS + 5_000)
        handler.postDelayed({ stopSelf() }, LIMIT_MS)
        runCatching { getSystemService(AudioManager::class.java)?.requestAudioFocus(focus) }
        playAlarm()
        runCatching { vibrate() }.onFailure { Log.w("RingService", "No vibration", it) }
        Alarms.refresh(this)
        return START_NOT_STICKY
    }

    private fun notification(): Notification {
        val channel = NotificationChannel(CHANNEL_ID, "기상 알람", NotificationManager.IMPORTANCE_HIGH)
            .apply {
                // Sound and vibration are looped and stopped together by the service.
                setSound(null, attributes)
                enableVibration(false)
                setShowBadge(false)
            }
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, RingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE
        )
        val dismiss = PendingIntent.getBroadcast(
            this, 0, Intent(this, AlarmReceiver::class.java).setAction(Alarms.DISMISS),
            PendingIntent.FLAG_IMMUTABLE
        )
        val action = Notification.Action.Builder(
            Icon.createWithResource(this, R.drawable.ic_alarm), "알람 끄기", dismiss
        ).build()
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_alarm)
            .setContentTitle("일어날 시간이에요")
            .setContentText("기상 알람이 울리고 있어요.")
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_ALARM)
            .setOngoing(true)
            .setContentIntent(open)
            .setFullScreenIntent(open, true)
            .setDeleteIntent(dismiss)
            .addAction(action)
            .apply {
                if (Build.VERSION.SDK_INT >= 31) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                }
            }
            .build()
    }

    private fun playAlarm() {
        try {
            val alarm = MediaPlayer()
            player = alarm
            alarm.setAudioAttributes(attributes)
            alarm.setOnErrorListener { _, _, _ -> useBeeper(); true }
            alarm.setOnPreparedListener {
                if (player === it) runCatching { it.start() }.onFailure { useBeeper() }
            }
            alarm.setDataSource(this, alarmUri)
            alarm.isLooping = true
            alarm.prepareAsync()
            handler.postDelayed({
                if (player === alarm && !runCatching { alarm.isPlaying }.getOrDefault(false)) useBeeper()
            }, 4_000)
        } catch (e: Exception) {
            useBeeper()
        }
    }

    private fun useBeeper() {
        if (!Alarms.isRinging || beeper != null) return
        player?.release()
        player = null
        beeper = runCatching { ToneGenerator(AudioManager.STREAM_ALARM, 85) }.getOrNull() ?: return
        val pulse = object : Runnable {
            override fun run() {
                val tone = beeper ?: return
                tone.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 850)
                handler.postDelayed(this, 1_300)
            }
        }
        pulse.run()
    }

    @Suppress("DEPRECATION")
    private fun vibrate() {
        val device = if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            getSystemService(Vibrator::class.java)
        } ?: return
        if (!device.hasVibrator()) return
        vibrator = device
        val effect = VibrationEffect.createWaveform(longArrayOf(0, 500, 350, 500, 1200), 0)
        if (Build.VERSION.SDK_INT >= 33) {
            device.vibrate(effect, VibrationAttributes.Builder().setUsage(VibrationAttributes.USAGE_ALARM).build())
        } else {
            device.vibrate(effect, attributes)
        }
    }

    override fun onDestroy() {
        Alarms.isRinging = false
        handler.removeCallbacksAndMessages(null)
        player?.release()
        beeper?.release()
        runCatching { vibrator?.cancel() }
        runCatching { getSystemService(AudioManager::class.java)?.abandonAudioFocusRequest(focus) }
        releaseLock()
        stopForeground(STOP_FOREGROUND_REMOVE)
        sendBroadcast(Intent(Alarms.STOPPED).setPackage(packageName))
        Alarms.refresh(this)
        super.onDestroy()
    }
}
