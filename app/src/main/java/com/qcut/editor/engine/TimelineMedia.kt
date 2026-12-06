package com.qcut.editor.engine

import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import com.qcut.editor.model.AspectRatio
import com.qcut.editor.model.ExportConfig
import com.qcut.editor.model.MediaType
import com.qcut.editor.model.TimelineClip
import kotlin.math.roundToInt

internal val TimelineClip.previewDurationMs: Long
    get() = if (type == MediaType.PHOTO) effectiveDurationMs else (trimEndMs - trimStartMs).coerceAtLeast(1L)

@OptIn(UnstableApi::class)
internal fun TimelineClip.toMediaItem(): MediaItem = MediaItem.Builder().setUri(uriString)
    .apply {
        if (type == MediaType.PHOTO) {
            setImageDurationMs(previewDurationMs)
        } else {
            setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder()
                    .setStartPositionMs(trimStartMs)
                    .setEndPositionMs(trimEndMs.coerceAtLeast(trimStartMs + 1))
                    .build()
            )
        }
    }.build()

internal fun ExportConfig.dimensions(aspect: AspectRatio): Pair<Int, Int> {
    val shortSide = when (resolutionLabel) {
        "720p" -> 720
        "2K" -> 1440
        "4K" -> 2160
        else -> 1080
    }
    val base = minOf(aspect.w, aspect.h)
    val width = (shortSide * aspect.w / base.toDouble() / 2).roundToInt() * 2
    val height = (shortSide * aspect.h / base.toDouble() / 2).roundToInt() * 2
    return width to height
}
