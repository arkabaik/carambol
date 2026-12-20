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
        val coinsBlack: List<Vec2>
    )

    fun detect(bitmap: Bitmap): Result {
        val w = bitmap.width
        val h = bitmap.height
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)

        val board = RectFlike(w * 0.05f, h * 0.25f, w * 0.95f, h * 0.75f)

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

        val whiteClusters = mutableListOf<Vec2>()
        val blackClusters = mutableListOf<Vec2>()
        val step = 24
        var y = board.top.toInt()
        while (y < board.bottom) {
            var x = board.left.toInt()
            while (x < board.right) {
                val p = pixels[y * w + x]
                val r = (p shr 16) and 0xFF; val g = (p shr 8) and 0xFF; val b = p and 0xFF
                if (r > 210 && g > 210 && b > 210) whiteClusters.add(Vec2(x.toFloat(), y.toFloat()))
                if (r < 60 && g < 60 && b < 60) blackClusters.add(Vec2(x.toFloat(), y.toFloat()))
                x += step
            }
            y += step
        }
        return Result(striker, board, mergeClusters(whiteClusters, 40f), mergeClusters(blackClusters, 40f))
    }

    private fun mergeClusters(points: List<Vec2>, radius: Float): List<Vec2> {
        val out = mutableListOf<Vec2>()
        for (p in points) {
            if (out.none { hypot(it.x - p.x, it.y - p.y) < radius }) out.add(p)
        }
        return out
    }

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
echo "[part3 done]"
