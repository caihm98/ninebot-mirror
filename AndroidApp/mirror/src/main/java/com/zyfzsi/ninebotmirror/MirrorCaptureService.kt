// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Display
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.zyfzsi.ninebotdash.core.ble.NinebotBLEConnectionState
import com.zyfzsi.ninebotdash.stream.AndroidNinebotStreamer

class MirrorCaptureService : Service() {
    companion object {
        const val ACTION_START = "com.zyfzsi.ninebotmirror.START_CAPTURE"
        const val ACTION_STOP = "com.zyfzsi.ninebotmirror.STOP_CAPTURE"
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
        private const val CHANNEL_ID = "ninebotmirror_capture"
        private const val NOTIFICATION_ID = 1201
    }

    private var mediaProjection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null
    private var mainHandler: Handler? = null
    private var displayManager: DisplayManager? = null
    private var displayListener: DisplayManager.DisplayListener? = null
    private var streamer: AndroidNinebotStreamer? = null
    private var lastRotation: Int = -1
    private var lastFrameUptimeMs: Long = 0L
    private var lastFps: Int = 15
    private var stopping: Boolean = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        MirrorGlobals.init(applicationContext)
        MirrorBleManager.init(applicationContext)
        mainHandler = Handler(mainLooper)
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopCapture()
            return START_NOT_STICKY
        }
        if (MirrorGlobals.captureActive) {
            MirrorGlobals.addLog("投屏服务已在运行")
            return START_NOT_STICKY
        }
        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, 0) ?: 0
        val resultData = if (Build.VERSION.SDK_INT >= 33) {
            intent?.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent?.getParcelableExtra(EXTRA_RESULT_DATA) as? Intent
        }
        if (resultData == null) {
            MirrorGlobals.captureStatus = "未获得屏幕录制权限"
            stopSelf()
            return START_NOT_STICKY
        }

        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        val settings = MirrorGlobals.settings
        val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val projection = manager.getMediaProjection(resultCode, resultData)
        if (projection == null) {
            MirrorGlobals.captureStatus = "创建屏幕录制会话失败"
            stopSelf()
            return START_NOT_STICKY
        }
        mediaProjection = projection

        val thread = HandlerThread("ninebotmirror-capture").also { it.start() }
        captureThread = thread
        captureHandler = Handler(thread.looper)

        val callback = object : MediaProjection.Callback() {
            override fun onStop() {
                if (!stopping) {
                    MirrorGlobals.addLog("系统结束了屏幕录制")
                    stopCapture()
                }
            }
        }
        projectionCallback = callback
        projection.registerCallback(callback, mainHandler)

        val uiStreamer = AndroidNinebotStreamer(applicationContext)
        streamer = uiStreamer
        lastFps = settings.targetFps.coerceIn(8, settings.targetModel.maxFps)
        uiStreamer.start(
            targetIP = settings.targetIP.trim().ifEmpty { settings.targetModel.defaultIp },
            model = settings.targetModel,
            fps = lastFps
        )

        MirrorGlobals.captureActive = true
        MirrorGlobals.captureStatus = "正在投屏 · ${settings.targetModel.displayName}"
        MirrorGlobals.addLog("开始屏幕镜像 → ${settings.targetIP.ifEmpty { settings.targetModel.defaultIp }} (${settings.targetModel.displayName})")

        displayManager = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val listener = object : DisplayManager.DisplayListener {
            override fun onDisplayAdded(displayId: Int) = Unit
            override fun onDisplayRemoved(displayId: Int) = Unit
            override fun onDisplayChanged(displayId: Int) {
                if (displayId == Display.DEFAULT_DISPLAY) {
                    captureHandler?.post {
                        val rotation = currentDisplayRotation()
                        if (rotation != lastRotation) {
                            recreateVirtualDisplay()
                        }
                    }
                }
            }
        }
        displayListener = listener
        displayManager?.registerDisplayListener(listener, mainHandler)

        captureHandler?.post {
            try {
                recreateVirtualDisplay()
            } catch (t: Throwable) {
                MirrorGlobals.addLog("创建虚拟屏幕失败：${t.message ?: t.javaClass.simpleName}")
                mainHandler?.post { stopCapture() }
            }
        }
        return START_NOT_STICKY
    }

    private fun currentDisplayRotation(): Int {
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        @Suppress("DEPRECATION")
        return wm.defaultDisplay.rotation
    }

    private fun recreateVirtualDisplay() {
        val projection = mediaProjection ?: return
        if (stopping || !MirrorGlobals.captureActive) return
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        @Suppress("DEPRECATION")
        val display = wm.defaultDisplay
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        display.getRealMetrics(metrics)
        val width = maxOf(1, metrics.widthPixels)
        val height = maxOf(1, metrics.heightPixels)
        val density = maxOf(1, metrics.densityDpi)
        val rotation = display.rotation

        try {
            virtualDisplay?.release()
            imageReader?.close()
        } catch (_: Throwable) {
        }

        val reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2)
        imageReader = reader
        lastRotation = rotation
        reader.setOnImageAvailableListener({ r ->
            handleImageAvailable(r)
        }, captureHandler)

        virtualDisplay = projection.createVirtualDisplay(
            "NinebotMirror",
            width,
            height,
            density,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface,
            null,
            captureHandler
        )
        MirrorGlobals.addLog("虚拟屏幕 ${width}×${height} rotation=$rotation")
    }

    private fun handleImageAvailable(reader: ImageReader) {
        if (stopping || !MirrorGlobals.captureActive) return
        val image = try { reader.acquireLatestImage() } catch (_: Throwable) { null } ?: return
        try {
            val settings = MirrorGlobals.settings
            val now = SystemClock.uptimeMillis()
            val fps = settings.targetFps.coerceIn(8, settings.targetModel.maxFps)
            if (fps != lastFps) {
                lastFps = fps
                streamer?.updateFps(fps)
            }
            val frameInterval = (1000L / fps).coerceAtLeast(1L)
            if (now - lastFrameUptimeMs < frameInterval) return
            lastFrameUptimeMs = now

            val source = imageToBitmap(image) ?: return
            val demo = settings.hudDemoMode
            val hudAllowed = demo || MirrorGlobals.bleState is NinebotBLEConnectionState.Connected
            val telemetry = if (demo) MirrorCompositor.demoTelemetry() else MirrorGlobals.telemetry
            val frame = MirrorCompositor.compose(source, settings, telemetry, hudAllowed)
            streamer?.submitFrame(frame)
            frame.recycle()
        } catch (t: Throwable) {
            MirrorGlobals.addLog("处理画面失败：${t.message ?: t.javaClass.simpleName}")
        } finally {
            try { image.close() } catch (_: Throwable) {}
        }
    }

    private fun imageToBitmap(image: Image): Bitmap? {
        val plane = image.planes.firstOrNull() ?: return null
        val width = image.width
        val height = image.height
        if (width <= 0 || height <= 0) return null
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride
        val rowPadding = rowStride - pixelStride * width
        val paddedWidth = width + maxOf(0, rowPadding / maxOf(1, pixelStride))
        val padded = Bitmap.createBitmap(paddedWidth, height, Bitmap.Config.ARGB_8888)
        try {
            padded.copyPixelsFromBuffer(plane.buffer)
            if (paddedWidth == width) return padded
            val cropped = Bitmap.createBitmap(padded, 0, 0, width, height)
            padded.recycle()
            return cropped
        } catch (t: Throwable) {
            padded.recycle()
            throw t
        }
    }

    private fun stopCapture() {
        if (stopping) return
        stopping = true
        MirrorGlobals.captureActive = false
        MirrorGlobals.captureStatus = "未开始投屏"
        displayListener?.let { displayManager?.unregisterDisplayListener(it) }
        displayListener = null
        try { virtualDisplay?.release() } catch (_: Throwable) {}
        virtualDisplay = null
        try { imageReader?.close() } catch (_: Throwable) {}
        imageReader = null
        projectionCallback?.let { callback ->
            try { mediaProjection?.unregisterCallback(callback) } catch (_: Throwable) {}
        }
        try { mediaProjection?.stop() } catch (_: Throwable) {}
        mediaProjection = null
        try { streamer?.stop() } catch (_: Throwable) {}
        streamer = null
        captureHandler?.removeCallbacksAndMessages(null)
        captureThread?.quitSafely()
        captureThread = null
        captureHandler = null
        MirrorGlobals.addLog("屏幕镜像已停止")
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Throwable) {}
        stopSelf()
    }

    override fun onDestroy() {
        if (!stopping) stopCapture()
        super.onDestroy()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "屏幕镜像",
                NotificationManager.IMPORTANCE_LOW
            ).apply { description = "NinebotMirror 屏幕镜像运行状态" }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this, 1, openIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val stopIntent = Intent(this, MirrorCaptureService::class.java).setAction(ACTION_STOP)
        val stopPending = PendingIntent.getService(
            this, 2, stopIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher)
            .setContentTitle("NinebotMirror 正在投屏")
            .setContentText("屏幕镜像与车辆蓝牙 HUD 运行中")
            .setOngoing(true)
            .setContentIntent(openPending)
            .addAction(R.drawable.ic_launcher, "停止投屏", stopPending)
        return builder.build()
    }
}
