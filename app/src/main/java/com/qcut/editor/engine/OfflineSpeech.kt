package com.qcut.editor.engine

import android.content.Context
import android.net.Uri
import com.qcut.editor.model.CaptionCue
import com.qcut.editor.model.QCutProject
import com.qcut.editor.model.TimelineClip
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Locale
import java.util.UUID
import java.util.zip.ZipInputStream
import kotlin.math.pow
import kotlin.math.roundToLong

internal enum class SpeechLanguage(val title: String, val modelName: String) {
    RUSSIAN("Русский", "vosk-model-small-ru-0.22"),
    ENGLISH("Английский", "vosk-model-small-en-us-0.15");

    val zipUrl: String get() = "https://alphacephei.com/vosk/models/$modelName.zip"
}

internal data class AudioCut(val startMs: Long, val endMs: Long, val title: String)
internal data class SpeechWord(val startMs: Long, val endMs: Long, val text: String)

internal class OfflineSpeech(private val context: Context) {
    private fun modelFolder(language: SpeechLanguage) = File(context.noBackupFilesDir, "speech/${language.modelName}")

    fun isInstalled(language: SpeechLanguage): Boolean = File(modelFolder(language), "am/final.mdl").isFile

    suspend fun install(language: SpeechLanguage, zip: Uri) = withContext(Dispatchers.IO) {
        if (isInstalled(language)) return@withContext
        val target = modelFolder(language)
        val parent = requireNotNull(target.parentFile)
        check(parent.mkdirs() || parent.isDirectory)
        val staging = Files.createTempDirectory(parent.toPath(), "install-").toFile()
        try {
            val input = context.contentResolver.openInputStream(zip) ?: error("Не удалось открыть ZIP.")
            ZipInputStream(input.buffered()).use { archive ->
                val allowed = setOf("am", "conf", "graph", "ivector")
                val buffer = ByteArray(32 * 1024)
                var total = 0L
                var entries = 0
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val entry = archive.nextEntry ?: break
                    check(++entries <= 250) { "В архиве слишком много файлов." }
                    val parts = entry.name.split('/').filter { it.isNotEmpty() }
                    require(parts.none { it == ".." || it == "." || ':' in it || '\\' in it } && !entry.name.startsWith('/')) {
                        "Некорректный путь в архиве."
                    }
                    val modelParts = if (parts.firstOrNull() == language.modelName) parts.drop(1) else parts
                    if (modelParts.firstOrNull() in allowed && !entry.isDirectory) {
                        val destination = File(staging, modelParts.joinToString("/"))
                        destination.parentFile?.mkdirs()
                        destination.outputStream().use { out ->
                            while (true) {
                                currentCoroutineContext().ensureActive()
                                val count = archive.read(buffer)
                                if (count < 0) break
                                total += count
                                require(total <= 220L * 1024 * 1024) { "Используйте малую мобильную модель." }
                                out.write(buffer, 0, count)
                            }
                        }
                    } else {
                        // Do not decompress skipped entries of an unbounded size.
                        while (true) {
                            val count = archive.read(buffer)
                            if (count < 0) break
                            currentCoroutineContext().ensureActive()
                            total += count
                            require(total <= 220L * 1024 * 1024) { "Используйте малую мобильную модель." }
                        }
                    }
                    archive.closeEntry()
                }
            }
            require(File(staging, "am/final.mdl").length() > 0 && File(staging, "conf/model.conf").length() > 0) {
                "Архив не содержит выбранную модель ${language.title}."
            }
            Model(staging.path).use {}
            Files.move(staging.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE)
        } finally {
            staging.deleteRecursively()
        }
    }

    suspend fun pauseCuts(clip: TimelineClip): List<AudioCut> = withContext(Dispatchers.IO) {
        val silence = PauseDetector()
        check(decodeClipAudio(context, clip, silence::accept)) { "В клипе нет звуковой дорожки." }
        silence.finish(clip.previewDurationMs)
    }

    suspend fun recognize(clip: TimelineClip, language: SpeechLanguage): List<SpeechWord> = withContext(Dispatchers.IO) {
        check(isInstalled(language)) { "Сначала установите модель ${language.title}." }
        val words = mutableListOf<SpeechWord>()
        Model(modelFolder(language).path).use { model ->
            Recognizer(model, SPEECH_SAMPLE_RATE.toFloat()).use { recognizer ->
                recognizer.setWords(true)
                check(decodeClipAudio(context, clip) { samples, length ->
                    if (recognizer.acceptWaveForm(samples, length)) words.addAll(parseWords(recognizer.result))
                }) { "В клипе нет звуковой дорожки." }
                words.addAll(parseWords(recognizer.finalResult))
            }
        }
        words.map { word ->
            word.copy(startMs = word.startMs.coerceIn(0, clip.previewDurationMs),
                endMs = word.endMs.coerceIn(0, clip.previewDurationMs))
        }.filter { it.endMs > it.startMs }
    }

    private fun parseWords(json: String): List<SpeechWord> {
        val array = JSONObject(json).optJSONArray("result") ?: return emptyList()
        return (0 until array.length()).mapNotNull { index ->
            val item = array.getJSONObject(index)
            val word = item.optString("word")
            val start = item.optDouble("start")
            val end = item.optDouble("end")
            if (word.isBlank() || !start.isFinite() || !end.isFinite() || end <= start) null
            else SpeechWord((start * 1000).roundToLong(), (end * 1000).roundToLong(), word)
        }
    }
}

private class PauseDetector {
    private val cutoffPower = (Short.MAX_VALUE * 10.0.pow(-38 / 20.0)).pow(2)
    private val frameSize = SPEECH_SAMPLE_RATE / 50
    private var frame = 0L
    private var count = 0
    private var sum = 0.0
    private var quietStart: Long? = null
    private var heardSignal = false
    private val cuts = mutableListOf<AudioCut>()

    fun accept(samples: ShortArray, length: Int) {
        repeat(length) { index ->
            val value = samples[index].toDouble()
            sum += value * value
            count++
            if (count == frameSize) {
                if (sum / count <= cutoffPower) {
                    if (quietStart == null) quietStart = frame
                } else {
                    heardSignal = true
                    closeQuiet(frame * 20)
                }
                frame++
                count = 0
                sum = 0.0
            }
        }
    }

    fun finish(durationMs: Long): List<AudioCut> {
        if (!heardSignal) return emptyList()
        closeQuiet(minOf(durationMs, frame * 20))
        return cuts
    }

    private fun closeQuiet(end: Long) {
        val start = quietStart?.times(20) ?: return
        if (end - start >= 540L) cuts.add(AudioCut(start + 105, end - 105, "Пауза"))
        quietStart = null
    }
}

internal fun fillerCuts(words: List<SpeechWord>): List<AudioCut> = words.mapIndexedNotNull { index, word ->
    val normalized = word.text.lowercase(Locale.ROOT).replace("-", "")
    val clearlyFiller = normalized in setOf("э", "ээ", "эээ", "эм", "эмм", "мм", "ммм", "uh", "um", "erm", "hmm")
    val alsoReview = normalized in setOf("ну", "типа", "короче", "значит", "like", "basically")
    val phrase = normalized == "как" && words.getOrNull(index + 1)?.text?.lowercase(Locale.ROOT) == "бы"
    val candidateEnd = if (phrase) words[index + 1].endMs else word.endMs
    if (candidateEnd - word.startMs >= 90L && (clearlyFiller || alsoReview || phrase)) {
        AudioCut(word.startMs, candidateEnd, if (phrase) "как бы" else word.text)
    } else null
}

internal fun makeCaptions(words: List<SpeechWord>, offset: Long): List<CaptionCue> {
    val cues = mutableListOf<CaptionCue>()
    val line = mutableListOf<SpeechWord>()
    fun finish() {
        if (line.isEmpty()) return
        cues.add(CaptionCue(startMs = offset + line.first().startMs, endMs = offset + line.last().endMs,
            text = line.joinToString(" ") { it.text }))
        line.clear()
    }
    words.forEach { word ->
        val first = line.firstOrNull()
        val last = line.lastOrNull()
        if (first != null && last != null &&
            (line.size >= 7 || word.startMs - last.endMs > 550 || word.endMs - first.startMs > 3600)) finish()
        line.add(word)
    }
    finish()
    return cues
}

internal fun applyAudioCuts(project: QCutProject, clip: TimelineClip, offset: Long, cuts: List<AudioCut>): QCutProject? {
    val duration = clip.previewDurationMs
    val ordered = cuts.sortedBy { it.startMs }
    val removed = mutableListOf<AudioCut>()
    ordered.forEach { cut ->
        val start = cut.startMs.coerceIn(0L, duration)
        val end = cut.endMs.coerceIn(start, duration)
        if (end > start) {
            val last = removed.lastOrNull()
            if (last != null && start - last.endMs < 120) {
                removed[removed.lastIndex] = last.copy(endMs = maxOf(last.endMs, end))
            } else removed.add(cut.copy(startMs = start, endMs = end))
        }
    }
    if (removed.isEmpty()) return null
    val ranges = mutableListOf<LongRange>()
    var cursor = 0L
    removed.forEach { cut ->
        if (cut.startMs > cursor) ranges.add(cursor..cut.startMs)
        cursor = cut.endMs
    }
    if (cursor < duration) ranges.add(cursor..duration)
    if (ranges.isEmpty()) return null
    val clips = ranges.mapIndexed { index, range ->
        clip.copy(
            id = if (index == 0) clip.id else UUID.randomUUID().toString(),
            trimStartMs = clip.trimStartMs + range.first,
            trimEndMs = clip.trimStartMs + range.last,
            fadeToBlack = clip.fadeToBlack && index == ranges.lastIndex
        )
    }
    fun retime(time: Long): Long = time - removed.sumOf { cut ->
        (time - offset - cut.startMs).coerceIn(0L, cut.endMs - cut.startMs)
    }
    return project.copy(
        clips = project.clips.flatMap { if (it.id == clip.id) clips else listOf(it) },
        captions = project.captions.mapNotNull { cue ->
            val start = retime(cue.startMs)
            val end = retime(cue.endMs)
            if (end > start) cue.copy(startMs = start, endMs = end) else null
        }
    )
}
