package com.qcut.editor.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.model.ExportConfig
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.theme.QCutColors

@Composable
fun ExportScreen(
    project: QCutProject,
    onUpdateConfig: (ExportConfig) -> Unit,
    onBack: () -> Unit,
    onStartRender: () -> Unit
) {
    val cfg = project.exportConfig
    val estimatedMb = remember(project.totalDurationMs, cfg.bitrateMbps) {
        val secs = (project.totalDurationMs / 1000.0).coerceAtLeast(1.0)
        ((secs * cfg.bitrateMbps) / 8.0).toInt().coerceAtLeast(1)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Background)
            .padding(14.dp),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("← Назад", fontSize = 13.sp, color = QCutColors.TextSecondary, modifier = Modifier.clickable { onBack() })
                Text("Экспорт видео", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.width(48.dp))
            }

            QCutCard {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text("${project.name}.mp4", fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        val sec = project.totalDurationMs / 1000
                        Text(
                            "${String.format("%02d:%02d", sec / 60, sec % 60)} • ${project.aspectRatio.label} • В галерею",
                            fontSize = 11.sp,
                            color = QCutColors.TextSecondary
                        )
                    }
                    Text("~$estimatedMb МБ", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
                }
            }

            // Resolution
            QCutCard {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Разрешение", fontSize = 12.sp, color = QCutColors.TextSecondary)
                    Text(cfg.resolutionLabel, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                }
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("720p", "1080p", "2K", "4K").forEach { res ->
                        OptionChip(
                            label = res,
                            selected = cfg.resolutionLabel == res,
                            modifier = Modifier.weight(1f),
                            onClick = { onUpdateConfig(cfg.copy(resolutionLabel = res)) }
                        )
                    }
                }
            }

            // FPS
            QCutCard {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Частота кадров (FPS)", fontSize = 12.sp, color = QCutColors.TextSecondary)
                    Text("${cfg.fps} fps", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                }
                Spacer(Modifier.height(8.dp))
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(24, 25, 30, 60, 120).forEach { fps ->
                        OptionChip(
                            label = "$fps",
                            selected = cfg.fps == fps,
                            modifier = Modifier.weight(1f),
                            onClick = { onUpdateConfig(cfg.copy(fps = fps)) }
                        )
                    }
                }
            }

            // Bitrate & Codec
            QCutCard {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Битрейт (VBR)", fontSize = 12.sp, color = QCutColors.TextSecondary)
                    Text("${cfg.bitrateMbps} Мбит/с", fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                }
                Slider(
                    value = cfg.bitrateMbps.toFloat(),
                    onValueChange = { onUpdateConfig(cfg.copy(bitrateMbps = it.toInt())) },
                    valueRange = 5f..100f,
                    colors = SliderDefaults.colors(thumbColor = QCutColors.Accent, activeTrackColor = QCutColors.Accent)
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("H.264", "HEVC", "AV1").forEach { codec ->
                        OptionChip(
                            label = codec,
                            selected = cfg.codec == codec,
                            modifier = Modifier.weight(1f),
                            onClick = { onUpdateConfig(cfg.copy(codec = codec)) }
                        )
                    }
                }
            }

            // Audio & Color
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                QCutCard(modifier = Modifier.weight(1f)) {
                    Text("Аудио-поток", fontSize = 11.sp, color = QCutColors.TextSecondary)
                    Spacer(Modifier.height(2.dp))
                    Text("AAC ${cfg.audioBitrateKbps} kbps • 48 кГц", fontSize = 11.sp, fontWeight = FontWeight.Medium)
                }
                QCutCard(modifier = Modifier.weight(1f)) {
                    Text("Цвет и HDR", fontSize = 11.sp, color = QCutColors.TextSecondary)
                    Spacer(Modifier.height(2.dp))
                    Text("Rec.709 (SDR)", fontSize = 11.sp, fontWeight = FontWeight.Medium)
                }
            }

            // Hardware GPU toggle
            QCutCard {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column {
                        Text("Аппаратный кодировщик (GPU)", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        Text("MediaCodec • Максимальная скорость", fontSize = 10.sp, color = QCutColors.TextSecondary)
                    }
                    Switch(
                        checked = cfg.hardwareEncoder,
                        onCheckedChange = { onUpdateConfig(cfg.copy(hardwareEncoder = it)) },
                        colors = SwitchDefaults.colors(checkedThumbColor = QCutColors.TextPrimary, checkedTrackColor = QCutColors.Accent)
                    )
                }
            }
        }

        Spacer(Modifier.height(10.dp))
        Button(
            onClick = onStartRender,
            modifier = Modifier.fillMaxWidth().height(50.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Accent)
        ) {
            Text("Сохранить на устройство", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
        }
    }
}

@Composable
private fun OptionChip(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (selected) QCutColors.Accent else QCutColors.SurfaceElevated)
            .clickable { onClick() }
            .padding(vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            fontSize = 11.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            color = if (selected) QCutColors.TextPrimary else QCutColors.TextSecondary
        )
    }
}
