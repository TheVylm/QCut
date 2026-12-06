package com.qcut.editor.engine

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import com.qcut.editor.model.TimelineClip
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import java.nio.ByteOrder
import kotlin.math.ceil

internal const val SPEECH_SAMPLE_RATE = 16_000

internal suspend fun decodeClipAudio(context: Context, clip: TimelineClip, onSamples: (ShortArray, Int) -> Unit): Boolean {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(context, Uri.parse(clip.uriString), emptyMap())
        val track = (0 until extractor.trackCount).firstOrNull {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
        } ?: return false
        extractor.selectTrack(track)
        val startUs = clip.trimStartMs * 1000
        val endUs = clip.trimEndMs * 1000
        extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        val format = extractor.getTrackFormat(track)
        val mime = requireNotNull(format.getString(MediaFormat.KEY_MIME))
        val codec = MediaCodec.createDecoderByType(mime)
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            val resampler = SpeechSamples(onSamples)
            var formatOut = format
            var fedAll = false
            var receivedAll = false
            var idle = 0

            while (!receivedAll) {
                currentCoroutineContext().ensureActive()
                var advanced = false
                if (!fedAll) {
                    val input = codec.dequeueInputBuffer(4_000)
                    if (input >= 0) {
                        val inputBuffer = requireNotNull(codec.getInputBuffer(input))
                        val time = extractor.sampleTime
                        val size = if (time in 0 until endUs + 100_000) extractor.readSampleData(inputBuffer, 0) else -1
                        if (size < 0) {
                            codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            fedAll = true
                        } else {
                            codec.queueInputBuffer(input, 0, size, time, 0)
                            extractor.advance()
                        }
                        advanced = true
                    }
                }
                when (val output = codec.dequeueOutputBuffer(info, 4_000)) {
                    MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        formatOut = codec.outputFormat
                        advanced = true
                    }
                    else -> if (output >= 0) {
                        try {
                            if (info.size > 0) {
                                val data = requireNotNull(codec.getOutputBuffer(output)).order(ByteOrder.nativeOrder())
                                data.position(info.offset)
                                data.limit(info.offset + info.size)
                                val rate = formatOut.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                                val channels = formatOut.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                                val pcm = if (formatOut.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                                    formatOut.getInteger(MediaFormat.KEY_PCM_ENCODING)
                                } else AudioFormat.ENCODING_PCM_16BIT
                                require(rate > 0 && channels in 1..16 && pcm in setOf(AudioFormat.ENCODING_PCM_FLOAT, AudioFormat.ENCODING_PCM_16BIT)) {
                                    "Неподдерживаемый формат звука."
                                }
                                val frameSize = channels * if (pcm == AudioFormat.ENCODING_PCM_FLOAT) 4 else 2
                                val frames = data.remaining() / frameSize
                                val first = ceil((startUs - info.presentationTimeUs) * rate / 1_000_000.0).toInt().coerceIn(0, frames)
                                val last = ceil((endUs - info.presentationTimeUs) * rate / 1_000_000.0).toInt().coerceIn(first, frames)
                                if (last > first) {
                                    val frameStartUs = info.presentationTimeUs - startUs + first * 1_000_000L / rate
                                    resampler.align(frameStartUs.coerceAtLeast(0))
                                    data.position(info.offset + first * frameSize)
                                    repeat(last - first) {
                                        var sample = 0f
                                        repeat(channels) {
                                            sample += if (pcm == AudioFormat.ENCODING_PCM_FLOAT) data.float * 32767f else data.short.toFloat()
                                        }
                                        resampler.append(sample / channels, rate)
                                    }
                                }
                            }
                            receivedAll = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        } finally {
                            codec.releaseOutputBuffer(output, false)
                        }
                        advanced = true
                    }
                }
                idle = if (advanced) 0 else idle + 1
                check(idle < 600) { "Декодер звука перестал отвечать." }
            }
            resampler.finish()
            return resampler.hasAudio
        } finally {
            codec.release()
        }
    } finally {
        extractor.release()
    }
}

private class SpeechSamples(private val onSamples: (ShortArray, Int) -> Unit) {
    private val chunk = ShortArray(1600)
    private var size = 0
    private var emitted = 0L
    private var phase = 0
    private var sum = 0f
    private var count = 0
    var hasAudio = false
        private set

    fun align(timestampUs: Long) {
        val expected = timestampUs * SPEECH_SAMPLE_RATE / 1_000_000
        // Preserve actual gaps. Ignore small output timestamp rounding between codec buffers.
        if (expected - emitted >= SPEECH_SAMPLE_RATE / 25) {
            var gap = expected - emitted
            while (gap-- > 0) emit(0)
        }
    }

    fun append(sample: Float, inputRate: Int) {
        hasAudio = true
        sum += sample
        count++
        phase += SPEECH_SAMPLE_RATE
        while (phase >= inputRate) {
            val value = if (count > 0) sum / count else sample
            emit(value.coerceIn(-32768f, 32767f).toInt().toShort())
            phase -= inputRate
            sum = 0f
            count = 0
        }
    }

    fun finish() {
        if (size > 0) onSamples(chunk, size)
    }

    private fun emit(sample: Short) {
        chunk[size++] = sample
        emitted++
        if (size == chunk.size) {
            onSamples(chunk, size)
            size = 0
        }
    }
}
