#!/usr/bin/env bash
set -euo pipefail

mkdir -p app/src/main/java/com/carrom/aim
mkdir -p app/src/main/res/layout
mkdir -p app/src/main/res/values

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
        versionCode 1
        versionName "1.0"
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
        android:label="Carrom Aim"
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
    android:background="#111111">

    <Button android:id="@+id/btnOverlay"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:text="Aktifkan Garis Bantu (Overlay)"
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

    fun predictPath(
        start: Vec2,
        aim: Vec2,
        boardRect: RectFlike,
        maxBounces: Int = 3
    ): List<Vec2> {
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
            if (t > 0f) {
                val y = o.y + d.y * t
                if (y in r.top..r.bottom) cands.add(t to Hit(Vec2(r.left, y), Vec2(1f, 0f)))
            }
        }
        if (d.x > 0f) {
            val t = (r.right - o.x) / d.x
            if (t > 0f) {
                val y = o.y + d.y * t
                if (y in r.top..r.bottom) cands.add(t to Hit(Vec2(r.right, y), Vec2(-1f, 0f)))
            }
        }
        if (d.y < 0f) {
            val t = (r.top - o.y) / d.y
            if (t > 0f) {
                val x = o.x + d.x * t
                if (x in r.left..r.right) cands.add(t to Hit(Vec2(x, r.top), Vec2(0f, 1f)))
            }
        }
        if (d.y > 0f) {
            val t = (r.bottom - o.y) / d.y
            if (t > 0f) {
                val x = o.x + d.x * t
                if (x in r.left..r.right) cands.add(t to Hit(Vec2(x, r.bottom), Vec2(0f, -1f)))
            }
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
}
EOF

cat > app/src/main/java/com/carrom/aim/AimCanvasView.kt <<'EOF'
package com.carrom.aim

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View
import kotlin.math.hypot

class AimCanvasView(context: Context) : View(context) {
    private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; strokeWidth = 4f; style = Paint.Style.STROKE
    }
    private val dashPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(180, 0, 255, 255); strokeWidth = 3f; style = Paint.Style.STROKE
    }
    private val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.CYAN; style = Paint.Style.FILL
    }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(140, 0, 255, 255); style = Paint.Style.STROKE; strokeWidth = 4f
    }

    var startPoint: Vec2? = null
    var aimPoint: Vec2? = null
    var pathPoints: List<Vec2> = emptyList()
    var onAimChange: ((Vec2) -> Unit)? = null

    init {
        setBackgroundColor(Color.TRANSPARENT)
        isClickable = true
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        pathPoints.forEachIndexed { i, p ->
            if (i == 0) return@forEachIndexed
            val prev = pathPoints[i - 1]
            if (i == 1) canvas.drawLine(prev.x, prev.y, p.x, p.y, linePaint)
            else drawDashed(canvas, prev, p)
            canvas.drawCircle(p.x, p.y, 8f, dotPaint)
        }
        startPoint?.let { canvas.drawCircle(it.x, it.y, 10f, dotPaint) }
        aimPoint?.let { canvas.drawCircle(it.x, it.y, 16f, ringPaint) }
    }

    private fun drawDashed(canvas: Canvas, a: Vec2, b: Vec2) {
        val dx = b.x - a.x; val dy = b.y - a.y
        val len = hypot(dx, dy); if (len == 0f) return
        var pos = 0f
        while (pos < len) {
            val end = (pos + 12f).coerceAtMost(len)
            canvas.drawLine(
                a.x + dx * pos / len, a.y + dy * pos / len,
                a.x + dx * end / len, a.y + dy * end / len, dashPaint
            )
            pos += 24f
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.action) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                onAimChange?.invoke(Vec2(event.x, event.y))
                return true
            }
        }
        return false
    }
}
EOF

cat > app/src/main/java/com/carrom/aim/AimOverlayService.kt <<'EOF'
package com.carrom.aim

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.graphics.PixelFormat
import android.os.Build
import android.os.IBinder
import android.view.Gravity
import android.view.WindowManager

class AimOverlayService : Service() {
    private lateinit var windowManager: WindowManager
    private lateinit var overlay: AimCanvasView

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        startForeground(1, buildNotification())

        overlay = AimCanvasView(this)
        overlay.onAimChange = { aim ->
            val start = Vec2(overlay.width / 2f, overlay.height * 0.82f)
            overlay.startPoint = start
            overlay.aimPoint = aim
            val rect = RectFlike(
                overlay.width * 0.04f, overlay.height * 0.28f,
                overlay.width * 0.96f, overlay.height * 0.72f
            )
            overlay.pathPoints = Geometry.predictPath(start, aim, rect, 3)
            overlay.invalidate()
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.START
        windowManager.addView(overlay, params)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    override fun onDestroy() {
        super.onDestroy()
        if (::overlay.isInitialized) windowManager.removeView(overlay)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun buildNotification(): Notification {
        val chId = "aim_ch"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(chId, "Carrom Aim", NotificationManager.IMPORTANCE_LOW))
        }
        return Notification.Builder(this, chId)
            .setContentTitle("Carrom Aim Overlay aktif")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .build()
    }
}
EOF

cat > app/src/main/java/com/carrom/aim/MainActivity.kt <<'EOF'
package com.carrom.aim

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity

class MainActivity : AppCompatActivity() {
    private val REQ_OVERLAY = 1001

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        findViewById<Button>(R.id.btnOverlay).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "Izinkan Display over other apps dulu", Toast.LENGTH_SHORT).show()
                startActivityForResult(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                    REQ_OVERLAY
                )
            } else {
                startService(Intent(this, AimOverlayService::class.java))
                Toast.makeText(this, "Overlay aktif", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnClose).setOnClickListener {
            stopService(Intent(this, AimOverlayService::class.java))
            Toast.makeText(this, "Overlay dimatikan", Toast.LENGTH_SHORT).show()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_OVERLAY && Settings.canDrawOverlays(this)) {
            startService(Intent(this, AimOverlayService::class.java))
        }
    }
}
EOF

echo "[✓] Project generated."
