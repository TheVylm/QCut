package com.qcut.editor.ui.screens

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.util.LruCache
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.rememberScrollableState
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qcut.editor.engine.previewDurationMs
import com.qcut.editor.model.MediaType
import com.qcut.editor.model.QCutProject
import com.qcut.editor.model.TimelineClip
import com.qcut.editor.ui.components.formatTime
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt
import kotlin.math.roundToLong

private data class TimelineEntry(val clip: TimelineClip, val startMs: Long)

@Composable
internal fun TimelineWorkspace(
    project: QCutProject,
    position: Long,
    selectedId: String?,
    zoom: Float,
    onSeek: (Long) -> Unit,
    onSelect: (TimelineClip, Long) -> Unit,
    onAddClip: () -> Unit,
    onOpenAudio: () -> Unit,
    onOpenCaptions: () -> Unit,
    importing: Boolean,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val entries = remember(project.clips) {
        var offset = 0L
        project.clips.map { clip ->
            TimelineEntry(clip, offset).also { offset += clip.previewDurationMs }
        }
    }
    val total = entries.lastOrNull()?.let { it.startMs + it.clip.previewDurationMs } ?: 0L
    val thumbnails = remember(context) { TimelineThumbnails(context.applicationContext) }
    val pxPerMs = with(LocalDensity.current) { zoom.dp.toPx() / 1000f }
    var cursor by remember { mutableDoubleStateOf(position.toDouble()) }
    val scroll = rememberScrollableState { delta ->
        val next = (cursor - delta / pxPerMs).coerceIn(0.0, total.toDouble())
        val consumed = ((cursor - next) * pxPerMs).toFloat()
        cursor = next
        if (consumed != 0f) onSeek(next.roundToLong())
        consumed
    }
    SideEffect {
        if (!scroll.isScrollInProgress) cursor = position.toDouble()
    }
    val displayPosition = if (scroll.isScrollInProgress) cursor.roundToLong() else position

    Row(modifier.fillMaxWidth().background(QCutColors.Timeline)) {
        Column(
            Modifier.width(44.dp).fillMaxHeight().background(QCutColors.Surface),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.height(29.dp))
            Box(Modifier.height(62.dp), contentAlignment = Alignment.Center) {
                Icon(Icons.Outlined.VideoLibrary, "Видеодорожка", Modifier.size(19.dp), tint = QCutColors.TextSecondary)
            }
            IconButton(onClick = onOpenAudio, modifier = Modifier.height(48.dp)) {
                Icon(Icons.Outlined.GraphicEq, "Звук проекта", Modifier.size(19.dp), tint = QCutColors.TextSecondary)
            }
            IconButton(onClick = onOpenCaptions, modifier = Modifier.height(44.dp)) {
                Icon(Icons.Outlined.Subtitles, "Дорожка субтитров", Modifier.size(19.dp), tint = QCutColors.TextSecondary)
            }
        }
        BoxWithConstraints(
            Modifier.weight(1f).fillMaxHeight().clipToBounds()
                .scrollable(state = scroll, orientation = Orientation.Horizontal, enabled = total > 0),
        ) {
            val widthPx = constraints.maxWidth
            val playhead = widthPx * 0.38f
            val origin = playhead - displayPosition * pxPerMs
            val density = LocalDensity.current
            val firstVisible = ((-origin / pxPerMs).toLong()).coerceAtLeast(0)
            val lastVisible = (((widthPx - origin) / pxPerMs).toLong()).coerceAtLeast(0)
            val tick = when {
                zoom >= 110f -> 500L
                zoom >= 50f -> 1000L
                else -> 2000L
            }
            val firstTick = (firstVisible / tick) * tick
            val textInset = with(density) { 5.dp.toPx() }
            val maxTick = minOf(lastVisible + tick, total + tick * 2)
            for (time in firstTick..maxTick step tick) {
                Text(
                    formatTime(time, tenths = tick < 1000L), fontSize = 10.sp, fontFamily = FontFamily.Monospace,
                    color = QCutColors.TextSecondary,
                    modifier = Modifier.offset { IntOffset((origin + time * pxPerMs + textInset).roundToInt(), 0) }
                        .padding(top = 4.dp)
                )
            }
            Canvas(Modifier.fillMaxWidth().height(29.dp)) {
                val bottom = size.height
                drawLine(QCutColors.Hairline, Offset(0f, bottom - 1f), Offset(size.width, bottom - 1f))
                val smallTick = tick / 4
                for (time in firstTick..maxTick step smallTick) {
                    val x = origin + time * pxPerMs
                    val length = if (time % tick == 0L) 6.dp.toPx() else 3.dp.toPx()
                    drawLine(QCutColors.Outline, Offset(x, bottom - length), Offset(x, bottom), strokeWidth = 1.dp.toPx())
                }
            }

            val tileWidth = with(density) { 48.dp.toPx() }.coerceAtLeast(1f)
            entries.forEach { entry ->
                val end = entry.startMs + entry.clip.previewDurationMs
                if (entry.startMs <= lastVisible && end > firstVisible) {
                    val left = origin + entry.startMs * pxPerMs
                    val right = origin + end * pxPerMs
                    val visibleLeft = left.coerceAtLeast(0f)
                    val visibleRight = right.coerceAtMost(widthPx.toFloat())
                    val visibleWidth = visibleRight - visibleLeft
                    if (visibleWidth > 0f) {
                        val clipWidth = right - left
                        val firstTile = floor(((visibleLeft - left) / tileWidth)).toInt()
                        val lastTile = ceil(((visibleRight - left) / tileWidth)).toInt()
                        val shape = RoundedCornerShape(4.dp)
                        val selected = entry.clip.id == selectedId
                        key(entry.clip.id) {
                            Box(
                                Modifier.offset { IntOffset(visibleLeft.roundToInt(), 0) }.padding(top = 30.dp)
                                    .width(with(density) { visibleWidth.toDp() }).height(61.dp).clip(shape)
                                    .background(QCutColors.SurfaceElevated)
                                    .clickable { onSelect(entry.clip, entry.startMs) }
                            ) {
                                for (index in firstTile until lastTile) {
                                    val offset = index * tileWidth
                                    val sourceTime = (((offset / clipWidth) * entry.clip.previewDurationMs).toLong()
                                        + entry.clip.trimStartMs).coerceAtMost(entry.clip.trimEndMs - 1)
                                    val frame = if (entry.clip.type == MediaType.PHOTO) 0L else sourceTime / 500 * 500
                                    ThumbnailFrame(thumbnails, entry.clip, frame,
                                        Modifier.offset { IntOffset((left - visibleLeft + offset).roundToInt(), 0) }
                                            .width(with(density) { tileWidth.toDp() }).fillMaxHeight())
                                }
                                Text(entry.clip.name, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                    fontSize = 10.sp, color = QCutColors.TextPrimary,
                                    modifier = Modifier.align(Alignment.BottomStart).fillMaxWidth()
                                        .background(QCutColors.Stage.copy(alpha = 0.84f)).padding(horizontal = 5.dp, vertical = 2.dp))
                                if (selected) Box(Modifier.matchParentSize().border(1.5.dp, QCutColors.Accent, shape))
                            }
                        }
                    }
                }
            }
            val addOffset = (origin + total * pxPerMs).roundToInt()
            if (addOffset in -44..widthPx) {
                FilledTonalIconButton(
                    onClick = onAddClip, enabled = !importing,
                    modifier = Modifier.offset { IntOffset(addOffset, 0) }.padding(start = 4.dp, top = 36.dp).size(48.dp),
                    shape = RoundedCornerShape(6.dp)
                ) { Icon(Icons.Outlined.Add, "Добавить клип") }
            }
            Box(Modifier.fillMaxWidth().padding(top = 98.dp).height(39.dp)
                .background(QCutColors.Surface).clickable(onClick = onOpenAudio)) {
                val audio = project.audioClips
                if (audio.isEmpty()) {
                    Text("+ Добавить звук", Modifier.align(Alignment.CenterStart).padding(start = 9.dp),
                        fontSize = 12.sp, color = QCutColors.TextSecondary)
                } else {
                    val end = audio.maxOf { it.durationMs }.coerceAtMost(total)
                    val left = origin.coerceAtLeast(0f)
                    val span = (origin + end * pxPerMs).coerceAtMost(widthPx.toFloat()) - left
                    if (span > 0) {
                        val title = if (audio.size == 1) audio.first().name else "${audio.first().name} +${audio.size - 1}"
                        TimelineLabel(title, Modifier.offset { IntOffset(left.roundToInt(), 0) }
                            .width(with(density) { span.toDp() }).fillMaxHeight(), onOpenAudio)
                    }
                }
            }
            Box(Modifier.fillMaxWidth().padding(top = 143.dp).height(37.dp)
                .background(QCutColors.Surface).clickable(onClick = onOpenCaptions)) {
                if (project.captions.isEmpty()) {
                    Text("+ Добавить субтитры", Modifier.align(Alignment.CenterStart).padding(start = 9.dp),
                        fontSize = 12.sp, color = QCutColors.TextSecondary)
                } else project.captions.forEach { cue ->
                    if (cue.startMs <= lastVisible && cue.endMs > firstVisible) {
                        val left = (origin + cue.startMs * pxPerMs).coerceAtLeast(0f)
                        val span = (origin + cue.endMs * pxPerMs).coerceAtMost(widthPx.toFloat()) - left
                        if (span > 0) {
                            TimelineLabel(cue.text, Modifier.offset { IntOffset(left.roundToInt(), 0) }
                                .width(with(density) { span.toDp() }).fillMaxHeight(), onOpenCaptions)
                        }
                    }
                }
            }
            Canvas(Modifier.matchParentSize()) {
                drawLine(QCutColors.Accent, Offset(playhead, 23.dp.toPx()), Offset(playhead, size.height), 1.5.dp.toPx())
                drawLine(QCutColors.Accent, Offset(playhead - 4.dp.toPx(), 23.dp.toPx()),
                    Offset(playhead + 4.dp.toPx(), 23.dp.toPx()), 2.dp.toPx())
            }
        }
    }
}

@Composable
private fun TimelineLabel(text: String, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.padding(end = 1.dp, top = 2.dp, bottom = 2.dp).clip(RoundedCornerShape(4.dp))
        .background(QCutColors.SurfaceElevated).clickable(onClick = onClick), contentAlignment = Alignment.CenterStart) {
        Text(text, Modifier.padding(horizontal = 6.dp), maxLines = 1, overflow = TextOverflow.Ellipsis,
            fontSize = 11.sp, color = QCutColors.TextSecondary)
    }
}

@Composable
private fun ThumbnailFrame(source: TimelineThumbnails, clip: TimelineClip, time: Long, modifier: Modifier) {
    var image by remember(clip.uriString, time) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(source, clip.uriString, time) { image = source.load(clip, time) }
    image?.let { Image(it.asImageBitmap(), null, modifier, contentScale = ContentScale.Crop) }
}

private class TimelineThumbnails(private val context: Context) {
    private val cache = LruCache<Pair<String, Long>, Bitmap>(84)
    private val decoders = Semaphore(2)

    suspend fun load(clip: TimelineClip, time: Long): Bitmap? {
        val key = clip.uriString to time
        cache.get(key)?.let { return it }
        return decoders.withPermit {
            cache.get(key) ?: withContext(Dispatchers.IO) {
                runCatching {
                    val uri = Uri.parse(clip.uriString)
                    if (clip.type == MediaType.PHOTO) {
                        val resolver = context.contentResolver
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            resolver.loadThumbnail(uri, android.util.Size(120, 120), null)
                        } else {
                            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
                            val options = BitmapFactory.Options().apply {
                                inSampleSize = (maxOf(bounds.outWidth, bounds.outHeight) / 160).coerceAtLeast(1)
                            }
                            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                        }
                    } else {
                        val retriever = MediaMetadataRetriever()
                        try {
                            retriever.setDataSource(context, uri)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                                retriever.getScaledFrameAtTime(time * 1000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 120, 96)
                            } else {
                                val frame = retriever.getFrameAtTime(time * 1000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                                frame?.let { Bitmap.createScaledBitmap(it, 120, 96, true) }
                            }
                        } finally {
                            retriever.release()
                        }
                    }
                }.getOrNull()?.also { cache.put(key, it) }
            }
        }
    }
}
