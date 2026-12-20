#!/usr/bin/env bash
set -e

cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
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

cat > app/src/main/res/drawable/ic_launcher.xml <<'EOF'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#0A0A0A" android:pathData="M0,0h108v108h-108z"/>
    <path android:fillColor="#33E0FF" android:pathData="M54,18 L74,54 L54,90 L34,54 Z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M54,30 L66,54 L54,78 L42,54 Z"/>
    <path android:fillColor="#0A0A0A" android:pathData="M54,42 L60,54 L54,66 L48,54 Z"/>
</vector>
EOF
echo "[part2 fixed]"
