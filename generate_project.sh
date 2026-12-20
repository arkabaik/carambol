#!/usr/bin/env bash
set -euo pipefail

mkdir -p app/src/main/java/com/carrom/aim
mkdir -p app/src/main/res/layout
mkdir -p app/src/main/res/values
mkdir -p app/src/main/res/drawable

cat > settings.gradle <<'EOF'
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "CarromAimOverlay"
include ':app'
EOF

cat > build.gradle <<'EOF'
plugins {
    id 'com.android.application' version '8.5.2' apply false
    id 'org.jetbrains.kotlin.android' version '1.9.24' apply false
}
EOF

cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx2048m
android.useAndroidX=true
kotlin.code.style=official
EOF

cat > app/build.gradle <<'EOF'
plugins {
    id 'com.android.application'
    id 'org.jetbrains.kotlin.android'
}

android {
    namespace 'com.carrom.aim'
    compileSdk 34
    defaultConfig {
        applicationId "com.carrom.aim"
        minSdk 26
        targetSdk 34
        versionCode 2
        versionName "1.1"
    }
    buildTypes {
        release { minifyEnabled false }
    }
    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = '17' }
}

dependencies {
    implementation 'androidx.core:core-ktx:1.13.1'
    implementation 'androidx.appcompat:appcompat:1.7.0'
}
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <application
        android:allowBackup="true"
        android:label="Karma Predict"
        android:icon="@drawable/ic_launcher"
        android:theme="@style/Theme.AppCompat.DayNight.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <service android:name=".AimOverlayService"
                 android:exported="false"
                 android:foregroundServiceType="mediaProjection" />
    </application>
</manifest>
EOF

cat > app/src/main/res/layout/activity_main.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:gravity="center"
    android:padding="32dp"
    android:background="#0A0A0A">

    <TextView
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="KARMA PREDICT"
        android:textColor="#33E0FF"
        android:textSize="28sp"
        android:textStyle="bold" />

    <TextView
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:text="Carrom Pool Aim Assistant"
        android:textColor="#AAAAAA"
        android:textSize="14sp" />

    <Button android:id="@+id/btnOverlay"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="48dp"
        android:text="Aktifkan &amp; Buka Carrom"
        android:textAllCaps="false" />

    <Button android:id="@+id/btnCapture"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="16dp"
        android:text="Izinkan Deteksi Layar"
        android:textAllCaps="false" />

    <Button android:id="@+id/btnClose"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="16dp"
        android:text="Matikan Overlay"
        android:textAllCaps="false" />
</LinearLayout>
EOF

cat > app/src/main/java/com/carrom/aim/Geometry.kt <<'EOF'
package com.carrom.aim

import kotlin.math.hypot

data class Vec2(val x: Float, val y: Float)
data class RectFlike(val left: Float, val top: Float, val right: Float, val bottom: Float)

object Geometry {
    private data class Hit(val point: Vec2, val normal: Vec2)

    fun predictPath(start: Vec2, aim: Vec2, boardRect: RectFlike, maxBounces: Int = 3): List<Vec2> {
        val points = mutableListOf(start)
        var cur = start
        var dir = normalize(Vec2(aim.x - start.x, aim.y - start.y))
        repeat(maxBounces) {
            val hit = rayRectIntersection(cur, dir, boardRect) ?: return points
            points.add(hit.point)
            dir = reflect(dir, hit.normal)
            cur = hit.point
        }
        return points
    }

    private fun rayRectIntersection(o: Vec2, d: Vec2, r: RectFlike): Hit? {
        val cands = mutableListOf<Pair<Float, Hit>>()
        if (d.x < 0f) {
            val t = (r.left - o.x) / d.x
            if (t > 0f) { val y = o.y + d.y * t; if (y in r.top..r.bottom) cands.add(t to Hit(Vec2(r.left, y), Vec2(1f, 0f))) }
        }
        if (d.x > 0f) {
            val t = (r.right - o.x) / d.x
            if (t > 0f) { val y = o.y + d.y * t; if (y in r.top..r.bottom) cands.add(t to Hit(Vec2(r.right, y), Vec2(-1f, 0f))) }
        }
        if (d.y < 0f) {
            val t = (r.top - o.y) / d.y
            if (t > 0f) { val x = o.x + d.x * t; if (x in r.left..r.right) cands.add(t to Hit(Vec2(x, r.top), Vec2(0f, 1f))) }
        }
        if (d.y > 0f) {
            val t = (r.bottom - o.y) / d.y
            if (t > 0f) { val x = o.x + d.x * t; if (x in r.left..r.right) cands.add(t to Hit(Vec2(x, r.bottom), Vec2(0f, -1f))) }
        }
        return cands.minByOrNull { it.first }?.second
    }

    private fun normalize(v: Vec2): Vec2 {
        val len = hypot(v.x, v.y)
        return if (len == 0f) Vec2(1f, 0f) else Vec2(v.x / len, v.y / len)
    }

    private fun reflect(d: Vec2, n: Vec2): Vec2 {
        val dot = d.x * n.x + d.y * n.y
        return normalize(Vec2(d.x - 2f * dot * n.x, d.y - 2f * dot * n.y))
    }

    fun lineHitsCircle(start: Vec2, dir: Vec2, center: Vec2, radius: Float): Boolean {
        val cx = center.x - start.x
        val cy = center.y - start.y
        val t = cx * dir.x + cy * dir.y
        if (t < 0f) return false
        val px = start.x + dir.x * t
        val py = start.y + dir.y * t
        return hypot(center.x - px, center.y - py) <= radius
    }
}
EOF

cat > app/src/main/java/com/carrom/aim/CoinDetector.kt <<'EOF'
package com.carrom.aim

import android.graphics.Bitmap
import kotlin.math.hypot

/**
 * Deteksi kasar berbasis warna:
 * - Striker: cakram putih besar di area bawah-tengah (radius lebih besar dari koin)
 * - Koin putih: piksel cerah (R,G,B > 200) membentuk blob bulat
 * - Koin hitam: piksel gelap (R,G,B < 70) di dalam area papan
 *
 * Bukan ML — cukup untuk auto-aim awal. Akurasi tergantung pencahayaan & skin papan.
 */
object CoinDetector {

    data class Result(
        val striker: Vec2?,
        val board: RectFlike,
        val coinsWhite: List<Vec2>,
        val coinsBlack: List<Vec2>
    )

    fun detect(bitmap: Bitmap): Result {
        val w = bitmap.width
        val h = bitmap.height
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)

        // Board kira-kira di 25%–75% tinggi layar, full lebar dengan margin 5%
        val board = RectFlike(w * 0.05f, h * 0.25f, w * 0.95f, h * 0.75f)

        // Cari striker: blob putih besar di area bawah papan (tengah horizontal)
        var strikerX = 0f; var strikerY = 0f; var strikerCount = 0
        val bottomMin = (board.bottom - (board.bottom - board.top) * 0.25f).toInt()
        val bottomMax = board.bottom.toInt()
        for (y in bottomMin until bottomMax) {
            for (x in (w * 0.25f).toInt() until (w * 0.75f).toInt()) {
                val p = pixels[y * w + x]
                val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF
                if (r > 220 && g > 220 && b > 220) {
                    strikerX += x; strikerY += y; strikerCount++
                }
            }
        }
        val striker = if (strikerCount > 200) Vec2(strikerX / strikerCount, strikerY / strikerCount) else null

        // Koin: sample grid di dalam board, cluster dengan step 20px
        val whiteClusters = mutableListOf<Vec2>()
        val blackClusters = mutableListOf<Vec2>()
        val step = 24
        var y = board.top.toInt()
        while (y < board.bottom) {
            var x = board.left.toInt()
            while (x < board.right) {
                val p = pixels[y * w + x]
                val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF
                val isWhite = r > 210 && g > 210 && b > 210
                val isBlack = r < 60 && g < 60 && b < 60
                if (isWhite) whiteClusters.add(Vec2(x.toFloat(), y.toFloat()))
                if (isBlack) blackClusters.add(Vec2(x.toFloat(), y.toFloat()))
                x += step
            }
            y += step
        }
        return Result(striker, board, mergeClusters(whiteClusters, 40f), mergeClusters(blackClusters, 40f))
    }

    private fun mergeClusters(points: List<Vec2>, radius: Float): List<Vec2> {
        val out = mutableListOf<Vec2>()
        for (p in points) {
            val near = out.firstOrNull { hypot(it.x - p.x, it.y - p.y) < radius }
            if (near == null) out.add(p)
        }
        return out
    }

    /** Koin terdekat dari striker yang berada di arah aim (dot product > 0) */
    fun pickTarget(striker: Vec2, aim: Vec2, coins: List<Vec2>): Vec2? {
        val dx = aim.x - striker.x; val dy = aim.y - striker.y
        val len = hypot(dx, dy); if (len == 0f) return null
        val ux = dx / len; val uy = dy / len
        return coins.minByOrNull { c ->
            val vx = c.x - striker.x; val vy = c.y - striker.y
            val proj = vx * ux + vy * uy
            val perp = hypot(vx - ux * proj, vy - uy * proj)
            if (proj < 0) 99999f else perp * 4f + proj
        }
    }
}
EOF

cat > app/src/main/java/com/carrom/aim/AimCanvasView.kt <<'EOF'
package com.carrom.aim

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PointF
import android.graphics.RectF
import android.view.View
import kotlin.math.atan2
import kotlin.math.hypot

class AimCanvasView(context: Context) : View(context) {
    private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; strokeWidth = 5f; style = Paint.Style.STROKE
        pathEffect = android.graphics.DashPathEffect(floatArrayOf(24f, 16f), 0f)
    }
    private val solidPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; strokeWidth = 4f; style = Paint.Style.STROKE
    }
    private val arrowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; style = Paint.Style.FILL
    }
    private val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; style = Paint.Style.FILL
    }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(150, 0, 255, 255); style = Paint.Style.STROKE; strokeWidth = 4f
    }
    private val targetPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.RED; style = Paint.Style.STROKE; strokeWidth = 5f
    }

    var path: List<Vec2> = emptyList()
    var striker: Vec2? = null
    var target: Vec2? = null
    var coins: List<Vec2> = emptyList()

    init { setBackgroundColor(Color.TRANSPARENT) }

    fun update(coinsList: List<Vec2>, strikerPos: Vec2?, targetPos: Vec2?, pathPoints: List<Vec2>) {
        coins = coinsList; striker = strikerPos; target = targetPos; path = pathPoints
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)

        // Draw detected coins (small dots)
        for (c in coins) {
            canvas.drawCircle(c.x, c.y, 12f, ringPaint)
        }

        // Draw path
        for (i in 1 until path.size) {
            val a = path[i - 1]; val b = path[i]
            if (i == 1) {
                canvas.drawLine(a.x, a.y, b.x, b.y, solidPaint)
            } else {
                canvas.drawLine(a.x, a.y, b.x, b.y, linePaint)
            }
            drawArrowHead(canvas, a, b)
        }

        striker?.let { canvas.drawCircle(it.x, it.y, 22f, dotPaint) }
        target?.let { canvas.drawCircle(it.x, it.y, 30f, targetPaint) }
    }

    private fun drawArrowHead(canvas: Canvas, a: Vec2, b: Vec2) {
        val dx = b.x - a.x; val dy = b.y - a.y
        val len = hypot(dx, dy); if (len < 10f) return
        val ux = dx / len; val uy = dy / len
        val tip = PointF(b.x, b.y)
        val left = PointF(b.x - 28f * ux + 12f * -uy, b.y - 28f * uy + 12f * ux)
        val right = PointF(b.x - 28f * ux - 12f * -uy, b.y - 28f * uy - 12f * ux)
        val path = Path().apply {
            moveTo(tip.x, tip.y); lineTo(left.x, left.y); lineTo(right.x, right.y); close()
        }
        canvas.drawPath(path, arrowPaint)
    }
}
EOF

cat > app/src/main/java/com/carrom/aim/AimOverlayService.kt <<'EOF'
package com.carrom.aim

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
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
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import kotlin.concurrent.thread

class AimOverlayService : Service() {

    private lateinit var wm: WindowManager
    private lateinit var overlay: AimCanvasView
    private var controlView: View? = null
    private var projection: MediaProjection? = null
    private var vd: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private val handler = Handler(Looper.getMainLooper())
    private var captureThread: Thread? = null

    private var currentCoins = listOf<Vec2>()
    private var currentStriker: Vec2? = null
    private var currentTarget: Vec2? = null

    override fun onCreate() {
        super.onCreate()
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        startForeground(1, buildNotification())

        // 1) OVERLAY — NOT TOUCHABLE, biar game tetap bisa disentuh
        overlay = AimCanvasView(this)
        val overlayParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )
        overlayParams.gravity = Gravity.TOP or Gravity.START
        wm.addView(overlay, overlayParams)

        // 2) CONTROL FAB kecil yang BISA disentuh untuk atur arah (drag)
        addControlFab()
    }

    private fun addControlFab() {
        val fab = View(this).apply {
            setBackgroundColor(android.graphics.Color.argb(200, 0, 180, 255))
            // kecil di tengah kanan layar
        }
        val size = (48 * resources.displayMetrics.density).toInt()
        val params = WindowManager.LayoutParams(
            size, size,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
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
                MotionEvent.ACTION_UP -> {
                    // Tap = toggle detection; panjang drag = pindah posisi
                }
            }
            true
        }
        wm.addView(fab, params)
        controlView = fab
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Kalau dikirim resultCode & data MediaProjection — mulai capture
        if (intent != null) {
            val rc = intent.getIntExtra("resultCode", -1)
            val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                intent.getParcelableExtra("data", Intent::class.java)
            else
                @Suppress("DEPRECATION") intent.getParcelableExtra("data")
            if (rc != -1 && data != null && projection == null) {
                val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                projection = mgr.getMediaProjection(rc, data)
                startCapture()
            }
        }
        return START_STICKY
    }

    private fun startCapture() {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        wm.defaultDisplay.getRealMetrics(metrics)
        val w = metrics.widthPixels; val h = metrics.heightPixels; val dpi = metrics.densityDpi

        reader = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 2)
        projection?.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() { reader?.close(); reader = null }
        }, handler)

        val dm = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        vd = projection?.createVirtualDisplay(
            "carrom-cap", w, h, dpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader?.surface, null, handler
        )

        // Capture loop tiap 500ms → detect → update overlay
        captureThread?.interrupt()
        captureThread = thread(name = "carrom-cap") {
            while (!Thread.currentThread().isInterrupted) {
                try {
                    val img = reader?.acquireLatestImage()
                    if (img != null) {
                        val plane = img.planes[0]
                        val rowStride = plane.rowStride
                        val pixelStride = plane.pixelStride
                        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                        val buf = bmp.copyPixelsFromBuffer(plane.buffer)
                        img.close()

                        // Only detect if user enabled
                        if (captureEnabled) {
                        
