package com.qcut.editor.model

import kotlinx.serialization.Serializable
import java.util.UUID

enum class AspectRatio(val label: String, val w: Int, val h: Int) {
    PORTRAIT_9_16("9:16", 9, 16),
    LANDSCAPE_16_9("16:9", 16, 9),
    SQUARE_1_1("1:1", 1, 1),
    PORTRAIT_4_5("4:5", 4, 5)
}

enum class SafeZoneMode(val label: String) {
    OFF("Выкл"),
    SHORTS("Shorts"),
    TIKTOK("TikTok"),
    REELS("Reels")
}

enum class MediaType { VIDEO, PHOTO, AUDIO }

enum class FilterPreset(val label: String) {
    ORIGINAL("Оригинал"),
    CINEMA_709("Кино 709"),
    BW_CONTRAST("Ч/Б Контраст"),
    FILM("Плёнка"),
    WARM("Тёплый")
}

enum class SubtitleAnim(val label: String) {
    KARAOKE("Karaoke"),
    WORD_POP("Word Pop"),
    BOX_PILL("Box Pill"),
    MASK_SLIDE("Mask Slide"),
    TYPEWRITER("Typewriter"),
    BLUR_REVEAL("Blur Reveal"),
    SPRING_BOUNCE("Spring Bounce"),
    MINIMAL_FADE("Minimal Fade")
}

enum class CaptionFont(val label: String, val systemFamily: String, val bold: Boolean = false) {
    SANS("Без засечек", "sans-serif"),
    BOLD("Жирный", "sans-serif", true),
    CONDENSED("Узкий", "sans-serif-condensed", true),
    SERIF("С засечками", "serif"),
    MONOSPACE("Моно", "monospace"),
    LIGHT("Тонкий", "sans-serif-light"),
    BLACK("Плотный", "sans-serif-black")
}

@Serializable
data class MediaAsset(
    val id: String = UUID.randomUUID().toString(),
    val uriString: String,
    val name: String,
    val type: MediaType,
    val durationMs: Long = 3000L
)

@Serializable
data class TimelineClip(
    val id: String = UUID.randomUUID().toString(),
    val assetId: String,
    val uriString: String,
    val name: String,
    val type: MediaType,
    val trimStartMs: Long = 0L,
    val trimEndMs: Long = 3000L,
    val speed: Float = 1.0f,
    val volume: Float = 1.0f,
    val kenBurnsZoom: Boolean = false,
    val filter: FilterPreset = FilterPreset.ORIGINAL,
    val sharpness: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val brightness: Float = 0f,
    val temperature: Float = 0f,
    val fadeToBlack: Boolean = false
) {
    val effectiveDurationMs: Long
        get() = ((trimEndMs - trimStartMs) / speed.coerceAtLeast(0.1f)).toLong().coerceAtLeast(100L)
}

@Serializable
data class CaptionCue(
    val id: String = UUID.randomUUID().toString(),
    val startMs: Long,
    val endMs: Long,
    val text: String
)

@Serializable
data class AudioSettings(
    val voiceGain: Float = 1.0f,
    val autoDuckingEnabled: Boolean = true,
    val duckingDb: Int = 12,
    val rnnoiseEnabled: Boolean = true,
    val deEsserEnabled: Boolean = true,
    val voicePreset: String = "Диктор"
)

@Serializable
data class ExportConfig(
    val resolutionLabel: String = "1080p",
    val fps: Int = 60,
    val bitrateMbps: Int = 12,
    val codec: String = "H.264",
    val hardwareEncoder: Boolean = true,
    val audioBitrateKbps: Int = 320
)

@Serializable
data class QCutProject(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val aspectRatio: AspectRatio = AspectRatio.PORTRAIT_9_16,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
    val mediaBin: List<MediaAsset> = emptyList(),
    val clips: List<TimelineClip> = emptyList(),
    val audioClips: List<MediaAsset> = emptyList(),
    val captions: List<CaptionCue> = emptyList(),
    val captionLanguage: String = "Русский (RU)",
    val captionAnim: SubtitleAnim = SubtitleAnim.KARAOKE,
    val captionFont: CaptionFont = CaptionFont.BOLD,
    val captionBacking: Boolean = true,
    val audioSettings: AudioSettings = AudioSettings(),
    val exportConfig: ExportConfig = ExportConfig()
) {
    val totalDurationMs: Long
        get() = clips.sumOf { it.effectiveDurationMs }
}
