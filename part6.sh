#!/usr/bin/env bash
set -e

cat > app/src/main/java/com/carrom/aim/MainActivity.kt <<'EOF'
package com.carrom.aim

import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.widget.Button
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity

class MainActivity : AppCompatActivity() {
    private val REQ_OVERLAY = 1001
    private val REQ_CAPTURE = 1002
    private var hasCapturePermission = false
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        findViewById<Button>(R.id.btnOverlay).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "Izinkan Display over other apps", Toast.LENGTH_SHORT).show()
                startActivityForResult(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                    REQ_OVERLAY
                )
            } else {
                if (!hasCapturePermission) {
                    val mgr = getSystemService(MediaProjectionManager::class.java)
                    startActivityForResult(mgr.createScreenCaptureIntent(), REQ_CAPTURE)
                } else {
                    launchGame()
                }
            }
        }

        findViewById<Button>(R.id.btnCapture).setOnClickListener {
            val mgr = getSystemService(MediaProjectionManager::class.java)
            startActivityForResult(mgr.createScreenCaptureIntent(), REQ_CAPTURE)
        }

        findViewById<Button>(R.id.btnClose).setOnClickListener {
            stopService(Intent(this, AimOverlayService::class.java))
            Toast.makeText(this, "Overlay dimatikan", Toast.LENGTH_SHORT).show()
        }
    }

    private fun launchGame() {
        val pkgs = listOf("com.miniclip.carrom", "com.miniclip.carrompool", "com.miniclip.carrom.pool")
        for (pkg in pkgs) {
            val i = packageManager.getLaunchIntentForPackage(pkg)
            if (i != null) {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
                return
            }
        }
        Toast.makeText(this, "Carrom Pool nggak ketemu — buka manual", Toast.LENGTH_LONG).show()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_OVERLAY -> {
                if (Settings.canDrawOverlays(this)) {
                    val mgr = getSystemService(MediaProjectionManager::class.java)
                    startActivityForResult(mgr.createScreenCaptureIntent(), REQ_CAPTURE)
                }
            }
            REQ_CAPTURE -> {
                if (resultCode == RESULT_OK && data != null) {
                    hasCapturePermission = true
                    val i = Intent(this, AimOverlayService::class.java).apply {
                        putExtra("resultCode", resultCode)
                        putExtra("data", data)
                    }
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O)
                        startForegroundService(i)
                    else startService(i)
                    handler.postDelayed({ launchGame() }, 800)
                }
            }
        }
    }
}
EOF
echo "[part6 done]"
