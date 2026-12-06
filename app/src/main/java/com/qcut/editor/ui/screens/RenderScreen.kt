package com.qcut.editor.ui.screens

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.engine.MediaExportEngine
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.theme.QCutColors
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

private data class RenderParticle(
    var angle: Float,
    var dist: Float,
    val speed: Float,
    val width: Float,
    val height: Float,
    val isAccent: Boolean
)

@Composable
fun RenderScreen(
    project: QCutProject,
    onDone: () -> Unit,
    onCancel: () -> Unit
) {
    val context = LocalContext.current
    val exportEngine = remember { MediaExportEngine(context) }

    var progress by remember { mutableIntStateOf(0) }
    var statusText by remember { mutableStateOf("Притяжение фрагментов...") }
    var savedPath by remember { mutableStateOf<String?>(null) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    // Particles pulled into the center sphere
    val particles = remember {
        List(44) { idx ->
            RenderParticle(
                angle = Random.nextFloat() * 6.283f,
                dist = 150f + Random.nextFloat() * 140f,
                speed = 1.6f + Random.nextFloat() * 1.8f,
                width = 6f + Random.nextFloat() * 7f,
                height = 4f + Random.nextFloat() * 4f,
                isAccent = idx % 3 == 0
            )
        }
    }

    // Continuous 60fps tick for particle attraction
    var frameTick by remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        exportEngine.startExport(
            project = project,
            onProgress = { pct ->
                progress = pct
                statusText = when {
                    pct < 30 -> "Притяжение фрагментов..."
                    pct < 70 -> "Склейка видео и аудио..."
                    pct < 99 -> "Кодирование ${project.exportConfig.codec}..."
                    else -> "Готово! Сохранено в галерею"
                }
            },
            onCompleted = { path ->
                progress = 100
                statusText = "Готово! Сохранено в галерею"
                savedPath = path
            },
            onError = { err ->
                errorMsg = err
                statusText = "Ошибка рендера"
            }
        )
        while (true) {
            withFrameNanos { frameTick = it }
        }
    }

    DisposableEffect(Unit) {
        onDispose { exportEngine.cancel() }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Background)
            .padding(18.dp),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Сборка проекта", fontSize = 13.sp, color = QCutColors.TextSecondary)
            Text(
                "${project.exportConfig.resolutionLabel} • ${project.exportConfig.fps}fps • ${project.exportConfig.codec}",
                fontSize = 11.sp,
                fontFamily = FontFamily.Monospace,
                color = QCutColors.Accent
            )
        }

        // Center Sphere + Particle Attraction Canvas
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
            contentAlignment = Alignment.Center
        ) {
            Canvas(modifier = Modifier.size(290.dp)) {
                // Depend on frameTick so Canvas redraws at 60Hz
                val tick = frameTick
                val cx = size.width / 2f
                val cy = size.height / 2f
                val pulse = sin(tick * 0.000000004).toFloat() * 4f
                val sphereR = 128f + pulse

                // Outer orbit guide
                drawCircle(
                    color = Color.White.copy(alpha = 0.06f),
                    radius = 250f,
                    center = Offset(cx, cy),
                    style = Stroke(width = 1.5f)
                )

                // Particles pulled inward into the sphere
                val activeMultiplier = if (progress < 100 && errorMsg == null) 1f else 0.15f
                particles.forEach { p ->
                    p.dist -= p.speed * activeMultiplier
                    p.angle += 0.014f
                    if (p.dist < sphereR - 10f) {
                        p.dist = 250f + Random.nextFloat() * 45f
                        p.angle = Random.nextFloat() * 6.283f
                    }
                    val x = cx + cos(p.angle) * p.dist
                    val y = cy + sin(p.angle) * p.dist
                    val alpha = ((p.dist - sphereR + 18f) / 80f).coerceIn(0f, 1f)

                    rotate(degrees = Math.toDegrees(p.angle.toDouble()).toFloat(), pivot = Offset(x, y)) {
                        drawRect(
                            color = if (p.isAccent) QCutColors.Accent.copy(alpha = alpha) else Color.White.copy(alpha = alpha * 0.7f),
                            topLeft = Offset(x - p.width / 2f, y - p.height / 2f),
                            size = Size(p.width, p.height)
                        )
                    }
                }

                // Core dark sphere with subtle #0A84FF rim glow
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(
                            Color(0xFF1E1E24),
                            Color(0xFF0C0C0E),
                            QCutColors.Accent.copy(alpha = 0.35f)
                        ),
                        center = Offset(cx - 24f, cy - 24f),
                        radius = sphereR
                    ),
                    radius = sphereR,
                    center = Offset(cx, cy)
                )

                // Progress arc around sphere
                val sweep = 360f * (progress / 100f)
                drawArc(
                    color = if (errorMsg != null) QCutColors.Danger else QCutColors.Accent,
                    startAngle = -90f,
                    sweepAngle = sweep,
                    useCenter = false,
                    topLeft = Offset(cx - sphereR - 10f, cy - sphereR - 10f),
                    size = Size((sphereR + 10f) * 2f, (sphereR + 10f) * 2f),
                    style = Stroke(width = 6f, cap = StrokeCap.Round)
                )
            }

            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    text = "$progress%",
                    fontSize = 36.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = FontFamily.Monospace,
                    color = QCutColors.TextPrimary
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    text = errorMsg ?: statusText,
                    fontSize = 11.sp,
                    color = if (errorMsg != null) QCutColors.Danger else QCutColors.TextSecondary
                )
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            QCutCard {
                Text("${project.name}.mp4", fontSize = 13.sp, fontWeight = FontWeight.Medium)
                Spacer(Modifier.height(2.dp))
                Text(
                    savedPath?.let { "Сохранено: $it" } ?: "Локальный рендер на устройстве",
                    fontSize = 11.sp,
                    color = if (savedPath != null) QCutColors.Accent else QCutColors.TextSecondary
                )
            }

            if (savedPath != null || errorMsg != null) {
                Button(
                    onClick = onDone,
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Accent)
                ) {
                    Text(if (savedPath != null) "Готово" else "Вернуться в редактор", fontWeight = FontWeight.SemiBold)
                }
            } else {
                Button(
                    onClick = {
                        exportEngine.cancel()
                        onCancel()
                    },
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Surface)
                ) {
                    Text("Отменить экспорт", color = QCutColors.TextSecondary)
                }
            }
        }
    }
}
