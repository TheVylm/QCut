package com.qcut.editor.ui.screens

import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.util.Size
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.engine.previewDurationMs
import com.qcut.editor.model.AspectRatio
import com.qcut.editor.model.QCutProject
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
        Column(Modifier.widthIn(max = 680.dp).fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(9.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                QCutLogoMark(27.dp)
                Text("QCut", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
            HorizontalDivider(color = QCutColors.Hairline)
            Row(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("Мои проекты", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                Button(
                    onClick = { create = true },
                    shape = RoundedCornerShape(6.dp),
                    contentPadding = PaddingValues(horizontal = 10.dp)
                ) {
                    Icon(Icons.Outlined.Add, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(5.dp))
                    Text("Создать проект")
                }
            }
            if (projects.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Text("Нет проектов", color = QCutColors.TextSecondary, style = MaterialTheme.typography.bodyMedium)
                }
            } else {
                LazyColumn(Modifier.fillMaxWidth().weight(1f), contentPadding = PaddingValues(bottom = 16.dp)) {
                    items(projects, key = { it.id }) { project ->
                        Column {
                            Row(
                                Modifier.fillMaxWidth().clickable { onOpenProject(project) }
                                    .padding(start = 16.dp, end = 8.dp, top = 10.dp, bottom = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(11.dp)
                            ) {
                                ProjectThumbnail(project.clips.firstOrNull()?.uriString, project.aspectRatio.label)
                                Column(Modifier.weight(1f)) {
                                    Text(project.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(
                                        "${formatTime(project.clips.sumOf { it.previewDurationMs })} · ${project.aspectRatio.label}",
                                        style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary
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
                            HorizontalDivider(Modifier.padding(start = 16.dp, end = 16.dp), color = QCutColors.Hairline)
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
        Modifier.size(76.dp, 52.dp).clip(RoundedCornerShape(5.dp)).background(QCutColors.SurfaceElevated),
        contentAlignment = Alignment.Center
    ) {
        val image = thumbnail
        if (image == null) {
            Text(aspect, color = QCutColors.TextSecondary, fontSize = 12.sp)
        } else {
            Image(image.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
    }
}
