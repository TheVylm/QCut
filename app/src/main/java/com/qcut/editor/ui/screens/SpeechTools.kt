package com.qcut.editor.ui.screens

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qcut.editor.engine.*
import com.qcut.editor.model.*
import com.qcut.editor.ui.components.formatTime
import com.qcut.editor.ui.theme.QCutColors
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

internal enum class SpeechTask(val label: String) {
    PAUSES("Паузы"), FILLERS("Слова-паразиты"), CAPTIONS("Автосубтитры")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SpeechSheet(
    clip: TimelineClip,
    initialTask: SpeechTask,
    projectOffset: Long,
    onDismiss: () -> Unit,
    onPreview: (AudioCut) -> Unit,
    onApplyCuts: (List<AudioCut>) -> Unit,
    onApplyCaptions: (List<CaptionCue>) -> Unit
) {
    val context = LocalContext.current
    val offline = remember { OfflineSpeech(context.applicationContext) }
    val scope = rememberCoroutineScope()
    var task by rememberSaveable { mutableStateOf(initialTask) }
    var language by rememberSaveable { mutableStateOf(SpeechLanguage.RUSSIAN) }
    var installed by remember(language) { mutableStateOf(offline.isInstalled(language)) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var cuts by remember { mutableStateOf(emptyList<AudioCut>()) }
    var subtitles by remember { mutableStateOf(emptyList<CaptionCue>()) }
    val checked = remember { mutableStateMapOf<Int, Boolean>() }

    fun clearResults() {
        cuts = emptyList()
        subtitles = emptyList()
        checked.clear()
        message = null
    }

    fun work(operation: suspend () -> Unit) {
        busy = true
        scope.launch {
            try {
                operation()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                message = failure.localizedMessage ?: "Обработка не завершилась."
            } catch (failure: LinkageError) {
                message = "Модуль распознавания недоступен на этом устройстве."
            } finally {
                busy = false
            }
        }
    }

    val zipPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) work {
            offline.install(language, uri)
            installed = offline.isInstalled(language)
            message = "Модель установлена."
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = QCutColors.Surface,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 22.dp),
            verticalArrangement = Arrangement.spacedBy(9.dp)) {
            item {
                Text("Обработка речи", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                Text(clip.name, color = QCutColors.TextSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    SpeechTask.entries.forEach { option ->
                        FilterChip(selected = task == option, enabled = !busy, label = { Text(option.label) }, onClick = {
                            task = option
                            clearResults()
                        })
                    }
                }
            }

            if (task != SpeechTask.PAUSES) {
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        SpeechLanguage.entries.forEach { option ->
                            FilterChip(selected = language == option, enabled = !busy, label = { Text(option.title) }, onClick = {
                                language = option
                                clearResults()
                            })
                        }
                    }
                    if (!installed) {
                        Text("Для распознавания установите языковую модель Vosk. После установки обработка работает офлайн.",
                            style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary)
                        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            TextButton(enabled = !busy, onClick = {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(language.zipUrl))
                                runCatching { context.startActivity(intent) }.onFailure { message = "Не удалось открыть браузер." }
                            }) { Text("Скачать ZIP") }
                            TextButton(enabled = !busy, onClick = {
                                zipPicker.launch(arrayOf("application/zip", "application/x-zip-compressed", "application/octet-stream"))
                            }) { Text("Установить ZIP") }
                        }
                    }
                }
            }

            item {
                if (busy) {
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                    Text("Обработка на устройстве", Modifier.padding(top = 5.dp), color = QCutColors.TextSecondary)
                } else {
                    Button(
                        enabled = task == SpeechTask.PAUSES || installed,
                        modifier = Modifier.fillMaxWidth(),
                        onClick = {
                            clearResults()
                            work {
                                when (task) {
                                    SpeechTask.PAUSES -> {
                                        cuts = offline.pauseCuts(clip)
                                        cuts.indices.forEach { checked[it] = true }
                                        if (cuts.isEmpty()) message = "Длинных тихих пауз не найдено."
                                    }
                                    SpeechTask.FILLERS -> {
                                        cuts = fillerCuts(offline.recognize(clip, language))
                                        if (cuts.isEmpty()) message = "В распознанной речи нет кандидатов на удаление."
                                    }
                                    SpeechTask.CAPTIONS -> {
                                        subtitles = makeCaptions(offline.recognize(clip, language), projectOffset)
                                        if (subtitles.isEmpty()) message = "Речь не распознана."
                                    }
                                }
                            }
                        }
                    ) { Text("Анализировать клип") }
                }
                message?.let { Text(it, color = QCutColors.TextSecondary, style = MaterialTheme.typography.bodySmall) }
            }

            itemsIndexed(cuts) { index, cut ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = checked[index] == true, onCheckedChange = { checked[index] = it })
                    Column(Modifier.weight(1f).clickable { checked[index] = checked[index] != true }) {
                        Text(cut.title)
                        Text("${formatTime(cut.startMs, true)} – ${formatTime(cut.endMs, true)}",
                            fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.labelSmall,
                            color = QCutColors.TextSecondary)
                    }
                    IconButton(onClick = { onPreview(cut) }) { Icon(Icons.Outlined.PlayArrow, "Прослушать") }
                }
                HorizontalDivider(color = QCutColors.Hairline)
            }
            if (cuts.isNotEmpty()) item {
                Button(
                    onClick = { onApplyCuts(cuts.filterIndexed { index, _ -> checked[index] == true }) },
                    enabled = checked.values.any { it }, modifier = Modifier.fillMaxWidth()
                ) { Text("Удалить выбранное") }
            }
            if (subtitles.isNotEmpty()) {
                itemsIndexed(subtitles) { _, cue ->
                    Text(cue.text, style = MaterialTheme.typography.bodyMedium)
                }
                item {
                    Button(onClick = { onApplyCaptions(subtitles) }, modifier = Modifier.fillMaxWidth()) {
                        Text("Добавить субтитры (${subtitles.size})")
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CaptionsSheet(
    project: QCutProject,
    canGenerate: Boolean,
    canAdd: Boolean,
    onDismiss: () -> Unit,
    onGenerate: () -> Unit,
    onAdd: (String) -> Unit,
    onUpdate: (QCutProject) -> Unit
) {
    var edit by remember { mutableStateOf<CaptionCue?>(null) }
    var adding by remember { mutableStateOf(false) }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = QCutColors.Surface,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 22.dp),
            verticalArrangement = Arrangement.spacedBy(7.dp)) {
            item {
                Text("Субтитры", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = onGenerate, enabled = canGenerate) { Text("Автосубтитры") }
                    OutlinedButton(onClick = { adding = true }, enabled = canAdd) { Text("Добавить текст") }
                }
            }
            item {
                Text("Шрифт", style = MaterialTheme.typography.titleSmall)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    CaptionFont.entries.forEach { font ->
                        FilterChip(selected = font == project.captionFont,
                            label = { Text(font.label, fontFamily = FontFamily(font.typeface())) },
                            onClick = { onUpdate(project.copy(captionFont = font)) })
                    }
                }
            }
            item {
                Text("Появление", style = MaterialTheme.typography.titleSmall)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    listOf(SubtitleAnim.BOX_PILL to "Статично", SubtitleAnim.MINIMAL_FADE to "Плавно", SubtitleAnim.WORD_POP to "Масштаб").forEach { (animation, label) ->
                        val current = if (project.captionAnim !in setOf(SubtitleAnim.MINIMAL_FADE, SubtitleAnim.WORD_POP)) {
                            SubtitleAnim.BOX_PILL
                        } else project.captionAnim
                        FilterChip(selected = animation == current, label = { Text(label) },
                            onClick = { onUpdate(project.copy(captionAnim = animation)) })
                    }
                }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("Подложка", Modifier.weight(1f))
                    Switch(checked = project.captionBacking, onCheckedChange = { onUpdate(project.copy(captionBacking = it)) })
                }
                HorizontalDivider(color = QCutColors.Hairline)
            }
            itemsIndexed(project.captions, key = { _, cue -> cue.id }) { _, cue ->
                Row(
                    Modifier.fillMaxWidth().clickable { edit = cue }.padding(vertical = 9.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Text(formatTime(cue.startMs, true), fontFamily = FontFamily.Monospace, color = QCutColors.TextSecondary)
                    Text(cue.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
    val cue = edit
    if (adding || cue != null) {
        var text by remember(cue) { mutableStateOf(cue?.text.orEmpty()) }
        AlertDialog(
            onDismissRequest = { adding = false; edit = null },
            title = { Text(if (adding) "Добавить текст" else "Редактировать текст") },
            text = { OutlinedTextField(text, { text = it.take(160) }, label = { Text("Текст") }) },
            confirmButton = {
                Button(enabled = text.isNotBlank(), onClick = {
                    if (cue != null) {
                        onUpdate(project.copy(captions = project.captions.map { if (it.id == cue.id) it.copy(text = text.trim()) else it }))
                    } else onAdd(text.trim())
                    adding = false
                    edit = null
                }) { Text("Сохранить") }
            },
            dismissButton = {
                TextButton(onClick = {
                    if (cue != null) onUpdate(project.copy(captions = project.captions.filterNot { it.id == cue.id }))
                    edit = null
                    adding = false
                }) {
                    Text(if (cue != null) "Удалить" else "Отмена")
                }
            }
        )
    }
}

private enum class StyleTab(val title: String) {
    FILTERS("Фильтры"), COLOR("Цвет"), TRANSITION("Переход")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ClipStyleSheet(
    clip: TimelineClip,
    canTransition: Boolean,
    onDismiss: () -> Unit,
    onAdjust: (TimelineClip) -> Unit,
    onUpdate: (TimelineClip) -> Unit
) {
    var tab by rememberSaveable { mutableStateOf(StyleTab.FILTERS) }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = QCutColors.Surface,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 22.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text("Оформление клипа", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                StyleTab.entries.forEach { option ->
                    FilterChip(selected = tab == option, label = { Text(option.title) }, onClick = { tab = option })
                }
            }
            HorizontalDivider(color = QCutColors.Hairline)
            when (tab) {
                StyleTab.FILTERS -> {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        FilterPreset.entries.forEach { filter ->
                            FilterChip(selected = clip.filter == filter, label = { Text(filter.label) },
                                onClick = { onUpdate(clip.copy(filter = filter)) })
                        }
                    }
                }
                StyleTab.COLOR -> {
                    ColorSlider("Яркость", clip.brightness, { onAdjust(clip.copy(brightness = it)) },
                        { onUpdate(clip.copy(brightness = it)) })
                    ColorSlider("Контраст", clip.contrast, { onAdjust(clip.copy(contrast = it)) },
                        { onUpdate(clip.copy(contrast = it)) })
                    ColorSlider("Насыщенность", clip.saturation, { onAdjust(clip.copy(saturation = it)) },
                        { onUpdate(clip.copy(saturation = it)) })
                    ColorSlider("Температура", clip.temperature, { onAdjust(clip.copy(temperature = it)) },
                        { onUpdate(clip.copy(temperature = it)) })
                    TextButton(onClick = { onUpdate(clip.copy(brightness = 0f, contrast = 0f, saturation = 0f, temperature = 0f)) }) {
                        Text("Сбросить коррекцию")
                    }
                }
                StyleTab.TRANSITION -> {
                    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Переход через чёрный")
                            Text(if (canTransition) "На стыке со следующим клипом" else "Добавьте следующий клип",
                                style = MaterialTheme.typography.bodySmall, color = QCutColors.TextSecondary)
                        }
                        Switch(checked = clip.fadeToBlack && canTransition, enabled = canTransition,
                            onCheckedChange = { onUpdate(clip.copy(fadeToBlack = it)) })
                    }
                }
            }
        }
    }
}

@Composable
private fun ColorSlider(label: String, value: Float, onPreview: (Float) -> Unit, onCommit: (Float) -> Unit) {
    var actual by remember(value) { mutableFloatStateOf(value.coerceIn(-100f, 100f)) }
    Column {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
            val amount = actual.roundToInt()
            Text(if (amount > 0) "+$amount" else amount.toString(),
                fontFamily = FontFamily.Monospace, color = QCutColors.TextSecondary)
        }
        Slider(
            value = actual, onValueChange = { actual = it; onPreview(it) },
            onValueChangeFinished = { onCommit(actual.roundToInt().toFloat()) },
            valueRange = -100f..100f,
            modifier = Modifier.fillMaxWidth().height(40.dp)
        )
    }
}
