package com.qcut.studio

import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.SonicAudioProcessor
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.Brightness
import androidx.media3.effect.Contrast
import androidx.media3.effect.HslAdjustment
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.OverlaySettings
import androidx.media3.effect.Presentation
import androidx.media3.effect.RgbAdjustment
import androidx.media3.effect.RgbFilter
import androidx.media3.effect.SpeedChangeEffect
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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeTransformer: Transformer? = null
    private var exportTempFile: File? = null
    @Volatile private var exportProgress: Int = 0
    @Volatile private var exportState: String = "idle" // idle, running, saving, done, error
    @Volatile private var exportError: String? = null
    @Volatile private var exportResultUri: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qcut.studio/audio")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "analyzeAudio" -> {
                        val path = call.argument<String>("path")
                        val inMs = (call.argument<Number>("inMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                        val outMs = call.argument<Number>("outMs")?.toLong() ?: -1L
                        val minPauseMs = (call.argument<Number>("minPauseMs")?.toLong() ?: 600L).coerceAtLeast(250L)
                        if (path.isNullOrEmpty()) {
                            result.error("ARG_ERROR", "Missing path", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val data = analyzeAudioFile(path, inMs, outMs, minPauseMs)
                                mainHandler.post { result.success(data) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("AUDIO_ERROR", e.message ?: "Audio analysis failed", null)
                                }
                            }
                        }.start()
                    }
                    "recognizeSpeech" -> {
                        val path = call.argument<String>("path")
                        val lang = call.argument<String>("lang") ?: "ru"
                        val inMs = (call.argument<Number>("inMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                        val outMs = call.argument<Number>("outMs")?.toLong() ?: -1L
                        if (path.isNullOrEmpty()) {
                            result.error("ARG_ERROR", "Missing path", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val words = recognizeSpeechVosk(path, lang, inMs, outMs)
                                mainHandler.post { result.success(words) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("ASR_ERROR", e.message ?: "Speech recognition failed", null)
                                }
                            }
                        }.start()
                    }
                    "extractThumbnails" -> {
                        val path = call.argument<String>("path")
                        val inMs = (call.argument<Number>("inMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                        val outMs = call.argument<Number>("outMs")?.toLong() ?: 3000L
                        val count = (call.argument<Number>("count")?.toInt() ?: 4).coerceIn(1, 8)
                        if (path.isNullOrEmpty()) {
                            result.error("ARG_ERROR", "Missing path", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val paths = extractThumbnails(path, inMs, outMs, count)
                                mainHandler.post { result.success(paths) }
                            } catch (e: Exception) {
                                mainHandler.post { result.success(emptyList<String>()) }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qcut.studio/export")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startExport" -> {
                        val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                        startExportJob(args, result)
                    }
                    "getProgress" -> {
                        result.success(
                            mapOf(
                                "state" to exportState,
                                "progress" to exportProgress,
                                "error" to exportError,
                                "uri" to exportResultUri,
                            )
                        )
                    }
                    "cancelExport" -> {
                        mainHandler.post {
                            activeTransformer?.cancel()
                            activeTransformer = null
                            exportTempFile?.delete()
                            exportTempFile = null
                            exportState = "idle"
                            exportProgress = 0
                        }
                        result.success(true)
                    }
                    "shareUri" -> {
                        val uriStr = call.argument<String>("uri")
                        if (!uriStr.isNullOrEmpty()) {
                            val share = Intent(Intent.ACTION_SEND).apply {
                                type = "video/mp4"
                                putExtra(Intent.EXTRA_STREAM, Uri.parse(uriStr))
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(share, "Поделиться видео"))
                        }
                        result.success(true)
                    }
                    "openUri" -> {
                        val uriStr = call.argument<String>("uri")
                        if (!uriStr.isNullOrEmpty()) {
                            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(Uri.parse(uriStr), "video/mp4")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(viewIntent, "Открыть видео"))
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // --- 1. Встроенный оффлайн Vosk ASR ---

    private fun ensureVoskModel(lang: String): File {
        val code = if (lang == "en") "en" else "ru"
        val destDir = File(noBackupFilesDir, "vosk/$code")
        val marker = File(destDir, "am/final.mdl")
        if (marker.isFile && marker.length() > 0) {
            return destDir
        }
        val manifestLines = assets.open("models/$code/manifest.txt").bufferedReader().use { it.readLines() }
        destDir.mkdirs()
        for (line in manifestLines) {
            val rel = line.trim()
            if (rel.isEmpty() || rel == "manifest.txt") continue
            val outFile = File(destDir, rel)
            outFile.parentFile?.mkdirs()
            assets.open("models/$code/$rel").use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            }
        }
        check(marker.isFile) { "Не удалось распаковать встроенную модель речи ($code)." }
        return destDir
    }

    private fun recognizeSpeechVosk(
        path: String,
        lang: String,
        inMs: Long,
        outMs: Long,
    ): Map<String, Any> {
        val modelDir = ensureVoskModel(lang)
        val words = mutableListOf<Map<String, Any>>()
        var hasAudio = false

        Model(modelDir.absolutePath).use { model ->
            Recognizer(model, 16000f).use { recognizer ->
                recognizer.setWords(true)
                hasAudio = decodePcm16kMono(path, inMs, outMs) { samples, len ->
                    if (recognizer.acceptWaveForm(samples, len)) {
                        parseVoskWords(recognizer.result, words)
                    }
                }
                if (hasAudio) {
                    parseVoskWords(recognizer.finalResult, words)
                }
            }
        }

        return mapOf(
            "hasAudio" to hasAudio,
            "words" to words,
        )
    }

    private fun parseVoskWords(jsonStr: String, out: MutableList<Map<String, Any>>) {
        val obj = JSONObject(jsonStr)
        val arr = obj.optJSONArray("result") ?: return
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val word = item.optString("word", "").trim()
            if (word.isEmpty()) continue
            val startMs = (item.optDouble("start", 0.0) * 1000.0).roundToInt().coerceAtLeast(0)
            val endMs = (item.optDouble("end", 0.0) * 1000.0).roundToInt().coerceAtLeast(startMs + 80)
            out.add(
                mapOf(
                    "word" to word,
                    "startMs" to startMs,
                    "endMs" to endMs,
                )
            )
        }
    }

    private fun decodePcm16kMono(
        path: String,
        inMs: Long,
        outMs: Long,
        onSamples: (ShortArray, Int) -> Unit,
    ): Boolean {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var audioTrack = -1
            for (i in 0 until extractor.trackCount) {
                val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME)
                if (mime?.startsWith("audio/") == true) {
                    audioTrack = i
                    break
                }
            }
            if (audioTrack < 0) return false

            extractor.selectTrack(audioTrack)
            val format = extractor.getTrackFormat(audioTrack)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: return false
            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION) else 0L
            val startUs = inMs * 1000L
            val endUs = if (outMs > inMs) outMs * 1000L else durationUs
            if (startUs > 0) extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            val info = MediaCodec.BufferInfo()
            var formatOut = format
            var fedAll = false
            var done = false
            var idle = 0
            val resampler = Resampler16k(onSamples)

            while (!done && idle < 600) {
                var progress = false
                if (!fedAll) {
                    val inIdx = codec.dequeueInputBuffer(4000)
                    if (inIdx >= 0) {
                        val buf = codec.getInputBuffer(inIdx)!!
                        val sampleTime = extractor.sampleTime
                        val readSize = if (sampleTime >= 0 && (endUs <= 0 || sampleTime <= endUs + 50_000)) {
                            extractor.readSampleData(buf, 0)
                        } else -1
                        if (readSize < 0) {
                            codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            fedAll = true
                        } else {
                            codec.queueInputBuffer(inIdx, 0, readSize, sampleTime, 0)
                            extractor.advance()
                        }
                        progress = true
                    }
                }
                val outIdx = codec.dequeueOutputBuffer(info, 4000)
                if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    formatOut = codec.outputFormat
                    progress = true
                } else if (outIdx >= 0) {
                    if (info.size > 0) {
                        val outBuf = codec.getOutputBuffer(outIdx)!!.order(ByteOrder.nativeOrder())
                        outBuf.position(info.offset)
                        outBuf.limit(info.offset + info.size)
                        val rate = formatOut.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(8000)
                        val channels = formatOut.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
                        val pcmEncoding = if (formatOut.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            formatOut.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        } else AudioFormat.ENCODING_PCM_16BIT

                        if (pcmEncoding == AudioFormat.ENCODING_PCM_FLOAT) {
                            val floats = outBuf.asFloatBuffer()
                            val mono = FloatArray(floats.remaining() / channels)
                            for (i in mono.indices) {
                                var sum = 0f
                                for (c in 0 until channels) sum += floats.get()
                                mono[i] = (sum / channels).coerceIn(-1f, 1f)
                            }
                            resampler.pushFloat(mono, rate)
                        } else {
                            val shorts = outBuf.asShortBuffer()
                            val mono = FloatArray(shorts.remaining() / channels)
                            for (i in mono.indices) {
                                var sum = 0f
                                for (c in 0 until channels) sum += shorts.get() / 32768f
                                mono[i] = (sum / channels).coerceIn(-1f, 1f)
                            }
                            resampler.pushFloat(mono, rate)
                        }
                    }
                    codec.releaseOutputBuffer(outIdx, false)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) done = true
                    progress = true
                }
                if (!progress) idle++ else idle = 0
            }
            resampler.flush()
            return true
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
        }
    }

    private class Resampler16k(private val onChunk: (ShortArray, Int) -> Unit) {
        private var srcPos = 0.0
        private val outBuf = ShortArray(4096)
        private var outCount = 0

        fun pushFloat(mono: FloatArray, srcRate: Int) {
            if (mono.isEmpty()) return
            val step = srcRate.toDouble() / 16000.0
            while (srcPos < mono.size) {
                val i0 = srcPos.toInt().coerceIn(0, mono.size - 1)
                val i1 = (i0 + 1).coerceIn(0, mono.size - 1)
                val frac = (srcPos - i0).toFloat()
                val sample = mono[i0] * (1f - frac) + mono[i1] * frac
                outBuf[outCount++] = (sample * 32767f).roundToInt().coerceIn(-32768, 32767).toShort()
                if (outCount == outBuf.size) {
                    onChunk(outBuf, outCount)
                    outCount = 0
                }
                srcPos += step
            }
            srcPos -= mono.size
        }

        fun flush() {
            if (outCount > 0) {
                onChunk(outBuf, outCount)
                outCount = 0
            }
        }
    }

    // --- 2. Анализ волны и пауз ---

    private fun analyzeAudioFile(
        path: String,
        inMs: Long,
        outMs: Long,
        minPauseMs: Long,
    ): Map<String, Any> {
        val windowMs = 50L
        val samplesPerWindow = (16000L * windowMs / 1000L).toInt()
        val windowRms = mutableListOf<Double>()
        var accSq = 0.0
        var accCount = 0

        val hasAudio = decodePcm16kMono(path, inMs, outMs) { samples, len ->
            for (i in 0 until len) {
                val v = samples[i] / 32768.0
                accSq += v * v
                accCount++
                if (accCount >= samplesPerWindow) {
                    windowRms.add(sqrt(accSq / accCount))
                    accSq = 0.0
                    accCount = 0
                }
            }
        }
        if (accCount > 0) windowRms.add(sqrt(accSq / accCount))

        if (!hasAudio || windowRms.isEmpty()) {
            return mapOf(
                "hasAudio" to false,
                "waveform" to emptyList<Double>(),
                "pauses" to emptyList<Map<String, Any>>(),
                "speechSegments" to emptyList<Map<String, Any>>(),
            )
        }

        val maxRms = (windowRms.maxOrNull() ?: 0.01).coerceAtLeast(0.005)
        val norm = windowRms.map { (it / maxRms).coerceIn(0.0, 1.0) }
        val targetBars = 96
        val waveform = List(targetBars) { i ->
            val from = (i * norm.size) / targetBars
            val to = (((i + 1) * norm.size) / targetBars).coerceAtLeast(from + 1).coerceAtMost(norm.size)
            var peak = 0.0
            for (j in from until to) if (norm[j] > peak) peak = norm[j]
            peak
        }

        val silenceThreshold = 0.12
        val pauses = mutableListOf<Map<String, Any>>()
        val speechSegments = mutableListOf<Map<String, Any>>()
        var silentStart = -1L
        var speechStart = -1L
        val totalAnalysedMs = norm.size * windowMs

        for (i in norm.indices) {
            val tMs = i * windowMs
            if (norm[i] < silenceThreshold) {
                if (silentStart < 0) silentStart = tMs
                if (speechStart >= 0 && tMs - speechStart >= 350L) {
                    speechSegments.add(mapOf("startMs" to speechStart, "endMs" to tMs))
                    speechStart = -1L
                }
            } else {
                if (silentStart >= 0) {
                    if (tMs - silentStart >= minPauseMs) {
                        pauses.add(mapOf("startMs" to silentStart, "endMs" to tMs))
                    }
                    silentStart = -1L
                }
                if (speechStart < 0) speechStart = tMs
            }
        }
        if (silentStart >= 0 && totalAnalysedMs - silentStart >= minPauseMs) {
            pauses.add(mapOf("startMs" to silentStart, "endMs" to totalAnalysedMs))
        }
        if (speechStart >= 0 && totalAnalysedMs - speechStart >= 300L) {
            speechSegments.add(mapOf("startMs" to speechStart, "endMs" to totalAnalysedMs))
        }

        return mapOf(
            "hasAudio" to true,
            "waveform" to waveform,
            "pauses" to pauses,
            "speechSegments" to speechSegments,
        )
    }

    // --- 3. Извлечение кадров-миниатюр для киноленты таймлайна ---

    private fun extractThumbnails(path: String, inMs: Long, outMs: Long, count: Int): List<String> {
        val dir = File(cacheDir, "thumbs").apply { mkdirs() }
        val key = abs(path.hashCode()).toString()
        val retriever = MediaMetadataRetriever()
        val results = mutableListOf<String>()
        try {
            retriever.setDataSource(path)
            val span = max(300L, outMs - inMs)
            for (i in 0 until count) {
                val outFile = File(dir, "t_${key}_${inMs}_${outMs}_$i.jpg")
                if (outFile.isFile && outFile.length() > 0) {
                    results.add(outFile.absolutePath)
                    continue
                }
                val timeUs = (inMs + (span * i) / max(1, count)) * 1000L
                val bmp = retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                if (bmp != null) {
                    val scaled = Bitmap.createScaledBitmap(bmp, 96, 96 * bmp.height / max(1, bmp.width), true)
                    FileOutputStream(outFile).use { fos ->
                        scaled.compress(Bitmap.CompressFormat.JPEG, 70, fos)
                    }
                    if (scaled != bmp) scaled.recycle()
                    bmp.recycle()
                    results.add(outFile.absolutePath)
                }
            }
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
        return results
    }

    // --- 4. Настоящий экспорт MP4 через Media3 Transformer + MediaStore ---

    @OptIn(UnstableApi::class)
    private fun startExportJob(args: Map<String, Any?>, result: MethodChannel.Result) {
        if (exportState == "running" || exportState == "saving") {
            result.error("BUSY", "Export already running", null)
            return
        }
        val clipsRaw = args["clips"] as? List<Map<String, Any?>> ?: emptyList()
        if (clipsRaw.isEmpty()) {
            result.error("NO_CLIPS", "No clips to export", null)
            return
        }

        val projectName = (args["name"] as? String)?.ifBlank { "QCut" } ?: "QCut"
        val resolution = args["resolution"] as? String ?: "1080p"
        val ratio = (args["ratio"] as? Number)?.toDouble() ?: (9.0 / 16.0)
        val codecName = args["codec"] as? String ?: "H.264"
        val bitrateMbps = (args["bitrate"] as? Number)?.toInt() ?: 12
        val colorMap = args["color"] as? Map<String, Any?> ?: emptyMap()
        val textsRaw = args["texts"] as? List<Map<String, Any?>> ?: emptyList()
        val musicPath = args["musicPath"] as? String

        val longEdge = when (resolution) {
            "720p" -> 1280
            "2K" -> 2560
            "4K" -> 3840
            else -> 1920
        }
        val (width, height) = if (ratio >= 1.0) {
            val h = (longEdge / ratio).roundToInt().let { it - (it % 2) }.coerceAtLeast(360)
            longEdge to h
        } else {
            val w = (longEdge * ratio).roundToInt().let { it - (it % 2) }.coerceAtLeast(360)
            w to longEdge
        }

        val clipEffects = buildColorEffects(colorMap)
        val presentation = Presentation.createForWidthAndHeight(width, height, Presentation.LAYOUT_SCALE_TO_FIT)
        val editedClips = clipsRaw.map { c ->
            val path = c["path"] as String
            val isImage = c["isImage"] as? Boolean ?: false
            val inMs = (c["inMs"] as? Number)?.toLong() ?: 0L
            val outMs = (c["outMs"] as? Number)?.toLong() ?: 3000L
            val speed = (c["speed"] as? Number)?.toFloat() ?: 1.0f
            val volume = (c["volume"] as? Number)?.toFloat() ?: 1.0f

            val itemBuilder = MediaItem.Builder().setUri(Uri.fromFile(File(path)))
            if (isImage) {
                itemBuilder.setImageDurationMs(max(300L, ((outMs - inMs) / speed).toLong()))
            } else {
                itemBuilder.setClippingConfiguration(
                    MediaItem.ClippingConfiguration.Builder()
                        .setStartPositionMs(inMs)
                        .setEndPositionMs(outMs)
                        .build()
                )
            }

            val videoFx = mutableListOf<Effect>()
            videoFx.addAll(clipEffects)
            if (!isImage && abs(speed - 1.0f) > 0.05f) {
                videoFx.add(SpeedChangeEffect(speed))
            }
            videoFx.add(presentation)

            val audioProcessors = mutableListOf<AudioProcessor>()
            if (!isImage && abs(speed - 1.0f) > 0.05f) {
                audioProcessors.add(SonicAudioProcessor().apply { setSpeed(speed) })
            }

            EditedMediaItem.Builder(itemBuilder.build())
                .setRemoveAudio(isImage || volume <= 0.01f)
                .setFrameRate(30)
                .setEffects(Effects(audioProcessors, videoFx))
                .build()
        }

        val sequences = mutableListOf(EditedMediaItemSequence.Builder(editedClips).build())
        if (!musicPath.isNullOrEmpty() && File(musicPath).isFile) {
            val musicItem = MediaItem.Builder().setUri(Uri.fromFile(File(musicPath))).build()
            sequences.add(
                EditedMediaItemSequence.Builder(
                    listOf(EditedMediaItem.Builder(musicItem).setRemoveVideo(true).build())
                ).build()
            )
        }

        val outputEffects = mutableListOf<Effect>()
        if (textsRaw.isNotEmpty()) {
            outputEffects.add(OverlayEffect(listOf(ExportTextOverlay(textsRaw))))
        }

        val composition = Composition.Builder(sequences)
            .setEffects(Effects(emptyList(), outputEffects))
            .experimentalSetForceAudioTrack(true)
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
            .build()

        val tempOut = File.createTempFile("qcut-export-", ".mp4", cacheDir)
        exportTempFile = tempOut
        exportProgress = 0
        exportState = "running"
        exportError = null
        exportResultUri = null

        mainHandler.post {
            try {
                val encoder = DefaultEncoderFactory.Builder(this)
                    .setRequestedVideoEncoderSettings(
                        VideoEncoderSettings.Builder()
                            .setBitrate(bitrateMbps.coerceIn(5, 100) * 1_000_000)
                            .build()
                    )
                    .build()

                val transformer = Transformer.Builder(this)
                    .setVideoMimeType(if (codecName == "HEVC") MimeTypes.VIDEO_H265 else MimeTypes.VIDEO_H264)
                    .setAudioMimeType(MimeTypes.AUDIO_AAC)
                    .setEncoderFactory(encoder)
                    .addListener(object : Transformer.Listener {
                        override fun onCompleted(comp: Composition, res: ExportResult) {
                            exportState = "saving"
                            exportProgress = 99
                            Thread {
                                try {
                                    val savedUri = saveToGallery(tempOut, projectName)
                                    exportResultUri = savedUri.toString()
                                    exportProgress = 100
                                    exportState = "done"
                                } catch (e: Exception) {
                                    exportError = e.message ?: "Ошибка сохранения в галерею"
                                    exportState = "error"
                                } finally {
                                    tempOut.delete()
                                    activeTransformer = null
                                }
                            }.start()
                        }

                        override fun onError(comp: Composition, res: ExportResult, err: ExportException) {
                            exportError = err.message ?: "Ошибка рендеринга"
                            exportState = "error"
                            tempOut.delete()
                            activeTransformer = null
                        }
                    })
                    .build()

                activeTransformer = transformer
                transformer.start(composition, tempOut.absolutePath)

                val holder = ProgressHolder()
                val poller = object : Runnable {
                    override fun run() {
                        if (exportState == "running" && activeTransformer != null) {
                            if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                                exportProgress = holder.progress.coerceIn(0, 98)
                            }
                            mainHandler.postDelayed(this, 150)
                        }
                    }
                }
                mainHandler.postDelayed(poller, 150)
                result.success(true)
            } catch (e: Exception) {
                exportError = e.message ?: "Не удалось запустить рендер"
                exportState = "error"
                tempOut.delete()
                result.error("EXPORT_START", exportError, null)
            }
        }
    }

    @OptIn(UnstableApi::class)
    private fun buildColorEffects(c: Map<String, Any?>): List<Effect> = buildList {
        val exposure = (c["exposure"] as? Number)?.toFloat() ?: 0f
        val contrast = (c["contrast"] as? Number)?.toFloat() ?: 0f
        val saturation = (c["saturation"] as? Number)?.toFloat() ?: 0f
        val temperature = (c["temperature"] as? Number)?.toFloat() ?: 0f
        val filter = c["filter"] as? String ?: "Оригинал"

        when (filter) {
            "Кино" -> add(Contrast(0.18f))
            "Ч/Б" -> add(RgbFilter.createGrayscaleFilter())
            "Пейзаж" -> add(HslAdjustment.Builder().adjustSaturation(25f).build())
            "Ночь" -> add(RgbAdjustment.Builder().setRedScale(0.85f).setBlueScale(1.18f).build())
            "Аниме" -> add(HslAdjustment.Builder().adjustSaturation(32f).adjustLightness(4f).build())
            "Винтаж" -> add(RgbAdjustment.Builder().setRedScale(1.14f).setBlueScale(0.86f).build())
        }
        if (abs(exposure) > 0.01f) add(Brightness((exposure * 0.3f).coerceIn(-0.8f, 0.8f)))
        if (abs(contrast) > 0.5f) add(Contrast((contrast / 100f).coerceIn(-0.8f, 0.8f)))
        if (abs(saturation) > 0.5f) add(HslAdjustment.Builder().adjustSaturation(saturation.coerceIn(-100f, 100f)).build())
        if (abs(temperature) > 0.5f) {
            val shift = temperature.coerceIn(-100f, 100f) / 350f
            add(RgbAdjustment.Builder().setRedScale(1f + shift).setBlueScale(1f - shift).build())
        }
    }

    private fun saveToGallery(file: File, projectName: String): Uri {
        val safeName = projectName.replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_").trim().ifBlank { "QCut" }
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, "${safeName}_${System.currentTimeMillis() / 1000}.mp4")
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/QCut")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        val uri = contentResolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Не удалось создать файл в галерее")
        try {
            contentResolver.openOutputStream(uri)?.use { out ->
                file.inputStream().use { it.copyTo(out) }
            } ?: throw IOException("Не удалось записать видео")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val published = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
                contentResolver.update(uri, published, null, null)
            }
            return uri
        } catch (e: Exception) {
            runCatching { contentResolver.delete(uri, null, null) }
            throw e
        }
    }

    @OptIn(UnstableApi::class)
    private class ExportTextOverlay(private val texts: List<Map<String, Any?>>) : BitmapOverlay() {
        private var videoWidth = 1080
        private var videoHeight = 1920
        private var lastKey: String? = null
        private var cached: Bitmap? = null
        private val empty = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)

        override fun configure(videoSize: Size) {
            videoWidth = videoSize.width
            videoHeight = videoSize.height
            lastKey = null
            cached = null
        }

        private fun activeAt(ms: Long): Map<String, Any?>? = texts.lastOrNull {
            val s = (it["startMs"] as? Number)?.toLong() ?: 0L
            val e = (it["endMs"] as? Number)?.toLong() ?: 0L
            val txt = it["text"] as? String ?: ""
            ms in s..e && txt.isNotBlank()
        }

        override fun getBitmap(presentationTimeUs: Long): Bitmap {
            val item = activeAt(presentationTimeUs / 1000L) ?: return empty
            val rawText = item["text"] as String
            val fontFamily = item["fontFamily"] as? String ?: "Обычный"
            val text = if (fontFamily == "Заглавный") rawText.uppercase() else rawText
            val color = (item["colorValue"] as? Number)?.toInt() ?: Color.WHITE
            val basePt = (item["fontSize"] as? Number)?.toFloat() ?: 22f
            val isSticker = basePt >= 34f
            val key = "$text|$color|$fontFamily|$basePt"
            if (lastKey == key && cached != null) return cached!!

            val width = (videoWidth * 0.86f).roundToInt().coerceAtLeast(1)
            val scaleFactor = basePt / 22f
            val fontSize = (min(videoWidth, videoHeight) * 0.055f * scaleFactor).coerceAtLeast(14f)
            val pad = (fontSize * 0.3f).roundToInt()
            val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
                textSize = fontSize
                this.color = color
                typeface = when (fontFamily) {
                    "Моно" -> Typeface.MONOSPACE
                    "Жирный" -> Typeface.DEFAULT_BOLD
                    else -> Typeface.DEFAULT_BOLD
                }
                if (!isSticker) setShadowLayer(fontSize * 0.08f, 0f, 2f, Color.BLACK)
            }
            val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, (width - 2 * pad).coerceAtLeast(1))
                .setAlignment(Layout.Alignment.ALIGN_CENTER)
                .setMaxLines(3)
                .setEllipsize(TextUtils.TruncateAt.END)
                .build()

            return Bitmap.createBitmap(width, (layout.height + 2 * pad).coerceAtLeast(1), Bitmap.Config.ARGB_8888).also { bmp ->
                Canvas(bmp).apply {
                    if (!isSticker) drawColor(0x99000000.toInt())
                    translate(pad.toFloat(), pad.toFloat())
                    layout.draw(this)
                }
                lastKey = key
                cached = bmp
            }
        }

        override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
            val item = activeAt(presentationTimeUs / 1000L)
            val ox = (item?.get("offsetX") as? Number)?.toFloat() ?: 0f
            val oy = (item?.get("offsetY") as? Number)?.toFloat() ?: 0f
            val anchorX = (ox / 180f).coerceIn(-0.75f, 0.75f)
            val anchorY = (-0.72f - (oy / 260f)).coerceIn(-0.9f, 0.9f)
            return OverlaySettings.Builder()
                .setBackgroundFrameAnchor(anchorX, anchorY)
                .setOverlayFrameAnchor(0f, -0.5f)
                .build()
        }
    }
}
