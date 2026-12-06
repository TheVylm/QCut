package com.qcut.editor.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.model.SafeZoneMode
import com.qcut.editor.ui.theme.QCutColors
import java.util.Locale

fun formatTime(milliseconds: Long, tenths: Boolean = false): String {
    val seconds = milliseconds / 1000
    val time = String.format(Locale.ROOT, "%02d:%02d", seconds / 60, seconds % 60)
    return if (tenths) "$time.${milliseconds % 1000 / 100}" else time
}

@Composable
fun QCutLogoMark(size: Dp = 32.dp) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(RoundedCornerShape(11.dp))
            .background(QCutColors.Accent),
        contentAlignment = Alignment.Center
    ) {
        Canvas(modifier = Modifier.size(size * 0.62f)) {
            val r = this.size.minDimension * 0.36f
            val center = Offset(this.size.width * 0.45f, this.size.height * 0.45f)
            drawCircle(
                color = QCutColors.OnAccent,
                radius = r,
                center = center,
                style = Stroke(width = this.size.minDimension * 0.13f)
            )
            drawLine(
                color = QCutColors.OnAccent,
                start = Offset(center.x + r * 0.45f, center.y + r * 0.45f),
                end = Offset(this.size.width * 0.88f, this.size.height * 0.88f),
                strokeWidth = this.size.minDimension * 0.14f,
                cap = StrokeCap.Round
            )
            drawCircle(
                color = QCutColors.OnAccent,
                radius = this.size.minDimension * 0.08f,
                center = center
            )
        }
    }
}

@Composable
fun QCutCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        modifier = modifier.then(if (onClick != null) Modifier.clickable { onClick() } else Modifier),
        shape = RoundedCornerShape(14.dp),
        color = QCutColors.Surface,
        border = BorderStroke(1.dp, QCutColors.Hairline)
    ) {
        Column(modifier = Modifier.padding(12.dp), content = content)
    }
}

@Composable
fun SafeZoneOverlay(mode: SafeZoneMode, modifier: Modifier = Modifier) {
    if (mode == SafeZoneMode.OFF) return

    Box(modifier = modifier.fillMaxSize()) {
        // Right action icons simulation
        Column(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(end = 8.dp, bottom = 58.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            repeat(3) {
                Box(
                    modifier = Modifier
                        .size(16.dp)
                        .border(1.dp, Color.White.copy(alpha = 0.65f), CircleShape)
                        .background(Color.White.copy(alpha = 0.08f), CircleShape)
                )
            }
        }

        // Top bar for TikTok
        if (mode == SafeZoneMode.TIKTOK) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(26.dp)
                    .align(Alignment.TopCenter)
                    .background(Color.Black.copy(alpha = 0.35f)),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "Подписки • Рекомендации",
                    fontSize = 9.sp,
                    color = Color.White.copy(alpha = 0.7f),
                    fontFamily = FontFamily.Monospace
                )
            }
        }

        // Bottom unsafe area warning
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .align(Alignment.BottomCenter)
                .background(QCutColors.SafeZoneWarning.copy(alpha = 0.14f))
        ) {
            Canvas(modifier = Modifier.fillMaxWidth().height(1.dp)) {
                drawLine(
                    color = QCutColors.SafeZoneWarning.copy(alpha = 0.8f),
                    start = Offset(0f, 0f),
                    end = Offset(size.width, 0f),
                    strokeWidth = 2f,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f)
                )
            }
            Text(
                text = "${mode.label} UI • Не перекрывать текст",
                fontSize = 9.sp,
                color = QCutColors.SafeZoneWarning,
                fontFamily = FontFamily.Monospace,
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .padding(horizontal = 8.dp)
            )
        }
    }
}

@Composable
fun QCutSelectionDialog(
    title: String,
    options: List<String>,
    selectedOption: String,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                options.forEach { option ->
                    val selected = option == selectedOption
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                            .selectable(selected, role = Role.RadioButton) {
                                onSelect(option)
                                onDismiss()
                            }
                            .padding(horizontal = 10.dp, vertical = 13.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        RadioButton(selected = selected, onClick = null)
                        Text(option, color = if (selected) QCutColors.Accent else QCutColors.TextPrimary)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Закрыть") } }
    )
}
