package com.qcut.editor.ui.screens

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qcut.editor.engine.MediaExportEngine
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.CancellationException

@Composable
fun RenderScreen(project: QCutProject, onDone: () -> Unit, onCancel: () -> Unit) {
    val context = LocalContext.current
    val engine = remember { MediaExportEngine(context.applicationContext) }
    var progress by remember { mutableStateOf<Int?>(null) }
    var savedUri by rememberSaveable { mutableStateOf<String?>(null) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }

    LaunchedEffect(project.id) {
        if (savedUri != null || error != null) return@LaunchedEffect
        try {
            savedUri = engine.export(project, onProgress = { progress = it }).toString()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            error = failure.localizedMessage ?: "Не удалось создать видео."
        }
    }

    val uri = savedUri?.let(Uri::parse)
    val failed = error != null
    val finished = uri != null
    val back = if (finished) onDone else onCancel
    BackHandler(onBack = back)
    val icon: ImageVector = when {
        finished -> Icons.Outlined.CheckCircle
        failed -> Icons.Outlined.ErrorOutline
        else -> Icons.Outlined.Movie
    }

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 520.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Box(Modifier.size(80.dp).background(QCutColors.SurfaceElevated, RoundedCornerShape(24.dp)),
                contentAlignment = Alignment.Center) {
                Icon(icon, null, Modifier.size(40.dp), tint = if (failed) QCutColors.Danger else QCutColors.Accent)
            }
            Spacer(Modifier.height(20.dp))
            Text(when {
                finished -> "Видео сохранено"
                failed -> "Ошибка экспорта"
                else -> "Сохраняем видео"
            }, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(6.dp))
            Text(error ?: if (finished) "Файл доступен в галерее" else project.name,
                textAlign = TextAlign.Center, color = QCutColors.TextSecondary, style = MaterialTheme.typography.bodyMedium)
            Spacer(Modifier.height(22.dp))
            if (!finished && !failed) {
                val percent = progress
                if (percent == null) {
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                } else {
                    LinearProgressIndicator(progress = { percent / 100f }, modifier = Modifier.fillMaxWidth())
                    Text("$percent%", Modifier.padding(top = 8.dp), color = QCutColors.Accent)
                }
                Spacer(Modifier.height(14.dp))
                OutlinedButton(onClick = onCancel, modifier = Modifier.fillMaxWidth()) { Text("Отменить экспорт") }
            }
            if (uri != null) {
                Button(onClick = {
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "video/mp4"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newUri(context.contentResolver, "Видео QCut", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    context.startActivity(Intent.createChooser(intent, null))
                }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Outlined.Share, null)
                    Spacer(Modifier.width(8.dp))
                    Text("Поделиться")
                }
                TextButton(onClick = onDone) { Text("Вернуться в редактор") }
            }
            if (failed) {
                Button(onClick = onCancel, modifier = Modifier.fillMaxWidth()) { Text("К настройкам экспорта") }
            }
        }
    }
}
