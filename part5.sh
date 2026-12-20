#!/usr/bin/env bash
set -e

cat > app/src/main/java/com/carrom/aim/AimOverlayService.kt <<'EOF'
package com.carrom.aim

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.DisplayMetrics
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import kotlin.concurrent.thread

class AimOverlayService : Service() {
    private val TAG = "KarmaPredict"
    private lateinit var wm: WindowManager
    private lateinit var overlay: AimCanvasView
    private var controlView: View? = null
    private var projection: MediaProjection? = null
    private var vd: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private val handler = Handler(Looper.getMainLooper())
    private var captureThread: Thread? = null
    private var captureEnabled = true
    private var overlayAdded = false

    override fun onCreate() {
        super.onCreate()
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        createChannel()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(1, buildNotification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
            } else {
                startForeground(1, buildNotification())
            }
        } catch (e: Exception) {
            Log.e(TAG, "startForeground err", e)
            stopSelf()
            return
        }
        Log.d(TAG, "service created, waiting for capture intent")
    }

    private fun ensureOverlay() {
        if (overlayAdded) return
        overlay = AimCanvasView(this)
        val overlayParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )
        overlayParams.gravity = Gravity.TOP or Gravity.START
        wm.addView(overlay, overlayParams)
        overlayAdded = true
        Log.d(TAG, "Overlay added")

        // Draw placeholder line immediately so user knows overlay is alive
        val w = resources.displayMetrics.widthPixels.toFloat()
        val h = resources.displayMetrics.heightPixels.toFloat()
        overlay.update(emptyList(), Vec2(w * 0.5f, h * 0.72f), null,
            listOf(Vec2(w * 0.5f, h * 0.72f), Vec2(w * 0.5f, h * 0.30f)))
    }

    private fun addControlFab() {
        if (controlView != null) return
        val fab = View(this).apply {
            setBackgroundColor(android.graphics.Color.argb(200, 0, 180, 255))
        }
        val size = (48 * resources.displayMetrics.density).toInt()
        val params = WindowManager.LayoutParams(
            size, size,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = 16; y = 300
        }
        var initialY = 0; var initialTouchY = 0f
        fab.setOnTouchListener { _, ev ->
            when (ev.action) {
                MotionEvent.ACTION_DOWN -> { initialY = params.y; initialTouchY = ev.rawY }
                MotionEvent.ACTION_MOVE -> {
                    params.y = initialY + (ev.rawY - initialTouchY).toInt()
                    wm.updateViewLayout(fab, params)
                }
            }
            true
        }
        wm.addView(fab, params)
        controlView = fab
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "onStartCommand called, intent=${intent != null}")
        ensureOverlay()
        addControlFab()

        if (intent != null) {
            val rc = intent.getIntExtra("resultCode", -1)
            val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                intent.getParcelableExtra("data", Intent::class.java)
            else
                @Suppress("DEPRECATION") intent.getParcelableExtra("data")
            Log.d(TAG, "rc=$rc data=${data != null} projection=${projection != null}")
            if (rc != -1 && data != null && projection == null) {
                val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                try {
                    projection = mgr.getMediaProjection(rc, data)
                } catch (e: Exception) {
                    Log.e(TAG, "getMediaProjection err", e)
                }
                Log.d(TAG, "projection=${projection != null}")
                if (projection != null) startCapture()
            }
        }
        return START_STICKY
    }

    private fun startCapture() {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        wm.defaultDisplay.getRealMetrics(metrics)
        val w = metrics.widthPixels; val h = metrics.heightPixels; val dpi = metrics.densityDpi
        Log.d(TAG, "startCapture w=$w h=$h dpi=$dpi")

        reader = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 2)
        projection?.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() { reader?.close(); reader = null; Log.d(TAG, "projection stopped") }
        }, handler)

        val dm = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        vd = projection?.createVirtualDisplay(
            "carrom-cap", w, h, dpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader?.surface, null, handler
        )
        Log.d(TAG, "vd=${vd != null}")

        captureThread?.interrupt()
        captureThread = thread(name = "carrom-cap") {
            var frameCount = 0
            while (!Thread.currentThread().isInterrupted) {
                try {
                    val img = reader?.acquireLatestImage()
                    if (img != null) {
                        val plane = img.planes[0]
                        val rowStride = plane.rowStride
                        val pixelStride = plane.pixelStride
                        val bufW = rowStride / pixelStride
                        val bmpFull = Bitmap.createBitmap(bufW, h, Bitmap.Config.ARGB_8888)
                        bmpFull.copyPixelsFromBuffer(plane.buffer)
                        img.close()
                        val bmp = if (bufW != w) Bitmap.createBitmap(bmpFull, 0, 0, w, h) else bmpFull
                        frameCount++
                        if (frameCount % 10 == 0) Log.d(TAG, "frame #$frameCount")

                        if (captureEnabled) {
                            val res = CoinDetector.detect(bmp)
                            val allCoins = res.coinsWhite + res.coinsBlack + res.coinsBlue
                            var striker = res.striker
                            if (striker == null) {
                                striker = Vec2(w * 0.5f, h * 0.72f)
                            }
                            val defaultAim = Vec2(striker.x, striker.y - 500f)
                            val target = CoinDetector.pickTarget(striker, defaultAim, allCoins)
                            val path = if (target != null) Geometry.predictPath(striker, target, res.board, 3)
                                       else listOf(striker, Vec2(striker.x, striker.y - 600f))
                            handler.post {
                                if (overlayAdded) overlay.update(allCoins, striker, target, path)
                            }
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "capture err", e)
                }
                Thread.sleep(300)
            }
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        captureThread?.interrupt()
        reader?.close()
        vd?.release()
        projection?.stop()
        if (::overlay.isInitialized) wm.removeView(overlay)
        controlView?.let { wm.removeView(it) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel("aim_ch", "Karma Predict", NotificationManager.IMPORTANCE_LOW))
        }
    }

    private fun buildNotification(): Notification {
        return Notification.Builder(this, "aim_ch")
            .setContentTitle("Karma Predict aktif")
            .setContentText("Overlay jalan — buka Carrom Pool")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .build()
    }
}
EOF
echo "[part5 fixed v3 — placeholder line + ensureOverlay]"
