package com.qcut.editor.engine

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import com.qcut.editor.model.MediaType
import com.qcut.editor.model.QCutProject
import java.io.File

class MediaExportEngine(private val context: Context) {

    private var activeTransformer: Transformer? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @OptIn(UnstableApi::class)
    fun startExport(
        project: QCutProject,
        onProgress: (Int) -> Unit,
        onCompleted: (String) -> Unit,
        onError: (String) -> Unit
    ) {
        if (project.clips.isEmpty()) {
            onError("Добавьте хотя бы один видеоклип или фото на таймлайн.")
            return
        }

        val outFile = File(context.cacheDir, "qcut_export_${System.currentTimeMillis()}.mp4")
        val mimeType = if (project.exportConfig.codec == "HEVC") {
            MimeTypes.VIDEO_H265
        } else {
            MimeTypes.VIDEO_H264
        }

        val editedItems = project.clips.map { clip ->
            val mediaItemBuilder = MediaItem.Builder()
                .setUri(Uri.parse(clip.uriString))

            if (clip.type == MediaType.VIDEO) {
                mediaItemBuilder.setClippingConfiguration(
                    MediaItem.ClippingConfiguration.Builder()
                        .setStartPositionMs(clip.trimStartMs)
                        .setEndPositionMs(clip.trimEndMs.coerceAtLeast(clip.trimStartMs + 200L))
                        .build()
                )
            } else if (clip.type == MediaType.PHOTO) {
                mediaItemBuilder.setImageDurationMs(clip.effectiveDurationMs)
            }

            EditedMediaItem.Builder(mediaItemBuilder.build())
                .setFrameRate(project.exportConfig.fps)
                .build()
        }

        val sequence = EditedMediaItemSequence.Builder(editedItems).build()
        val composition = Composition.Builder(sequence).build()

        val transformer = Transformer.Builder(context)
            .setVideoMimeType(mimeType)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    mainHandler.removeCallbacksAndMessages(null)
                    val savedPath = saveToGallery(outFile, "${project.name}.mp4")
                    onProgress(100)
                    onCompleted(savedPath)
                }

                override fun onError(
                    composition: Composition,
                    exportResult: ExportResult,
                    exportException: ExportException
                ) {
                    mainHandler.removeCallbacksAndMessages(null)
                    onError(exportException.localizedMessage ?: "Ошибка рендера видео")
                }
            })
            .build()

        activeTransformer = transformer
        transformer.start(composition, outFile.absolutePath)

        val progressHolder = ProgressHolder()
        val poll = object : Runnable {
            override fun run() {
                val state = transformer.getProgress(progressHolder)
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    onProgress(progressHolder.progress.coerceIn(0, 99))
                }
                if (state != Transformer.PROGRESS_STATE_NOT_STARTED) {
                    mainHandler.postDelayed(this, 80L)
                }
            }
        }
        mainHandler.post(poll)
    }

    @OptIn(UnstableApi::class)
    fun cancel() {
        mainHandler.removeCallbacksAndMessages(null)
        activeTransformer?.cancel()
        activeTransformer = null
    }

    private fun saveToGallery(tempFile: File, displayName: String): String {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/QCut")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
        if (uri != null) {
            resolver.openOutputStream(uri)?.use { out ->
                tempFile.inputStream().use { inp -> inp.copyTo(out) }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Video.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            }
            tempFile.delete()
            return "Movies/QCut/$displayName"
        }
        return tempFile.absolutePath
    }
}
