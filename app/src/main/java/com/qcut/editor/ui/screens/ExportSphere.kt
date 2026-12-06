package com.qcut.editor.ui.screens

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.qcut.editor.ui.theme.QCutColors
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private const val TURN = (2 * PI).toFloat()

@Composable
internal fun ExportSphere(progress: Int?, modifier: Modifier = Modifier) {
    val rotation by rememberInfiniteTransition(label = "Вращение сферы").animateFloat(
        initialValue = 0f, targetValue = TURN,
        animationSpec = infiniteRepeatable(tween(8400, easing = LinearEasing), RepeatMode.Restart),
        label = "Угол сферы"
    )
    Canvas(modifier) {
        val radius = size.minDimension * 0.39f
        val orbit = size.minDimension * 0.46f
        val tiltCos = cos(0.32f)
        val tiltSin = sin(0.32f)
        drawCircle(
            Brush.radialGradient(listOf(QCutColors.SurfaceElevated, QCutColors.Stage),
                center = center - Offset(radius * 0.37f, radius * 0.35f), radius = radius * 1.65f),
            radius = radius
        )
        val front = Path()
        val back = Path()
        fun line(isMeridian: Boolean, fixed: Float) {
            var previous: Offset? = null
            var previousDepth = 0f
            for (step in 0..56) {
                val angle = step / 56f * if (isMeridian) PI.toFloat() else TURN
                val latitude = if (isMeridian) angle - PI.toFloat() / 2 else fixed
                val longitude = if (isMeridian) fixed + rotation else angle
                val x = cos(latitude) * cos(longitude)
                val y = sin(latitude)
                val z = cos(latitude) * sin(longitude)
                val depth = y * tiltSin + z * tiltCos
                val point = center + Offset(x * radius, (y * tiltCos - z * tiltSin) * radius)
                previous?.let { last ->
                    val path = if (depth + previousDepth >= 0f) front else back
                    path.moveTo(last.x, last.y)
                    path.lineTo(point.x, point.y)
                }
                previous = point
                previousDepth = depth
            }
        }
        for (i in 0 until 12) line(isMeridian = true, fixed = TURN * i / 12)
        for (i in -3..3) line(isMeridian = false, fixed = PI.toFloat() * i / 9)
        drawPath(back, QCutColors.Accent.copy(alpha = 0.13f), style = Stroke(0.65.dp.toPx()))
        drawPath(front, QCutColors.Accent.copy(alpha = 0.70f), style = Stroke(0.85.dp.toPx()))
        drawCircle(QCutColors.Accent.copy(alpha = 0.65f), radius = radius, style = Stroke(1.dp.toPx()))
        drawCircle(QCutColors.Outline, radius = orbit, style = Stroke(1.dp.toPx()))
        val sweep = progress?.let { it * 3.6f } ?: 42f
        drawArc(
            QCutColors.Accent, if (progress == null) rotation / TURN * 360f - 90f else -90f,
            sweep, false, topLeft = center - Offset(orbit, orbit), size = Size(orbit * 2, orbit * 2),
            style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round)
        )
    }
}
