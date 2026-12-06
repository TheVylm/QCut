package com.qcut.editor.ui.screens

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.qcut.editor.engine.dimensions
import com.qcut.editor.engine.previewDurationMs
import com.qcut.editor.model.ExportConfig
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.components.formatTime
import com.qcut.editor.ui.theme.QCutColors

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ExportScreen(
    project: QCutProject,
    onUpdateConfig: (ExportConfig) -> Unit,
    onBack: () -> Unit,
    onStartRender: () -> Unit
) {
    val context = LocalContext.current
    val config = project.exportConfig
    val (width, height) = config.dimensions(project.aspectRatio)
    var denied by remember { mutableStateOf(false) }
    val storagePermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
        denied = !allowed
        if (allowed) onStartRender()
    }
    BackHandler(onBack = onBack)

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 630.dp).fillMaxHeight().padding(horizontal = 18.dp)) {
            Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "К монтажу") }
                Text("Экспорт", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            }
            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                QCutCard(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Icon(Icons.Outlined.Movie, null, tint = QCutColors.Lavender, modifier = Modifier.size(32.dp))
                        Column {
                            Text(project.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                            Text(
                                "MP4 · $width × $height · ${formatTime(project.clips.sumOf { it.previewDurationMs }, tenths = true)}",
                                style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary
                            )
                        }
                    }
                }
                QCutCard(Modifier.fillMaxWidth()) {
                    Text("Разрешение", style = MaterialTheme.typography.titleMedium)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("720p", "1080p", "2K", "4K").forEach { resolution ->
                            FilterChip(selected = config.resolutionLabel == resolution, label = { Text(resolution) },
                                onClick = { onUpdateConfig(config.copy(resolutionLabel = resolution)) })
                        }
                    }
                }
                QCutCard(Modifier.fillMaxWidth()) {
                    Text("Видеокодек", style = MaterialTheme.typography.titleMedium)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("H.264", "HEVC").forEach { codec ->
                            FilterChip(selected = if (codec == "H.264") config.codec != "HEVC" else config.codec == codec,
                                label = { Text(codec) }, onClick = { onUpdateConfig(config.copy(codec = codec)) })
                        }
                    }
                    Text("H.264 подходит для большинства телефонов и приложений.", style = MaterialTheme.typography.bodySmall,
                        color = QCutColors.TextSecondary)
                }
                QCutCard(Modifier.fillMaxWidth()) {
                    var bitrate by remember(config.bitrateMbps) { mutableFloatStateOf(config.bitrateMbps.coerceIn(5, 100).toFloat()) }
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("Битрейт видео", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
                        Text("${bitrate.toInt()} Мбит/с", color = QCutColors.Accent)
                    }
                    Slider(value = bitrate, onValueChange = { bitrate = it },
                        onValueChangeFinished = { onUpdateConfig(config.copy(bitrateMbps = bitrate.toInt())) },
                        valueRange = 5f..100f)
                }
            }
            if (denied) {
                Text("Разрешите запись в хранилище, чтобы сохранить видео.", color = QCutColors.Danger,
                    style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(vertical = 6.dp))
            }
            Button(
                onClick = {
                    if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P &&
                        ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
                    ) {
                        storagePermission.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                    } else onStartRender()
                },
                modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp).heightIn(min = 52.dp),
                shape = RoundedCornerShape(14.dp),
                enabled = project.clips.isNotEmpty()
            ) {
                Icon(Icons.Outlined.Download, null)
                Spacer(Modifier.width(8.dp))
                Text("Сохранить видео", fontWeight = FontWeight.Bold)
            }
        }
    }
}
