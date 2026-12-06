package com.qcut.editor.ui.screens

import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.util.Size
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size as CanvasSize
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.model.AspectRatio
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.components.QCutLogoMark
import com.qcut.editor.ui.components.formatTime
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun HomeScreen(
    projects: List<QCutProject>,
    onCreateProject: (AspectRatio) -> Unit,
    onOpenProject: (QCutProject) -> Unit,
    onDeleteProject: (QCutProject) -> Unit
) {
    var create by remember { mutableStateOf(false) }
    var toDelete by remember { mutableStateOf<QCutProject?>(null) }

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        LazyColumn(
            modifier = Modifier.widthIn(max = 680.dp).fillMaxHeight(),
            contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    QCutLogoMark(36.dp)
                    Text("QCut", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.height(20.dp))
                Text("Мои проекты", style = MaterialTheme.typography.displaySmall, fontWeight = FontWeight.Bold)
                Text("Видеоредактор для Android", color = QCutColors.TextSecondary)
                Spacer(Modifier.height(8.dp))
            }
            item { NewProjectCard { create = true } }
            item {
                Spacer(Modifier.height(12.dp))
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("На этом устройстве", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    if (projects.isNotEmpty()) Text(projects.size.toString(), color = QCutColors.TextSecondary)
                }
            }
            if (projects.isEmpty()) {
                item {
                    QCutCard(Modifier.fillMaxWidth()) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            Icon(Icons.Outlined.VideoLibrary, null, tint = QCutColors.Lavender, modifier = Modifier.padding(4.dp))
                            Column {
                                Text("Здесь будут ваши проекты", fontWeight = FontWeight.SemiBold)
                                Text("Создайте проект и добавьте видео или фото.", style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary)
                            }
                        }
                    }
                }
            }
            items(projects, key = { it.id }) { project ->
                QCutCard(Modifier.fillMaxWidth(), onClick = { onOpenProject(project) }) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        ProjectThumbnail(project.clips.firstOrNull()?.uriString, project.aspectRatio.label)
                        Column(Modifier.weight(1f)) {
                            Text(project.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${formatTime(project.totalDurationMs)} · ${project.aspectRatio.label}",
                                style = MaterialTheme.typography.bodySmall,
                                color = QCutColors.TextSecondary
                            )
                        }
                        var menu by remember { mutableStateOf(false) }
                        Box {
                            IconButton(onClick = { menu = true }) { Icon(Icons.Outlined.MoreVert, "Действия с проектом") }
                            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                                DropdownMenuItem(text = { Text("Удалить проект") }, leadingIcon = {
                                    Icon(Icons.Outlined.DeleteOutline, null)
                                }, onClick = { menu = false; toDelete = project })
                            }
                        }
                    }
                }
            }
        }
    }

    if (create) {
        var aspect by remember { mutableStateOf(AspectRatio.PORTRAIT_9_16) }
        AlertDialog(
            onDismissRequest = { create = false },
            title = { Text("Формат проекта") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    AspectRatio.entries.forEach { ratio ->
                        val label = when (ratio) {
                            AspectRatio.PORTRAIT_9_16 -> "Вертикальный"
                            AspectRatio.LANDSCAPE_16_9 -> "Горизонтальный"
                            AspectRatio.SQUARE_1_1 -> "Квадратный"
                            AspectRatio.PORTRAIT_4_5 -> "Портретный"
                        }
                        Row(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .selectable(aspect == ratio, role = Role.RadioButton) { aspect = ratio }
                                .padding(horizontal = 10.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            RadioButton(selected = aspect == ratio, onClick = null)
                            Text(label, Modifier.weight(1f))
                            Text(ratio.label, color = QCutColors.TextSecondary)
                        }
                    }
                }
            },
            confirmButton = { Button(onClick = { create = false; onCreateProject(aspect) }) { Text("Создать") } },
            dismissButton = { TextButton(onClick = { create = false }) { Text("Отмена") } }
        )
    }

    toDelete?.let { project ->
        AlertDialog(
            onDismissRequest = { toDelete = null },
            title = { Text("Удалить проект?") },
            text = { Text("«${project.name}» будет удалён с устройства. Исходные видео и фото сохранятся.") },
            confirmButton = {
                TextButton(onClick = { toDelete = null; onDeleteProject(project) }) {
                    Text("Удалить", color = QCutColors.Danger)
                }
            },
            dismissButton = { TextButton(onClick = { toDelete = null }) { Text("Отмена") } }
        )
    }
}

@Composable
private fun NewProjectCard(onCreate: () -> Unit) {
    Box(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(
            Brush.linearGradient(listOf(QCutColors.SurfaceElevated, QCutColors.Surface, QCutColors.OnAccent))
        )
    ) {
        Canvas(Modifier.matchParentSize()) {
            val x = size.width * 0.80f
            val y = size.height * 0.38f
            val unit = size.width.coerceAtMost(560.dp.toPx()) / 10f
            rotate(-18f, Offset(x, y)) {
                drawRoundRect(QCutColors.Lavender.copy(alpha = 0.30f), Offset(x - unit, y - unit), CanvasSize(unit * 3.1f, unit * 0.74f), CornerRadius(unit * 0.18f))
                drawRoundRect(QCutColors.Accent.copy(alpha = 0.50f), Offset(x - unit * 0.60f, y), CanvasSize(unit * 2.8f, unit * 0.65f), CornerRadius(unit * 0.18f))
                drawLine(QCutColors.TextPrimary.copy(alpha = 0.6f), Offset(x + unit * 0.35f, y - unit * 1.3f), Offset(x + unit * 0.35f, y + unit), strokeWidth = 2.dp.toPx())
            }
        }
        Column(Modifier.fillMaxWidth().padding(20.dp)) {
            Icon(Icons.Outlined.Movie, null, tint = QCutColors.Accent)
            Spacer(Modifier.height(16.dp))
            Text("Новый проект", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text("Выберите формат кадра", color = QCutColors.TextSecondary)
            Spacer(Modifier.height(18.dp))
            Button(
                onClick = onCreate, modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                shape = RoundedCornerShape(13.dp), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)
            ) {
                Icon(Icons.Outlined.Add, null)
                Text("Создать проект", Modifier.weight(1f).padding(horizontal = 8.dp), fontWeight = FontWeight.SemiBold)
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, null)
            }
        }
    }
}

@Composable
private fun ProjectThumbnail(uri: String?, aspect: String) {
    val context = LocalContext.current
    var thumbnail by remember(uri) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(uri) {
        if (uri != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            thumbnail = withContext(Dispatchers.IO) {
                runCatching { context.contentResolver.loadThumbnail(Uri.parse(uri), Size(176, 112), null) }.getOrNull()
            }
        }
    }
    Box(
        Modifier.size(76.dp, 52.dp).clip(RoundedCornerShape(10.dp)).background(QCutColors.SurfaceElevated),
        contentAlignment = Alignment.Center
    ) {
        val image = thumbnail
        if (image == null) {
            Text(aspect, color = QCutColors.Lavender, fontSize = 12.sp)
        } else {
            Image(image.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
    }
}
