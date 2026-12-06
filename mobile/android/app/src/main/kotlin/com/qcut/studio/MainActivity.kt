package com.qcut.studio

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qcut.studio/audio")
            .setMethodCallHandler { call, result ->
                if (call.method == "analyzeAudio") {
                    val path = call.argument<String>("path")
                    val inMs = (call.argument<Number>("inMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                    val outMs = call.argument<Number>("outMs")?.toLong() ?: -1L
                    val minPauseMs = (call.argument<Number>("minPauseMs")?.toLong() ?: 600L).coerceAtLeast(250L)

                    if (path.isNullOrEmpty()) {
                        result.error("ARG_ERROR", "Missing path", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        val mainHandler = Handler(Looper.getMainLooper())
                        try {
                            val data = analyzeAudioFile(path, inMs, outMs, minPauseMs)
                            mainHandler.post { result.success(data) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("AUDIO_ERROR", e.message ?: "Audio analysis failed", null)
                            }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun analyzeAudioFile(
        path: String,
        inMs: Long,
        outMs: Long,
        minPauseMs: Long,
    ): Map<String, Any> {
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
            if (audioTrack < 0) {
                return mapOf(
                    "hasAudio" to false,
                    "waveform" to emptyList<Double>(),
                    "pauses" to emptyList<Map<String, Any>>(),
                    "speechSegments" to emptyList<Map<String, Any>>(),
                )
            }

            extractor.selectTrack(audioTrack)
            val format = extractor.getTrackFormat(audioTrack)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: return mapOf("hasAudio" to false)
            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else 0L
            val startUs = inMs * 1000L
            val endUs = if (outMs > inMs) outMs * 1000L else durationUs
            if (startUs > 0) {
                extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            }

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            val info = MediaCodec.BufferInfo()
            var formatOut = format
            var fedAll = false
            var done = false

            // Собираем RMS по окнам 50 мс
            val windowMs = 50L
            val windowRms = mutableListOf<Double>()
            var accSq = 0.0
            var accCount = 0L
            var sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(8000)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
            var samplesPerWindow = (sampleRate * windowMs / 1000L).coerceAtLeast(1L)

            var idle = 0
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
                    sampleRate = formatOut.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(8000)
                    channels = formatOut.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
                    samplesPerWindow = (sampleRate * windowMs / 1000L).coerceAtLeast(1L)
                    progress = true
                } else if (outIdx >= 0) {
                    if (info.size > 0) {
                        val outBuf = codec.getOutputBuffer(outIdx)!!.order(ByteOrder.nativeOrder())
                        outBuf.position(info.offset)
                        outBuf.limit(info.offset + info.size)
                        val pcmEncoding = if (formatOut.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            formatOut.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        } else AudioFormat.ENCODING_PCM_16BIT

                        if (pcmEncoding == AudioFormat.ENCODING_PCM_FLOAT) {
                            val floats = outBuf.asFloatBuffer()
                            while (floats.remaining() >= channels) {
                                var mono = 0.0
                                for (c in 0 until channels) {
                                    mono += abs(floats.get().toDouble())
                                }
                                mono /= channels
                                accSq += mono * mono
                                accCount++
                                if (accCount >= samplesPerWindow) {
                                    windowRms.add(sqrt(accSq / accCount))
                                    accSq = 0.0
                                    accCount = 0L
                                }
                            }
                        } else {
                            val shorts = outBuf.asShortBuffer()
                            while (shorts.remaining() >= channels) {
                                var mono = 0.0
                                for (c in 0 until channels) {
                                    mono += abs(shorts.get().toDouble() / 32768.0)
                                }
                                mono /= channels
                                accSq += mono * mono
                                accCount++
                                if (accCount >= samplesPerWindow) {
                                    windowRms.add(sqrt(accSq / accCount))
                                    accSq = 0.0
                                    accCount = 0L
                                }
                            }
                        }
                    }
                    codec.releaseOutputBuffer(outIdx, false)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        done = true
                    }
                    progress = true
                }
                if (!progress) idle++ else idle = 0
            }

            if (accCount > 0) {
                windowRms.add(sqrt(accSq / accCount))
            }

            if (windowRms.isEmpty()) {
                return mapOf(
                    "hasAudio" to false,
                    "waveform" to emptyList<Double>(),
                    "pauses" to emptyList<Map<String, Any>>(),
                    "speechSegments" to emptyList<Map<String, Any>>(),
                )
            }

            val maxRms = (windowRms.maxOrNull() ?: 0.01).coerceAtLeast(0.005)
            val norm = windowRms.map { (it / maxRms).coerceIn(0.0, 1.0) }

            // Сжимаем до ~96 столбиков для отрисовки реальной волны
            val targetBars = 96
            val waveform = mutableListOf<Double>()
            for (i in 0 until targetBars) {
                val from = (i * norm.size) / targetBars
                val to = (((i + 1) * norm.size) / targetBars).coerceAtLeast(from + 1).coerceAtMost(norm.size)
                var peak = 0.0
                for (j in from until to) {
                    if (norm[j] > peak) peak = norm[j]
                }
                waveform.add(peak)
            }

            // Порог тишины (12% от пиковой громкости)
            val silenceThreshold = 0.12
            val pauses = mutableListOf<Map<String, Any>>()
            val speechSegments = mutableListOf<Map<String, Any>>()

            var silentStart = -1L
            var speechStart = -1L
            val totalAnalysedMs = norm.size * windowMs

            for (i in norm.indices) {
                val tMs = i * windowMs
                val isSilent = norm[i] < silenceThreshold
                if (isSilent) {
                    if (silentStart < 0) silentStart = tMs
                    if (speechStart >= 0 && tMs - speechStart >= 350L) {
                        // Завершаем речевой сегмент если пауза длится >= 350мс
                        speechSegments.add(mapOf("startMs" to speechStart, "endMs" to tMs))
                        speechStart = -1L
                    }
                } else {
                    if (silentStart >= 0) {
                        val pauseLen = tMs - silentStart
                        if (pauseLen >= minPauseMs) {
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
                speechSegments.add(mapOf("startMs" to speechStart, "endMs" to min(totalAnalysedMs, totalAnalysedMs)))
            }

            return mapOf(
                "hasAudio" to true,
                "waveform" to waveform,
                "pauses" to pauses,
                "speechSegments" to speechSegments,
            )
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
        }
    }
}
