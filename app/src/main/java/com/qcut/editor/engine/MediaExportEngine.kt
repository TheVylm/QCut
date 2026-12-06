package com.qcut.editor.engine

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import com.qcut.editor.model.QCutProject
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import java.io.File
import java.io.IOException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

class MediaExportEngine(private val context: Context) {
    @OptIn(UnstableApi::class)
    suspend fun export(project: QCutProject, onProgress: (Int) -> Unit): Uri {
        require(project.clips.isNotEmpty())
        val output = File.createTempFile("qcut-export-", ".mp4", context.cacheDir)
        try {
            val config = project.exportConfig
            val (width, height) = config.dimensions(project.aspectRatio)
            val composition = buildComposition(project, width, height)
            val encoder = DefaultEncoderFactory.Builder(context)
                .setRequestedVideoEncoderSettings(
                    VideoEncoderSettings.Builder().setBitrate(config.bitrateMbps.coerceIn(5, 100) * 1_000_000).build()
                )
                .build()
            coroutineScope {
                suspendCancellableCoroutine { continuation ->
                    val transformer = Transformer.Builder(context)
                        .setVideoMimeType(if (config.codec == "HEVC") MimeTypes.VIDEO_H265 else MimeTypes.VIDEO_H264)
                        .setAudioMimeType(MimeTypes.AUDIO_AAC)
                        .setEncoderFactory(encoder)
                        .addListener(object : Transformer.Listener {
                            override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                                if (continuation.isActive) continuation.resume(Unit)
                            }

                            override fun onError(composition: Composition, result: ExportResult, error: ExportException) {
                                if (continuation.isActive) continuation.resumeWithException(error)
                            }
                        })
                        .build()
                    transformer.start(composition, output.absolutePath)
                    val progress = ProgressHolder()
                    val polling = launch {
                        while (continuation.isActive) {
                            if (transformer.getProgress(progress) == Transformer.PROGRESS_STATE_AVAILABLE) {
                                onProgress(progress.progress.coerceIn(0, 99))
                            }
                            delay(120)
                        }
                    }
                    continuation.invokeOnCancellation {
                        polling.cancel()
                        // The caller and Transformer both run on the main looper.
                        transformer.cancel()
                    }
                }
            }
            return withContext(Dispatchers.IO) { saveToGallery(output, project.name) }
        } finally {
            output.delete()
        }
    }

    @OptIn(UnstableApi::class)
    private fun buildComposition(project: QCutProject, width: Int, height: Int): Composition {
        val presentation = Presentation.createForWidthAndHeight(width, height, Presentation.LAYOUT_SCALE_TO_FIT)
        val footage = project.clips.map { clip ->
            EditedMediaItem.Builder(clip.toMediaItem())
                .setRemoveAudio(clip.volume <= 0f)
                .setFrameRate(30)
                .setEffects(Effects(emptyList(), clip.colorEffects() + presentation))
                .build()
        }
        val sequences = mutableListOf(EditedMediaItemSequence.Builder(footage).build())
        val duration = project.clips.sumOf { it.previewDurationMs }
        project.audioClips.filter { it.durationMs > 0 }.forEach { audio ->
            val media = MediaItem.Builder().setUri(audio.uriString).apply {
                if (audio.durationMs > duration) {
                    setClippingConfiguration(MediaItem.ClippingConfiguration.Builder().setEndPositionMs(duration).build())
                }
            }.build()
            val track = EditedMediaItem.Builder(media).setRemoveVideo(true).build()
            sequences.add(EditedMediaItemSequence.Builder(track).build())
        }
        return Composition.Builder(sequences)
            .setEffects(Effects(emptyList(), project.outputEffects()))
            .experimentalSetForceAudioTrack(true)
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
            .build()
    }

    private fun saveToGallery(file: File, projectName: String): Uri {
        val name = projectName.replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_").trim().ifBlank { "QCut" }
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, "$name.mp4")
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/QCut")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Не удалось создать файл в галерее")
        try {
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } }
                ?: throw IOException("Не удалось открыть файл для записи")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val published = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
                if (resolver.update(uri, published, null, null) != 1) throw IOException("Не удалось опубликовать видео")
            }
            return uri
        } catch (error: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw error
        }
    }
}
