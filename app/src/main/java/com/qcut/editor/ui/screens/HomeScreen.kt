package com.qcut.editor.ui.screens

import android.os.Environment
import android.os.StatFs
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.model.AspectRatio
import com.qcut.editor.model.QCutProject
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.components.QCutLogoMark
import com.qcut.editor.ui.theme.QCutColors

@Composable
fun HomeScreen(
    projects: List<QCutProject>,
    onCreateProject: (AspectRatio) -> Unit,
    onOpenProject: (QCutProject) -> Unit,
    onDeleteProject: (QCutProject) -> Unit
) {
    var selectedAspect by remember { mutableStateOf(AspectRatio.PORTRAIT_9_16) }
    val freeGb = remember {
        runCatching {
            val stat = StatFs(Environment.getDataDirectory().path)
            val bytes = stat.availableBlocksLong * stat.blockSizeLong
            String.format("%.1f ГБ", bytes / (1024.0 * 1024.0 * 1024.0))
        }.getOrDefault("Локально")
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Background)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // Header
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                QCutLogoMark(size = 34.dp)
                Column {
                    Text("QCut", fontWeight = FontWeight.SemiBold, fontSize = 18.sp, color = QCutColors.TextPrimary)
                    Text("Офлайн студия • $freeGb свободно", fontSize = 11.sp, color = QCutColors.TextSecondary)
                }
            }
            Surface(
                shape = RoundedCornerShape(10.dp),
                color = QCutColors.Surface,
                border = BorderStroke(1.dp, QCutColors.Hairline)
            ) {
                Text(
                    "Beta 0.1",
                    fontSize = 11.sp,
                    color = QCutColors.Accent,
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                )
            }
        }

        // Create Project Card + Aspect Ratio Picker
        QCutCard {
            Button(
                onClick = { onCreateProject(selectedAspect) },
                modifier = Modifier.fillMaxWidth().height(48.dp),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Accent)
            ) {
                Icon(Icons.Outlined.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text("Создать проект", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
            }
            Spacer(Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                AspectRatio.entries.forEach { ratio ->
                    val isSel = ratio == selectedAspect
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (isSel) QCutColors.SurfaceElevated else QCutColors.Background)
                            .clickable { selectedAspect = ratio }
                            .padding(vertical = 7.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = ratio.label,
                            fontSize = 12.sp,
                            fontWeight = if (isSel) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (isSel) QCutColors.Accent else QCutColors.TextSecondary
                        )
                    }
                }
            }
        }

        // Dense 2x3 Quick Tools Grid
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Быстрый старт", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = QCutColors.TextSecondary)
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                QuickToolTile(Icons.Outlined.AutoFixHigh, "ИИ-чистка", "Паузы и «эээ»", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
                QuickToolTile(Icons.Outlined.Subtitles, "Субтитры", "30+ языков", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
                QuickToolTile(Icons.Outlined.Mic, "Озвучка", "Шумодав AI", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                QuickToolTile(Icons.Outlined.PhotoLibrary, "Фото + Бит", "Монтаж в такт", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
                QuickToolTile(Icons.Outlined.CenterFocusStrong, "Трекинг", "Слежение AI", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
                QuickToolTile(Icons.Outlined.Tune, "Цвет и LUT", "Резкость + ИИ", Modifier.weight(1f)) {
                    onCreateProject(selectedAspect)
                }
            }
        }

        // Projects List
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Проекты на устройстве (${projects.size})", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = QCutColors.TextSecondary)
        }

        if (projects.isEmpty()) {
            QCutCard(modifier = Modifier.fillMaxWidth()) {
                Text(
                    "Пока нет сохранённых проектов. Нажмите «Создать проект», чтобы добавить видео или фото.",
                    fontSize = 12.sp,
                    color = QCutColors.TextSecondary
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(projects, key = { it.id }) { proj ->
                    QCutCard(onClick = { onOpenProject(proj) }) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .width(56.dp)
                                    .height(42.dp)
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(QCutColors.SurfaceElevated),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(proj.aspectRatio.label, fontSize = 10.sp, fontFamily = FontFamily.Monospace, color = QCutColors.TextSecondary)
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(proj.name, fontSize = 13.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                val sec = proj.totalDurationMs / 1000
                                Text(
                                    "${String.format("%02d:%02d", sec / 60, sec % 60)} • ${proj.clips.size} клипов • ${proj.exportConfig.resolutionLabel}",
                                    fontSize = 11.sp,
                                    color = QCutColors.TextSecondary
                                )
                            }
                            IconButton(onClick = { onDeleteProject(proj) }, modifier = Modifier.size(28.dp)) {
                                Icon(Icons.Outlined.DeleteOutline, contentDescription = "Удалить", tint = QCutColors.TextSecondary, modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun QuickToolTile(
    icon: ImageVector,
    title: String,
    subtitle: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    QCutCard(modifier = modifier, onClick = onClick) {
        Icon(icon, contentDescription = null, tint = QCutColors.TextPrimary, modifier = Modifier.size(18.dp))
        Spacer(Modifier.height(6.dp))
        Text(title, fontSize = 11.sp, fontWeight = FontWeight.Medium, maxLines = 1)
        Text(subtitle, fontSize = 9.sp, color = QCutColors.TextSecondary, maxLines = 1)
    }
}
