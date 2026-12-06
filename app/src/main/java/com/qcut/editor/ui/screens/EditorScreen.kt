package com.qcut.editor.ui.screens

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.qcut.editor.model.*
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.components.QCutSelectionDialog
import com.qcut.editor.ui.components.SafeZoneOverlay
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.delay
import java.io.File

private enum class EditorSheet {
    TIMELINE, MEDIA, EDIT, AUDIO, CAPTIONS, AI_HUB, STYLE
}

@Composable
fun EditorScreen(
    project: QCutProject,
    onUpdateProject: (QCutProject) -> Unit,
    onBack: () -> Unit,
    onExport: () -> Unit
) {
    val context = LocalContext.current
    var activeSheet by remember { mutableStateOf(EditorSheet.TIMELINE) }
    var safeZone by remember { mutableStateOf(SafeZoneMode.SHORTS) }
    var selectedClipId by remember(project.clips) {
        mutableStateOf(project.clips.firstOrNull()?.id)
    }
    var showLangDialog by remember { mutableStateOf(false) }
    var isRecordingVoice by remember { mutableStateOf(false) }
    var recorder by remember { mutableStateOf<MediaRecorder?>(null) }
    var activeVoiceFile by remember { mutableStateOf<File?>(null) }
    var aiStatusNote by remember { mutableStateOf<String?>(null) }

    // ExoPlayer for real-time preview
    val exoPlayer = remember {
        ExoPlayer.Builder(context).build()
    }
    var isPlaying by remember { mutableStateOf(false) }
    var currentPosMs by remember { mutableLongStateOf(0L) }

    // Sync playlist with project clips
    LaunchedEffect(project.clips) {
        exoPlayer.clearMediaItems()
        val videoOrPhotoItems = project.clips.map { clip ->
            MediaItem.Builder()
                .setUri(Uri.parse(clip.uriString))
                .apply {
                    if (clip.type == MediaType.VIDEO) {
                        setClippingConfiguration(
                            MediaItem.ClippingConfiguration.Builder()
                                .setStartPositionMs(clip.trimStartMs)
                                .setEndPositionMs(clip.trimEndMs.coerceAtLeast(clip.trimStartMs + 200L))
                                .build()
                        )
                    } else if (clip.type == MediaType.PHOTO) {
                        setImageDurationMs(clip.effectiveDurationMs)
                    }
                }
                .build()
        }
        if (videoOrPhotoItems.isNotEmpty()) {
            exoPlayer.setMediaItems(videoOrPhotoItems)
            exoPlayer.prepare()
        }
    }

    LaunchedEffect(isPlaying) {
        while (isPlaying) {
            currentPosMs = exoPlayer.currentPosition.coerceAtLeast(0L)
            if (!exoPlayer.isPlaying && exoPlayer.playbackState == ExoPlayer.STATE_ENDED) {
                isPlaying = false
            }
            delay(50L)
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            runCatching { recorder?.release() }
            exoPlayer.release()
        }
    }

    // Media Picker for Video, Photo, Audio
    val mediaPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        val newAssets = mutableListOf<MediaAsset>()
        val newClips = mutableListOf<TimelineClip>()

        uris.forEach { uri ->
            runCatching {
                context.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
            val mime = context.contentResolver.getType(uri) ?: ""
            val name = queryFileName(context, uri)
            val type = when {
                mime.startsWith("image/") -> MediaType.PHOTO
                mime.startsWith("audio/") -> MediaType.AUDIO
                else -> MediaType.VIDEO
            }
            val durationMs = if (type == MediaType.PHOTO) {
                3000L
            } else {
                queryMediaDuration(context, uri).coerceAtLeast(1000L)
            }
            val asset = MediaAsset(
                uriString = uri.toString(),
                name = name,
                type = type,
                durationMs = durationMs
            )
            newAssets.add(asset)
            if (type != MediaType.AUDIO) {
                newClips.add(
                    TimelineClip(
                        assetId = asset.id,
                        uriString = asset.uriString,
                        name = asset.name,
                        type = asset.type,
                        trimStartMs = 0L,
                        trimEndMs = durationMs,
                        kenBurnsZoom = (type == MediaType.PHOTO)
                    )
                )
            }
        }

        val updatedAudio = if (newAssets.any { it.type == MediaType.AUDIO }) {
            project.audioClips + newAssets.filter { it.type == MediaType.AUDIO }
        } else project.audioClips

        onUpdateProject(
            project.copy(
                mediaBin = project.mediaBin + newAssets,
                clips = project.clips + newClips,
                audioClips = updatedAudio
            )
        )
        activeSheet = EditorSheet.TIMELINE
    }

    // Microphone permission launcher for Voiceover
    val micPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            val outDir = File(context.filesDir, "voiceovers").apply { mkdirs() }
            val outFile = File(outDir, "voice_${System.currentTimeMillis()}.m4a")
            val rec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(context)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            rec.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(48000)
                setAudioEncodingBitRate(192000)
                setOutputFile(outFile.absolutePath)
                prepare()
                start()
            }
            recorder = rec
            activeVoiceFile = outFile
            isRecordingVoice = true
        }
    }

    val selectedClip = project.clips.find { it.id == selectedClipId }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Background)
    ) {
        // 1. Top Bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack, modifier = Modifier.size(34.dp)) {
                Icon(Icons.Outlined.Close, contentDescription = "Выйти", tint = QCutColors.TextPrimary, modifier = Modifier.size(18.dp))
            }

            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = QCutColors.Surface,
                    border = BorderStroke(1.dp, QCutColors.Hairline),
                    modifier = Modifier.clickable {
                        val all = SafeZoneMode.entries
                        safeZone = all[(all.indexOf(safeZone) + 1) % all.size]
                    }
                ) {
                    Text(
                        "Рамка: ${safeZone.label}",
                        fontSize = 11.sp,
                        color = QCutColors.TextPrimary,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                    )
                }

                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = QCutColors.Surface,
                    border = BorderStroke(1.dp, QCutColors.Hairline),
                    modifier = Modifier.clickable { onExport() }
                ) {
                    Text(
                        "${project.exportConfig.resolutionLabel} ${project.exportConfig.fps}",
                        fontSize = 11.sp,
                        color = QCutColors.TextSecondary,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                    )
                }
            }

            Button(
                onClick = onExport,
                shape = RoundedCornerShape(20.dp),
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 0.dp),
                modifier = Modifier.height(30.dp),
                colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Accent)
            ) {
                Text("Экспорт", fontSize = 12.sp, fontWeight = FontWeight.Medium)
            }
        }

        HorizontalDivider(color = QCutColors.Hairline)

        // 2. Video Preview Player + Safe Zone Overlay
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(0.44f)
                .background(Color.Black)
                .padding(8.dp),
            contentAlignment = Alignment.Center
        ) {
            val aspect = project.aspectRatio.w.toFloat() / project.aspectRatio.h.toFloat()
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .aspectRatio(aspect, matchHeightConstraintsFirst = true)
                    .clip(RoundedCornerShape(12.dp))
                    .background(QCutColors.Surface)
                    .border(1.dp, QCutColors.Hairline, RoundedCornerShape(12.dp)),
                contentAlignment = Alignment.Center
            ) {
                if (project.clips.isNotEmpty()) {
                    AndroidView(
                        factory = { ctx ->
                            PlayerView(ctx).apply {
                                player = exoPlayer
                                useController = false
                                layoutParams = FrameLayout.LayoutParams(
                                    ViewGroup.LayoutParams.MATCH_PARENT,
                                    ViewGroup.LayoutParams.MATCH_PARENT
                                )
                            }
                        },
                        modifier = Modifier.fillMaxSize()
                    )
                } else {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .clickable { mediaPicker.launch(arrayOf("video/*", "image/*", "audio/*")) }
                            .padding(16.dp)
                    ) {
                        Icon(Icons.Outlined.AddPhotoAlternate, contentDescription = null, tint = QCutColors.Accent, modifier = Modifier.size(28.dp))
                        Spacer(Modifier.height(6.dp))
                        Text("Добавить видео или фото", fontSize = 11.sp, color = QCutColors.TextSecondary)
                    }
                }

                // Active Caption Preview
                if (project.captions.isNotEmpty()) {
                    Surface(
                        color = Color.Black.copy(alpha = 0.78f),
                        shape = RoundedCornerShape(6.dp),
                        border = BorderStroke(1.dp, QCutColors.Hairline),
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .padding(bottom = 58.dp, start = 10.dp, end = 10.dp)
                    ) {
                        Text(
                            text = project.captions.first().text,
                            fontSize = 11.sp,
                            color = Color.White,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)
                        )
                    }
                }

                SafeZoneOverlay(mode = safeZone)
            }
        }

        // 3. Transport Bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(40.dp)
                .background(Color(0xFF0A0A0B))
                .border(1.dp, QCutColors.Hairline)
                .padding(horizontal = 14.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            val curSec = currentPosMs / 1000
            val totSec = project.totalDurationMs / 1000
            Text(
                "${String.format("%02d:%02d", curSec / 60, curSec % 60)} / ${String.format("%02d:%02d", totSec / 60, totSec % 60)}",
                fontSize = 11.sp,
                fontFamily = FontFamily.Monospace,
                color = QCutColors.TextSecondary
            )

            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(Color.White)
                    .clickable {
                        if (isPlaying) {
                            exoPlayer.pause()
                            isPlaying = false
                        } else {
                            exoPlayer.play()
                            isPlaying = true
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    if (isPlaying) Icons.Outlined.Pause else Icons.Outlined.PlayArrow,
                    contentDescription = null,
                    tint = Color.Black,
                    modifier = Modifier.size(16.dp)
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(
                    Icons.Outlined.ContentCut,
                    contentDescription = "Разделить",
                    tint = QCutColors.TextSecondary,
                    modifier = Modifier
                        .size(18.dp)
                        .clickable {
                            selectedClip?.let { clip ->
                                val mid = (clip.trimStartMs + clip.trimEndMs) / 2
                                if (mid > clip.trimStartMs + 200 && clip.trimEndMs > mid + 200) {
                                    val first = clip.copy(trimEndMs = mid)
                                    val second = clip.copy(id = java.util.UUID.randomUUID().toString(), trimStartMs = mid)
                                    val idx = project.clips.indexOfFirst { it.id == clip.id }
                                    val mutable = project.clips.toMutableList()
                                    mutable[idx] = first
                                    mutable.add(idx + 1, second)
                                    onUpdateProject(project.copy(clips = mutable))
                                }
                            }
                        }
                )
                Icon(
                    Icons.Outlined.DeleteOutline,
                    contentDescription = "Удалить клип",
                    tint = QCutColors.TextSecondary,
                    modifier = Modifier
                        .size(18.dp)
                        .clickable {
                            selectedClipId?.let { id ->
                                onUpdateProject(project.copy(clips = project.clips.filterNot { it.id == id }))
                            }
                        }
                )
            }
        }

        // 4. Bottom Workspace Area (Timeline or Active Tool Sheet)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(0.56f)
                .background(QCutColors.Background)
        ) {
            when (activeSheet) {
                EditorSheet.TIMELINE -> TimelinePanel(
                    project = project,
                    selectedClipId = selectedClipId,
                    onSelectClip = { selectedClipId = it },
                    onAddMedia = { mediaPicker.launch(arrayOf("video/*", "image/*", "audio/*")) },
                    onSelectSheet = { activeSheet = it }
                )

                EditorSheet.MEDIA -> MediaBinPanel(
                    project = project,
                    onImport = { mediaPicker.launch(arrayOf("video/*", "image/*", "audio/*")) },
                    onAddAssetToTimeline = { asset ->
                        if (asset.type == MediaType.AUDIO) {
                            onUpdateProject(project.copy(audioClips = project.audioClips + asset))
                        } else {
                            val clip = TimelineClip(
                                assetId = asset.id,
                                uriString = asset.uriString,
                                name = asset.name,
                                type = asset.type,
                                trimStartMs = 0L,
                                trimEndMs = asset.durationMs,
                                kenBurnsZoom = (asset.type == MediaType.PHOTO)
                            )
                            onUpdateProject(project.copy(clips = project.clips + clip))
                        }
                        activeSheet = EditorSheet.TIMELINE
                    },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )

                EditorSheet.EDIT -> EditClipPanel(
                    clip = selectedClip,
                    onUpdateClip = { updated ->
                        onUpdateProject(project.copy(clips = project.clips.map { if (it.id == updated.id) updated else it }))
                    },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )

                EditorSheet.AUDIO -> VoiceStudioPanel(
                    project = project,
                    isRecording = isRecordingVoice,
                    onToggleRecord = {
                        if (isRecordingVoice) {
                            runCatching {
                                recorder?.stop()
                                recorder?.release()
                            }
                            recorder = null
                            isRecordingVoice = false
                            activeVoiceFile?.let { f ->
                                val asset = MediaAsset(
                                    uriString = Uri.fromFile(f).toString(),
                                    name = "Озвучка (${project.audioClips.size + 1})",
                                    type = MediaType.AUDIO,
                                    durationMs = 4000L
                                )
                                onUpdateProject(project.copy(audioClips = project.audioClips + asset))
                            }
                        } else {
                            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                                micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                            } else {
                                micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                            }
                        }
                    },
                    onUpdateAudio = { onUpdateProject(project.copy(audioSettings = it)) },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )

                EditorSheet.CAPTIONS -> CaptionsPanel(
                    project = project,
                    onOpenLanguagePicker = { showLangDialog = true },
                    onSelectAnim = { onUpdateProject(project.copy(captionAnim = it)) },
                    onGenerateDemoCaptions = {
                        val cues = listOf(
                            CaptionCue(startMs = 0L, endMs = 2200L, text = "Чистый звук без пауз"),
                            CaptionCue(startMs = 2300L, endMs = 4500L, text = "Локальный монтаж в QCut")
                        )
                        onUpdateProject(project.copy(captions = cues))
                    },
                    onUpdateCueText = { cueId, newText ->
                        onUpdateProject(project.copy(captions = project.captions.map {
                            if (it.id == cueId) it.copy(text = newText) else it
                        }))
                    },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )

                EditorSheet.AI_HUB -> LocalAiHubPanel(
                    statusNote = aiStatusNote,
                    onRunTool = { toolName ->
                        aiStatusNote = "$toolName: готово к обработке локально на устройстве"
                    },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )

                EditorSheet.STYLE -> StyleFilterPanel(
                    clip = selectedClip,
                    onUpdateClip = { updated ->
                        onUpdateProject(project.copy(clips = project.clips.map { if (it.id == updated.id) updated else it }))
                    },
                    onClose = { activeSheet = EditorSheet.TIMELINE }
                )
            }
        }
    }

    if (showLangDialog) {
        QCutSelectionDialog(
            title = "Язык распознавания (30+ стран)",
            options = listOf(
                "Русский (RU)", "English (US/UK)", "Українська (UA)",
                "Deutsch (DE)", "Español (ES)", "Français (FR)",
                "Italiano (IT)", "Türkçe (TR)", "日本語 (JP)", "한국어 (KR)", "中文 (CN)"
            ),
            selectedOption = project.captionLanguage,
            onSelect = { onUpdateProject(project.copy(captionLanguage = it)) },
            onDismiss = { showLangDialog = false }
        )
    }
}

@Composable
private fun TimelinePanel(
    project: QCutProject,
    selectedClipId: String?,
    onSelectClip: (String) -> Unit,
    onAddMedia: () -> Unit,
    onSelectSheet: (EditorSheet) -> Unit
) {
    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Captions track
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(26.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(QCutColors.Surface)
                    .border(1.dp, QCutColors.Hairline, RoundedCornerShape(6.dp))
                    .clickable { onSelectSheet(EditorSheet.CAPTIONS) }
                    .padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    project.captions.firstOrNull()?.text ?: "T Добавить или распознать субтитры",
                    fontSize = 10.sp,
                    color = if (project.captions.isNotEmpty()) QCutColors.TextPrimary else QCutColors.TextSecondary
                )
                Text(project.captionLanguage.take(2), fontSize = 9.sp, color = QCutColors.Accent)
            }

            // Main Video + Photo Track
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(48.dp)
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                project.clips.forEach { clip ->
                    val isSel = clip.id == selectedClipId
                    Box(
                        modifier = Modifier
                            .width(120.dp)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(10.dp))
                            .background(QCutColors.SurfaceElevated)
                            .border(
                                1.5.dp,
                                if (isSel) QCutColors.Accent else QCutColors.Hairline,
                                RoundedCornerShape(10.dp)
                            )
                            .clickable { onSelectClip(clip.id) }
                            .padding(horizontal = 8.dp, vertical = 6.dp)
                    ) {
                        Column(verticalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxSize()) {
                            Text(clip.name, fontSize = 10.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${if (clip.type == MediaType.PHOTO) "Фото" else "Видео"} • ${String.format("%.1fс", clip.effectiveDurationMs / 1000f)}",
                                fontSize = 9.sp,
                                color = QCutColors.TextSecondary
                            )
                        }
                    }
                }

                Box(
                    modifier = Modifier
                        .size(38.dp, 46.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(QCutColors.Surface)
                        .border(1.dp, QCutColors.Hairline, RoundedCornerShape(10.dp))
                        .clickable { onAddMedia() },
                    contentAlignment = Alignment.Center
                ) {
                    Text("+", fontSize = 18.sp, color = QCutColors.Accent, fontWeight = FontWeight.Bold)
                }
            }

            // Audio / Voiceover Track
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(32.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(QCutColors.Surface)
                    .border(1.dp, QCutColors.Hairline, RoundedCornerShape(8.dp))
                    .clickable { onSelectSheet(EditorSheet.AUDIO) }
                    .padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    project.audioClips.lastOrNull()?.name ?: "Аудио / Запись озвучки",
                    fontSize = 10.sp,
                    color = QCutColors.TextPrimary
                )
                Text(
                    if (project.audioSettings.autoDuckingEnabled) "Ducking -${project.audioSettings.duckingDb} дБ" else "Без дакинга",
                    fontSize = 9.sp,
                    color = QCutColors.Accent
                )
            }
        }

        // Redesigned 6-Category Bottom Toolbar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color(0xFF0D0D0F))
                .border(1.dp, QCutColors.Hairline)
                .padding(horizontal = 6.dp, vertical = 6.dp),
            horizontalArrangement = Arrangement.SpaceEvenly
        ) {
            ToolbarTab(Icons.Outlined.AddBox, "Медиа") { onSelectSheet(EditorSheet.MEDIA) }
            ToolbarTab(Icons.Outlined.ContentCut, "Монтаж") { onSelectSheet(EditorSheet.EDIT) }
            ToolbarTab(Icons.Outlined.Mic, "Аудио") { onSelectSheet(EditorSheet.AUDIO) }
            ToolbarTab(Icons.Outlined.Title, "Текст") { onSelectSheet(EditorSheet.CAPTIONS) }
            ToolbarTab(Icons.Outlined.AutoAwesome, "ИИ") { onSelectSheet(EditorSheet.AI_HUB) }
            ToolbarTab(Icons.Outlined.Tune, "Стиль") { onSelectSheet(EditorSheet.STYLE) }
        }
    }
}

@Composable
private fun ToolbarTab(icon: ImageVector, label: String, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .clip(RoundedCornerShape(10.dp))
            .clickable { onClick() }
            .padding(horizontal = 10.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(icon, contentDescription = label, tint = QCutColors.TextPrimary, modifier = Modifier.size(19.dp))
        Spacer(Modifier.height(3.dp))
        Text(label, fontSize = 10.sp, color = QCutColors.TextSecondary)
    }
}

@Composable
private fun MediaBinPanel(
    project: QCutProject,
    onImport: () -> Unit,
    onAddAssetToTimeline: (MediaAsset) -> Unit,
    onClose: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text("Медиатека проекта (${project.mediaBin.size})", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("+ Импорт", fontSize = 12.sp, color = QCutColors.Accent, fontWeight = FontWeight.SemiBold, modifier = Modifier.clickable { onImport() })
                Text("Готово", fontSize = 12.sp, color = QCutColors.TextSecondary, modifier = Modifier.clickable { onClose() })
            }
        }
        HorizontalDivider(color = QCutColors.Hairline)

        if (project.mediaBin.isEmpty()) {
            QCutCard(onClick = onImport, modifier = Modifier.fillMaxWidth()) {
                Text("Нажмите «+ Импорт», чтобы добавить фото, видео или музыку в проект.", fontSize = 12.sp, color = QCutColors.TextSecondary)
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(3),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(project.mediaBin) { asset ->
                    QCutCard(onClick = { onAddAssetToTimeline(asset) }) {
                        Text(asset.type.name, fontSize = 9.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
                        Spacer(Modifier.height(4.dp))
                        Text(asset.name, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${asset.durationMs / 1000}с • +", fontSize = 9.sp, color = QCutColors.TextSecondary)
                    }
                }
            }
        }
    }
}

@Composable
private fun EditClipPanel(
    clip: TimelineClip?,
    onUpdateClip: (TimelineClip) -> Unit,
    onClose: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Монтаж клипа", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text("Готово", fontSize = 12.sp, color = QCutColors.Accent, modifier = Modifier.clickable { onClose() })
        }
        HorizontalDivider(color = QCutColors.Hairline)
        if (clip == null) {
            Text("Выберите клип на таймлайне.", fontSize = 12.sp, color = QCutColors.TextSecondary)
        } else {
            QCutCard {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Скорость", fontSize = 12.sp)
                    Text("${String.format("%.1fx", clip.speed)}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
                }
                Slider(
                    value = clip.speed,
                    onValueChange = { onUpdateClip(clip.copy(speed = it)) },
                    valueRange = 0.2f..4.0f,
                    colors = SliderDefaults.colors(thumbColor = QCutColors.Accent, activeTrackColor = QCutColors.Accent)
                )
            }
            if (clip.type == MediaType.PHOTO) {
                QCutCard {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Column {
                            Text("Движение фото (Ken Burns)", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                            Text("Плавный зум на фотографии", fontSize = 10.sp, color = QCutColors.TextSecondary)
                        }
                        Switch(
                            checked = clip.kenBurnsZoom,
                            onCheckedChange = { onUpdateClip(clip.copy(kenBurnsZoom = it)) },
                            colors = SwitchDefaults.colors(checkedTrackColor = QCutColors.Accent)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun VoiceStudioPanel(
    project: QCutProject,
    isRecording: Boolean,
    onToggleRecord: () -> Unit,
    onUpdateAudio: (AudioSettings) -> Unit,
    onClose: () -> Unit
) {
    val audio = project.audioSettings
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Озвучка и студия голоса", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text("Готово", fontSize = 12.sp, color = QCutColors.Accent, modifier = Modifier.clickable { onClose() })
        }
        HorizontalDivider(color = QCutColors.Hairline)

        QCutCard {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Column {
                    Text(if (isRecording) "Идёт запись голоса..." else "Записать озвучку поверх видео", fontSize = 12.sp, fontWeight = FontWeight.Medium)
                    Text("48 кГц AAC • Сохраняется локально", fontSize = 10.sp, color = QCutColors.TextSecondary)
                }
                Button(
                    onClick = onToggleRecord,
                    colors = ButtonDefaults.buttonColors(containerColor = if (isRecording) QCutColors.Danger else QCutColors.Accent),
                    shape = RoundedCornerShape(20.dp),
                    contentPadding = PaddingValues(horizontal = 14.dp, vertical = 4.dp),
                    modifier = Modifier.height(32.dp)
                ) {
                    Text(if (isRecording) "Стоп" else "Запись", fontSize = 11.sp)
                }
            }
        }

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf("Диктор", "Подкаст", "Чистый", "Тёплый").forEach { preset ->
                val isSel = audio.voicePreset == preset
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (isSel) QCutColors.Accent else QCutColors.SurfaceElevated)
                        .clickable { onUpdateAudio(audio.copy(voicePreset = preset)) }
                        .padding(vertical = 7.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(preset, fontSize = 11.sp, color = if (isSel) Color.White else QCutColors.TextSecondary)
                }
            }
        }

        QCutCard {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("Приглушение музыки (Auto-Ducking)", fontSize = 11.sp)
                Text("-${audio.duckingDb} дБ", fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
            }
            Slider(
                value = audio.duckingDb.toFloat(),
                onValueChange = { onUpdateAudio(audio.copy(duckingDb = it.toInt())) },
                valueRange = 3f..24f,
                colors = SliderDefaults.colors(thumbColor = QCutColors.Accent, activeTrackColor = QCutColors.Accent)
            )
        }

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            QCutCard(modifier = Modifier.weight(1f)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("Шумодав", fontSize = 11.sp)
                    Switch(checked = audio.rnnoiseEnabled, onCheckedChange = { onUpdateAudio(audio.copy(rnnoiseEnabled = it)) })
                }
            }
            QCutCard(modifier = Modifier.weight(1f)) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("De-Esser", fontSize = 11.sp)
                    Switch(checked = audio.deEsserEnabled, onCheckedChange = { onUpdateAudio(audio.copy(deEsserEnabled = it)) })
                }
            }
        }
    }
}

@Composable
private fun CaptionsPanel(
    project: QCutProject,
    onOpenLanguagePicker: () -> Unit,
    onSelectAnim: (SubtitleAnim) -> Unit,
    onGenerateDemoCaptions: () -> Unit,
    onUpdateCueText: (String, String) -> Unit,
    onClose: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Автосубтитры и Анимации", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text("Готово", fontSize = 12.sp, color = QCutColors.Accent, modifier = Modifier.clickable { onClose() })
        }
        HorizontalDivider(color = QCutColors.Hairline)

        QCutCard(onClick = onOpenLanguagePicker) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Text("Язык речи (Whisper AI)", fontSize = 11.sp, color = QCutColors.TextSecondary)
                Text("${project.captionLanguage} ▾", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = QCutColors.Accent)
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            SubtitleAnim.entries.forEach { anim ->
                val isSel = anim == project.captionAnim
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (isSel) QCutColors.Accent else QCutColors.SurfaceElevated)
                        .clickable { onSelectAnim(anim) }
                        .padding(horizontal = 10.dp, vertical = 7.dp)
                ) {
                    Text(anim.label, fontSize = 11.sp, color = if (isSel) Color.White else QCutColors.TextSecondary)
                }
            }
        }

        if (project.captions.isEmpty()) {
            Button(
                onClick = onGenerateDemoCaptions,
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(10.dp),
                colors = ButtonDefaults.buttonColors(containerColor = QCutColors.Accent)
            ) {
                Text("Создать субтитры (Офлайн)", fontSize = 12.sp)
            }
        } else {
            project.captions.forEach { cue ->
                QCutCard {
                    OutlinedTextField(
                        value = cue.text,
                        onValueChange = { onUpdateCueText(cue.id, it) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        textStyle = LocalTextStyle.current.copy(fontSize = 12.sp, color = Color.White)
                    )
                }
            }
        }
    }
}

@Composable
private fun LocalAiHubPanel(
    statusNote: String?,
    onRunTool: (String) -> Unit,
    onClose: () -> Unit
) {
    val tools = listOf(
        "Вырезка пауз и «эээ»" to "Silero VAD + Whisper",
        "Трекинг персонажа" to "Auto-Reframe 9:16",
        "Удаление фона" to "Без зелёного экрана",
        "Beat-Sync (в такт)" to "Нарезка под бит",
        "Улучшение качества" to "AI Upscale + Denoise",
        "ИИ-цветокоррекция" to "Автобаланс и тон кожи",
        "Плавное слоу-мо" to "Optical Flow 60fps",
        "Нарезка по сценам" to "Автопоиск склеек"
    )
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Локальный ИИ (Офлайн)", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text("Закрыть", fontSize = 12.sp, color = QCutColors.Accent, modifier = Modifier.clickable { onClose() })
        }
        if (statusNote != null) {
            Text(statusNote, fontSize = 11.sp, color = QCutColors.Accent)
        }
        LazyVerticalGrid(
            columns = GridCells.Fixed(2),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            items(tools) { (title, sub) ->
                QCutCard(onClick = { onRunTool(title) }) {
                    Text(title, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                    Text(sub, fontSize = 9.sp, color = QCutColors.TextSecondary)
                }
            }
        }
    }
}

@Composable
private fun StyleFilterPanel(
    clip: TimelineClip?,
    onUpdateClip: (TimelineClip) -> Unit,
    onClose: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(QCutColors.Surface)
            .padding(12.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Фильтры, Резкость и Цвет", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text("Готово", fontSize = 12.sp, color = QCutColors.Accent, modifier = Modifier.clickable { onClose() })
        }
        HorizontalDivider(color = QCutColors.Hairline)

        if (clip == null) {
            Text("Добавьте видео или фото на таймлайн.", fontSize = 12.sp, color = QCutColors.TextSecondary)
        } else {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                FilterPreset.entries.forEach { preset ->
                    val isSel = clip.filter == preset
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (isSel) QCutColors.Accent else QCutColors.SurfaceElevated)
                            .clickable { onUpdateClip(clip.copy(filter = preset)) }
                            .padding(horizontal = 10.dp, vertical = 7.dp)
                    ) {
                        Text(preset.label, fontSize = 11.sp, color = if (isSel) Color.White else QCutColors.TextSecondary)
                    }
                }
            }

            QCutCard {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Резкость (Sharpness)", fontSize = 11.sp)
                    Text("+${clip.sharpness.toInt()}", fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
                }
                Slider(
                    value = clip.sharpness,
                    onValueChange = { onUpdateClip(clip.copy(sharpness = it)) },
                    valueRange = 0f..100f,
                    colors = SliderDefaults.colors(thumbColor = QCutColors.Accent, activeTrackColor = QCutColors.Accent)
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Контраст", fontSize = 11.sp)
                    Text("${clip.contrast.toInt()}", fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = QCutColors.Accent)
                }
                Slider(
                    value = clip.contrast,
                    onValueChange = { onUpdateClip(clip.copy(contrast = it)) },
                    valueRange = -50f..50f,
                    colors = SliderDefaults.colors(thumbColor = QCutColors.Accent, activeTrackColor = QCutColors.Accent)
                )
            }
        }
    }
}

private fun queryFileName(context: android.content.Context, uri: Uri): String {
    context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
        if (idx >= 0 && cursor.moveToFirst()) {
            return cursor.getString(idx) ?: "Клип"
        }
    }
    return uri.lastPathSegment ?: "Клип"
}

private fun queryMediaDuration(context: android.content.Context, uri: Uri): Long {
    return runCatching {
        val retriever = MediaMetadataRetriever()
        retriever.setDataSource(context, uri)
        val dur = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 3000L
        retriever.release()
        dur
    }.getOrDefault(3000L)
}
