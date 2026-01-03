package ai.walkinlight.light.im

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import ai.walkinlight.light.MainActivity
import ai.walkinlight.light.R

/**
 * IM 前台服务
 *
 * 用于在 Android 8+ 上保持 XMPP 连接在后台运行。
 *
 * 功能：
 * - 显示持久通知表示消息服务运行中
 * - 持有 WakeLock 防止 CPU 休眠
 * - 点击通知跳转到应用
 *
 * 参考：Conversations XmppConnectionService
 */
class ImForegroundService : Service() {

    companion object {
        private const val TAG = "ImForegroundService"
        private const val NOTIFICATION_ID = 1001
        private const val CHANNEL_ID = "im_foreground_channel"
        private const val WAKELOCK_TAG = "AriseEdx:ImWakeLock"

        // 操作常量
        const val ACTION_START = "ai.walkinlight.light.im.ACTION_START"
        const val ACTION_STOP = "ai.walkinlight.light.im.ACTION_STOP"

        /**
         * 启动前台服务
         */
        fun start(context: Context) {
            val intent = Intent(context, ImForegroundService::class.java).apply {
                action = ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            Log.i(TAG, "Foreground service start requested")
        }

        /**
         * 停止前台服务
         */
        fun stop(context: Context) {
            val intent = Intent(context, ImForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            context.stopService(intent)
            Log.i(TAG, "Foreground service stop requested")
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var isRunning = false

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "Service created")
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                if (!isRunning) {
                    startForegroundWithNotification()
                    acquireWakeLock()
                    isRunning = true
                    Log.i(TAG, "Foreground service started")
                }
            }
            ACTION_STOP -> {
                stopForegroundService()
            }
            else -> {
                // 系统重启服务时没有 action，默认启动
                if (!isRunning) {
                    startForegroundWithNotification()
                    acquireWakeLock()
                    isRunning = true
                    Log.i(TAG, "Foreground service restarted by system")
                }
            }
        }

        // START_STICKY: 服务被杀死后系统会尝试重新创建
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? {
        return null
    }

    override fun onDestroy() {
        super.onDestroy()
        releaseWakeLock()
        isRunning = false
        Log.d(TAG, "Service destroyed")
    }

    /**
     * 创建通知渠道（Android 8.0+）
     */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "消息服务",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "保持消息服务在后台运行"
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }

            val notificationManager = getSystemService(NotificationManager::class.java)
            notificationManager.createNotificationChannel(channel)
            Log.d(TAG, "Notification channel created")
        }
    }

    /**
     * 启动前台服务并显示通知
     */
    private fun startForegroundWithNotification() {
        val notification = createNotification()
        startForeground(NOTIFICATION_ID, notification)
        Log.d(TAG, "Started foreground with notification")
    }

    /**
     * 创建前台服务通知
     */
    private fun createNotification(): Notification {
        // 点击通知打开应用
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Light")
            .setContentText("消息服务运行中")
            .setSmallIcon(android.R.drawable.ic_dialog_info) // TODO: 使用应用图标
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }

    /**
     * 获取 WakeLock 防止 CPU 休眠
     */
    private fun acquireWakeLock() {
        if (wakeLock == null) {
            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                WAKELOCK_TAG
            ).apply {
                setReferenceCounted(false)
            }
        }
        wakeLock?.acquire(10 * 60 * 1000L) // 10 分钟超时，防止永久持有
        Log.d(TAG, "WakeLock acquired")
    }

    /**
     * 释放 WakeLock
     */
    private fun releaseWakeLock() {
        wakeLock?.let {
            if (it.isHeld) {
                it.release()
                Log.d(TAG, "WakeLock released")
            }
        }
        wakeLock = null
    }

    /**
     * 停止前台服务
     */
    private fun stopForegroundService() {
        releaseWakeLock()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
        isRunning = false
        Log.i(TAG, "Foreground service stopped")
    }
}
