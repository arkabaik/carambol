#!/usr/bin/env bash
set -e

cat > app/src/main/java/com/carrom/aim/AimCanvasView.kt <<'EOF'
package com.carrom.aim

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PointF
import android.view.View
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
        for (c in coins) canvas.drawCircle(c.x, c.y, 12f, ringPaint)
        for (i in 1 until path.size) {
            val a = path[i - 1]; val b = path[i]
            if (i == 1) canvas.drawLine(a.x, a.y, b.x, b.y, solidPaint)
            else canvas.drawLine(a.x, a.y, b.x, b.y, linePaint)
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
        val p = Path().apply {
            moveTo(tip.x, tip.y); lineTo(left.x, left.y); lineTo(right.x, right.y); close()
        }
        canvas.drawPath(p, arrowPaint)
    }
}
EOF
echo "[part4 done]"
