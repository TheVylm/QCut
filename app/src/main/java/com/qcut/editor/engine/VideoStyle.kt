package com.qcut.editor.engine

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Brightness
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.OverlaySettings
import androidx.media3.effect.RgbAdjustment
import androidx.media3.effect.RgbFilter
import androidx.media3.effect.RgbMatrix
import com.qcut.editor.model.CaptionCue
import com.qcut.editor.model.CaptionFont
import com.qcut.editor.model.FilterPreset
import com.qcut.editor.model.QCutProject
import com.qcut.editor.model.SubtitleAnim
import com.qcut.editor.model.TimelineClip
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt

internal fun CaptionFont.typeface(): Typeface =
    Typeface.create(systemFamily, if (bold) Typeface.BOLD else Typeface.NORMAL)

internal fun QCutProject.captionAt(positionMs: Long): CaptionCue? =
    captions.lastOrNull { positionMs in it.startMs until it.endMs && it.text.isNotBlank() }

internal fun QCutProject.captionOpacity(cue: CaptionCue, positionMs: Long): Float =
    if (captionAnim == SubtitleAnim.MINIMAL_FADE) {
        (min(positionMs - cue.startMs, cue.endMs - positionMs) / 140f).coerceIn(0f, 1f)
    } else 1f

internal fun QCutProject.captionScale(cue: CaptionCue, positionMs: Long): Float =
    if (captionAnim == SubtitleAnim.WORD_POP) {
        0.86f + 0.14f * ((positionMs - cue.startMs) / 160f).coerceIn(0f, 1f)
    } else 1f

@OptIn(UnstableApi::class)
internal fun TimelineClip.colorEffects(): List<Effect> = buildList {
    when (filter) {
        FilterPreset.ORIGINAL -> Unit
        FilterPreset.CINEMA_709 -> add(Contrast(0.18f))
        FilterPreset.BW_CONTRAST -> add(RgbFilter.createGrayscaleFilter())
        FilterPreset.FILM -> add(HslAdjustment.Builder().adjustSaturation(-24f).adjustLightness(5f).build())
        FilterPreset.WARM -> add(RgbAdjustment.Builder().setRedScale(1.13f).setBlueScale(0.88f).build())
    }
    if (brightness != 0f) add(Brightness((brightness / 100f).coerceIn(-1f, 1f)))
    if (contrast != 0f) add(Contrast((contrast / 100f).coerceIn(-1f, 1f)))
    if (saturation != 0f) add(HslAdjustment.Builder().adjustSaturation(saturation.coerceIn(-100f, 100f)).build())
    if (temperature != 0f) {
        val shift = temperature.coerceIn(-100f, 100f) / 400f
        add(RgbAdjustment.Builder().setRedScale(1f + shift).setBlueScale(1f - shift).build())
    }
}

@OptIn(UnstableApi::class)
internal fun QCutProject.outputEffects(): List<Effect> = buildList {
    val fades = fadeEdges()
    if (fades.isNotEmpty()) {
        add(RgbMatrix { timeUs, _ ->
            val brightness = fadeBrightness(fades, timeUs / 1000)
            floatArrayOf(
                brightness, 0f, 0f, 0f, 0f, brightness, 0f, 0f,
                0f, 0f, brightness, 0f, 0f, 0f, 0f, 1f
            )
        })
    }
    if (captions.any { it.text.isNotBlank() }) add(OverlayEffect(listOf(ProjectCaptionOverlay(this@outputEffects))))
}

internal data class FadeEdge(val time: Long, val duration: Long)

internal fun QCutProject.fadeEdges(): List<FadeEdge> = buildList {
    var position = 0L
    clips.forEachIndexed { index, clip ->
        position += clip.previewDurationMs
        val next = clips.getOrNull(index + 1)
        if (clip.fadeToBlack && next != null) {
            val length = minOf(250L, clip.previewDurationMs / 2, next.previewDurationMs / 2)
            if (length > 0) add(FadeEdge(position, length))
        }
    }
}

internal fun fadeBrightness(edges: List<FadeEdge>, time: Long): Float {
    val edge = edges.firstOrNull { abs(time - it.time) < it.duration } ?: return 1f
    return (abs(time - edge.time).toFloat() / edge.duration).coerceIn(0f, 1f)
}

@OptIn(UnstableApi::class)
private class ProjectCaptionOverlay(private val project: QCutProject) : BitmapOverlay() {
    private var videoWidth = 0
    private var videoHeight = 0
    private var lastText: String? = null
    private var rendered: Bitmap? = null
    private val transparent = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)

    override fun configure(videoSize: Size) {
        videoWidth = videoSize.width
        videoHeight = videoSize.height
        lastText = null
        rendered = null
    }

    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        val cue = project.captionAt(presentationTimeUs / 1000) ?: return transparent
        if (lastText == cue.text) rendered?.let { return it }

        val width = (videoWidth * 0.86f).roundToInt().coerceAtLeast(1)
        val fontSize = (min(videoWidth, videoHeight) * 0.057f).coerceAtLeast(12f)
        val padding = (fontSize * 0.27f).roundToInt()
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
            textSize = fontSize
            color = Color.WHITE
            typeface = project.captionFont.typeface()
            setShadowLayer(fontSize * 0.075f, 0f, fontSize * 0.035f, Color.BLACK)
        }
        val text = cue.text
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, (width - 2 * padding).coerceAtLeast(1))
            .setAlignment(Layout.Alignment.ALIGN_CENTER).setMaxLines(3).setEllipsize(TextUtils.TruncateAt.END)
            .setIncludePad(false).build()
        return Bitmap.createBitmap(width, (layout.height + 2 * padding).coerceAtLeast(1), Bitmap.Config.ARGB_8888).also { bitmap ->
            Canvas(bitmap).apply {
                if (project.captionBacking) drawColor(0xB8000000.toInt())
                translate(padding.toFloat(), padding.toFloat())
                layout.draw(this)
            }
            lastText = text
            rendered = bitmap
        }
    }

    override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
        val time = presentationTimeUs / 1000
        val cue = project.captionAt(time)
        val opacity = cue?.let { project.captionOpacity(it, time) } ?: 0f
        val scale = cue?.let { project.captionScale(it, time) } ?: 1f
        return OverlaySettings.Builder().setAlphaScale(opacity).setScale(scale, scale)
            .setBackgroundFrameAnchor(0f, -0.75f).setOverlayFrameAnchor(0f, -1f).build()
    }
}
