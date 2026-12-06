package com.qcut.editor.ui.screens

import android.Manifest
import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Redo
import androidx.compose.material.icons.automirrored.outlined.Undo
import androidx.compose.material.icons.automirrored.outlined.VolumeOff
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.Player
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.qcut.editor.engine.*
import com.qcut.editor.model.*
import com.qcut.editor.ui.components.QCutCard
import com.qcut.editor.ui.components.QCutSelectionDialog
import com.qcut.editor.ui.components.SafeZoneOverlay
import com.qcut.editor.ui.components.formatTime
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID
import kotlin.math.roundToLong

private enum class EditorPanel { MEDIA, AUDIO, SPEECH, CAPTIONS, STYLE }

@androidx.annotation.OptIn(UnstableApi::class)
@Composable
fun EditorScreen(
    project: QCutProject,
    onUpdateProject: (QCutProject) -> Unit,
    onBack: () -> Unit,
    onExport: () -> Unit,
    onQuickExport: () -> Unit
) {
    val context = LocalContext.current
    val currentProject by rememberUpdatedState(project)
    val updateProject by rememberUpdatedState(onUpdateProject)
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val player = remember { ExoPlayer.Builder(context).build() }
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    var playing by remember { mutableStateOf(false) }
    var position by rememberSaveable { mutableLongStateOf(0L) }
    var zoom by rememberSaveable { mutableFloatStateOf(70f) }
    var previewOnly by rememberSaveable { mutableStateOf(false) }
    val undo = remember { mutableStateListOf<QCutProject>() }
    val redo = remember { mutableStateListOf<QCutProject>() }
    var importing by remember { mutableStateOf(false) }
    var panel by rememberSaveable { mutableStateOf<EditorPanel?>(null) }
    var speechTask by rememberSaveable { mutableStateOf(SpeechTask.PAUSES) }
    var styleDraft by remember { mutableStateOf<TimelineClip?>(null) }
    var currentIndex by remember { mutableIntStateOf(0) }
    var samplePlayback by remember { mutableStateOf<Job?>(null) }
    var showTrim by rememberSaveable { mutableStateOf(false) }
    var showRename by rememberSaveable { mutableStateOf(false) }
    var showGuides by rememberSaveable { mutableStateOf(false) }
    var safeZone by rememberSaveable { mutableStateOf(SafeZoneMode.OFF) }
    var recording by remember { mutableStateOf<Pair<MediaRecorder, File>?>(null) }
    val selected = project.clips.find { it.id == selectedId }
    val speechClip = selected?.takeIf { it.type == MediaType.VIDEO }
        ?: project.clips.getOrNull(currentIndex)?.takeIf { it.type == MediaType.VIDEO }
    val total = project.clips.sumOf { it.previewDurationMs }

    fun applyEdit(updated: QCutProject) {
        if (updated == currentProject) return
        if (undo.size == 32) undo.removeAt(0)
        undo.add(currentProject)
        redo.clear()
        updateProject(updated)
    }

    fun restoreEdit(source: MutableList<QCutProject>, target: MutableList<QCutProject>) {
        val previous = source.removeLastOrNull() ?: return
        target.add(currentProject)
        updateProject(currentProject.copy(
            clips = previous.clips, mediaBin = previous.mediaBin, audioClips = previous.audioClips,
            captions = previous.captions, captionAnim = previous.captionAnim, captionFont = previous.captionFont,
            captionBacking = previous.captionBacking
        ))
    }

    fun syncPosition() {
        val clips = currentProject.clips
        val index = player.currentMediaItemIndex
        if (index in clips.indices && player.mediaItemCount == clips.size) {
            position = (clips.take(index).sumOf { it.previewDurationMs } + player.currentPosition)
                .coerceIn(0L, clips.sumOf { it.previewDurationMs })
        }
    }

    fun seekTo(offset: Long) {
        if (player.mediaItemCount != project.clips.size || project.clips.isEmpty()) return
        position = offset.coerceIn(0L, total)
        var elapsed = 0L
        project.clips.forEachIndexed { index, clip ->
            val end = elapsed + clip.previewDurationMs
            if (position < end || index == project.clips.lastIndex) {
                player.seekTo(index, (position - elapsed).coerceIn(0L, clip.previewDurationMs - 1))
                return
            }
            elapsed = end
        }
    }

    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) { playing = isPlaying }
            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                currentIndex = player.currentMediaItemIndex
                player.volume = currentProject.clips.getOrNull(currentIndex)?.volume?.coerceIn(0f, 1f) ?: 1f
            }
            override fun onPositionDiscontinuity(oldPosition: Player.PositionInfo, newPosition: Player.PositionInfo, reason: Int) {
                syncPosition()
            }
            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                scope.launch { snackbar.showSnackbar("Не удалось открыть клип. Проверьте исходный файл.") }
            }
        }
        player.addListener(listener)
        onDispose {
            recording?.let { (recorder, file) -> recorder.release(); file.delete() }
            player.removeListener(listener)
            player.release()
        }
    }

    LaunchedEffect(project.clips) {
        val target = position
        player.pause()
        if (project.clips.isEmpty()) {
            player.clearMediaItems()
            position = 0L
        } else {
            player.setMediaItems(project.clips.map { it.toMediaItem() })
            seekTo(target)
            player.volume = project.clips.getOrNull(player.currentMediaItemIndex)?.volume?.coerceIn(0f, 1f) ?: 1f
            player.prepare()
        }
    }
    LaunchedEffect(playing) {
        while (playing) {
            syncPosition()
            delay(60)
        }
    }
    val playbackClip = project.clips.getOrNull(currentIndex)
    val previewClip = styleDraft?.takeIf { it.id == playbackClip?.id } ?: playbackClip
    val previewEffects = remember(previewClip) { previewClip?.colorEffects().orEmpty() }
    LaunchedEffect(previewEffects) {
        if (styleDraft != null) delay(45)
        player.setVideoEffects(previewEffects)
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        importing = true
        scope.launch {
            val assets = withContext(Dispatchers.IO) { uris.mapNotNull { readAsset(context, it) } }
            val latest = currentProject
            val visual = assets.filter { it.type != MediaType.AUDIO }.map { it.toClip() }
            if (visual.isNotEmpty()) {
                selectedId = visual.first().id
                position = latest.clips.sumOf { it.previewDurationMs }
            }
            if (assets.isNotEmpty()) applyEdit(
                latest.copy(
                    mediaBin = latest.mediaBin + assets,
                    clips = latest.clips + visual,
                    audioClips = latest.audioClips + assets.filter { it.type == MediaType.AUDIO }
                )
            )
            importing = false
            if (assets.size != uris.size) snackbar.showSnackbar("Часть файлов не удалось добавить.")
        }
    }

    val microphone = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
        if (!allowed) {
            scope.launch { snackbar.showSnackbar("Для записи нужен доступ к микрофону.") }
        } else {
            val directory = File(context.filesDir, "voiceovers").apply { mkdirs() }
            val file = File(directory, "${UUID.randomUUID()}.m4a")
            @Suppress("DEPRECATION")
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(context) else MediaRecorder()
            runCatching {
                recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
                recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                recorder.setAudioSamplingRate(48000)
                recorder.setAudioEncodingBitRate(128000)
                recorder.setOutputFile(file.path)
                recorder.prepare()
                recorder.start()
            }.onSuccess {
                recording = recorder to file
            }.onFailure {
                recorder.release()
                file.delete()
                scope.launch { snackbar.showSnackbar("Не удалось начать запись.") }
            }
        }
    }

    fun toggleRecording() {
        val active = recording
        if (active == null) {
            player.pause()
            microphone.launch(Manifest.permission.RECORD_AUDIO)
        } else {
            val (recorder, file) = active
            val recorded = runCatching { recorder.stop() }.isSuccess
            recorder.release()
            recording = null
            val duration = if (recorded) mediaDuration(context, Uri.fromFile(file)) else null
            if (duration != null) {
                val asset = MediaAsset(uriString = Uri.fromFile(file).toString(), type = MediaType.AUDIO,
                    name = "Озвучка ${project.audioClips.size + 1}", durationMs = duration)
                applyEdit(project.copy(audioClips = project.audioClips + asset))
            } else {
                file.delete()
                scope.launch { snackbar.showSnackbar("Запись слишком короткая или недоступна.") }
            }
        }
    }

    fun exitEditor() {
        if (recording != null) toggleRecording() else onBack()
    }

    BackHandler { exitEditor() }

    val visualPicker = { picker.launch(arrayOf("video/*", "image/*")) }
    val selectedIndex = project.clips.indexOf(selected)
    val clipStart = if (selectedIndex < 0) 0L else project.clips.take(selectedIndex).sumOf { it.previewDurationMs }
    val splitOffset = position - clipStart
    val canSplit = selected?.type == MediaType.VIDEO && splitOffset >= 200 && splitOffset <= selected.previewDurationMs - 200

    fun replaceSelection(replacement: List<TimelineClip>) {
        if (selectedIndex < 0) return
        val clips = project.clips.toMutableList()
        clips.removeAt(selectedIndex)
        clips.addAll(selectedIndex, replacement)
        selectedId = clips.getOrNull(selectedIndex.coerceAtMost(clips.lastIndex))?.id
        applyEdit(project.copy(clips = clips))
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().height(54.dp).padding(end = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = ::exitEditor) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "К проектам") }
                Column(Modifier.weight(1f).clickable { showRename = true }.padding(horizontal = 4.dp, vertical = 5.dp)) {
                    Text(project.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(project.aspectRatio.label, style = MaterialTheme.typography.labelSmall, color = QCutColors.TextSecondary)
                }
                IconButton(onClick = { showGuides = true }) {
                    Icon(Icons.Outlined.CropFree, "Безопасная зона", tint = if (safeZone == SafeZoneMode.OFF) QCutColors.TextSecondary else QCutColors.Accent)
                }
                FilledTonalButton(
                    onClick = { player.pause(); onExport() },
                    enabled = project.clips.isNotEmpty() && recording == null && !importing,
                    shape = RoundedCornerShape(6.dp),
                    contentPadding = PaddingValues(horizontal = 7.dp)
                ) {
                    Text(project.exportConfig.resolutionLabel)
                    Spacer(Modifier.width(2.dp))
                    Icon(Icons.Outlined.ExpandMore, null, Modifier.size(15.dp))
                }
                Spacer(Modifier.width(6.dp))
                Button(
                    onClick = { player.pause(); onQuickExport() },
                    enabled = project.clips.isNotEmpty() && recording == null && !importing,
                    shape = RoundedCornerShape(6.dp),
                    contentPadding = PaddingValues(horizontal = 9.dp)
                ) { Text("Экспорт", fontWeight = FontWeight.SemiBold) }
            }

            val fades = remember(project.clips) { project.fadeEdges() }
            val preview: @Composable (Modifier) -> Unit = { modifier ->
                PreviewStage(project, player, position, fadeBrightness(fades, position), safeZone, importing, visualPicker, modifier)
            }
            val workspace: @Composable (Modifier) -> Unit = { modifier ->
                Column(modifier) {
                    HorizontalDivider(color = QCutColors.Hairline)
                    Row(
                        Modifier.background(QCutColors.Surface).fillMaxWidth().height(48.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        IconButton(
                            onClick = {
                                if (playing) player.pause() else {
                                    if (player.playbackState == Player.STATE_ENDED) seekTo(0)
                                    player.play()
                                }
                            },
                            enabled = project.clips.isNotEmpty() && recording == null
                        ) {
                            Icon(if (playing) Icons.Outlined.Pause else Icons.Outlined.PlayArrow,
                                if (playing) "Пауза" else "Воспроизвести", Modifier.size(23.dp))
                        }
                        Column(Modifier.weight(1f)) {
                            Text(formatTime(position, tenths = true), fontFamily = FontFamily.Monospace,
                                style = MaterialTheme.typography.labelLarge)
                            Text(formatTime(total, tenths = true), fontFamily = FontFamily.Monospace,
                                style = MaterialTheme.typography.labelSmall, color = QCutColors.TextSecondary)
                        }
                        if (!previewOnly) {
                            IconButton(onClick = { zoom = (zoom / 1.5f).coerceAtLeast(30f) }, enabled = zoom > 30f, modifier = Modifier.width(38.dp)) {
                                Icon(Icons.Outlined.ZoomOut, "Уменьшить масштаб", Modifier.size(20.dp))
                            }
                            IconButton(onClick = { zoom = (zoom * 1.5f).coerceAtMost(220f) }, enabled = zoom < 220f, modifier = Modifier.width(38.dp)) {
                                Icon(Icons.Outlined.ZoomIn, "Увеличить масштаб", Modifier.size(20.dp))
                            }
                            IconButton(onClick = { restoreEdit(undo, redo) }, enabled = undo.isNotEmpty(), modifier = Modifier.width(38.dp)) {
                                Icon(Icons.AutoMirrored.Outlined.Undo, "Отменить", Modifier.size(20.dp))
                            }
                            IconButton(onClick = { restoreEdit(redo, undo) }, enabled = redo.isNotEmpty(), modifier = Modifier.width(38.dp)) {
                                Icon(Icons.AutoMirrored.Outlined.Redo, "Повторить", Modifier.size(20.dp))
                            }
                        }
                        IconButton(onClick = { previewOnly = !previewOnly }) {
                            Icon(if (previewOnly) Icons.Outlined.FullscreenExit else Icons.Outlined.Fullscreen,
                                if (previewOnly) "Показать таймлайн" else "Увеличить предпросмотр", Modifier.size(22.dp))
                        }
                    }
                    if (!previewOnly) {
                        TimelineWorkspace(
                            project, position, selected?.id, zoom,
                            onSeek = { if (playing) player.pause(); seekTo(it) },
                            onSelect = { clip, start ->
                                selectedId = clip.id
                                if (position !in start until (start + clip.previewDurationMs)) seekTo(start)
                            },
                            onAddClip = visualPicker, onOpenAudio = { panel = EditorPanel.AUDIO },
                            onOpenCaptions = { panel = EditorPanel.CAPTIONS },
                            importing = importing, modifier = Modifier.weight(1f)
                        )
                    }
                }
            }

            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                if (!previewOnly && maxWidth > maxHeight && maxWidth >= 540.dp) {
                    Row(Modifier.fillMaxSize()) {
                        preview(Modifier.weight(1f).fillMaxHeight())
                        workspace(Modifier.weight(1.15f).fillMaxHeight())
                    }
                } else {
                    val workspaceHeight = if (previewOnly) 49.dp else minOf(248.dp, maxHeight * 0.53f)
                    Column(Modifier.fillMaxSize()) {
                        preview(Modifier.weight(1f).fillMaxWidth())
                        workspace(Modifier.fillMaxWidth().height(workspaceHeight))
                    }
                }
            }

            if (!previewOnly) {
                HorizontalDivider(color = QCutColors.Hairline)
                Row(
                    Modifier.fillMaxWidth().background(QCutColors.Surface)
                        .horizontalScroll(rememberScrollState()).padding(start = 4.dp, end = 4.dp, top = 2.dp, bottom = 2.dp)
                ) {
                    if (selected == null) {
                        EditorTool(Icons.Outlined.AddBox, "Импорт", !importing, visualPicker)
                        EditorTool(Icons.Outlined.VideoLibrary, "Медиа") { panel = EditorPanel.MEDIA }
                        EditorTool(Icons.Outlined.GraphicEq, "Звук") { panel = EditorPanel.AUDIO }
                        EditorTool(Icons.Outlined.ContentCut, "Клип", project.clips.isNotEmpty()) {
                            selectedId = project.clips.getOrNull(player.currentMediaItemIndex)?.id ?: project.clips.firstOrNull()?.id
                        }
                        EditorTool(Icons.Outlined.Subtitles, "Субтитры", total > 0) { panel = EditorPanel.CAPTIONS }
                    } else {
                        EditorTool(Icons.Outlined.Close, "Снять выбор") { selectedId = null }
                        EditorTool(Icons.Outlined.Timelapse, "Обрезать") { showTrim = true }
                        EditorTool(Icons.Outlined.ContentCut, "Разделить", canSplit) {
                            val splitAt = selected.trimStartMs + splitOffset
                            replaceSelection(listOf(selected.copy(trimEndMs = splitAt, fadeToBlack = false),
                                selected.copy(id = UUID.randomUUID().toString(), trimStartMs = splitAt)))
                        }
                        EditorTool(Icons.Outlined.RecordVoiceOver, "Речь", selected.type == MediaType.VIDEO) {
                            speechTask = SpeechTask.PAUSES
                            player.pause()
                            panel = EditorPanel.SPEECH
                        }
                        EditorTool(Icons.Outlined.Tune, "Цвет") {
                            player.pause()
                            if (position !in clipStart until (clipStart + selected.previewDurationMs)) seekTo(clipStart)
                            panel = EditorPanel.STYLE
                        }
                        if (selected.type == MediaType.VIDEO) {
                            val muted = selected.volume <= 0f
                            EditorTool(if (muted) Icons.AutoMirrored.Outlined.VolumeOff else Icons.AutoMirrored.Outlined.VolumeUp,
                                if (muted) "Включить звук" else "Без звука") {
                                replaceSelection(listOf(selected.copy(volume = if (muted) 1f else 0f)))
                            }
                        }
                        EditorTool(Icons.Outlined.Subtitles, "Субтитры") { panel = EditorPanel.CAPTIONS }
                        EditorTool(Icons.Outlined.DeleteOutline, "Удалить") { replaceSelection(emptyList()) }
                    }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 62.dp))
    }

    if (showGuides) {
        QCutSelectionDialog("Безопасная зона", SafeZoneMode.entries.map { it.label }, safeZone.label,
            onSelect = { label -> safeZone = SafeZoneMode.entries.first { it.label == label } },
            onDismiss = { showGuides = false })
    }
    if (showTrim && selected != null) {
        val sourceDuration = project.mediaBin.find { it.id == selected.assetId }?.durationMs
            ?.coerceAtLeast(selected.trimEndMs) ?: selected.trimEndMs
        TrimDialog(selected, sourceDuration, onDismiss = { showTrim = false }, onApply = {
            showTrim = false
            replaceSelection(listOf(it))
        })
    }
    if (showRename) {
        var name by rememberSaveable { mutableStateOf(project.name) }
        AlertDialog(
            onDismissRequest = { showRename = false },
            title = { Text("Название проекта") },
            text = { OutlinedTextField(name, { name = it.take(80) }, singleLine = true, label = { Text("Название") }) },
            confirmButton = {
                Button(enabled = name.isNotBlank(), onClick = {
                    showRename = false
                    onUpdateProject(project.copy(name = name.trim()))
                }) { Text("Сохранить") }
            },
            dismissButton = { TextButton(onClick = { showRename = false }) { Text("Отмена") } }
        )
    }

    if (panel in listOf(EditorPanel.MEDIA, EditorPanel.AUDIO)) {
        val active = panel
        val audio = active == EditorPanel.AUDIO
        AssetSheet(
            title = if (audio) "Звук проекта" else "Медиатека",
            assets = if (audio) project.audioClips else project.mediaBin.filter { it.type != MediaType.AUDIO },
            audio = audio,
            importing = importing,
            recording = recording != null,
            onDismiss = { if (recording == null) panel = null },
            onImport = { if (audio) picker.launch(arrayOf("audio/*")) else visualPicker() },
            onRecord = ::toggleRecording,
            onAsset = { asset ->
                if (audio) {
                    applyEdit(project.copy(audioClips = project.audioClips.filterNot { it.id == asset.id }))
                } else {
                    val clip = asset.toClip()
                    selectedId = clip.id
                    position = total
                    applyEdit(project.copy(clips = project.clips + clip))
                    panel = null
                }
            }
        )
    }
    if (panel == EditorPanel.STYLE && selected != null) {
        ClipStyleSheet(
            styleDraft ?: selected, selectedIndex < project.clips.lastIndex,
            onDismiss = { styleDraft = null; panel = null },
            onAdjust = { styleDraft = it },
            onUpdate = { styleDraft = null; replaceSelection(listOf(it)) }
        )
    }
    if (panel == EditorPanel.CAPTIONS) {
        CaptionsSheet(
            project, canGenerate = speechClip != null, canAdd = position < total,
            onDismiss = { panel = null },
            onGenerate = { speechTask = SpeechTask.CAPTIONS; player.pause(); panel = EditorPanel.SPEECH },
            onAdd = { text ->
                val cue = CaptionCue(startMs = position, endMs = minOf(total, position + 2500), text = text)
                applyEdit(project.copy(captions = (project.captions + cue).sortedBy { it.startMs }))
            }, onUpdate = ::applyEdit
        )
    }
    if (panel == EditorPanel.SPEECH && speechClip != null) {
        val offset = project.clips.takeWhile { it.id != speechClip.id }.sumOf { it.previewDurationMs }
        SpeechSheet(
            speechClip, speechTask, offset,
            onDismiss = { samplePlayback?.cancel(); player.pause(); panel = null },
            onPreview = { cut ->
                samplePlayback?.cancel()
                samplePlayback = scope.launch {
                    seekTo(offset + (cut.startMs - 200L).coerceAtLeast(0))
                    player.play()
                    delay((cut.endMs - cut.startMs + 420).coerceAtMost(2200))
                    player.pause()
                }
            },
            onApplyCuts = { cuts ->
                samplePlayback?.cancel()
                player.pause()
                val cleaned = applyAudioCuts(project, speechClip, offset, cuts)
                if (cleaned != null) {
                    applyEdit(cleaned)
                    panel = null
                } else scope.launch { snackbar.showSnackbar("Выделенные участки занимают весь клип.") }
            },
            onApplyCaptions = { cues ->
                val end = offset + speechClip.previewDurationMs
                val existing = project.captions.filter { it.endMs <= offset || it.startMs >= end }
                applyEdit(project.copy(captions = (existing + cues).sortedBy { it.startMs }))
                panel = EditorPanel.CAPTIONS
            }
        )
    }
}

@Composable
private fun PreviewStage(
    project: QCutProject,
    player: ExoPlayer,
    position: Long,
    brightness: Float,
    safeZone: SafeZoneMode,
    importing: Boolean,
    onImport: () -> Unit,
    modifier: Modifier
) {
    BoxWithConstraints(modifier.background(QCutColors.Stage).padding(5.dp), contentAlignment = Alignment.Center) {
        val ratio = project.aspectRatio.w.toFloat() / project.aspectRatio.h
        val frameWidth = maxOf(0.dp, minOf(maxWidth, maxHeight * ratio))
        val showEmptyLabel = frameWidth >= 90.dp && maxHeight >= 80.dp
        Box(Modifier.width(frameWidth).aspectRatio(ratio)
            .background(if (project.clips.isEmpty()) QCutColors.Surface else Color.Black),
            contentAlignment = Alignment.Center) {
            if (project.clips.isNotEmpty()) {
                AndroidView(
                    factory = { context -> PlayerView(context).apply { useController = false; this.player = player } },
                    modifier = Modifier.fillMaxSize(),
                    onRelease = { it.player = null }
                )
                if (brightness < 1f) {
                    Box(Modifier.matchParentSize().background(Color.Black.copy(alpha = 1f - brightness)))
                }
                project.captionAt(position)?.let { cue ->
                    val frameHeight = frameWidth / ratio
                    val fontSize = with(LocalDensity.current) { (minOf(frameWidth, frameHeight) * 0.057f).toSp() }
                    Text(
                        cue.text, color = Color.White, fontSize = fontSize, maxLines = 3,
                        fontFamily = FontFamily(project.captionFont.typeface()),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = frameHeight * 0.125f)
                            .fillMaxWidth(0.86f)
                            .graphicsLayer {
                                alpha = project.captionOpacity(cue, position)
                                scaleX = project.captionScale(cue, position)
                                scaleY = scaleX
                            }
                            .background(if (project.captionBacking) Color.Black.copy(alpha = 0.72f) else Color.Transparent)
                            .padding(3.dp)
                    )
                }
                SafeZoneOverlay(safeZone)
            } else if (importing) {
                CircularProgressIndicator(Modifier.size(24.dp))
            } else {
                Column(
                    Modifier.clip(RoundedCornerShape(10.dp)).clickable(onClick = onImport).padding(10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(Icons.Outlined.AddPhotoAlternate, "Добавить видео или фото", Modifier.size(30.dp), tint = QCutColors.Accent)
                    if (showEmptyLabel) {
                        Text("Добавить", style = MaterialTheme.typography.labelMedium, color = QCutColors.TextSecondary)
                    }
                }
            }
        }
    }
}

@Composable
private fun EditorTool(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    enabled: Boolean = true,
    onClick: () -> Unit
) {
    val tint = if (enabled) QCutColors.TextPrimary else QCutColors.TextSecondary.copy(alpha = 0.48f)
    Column(
        Modifier.widthIn(min = 62.dp).clip(RoundedCornerShape(5.dp)).clickable(enabled = enabled, onClick = onClick)
            .heightIn(min = 54.dp).padding(horizontal = 8.dp, vertical = 7.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(icon, null, Modifier.size(21.dp), tint = tint)
        Text(label, style = MaterialTheme.typography.labelSmall, color = tint)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AssetSheet(
    title: String,
    assets: List<MediaAsset>,
    audio: Boolean,
    importing: Boolean,
    recording: Boolean,
    onDismiss: () -> Unit,
    onImport: () -> Unit,
    onRecord: () -> Unit,
    onAsset: (MediaAsset) -> Unit
) {
    val recordingNow by rememberUpdatedState(recording)
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = QCutColors.Surface,
        sheetState = rememberModalBottomSheetState(
            skipPartiallyExpanded = true,
            confirmValueChange = { value -> value != SheetValue.Hidden || !recordingNow }
        )) {
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text(title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                if (audio) Text("Дорожки звучат в экспортированном видео с начала проекта.",
                    style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary)
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = onImport, enabled = !importing && !recording) {
                        Icon(Icons.Outlined.Add, null)
                        Text(if (audio) "Добавить звук" else "Импортировать")
                    }
                    if (audio) {
                        OutlinedButton(onClick = onRecord, enabled = !importing) {
                            Icon(if (recording) Icons.Outlined.Stop else Icons.Outlined.Mic, null, Modifier.size(18.dp))
                            Spacer(Modifier.width(4.dp))
                            Text(if (recording) "Остановить" else "Записать")
                        }
                    }
                }
            }
            items(assets) { asset ->
                QCutCard(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(when (asset.type) {
                            MediaType.AUDIO -> Icons.Outlined.AudioFile
                            MediaType.VIDEO -> Icons.Outlined.VideoFile
                            MediaType.PHOTO -> Icons.Outlined.Image
                        }, null, tint = QCutColors.TextSecondary)
                        Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                            Text(asset.name, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(formatTime(asset.durationMs, tenths = true), style = MaterialTheme.typography.labelSmall,
                                color = QCutColors.TextSecondary)
                        }
                        IconButton(onClick = { onAsset(asset) }, enabled = !recording) {
                            Icon(if (audio) Icons.Outlined.DeleteOutline else Icons.Outlined.Add,
                                if (audio) "Убрать из проекта" else "Добавить на таймлайн")
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TrimDialog(clip: TimelineClip, duration: Long, onDismiss: () -> Unit, onApply: (TimelineClip) -> Unit) {
    val maxDuration = if (clip.type == MediaType.PHOTO) maxOf(duration, 15_000L) else duration.coerceAtLeast(1)
    var start by remember(clip) { mutableLongStateOf(clip.trimStartMs) }
    var end by remember(clip) { mutableLongStateOf(clip.trimEndMs) }
    val minLength = minOf(200L, maxDuration)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (clip.type == MediaType.PHOTO) "Длительность фото" else "Обрезать клип") },
        text = {
            Column {
                Text("${formatTime(start, tenths = true)} – ${formatTime(end, tenths = true)}", fontFamily = FontFamily.Monospace)
                if (clip.type == MediaType.PHOTO) {
                    Slider((end - start).toFloat().coerceIn(minLength.toFloat(), maxDuration.toFloat()), {
                        start = 0
                        end = it.roundToLong()
                    }, valueRange = minLength.toFloat()..maxDuration.toFloat())
                } else {
                    RangeSlider(start.toFloat()..end.toFloat(), {
                        start = it.start.roundToLong()
                        end = it.endInclusive.roundToLong()
                    }, valueRange = 0f..maxDuration.toFloat())
                }
            }
        },
        confirmButton = { Button(enabled = end - start >= minLength,
            onClick = { onApply(clip.copy(trimStartMs = start, trimEndMs = end)) }) { Text("Применить") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Отмена") } }
    )
}

private fun MediaAsset.toClip() = TimelineClip(
    assetId = id, uriString = uriString, name = name, type = type, trimEndMs = durationMs
)

private fun readAsset(context: Context, uri: Uri): MediaAsset? = runCatching {
    val resolver = context.contentResolver
    val mime = resolver.getType(uri).orEmpty()
    val type = when {
        mime.startsWith("image/") -> MediaType.PHOTO
        mime.startsWith("audio/") -> MediaType.AUDIO
        mime.startsWith("video/") -> MediaType.VIDEO
        else -> return null
    }
    val duration = if (type == MediaType.PHOTO) 3000L else mediaDuration(context, uri) ?: return null
    val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
        if (it.moveToFirst()) it.getString(0) else null
    } ?: "Медиа"
    resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
    MediaAsset(uriString = uri.toString(), name = name, type = type, durationMs = duration)
}.getOrNull()

private fun mediaDuration(context: Context, uri: Uri): Long? = runCatching {
    val retriever = MediaMetadataRetriever()
    try {
        retriever.setDataSource(context, uri)
        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()?.takeIf { it > 0 }
    } finally {
        retriever.release()
    }
}.getOrNull()
