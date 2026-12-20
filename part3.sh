#!/usr/bin/env bash
set -e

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
}
EOF

cat > app/src/main/java/com/carrom/aim/CoinDetector.kt <<'EOF'
package com.carrom.aim

import android.graphics.Bitmap
import kotlin.math.hypot

object CoinDetector {
    data class Result(
        val striker: Vec2?,
        val board: RectFlike,
        val coinsWhite: List<Vec2>,
        val coinsBlack: List<Vec2>,
        val coinsBlue: List<Vec2>
    )

    fun detect(bitmap: Bitmap): Result {
        val w = bitmap.width
        val h = bitmap.height
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)

        // Board posisi di layar (lihat screenshot: papan di 25%–75% tinggi, margin 4% kiri-kanan)
        val board = RectFlike(w * 0.04f, h * 0.25f, w * 0.96f, h * 0.75f)

        // Striker: blob putih besar di tengah-bawah papan (area 60%-85% tinggi)
        var sX = 0f; var sY = 0f; var sCount = 0
        val sTop = (h * 0.60f).toInt(); val sBottom = (h * 0.85f).toInt()
        val sLeft = (w * 0.30f).toInt(); val sRight = (w * 0.70f).toInt()
        for (y in sTop until sBottom) {
            for (x in sLeft until sRight) {
                val p = pixels[y * w + x]
                val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF
                // putih sangat terang (stiker striker), hindari papan krem
                if (r > 235 && g > 235 && b > 235) {
                    sX += x; sY += y; sCount++
                }
            }
        }
        val striker = if (sCount > 300) Vec2(sX / sCount, sY / sCount) else null

        // Koin: scan area tengah papan (25%-75% tinggi, 20%-80% lebar)
        val whiteClusters = mutableListOf<Vec2>()
        val blackClusters = mutableListOf<Vec2>()
        val blueClusters = mutableListOf<Vec2>()
        val step = 20
        var y = (h * 0.28f).toInt()
        val yMax = (h * 0.72f).toInt()
        while (y < yMax) {
            var x = (w * 0.18f).toInt()
            val xMax = (w * 0.82f).toInt()
            while (x < xMax) {
                val p = pixels[y * w + x]
                val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF
                val isWhite = r > 225 && g > 225 && b > 225
                val isBlack = r < 55 && g < 55 && b < 55
                val isBlue = b > 170 && r < 90 && g in 80..200
                if (isWhite) whiteClusters.add(Vec2(x.toFloat(), y.toFloat()))
                if (isBlack) blackClusters.add(Vec2(x.toFloat(), y.toFloat()))
                if (isBlue) blueClusters.add(Vec2(x.toFloat(), y.toFloat()))
                x += step
            }
            y += step
        }
        return Result(striker, board,
            mergeClusters(whiteClusters, 45f),
            mergeClusters(blackClusters, 45f),
            mergeClusters(blueClusters, 45f))
    }

    private fun mergeClusters(points: List<Vec2>, radius: Float): List<Vec2> {
        val out = mutableListOf<Vec2>()
        for (p in points) {
            if (out.none { hypot(it.x - p.x, it.y - p.y) < radius }) out.add(p)
        }
        return out
    }

    fun pickTarget(striker: Vec2, aim: Vec2, coins: List<Vec2>): Vec2? {
        if (coins.isEmpty()) return null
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
echo "[part3 fixed]"
