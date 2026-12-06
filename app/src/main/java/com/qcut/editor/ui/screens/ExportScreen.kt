package com.qcut.editor.ui.screens

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.qcut.editor.engine.dimensions
import com.qcut.editor.engine.previewDurationMs
import com.qcut.editor.model.ExportConfig
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.theme.QCutColors
import java.util.Locale
import kotlin.math.roundToInt

@OptIn(ExperimentalMaterial3Api::class)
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
    val duration = project.clips.sumOf { it.previewDurationMs }
    var bitrate by remember(config.bitrateMbps) { mutableFloatStateOf(config.bitrateMbps.coerceIn(5, 100).toFloat()) }
    val approxMb = duration * (bitrate + 0.3f) / 8000f

    ModalBottomSheet(
        onDismissRequest = onBack,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = QCutColors.Surface,
        shape = RoundedCornerShape(topStart = 12.dp, topEnd = 12.dp)
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Экспорт видео", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                    Text("MP4 · $width × $height", style = MaterialTheme.typography.labelMedium,
                        fontFamily = FontFamily.Monospace, color = QCutColors.TextSecondary)
                }
                IconButton(onClick = onBack) { Icon(Icons.Outlined.Close, "Закрыть настройки") }
            }
            HorizontalDivider(color = QCutColors.Hairline)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Разрешение", style = MaterialTheme.typography.titleSmall)
                ExportOptions(listOf("720p", "1080p", "2K", "4K"), config.resolutionLabel) {
                    onUpdateConfig(config.copy(resolutionLabel = it))
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Кодек", style = MaterialTheme.typography.titleSmall)
                ExportOptions(listOf("H.264", "HEVC"), if (config.codec == "HEVC") "HEVC" else "H.264") {
                    onUpdateConfig(config.copy(codec = it))
                }
            }
            Column {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("Битрейт видео", Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
                    Text("${bitrate.roundToInt()} Мбит/с", style = MaterialTheme.typography.labelMedium, color = QCutColors.Accent)
                }
                Slider(
                    value = bitrate,
                    onValueChange = { bitrate = it },
                    onValueChangeFinished = { onUpdateConfig(config.copy(bitrateMbps = bitrate.roundToInt())) },
                    valueRange = 5f..100f,
                    modifier = Modifier.fillMaxWidth().height(40.dp)
                )
                Text("Около ${String.format(Locale.getDefault(), "%.1f", approxMb)} МБ",
                    style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary)
            }
            if (denied) {
                Text("Разрешите запись в хранилище, чтобы сохранить видео.", color = QCutColors.Danger,
                    style = MaterialTheme.typography.bodySmall)
            }
            Button(
                onClick = {
                    if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P &&
                        ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
                    ) {
                        storagePermission.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                    } else onStartRender()
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 47.dp),
                shape = RoundedCornerShape(6.dp),
                enabled = project.clips.isNotEmpty()
            ) {
                Icon(Icons.Outlined.Download, null, Modifier.size(19.dp))
                Spacer(Modifier.width(8.dp))
                Text("Сохранить видео", fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun ExportOptions(options: List<String>, current: String, onSelect: (String) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        options.forEach { option ->
            val selected = option == current
            Box(
                Modifier.weight(1f).clip(RoundedCornerShape(5.dp))
                    .background(if (selected) QCutColors.Accent else QCutColors.SurfaceElevated)
                    .selectable(selected, role = Role.RadioButton) { onSelect(option) }
                    .heightIn(min = 42.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(option, style = MaterialTheme.typography.labelLarge,
                    color = if (selected) QCutColors.OnAccent else QCutColors.TextPrimary)
            }
        }
    }
}
