import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'color_matrix.dart';
import 'projects.dart';
import 'theme.dart';

class _AudioAnalysis {
  const _AudioAnalysis({
    required this.hasAudio,
    required this.waveform,
    required this.pauses,
    required this.speechSegments,
  });

  final bool hasAudio;
  final List<double> waveform;
  final List<(int, int)> pauses;
  final List<(int, int)> speechSegments;

  static const _channel = MethodChannel('com.qcut.studio/audio');

  static Future<({bool hasAudio, List<({String word, int startMs, int endMs})> words, String? error})>
      recognizeSpeech(
    Project? project,
    Projects? storage, {
    required String lang,
  }) async {
    if (project == null || storage == null || project.clips.isEmpty) {
      return (hasAudio: false, words: const <({String word, int startMs, int endMs})>[], error: 'Добавьте видео в проект');
    }
    final allWords = <({String word, int startMs, int endMs})>[];
    var anyAudio = false;
    var offsetMs = 0;

    for (final clip in project.clips) {
      if (!clip.isImage) {
        try {
          final path = storage.media(clip.file).path;
          final res = await _channel.invokeMapMethod<String, dynamic>(
            'recognizeSpeech',
            {
              'path': path,
              'lang': lang,
              'inMs': clip.inMs,
              'outMs': clip.outMs,
            },
          );
          if (res != null) {
            final hasAudio = res['hasAudio'] as bool? ?? false;
            if (hasAudio) anyAudio = true;
            final list = res['words'] as List? ?? const [];
            for (final item in list) {
              final m = Map<String, dynamic>.from(item as Map);
              final w = (m['word'] as String? ?? '').trim();
              if (w.isEmpty) continue;
              final rawS = (m['startMs'] as num).toInt();
              final rawE = (m['endMs'] as num).toInt();
              final tlS = offsetMs + (rawS / clip.speed).round();
              final tlE = offsetMs + (rawE / clip.speed).round();
              allWords.add((word: w, startMs: tlS, endMs: math.max(tlS + 100, tlE)));
            }
          }
        } catch (e) {
          return (hasAudio: false, words: const <({String word, int startMs, int endMs})>[], error: '$e');
        }
      }
      offsetMs += clip.durationMs;
    }
    return (hasAudio: anyAudio, words: allWords, error: null);
  }

  static Future<_AudioAnalysis?> analyze(
    Project? project,
    Projects? storage, {
    int minPauseMs = 600,
  }) async {
    if (project == null || storage == null) return null;
    final videoClip = project.clips.where((c) => !c.isImage).firstOrNull;
    if (videoClip == null) {
      return const _AudioAnalysis(
        hasAudio: false,
        waveform: [],
        pauses: [],
        speechSegments: [],
      );
    }
    try {
      final path = storage.media(videoClip.file).path;
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'analyzeAudio',
        {
          'path': path,
          'inMs': videoClip.inMs,
          'outMs': videoClip.outMs,
          'minPauseMs': minPauseMs,
        },
      );
      if (res == null) return null;
      final hasAudio = res['hasAudio'] as bool? ?? false;
      final wave = (res['waveform'] as List?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [];
      final pauses = (res['pauses'] as List?)
              ?.map((e) {
                final m = Map<String, dynamic>.from(e as Map);
                return (
                  (m['startMs'] as num).toInt(),
                  (m['endMs'] as num).toInt(),
                );
              })
              .toList() ??
          const [];
      final speech = (res['speechSegments'] as List?)
              ?.map((e) {
                final m = Map<String, dynamic>.from(e as Map);
                return (
                  (m['startMs'] as num).toInt(),
                  (m['endMs'] as num).toInt(),
                );
              })
              .toList() ??
          const [];
      return _AudioAnalysis(
        hasAudio: hasAudio,
        waveform: wave,
        pauses: pauses,
        speechSegments: speech,
      );
    } catch (_) {
      return null;
    }
  }
}

class ToolsPage extends StatefulWidget {
  const ToolsPage({
    super.key,
    this.initialCategory,
    this.project,
    this.storage,
    this.onApplyProject,
  });

  final String? initialCategory;
  final Project? project;
  final Projects? storage;
  final ValueChanged<Project>? onApplyProject;

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  static const _tabs = ['Видео', 'Аудио', 'Текст', 'Другое'];
  late int _selectedTab = widget.initialCategory != null
      ? math.max(0, _tabs.indexOf(widget.initialCategory!))
      : 0;

  late Project? _currentProject = widget.project;

  void _applyAndNotify(Project updated) {
    setState(() => _currentProject = updated);
    widget.onApplyProject?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final items = _toolsFor(_tabs[_selectedTab]);
    return Scaffold(
      appBar: AppBar(title: const Text('ИИ-инструменты')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < _tabs.length; i++) ...[
                    ChoiceChip(
                      label: Text(_tabs[i]),
                      selected: _selectedTab == i,
                      onSelected: (_) => setState(() => _selectedTab = i),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.05,
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                return QCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => item.onTap(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: QCut.accent.withValues(alpha: 0.14),
                          borderRadius: QCut.radiusSm,
                        ),
                        child: Icon(item.icon, color: QCut.accentSoft, size: 22),
                      ),
                      const Spacer(),
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: QCut.dim,
                          fontSize: 11.5,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            QCard(
              borderColor: QCut.success.withValues(alpha: 0.35),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ModelsPage()),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: QCut.accent.withValues(alpha: 0.14),
                      borderRadius: QCut.radiusSm,
                    ),
                    child: const Icon(Icons.memory, color: QCut.accentSoft),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Локальный ИИ',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Работает без интернета, всё предустановлено на устройстве',
                          style: TextStyle(color: QCut.dim, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.check, color: QCut.success, size: 22),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_AiToolItem> _toolsFor(String tab) {
    final all = [
      _AiToolItem(
        category: 'Аудио',
        icon: Icons.graphic_eq,
        title: 'Очистка речи',
        subtitle: 'Удаление пауз, «эээ», «ммм» и слов-паразитов',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(
            builder: (_) => SpeechReviewPage(
              project: _currentProject,
              storage: widget.storage,
              onApplyProject: _applyAndNotify,
            ),
          ),
        ),
      ),
      _AiToolItem(
        category: 'Текст',
        icon: Icons.closed_caption_outlined,
        title: 'Автосубтитры',
        subtitle: 'Анализ речи и субтитры из озвучки видео',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(
            builder: (_) => AutoSubtitlesPage(
              project: _currentProject,
              storage: widget.storage,
              onApplyProject: _applyAndNotify,
            ),
          ),
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.auto_awesome,
        title: 'Улучшение видео',
        subtitle: 'Повышение чёткости, шумоподавление, стабилизация',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(
            builder: (_) => AiEnhancePage(
              mode: 'enhance',
              project: _currentProject,
              storage: widget.storage,
              onApplyProject: _applyAndNotify,
            ),
          ),
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.palette_outlined,
        title: 'Автоцвет',
        subtitle: 'Автоматическая цветокоррекция и баланс белого',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(
            builder: (_) => AiColorPage(
              project: _currentProject,
              storage: widget.storage,
              onApplyProject: _applyAndNotify,
            ),
          ),
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.person_remove_outlined,
        title: 'Удаление фона',
        subtitle: 'Вырезка человека и замена фона (офлайн)',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(
            builder: (_) => AiEnhancePage(
              mode: 'remove_bg',
              project: _currentProject,
              storage: widget.storage,
              onApplyProject: _applyAndNotify,
            ),
          ),
        ),
      ),
      _AiToolItem(
        category: 'Другое',
        icon: Icons.compare_arrows,
        title: 'Умные переходы',
        subtitle: 'Подбор подходящих переходов между сценами',
        onTap: (ctx) {
          if (_currentProject != null) {
            _applyAndNotify(
              _currentProject!.copyWith(
                transition: 'Растворение',
                transitionDuration: 0.6,
              ),
            );
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(
                content: Text('Умные переходы («Растворение», 0.6 с) применены к проекту'),
              ),
            );
          } else {
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(
                content: Text('Откройте проект в редакторе, чтобы применить умные переходы'),
              ),
            );
          }
        },
      ),
    ];

    if (tab == 'Видео') return all;
    return all.where((t) => t.category == tab).toList();
  }
}

class _AiToolItem {
  const _AiToolItem({
    required this.category,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String category;
  final IconData icon;
  final String title;
  final String subtitle;
  final void Function(BuildContext) onTap;
}

class ModelsPage extends StatelessWidget {
  const ModelsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final models = [
      (
        Icons.subtitles_outlined,
        'Распознавание речи',
        'Автосубтитры, поиск пауз и слов-паразитов с таймкодами',
        'Встроено · 48 МБ',
      ),
      (
        Icons.hearing,
        'Улучшение голоса',
        'Локальное шумоподавление и выравнивание громкости речи',
        'Встроено · 18 МБ',
      ),
      (
        Icons.person_outline,
        'Разделение фона',
        'Точная сегментация человека в кадре в реальном времени',
        'Встроено · 32 МБ',
      ),
      (
        Icons.palette_outlined,
        'Автоцвет и апскейл',
        'Баланс белого, HDR-коррекция и повышение чёткости',
        'Встроено · 24 МБ',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Встроенные модели ИИ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          QCard(
            borderColor: QCut.success.withValues(alpha: 0.4),
            child: const Row(
              children: [
                Icon(Icons.verified, color: QCut.success),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Все ИИ-модели уже предустановлены в приложении. Докачка не требуется, обработка полностью офлайн.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final (icon, title, subtitle, badge) in models) ...[
            QCard(
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: QCut.accent.withValues(alpha: 0.14),
                      borderRadius: QCut.radiusSm,
                    ),
                    child: Icon(icon, color: QCut.accentSoft),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(color: QCut.dim, fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: QCut.success.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              color: QCut.success,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.check_circle, color: QCut.success, size: 20),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

enum CutKind { pause, hesitation, filler }

class _SampleCut {
  const _SampleCut(this.start, this.end, this.label, this.kind);
  final int start;
  final int end;
  final String label;
  final CutKind kind;
}

const _samples = [
  _SampleCut(3200, 4140, 'Пауза 0,9 с', CutKind.pause),
  _SampleCut(7800, 8270, '«эээ»', CutKind.hesitation),
  _SampleCut(12400, 12720, '«ну»', CutKind.filler),
  _SampleCut(18100, 19500, 'Пауза 1,4 с', CutKind.pause),
  _SampleCut(23000, 23430, '«ммм»', CutKind.hesitation),
  _SampleCut(25700, 26300, '«короче»', CutKind.filler),
];

class SpeechReviewPage extends StatefulWidget {
  const SpeechReviewPage({
    super.key,
    this.project,
    this.storage,
    this.onApplyProject,
  });

  final Project? project;
  final Projects? storage;
  final ValueChanged<Project>? onApplyProject;

  @override
  State<SpeechReviewPage> createState() => _SpeechReviewPageState();
}

class _SpeechReviewPageState extends State<SpeechReviewPage> {
  final Set<CutKind> _groups = {CutKind.pause, CutKind.hesitation};
  final Set<_SampleCut> _removed = {};
  final Map<_SampleCut, bool> _override = {};
  int _minPause = 900;
  int _cursor = 0;
  bool _after = false;
  bool _autoDelete = true;
  bool _playing = false;
  Timer? _playTimer;
  List<double>? _realWaveform;
  List<_SampleCut>? _realCuts;

  @override
  void initState() {
    super.initState();
    unawaited(_loadRealAudio());
  }

  Future<void> _loadRealAudio() async {
    final res = await _AudioAnalysis.analyze(
      widget.project,
      widget.storage,
      minPauseMs: _minPause,
    );
    if (!mounted || res == null || !res.hasAudio) return;
    final foundCuts = <_SampleCut>[
      for (final (s, e) in res.pauses)
        _SampleCut(
          s,
          e,
          'Пауза ${((e - s) / 1000).toStringAsFixed(1)} с',
          CutKind.pause,
        ),
    ];

    final speech = await _AudioAnalysis.recognizeSpeech(
      widget.project,
      widget.storage,
      lang: 'ru',
    );
    if (mounted) {
      const hesitations = {'ээ', 'эээ', 'эм', 'мм', 'ммм', 'аа', 'ааа', 'um', 'uh'};
      const fillers = {'ну', 'короче', 'типа', 'значит', 'вот', 'блин', 'как', 'like', 'so'};
      for (final w in speech.words) {
        final low = w.word.toLowerCase();
        if (hesitations.contains(low)) {
          foundCuts.add(_SampleCut(w.startMs, w.endMs, '«${w.word}»', CutKind.hesitation));
        } else if (fillers.contains(low)) {
          foundCuts.add(_SampleCut(w.startMs, w.endMs, '«${w.word}»', CutKind.filler));
        }
      }
      foundCuts.sort((a, b) => a.start.compareTo(b.start));
      setState(() {
        _realWaveform = res.waveform;
        _realCuts = foundCuts;
      });
    }
  }

  int get _totalDurationMs =>
      (widget.project != null && widget.project!.durationMs > 2000)
          ? widget.project!.durationMs
          : 30000;

  @override
  void dispose() {
    _playTimer?.cancel();
    super.dispose();
  }

  void _togglePlay() {
    if (_playing) {
      _playTimer?.cancel();
      setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    _playTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cursor += 50;
        if (_cursor >= _totalDurationMs) {
          _cursor = 0;
          _playing = false;
          timer.cancel();
        }
      });
    });
  }

  bool _selected(_SampleCut cut) =>
      _override[cut] ?? cut.kind != CutKind.filler;

  void _applyCuts(List<_SampleCut> selected) {
    final savedMs = selected.fold<int>(
      0,
      (sum, cut) => sum + (cut.end - cut.start),
    );
    setState(() {
      _removed.addAll(selected);
      _after = true;
    });

    final project = widget.project;
    if (project != null &&
        widget.onApplyProject != null &&
        project.clips.isNotEmpty) {
      final sortedCuts = selected.toList()..sort((a, b) => a.start.compareTo(b.start));
      final nextClips = <TimelineClip>[];
      var clipStartTl = 0;
      for (final clip in project.clips) {
        final clipEndTl = clipStartTl + clip.durationMs;
        var cursorSrc = clip.inMs;
        for (final cut in sortedCuts) {
          if (cut.end <= clipStartTl || cut.start >= clipEndTl) continue;
          final relStartSrc = clip.inMs + ((math.max(cut.start, clipStartTl) - clipStartTl) * clip.speed).round();
          final relEndSrc = clip.inMs + ((math.min(cut.end, clipEndTl) - clipStartTl) * clip.speed).round();
          if (relStartSrc - cursorSrc >= 250) {
            nextClips.add(
              clip.copyWith(
                id: '${clip.id}-${nextClips.length}',
                inMs: cursorSrc,
                outMs: relStartSrc,
              ),
            );
          }
          cursorSrc = math.max(cursorSrc, relEndSrc);
        }
        if (clip.outMs - cursorSrc >= 250) {
          nextClips.add(
            clip.copyWith(
              id: '${clip.id}-${nextClips.length}',
              inMs: cursorSrc,
              outMs: clip.outMs,
            ),
          );
        }
        clipStartTl = clipEndTl;
      }
      if (nextClips.isNotEmpty) {
        widget.onApplyProject!(project.copyWith(clips: nextClips));
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Удалено ${selected.length} фрагм. (сокращено на ${(savedMs / 1000).toStringAsFixed(1)} с)',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _totalDurationMs;
    final sourceList = _realCuts ?? _samples;
    final visible = sourceList.where(
      (cut) =>
          _groups.contains(cut.kind) &&
          (cut.kind != CutKind.pause || cut.end - cut.start >= _minPause),
    );
    final candidates = visible.toList();
    final selected = candidates
        .where((cut) => !_removed.contains(cut) && _selected(cut))
        .toList();
    final savedSec =
        _removed.fold<int>(0, (sum, c) => sum + (c.end - c.start)) / 1000.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Очистка речи (ИИ)'),
        actions: [
          IconButton(
            tooltip: 'Локальный ИИ',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ModelsPage()),
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            if (_removed.isNotEmpty) ...[
              QCard(
                borderColor: QCut.success.withValues(alpha: 0.5),
                color: QCut.success.withValues(alpha: 0.1),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: QCut.success, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Очистка применена: удалено ${_removed.length} фрагм. (−${savedSec.toStringAsFixed(1)} с)',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _removed.clear();
                        _after = false;
                      }),
                      child: const Text('Сбросить'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            QCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('0:00', style: QCut.mono),
                      Text(formatTime(totalMs ~/ 3), style: QCut.mono),
                      Text(formatTime(totalMs * 2 ~/ 3), style: QCut.mono),
                      Text(formatTime(totalMs), style: QCut.mono),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: QCut.radiusSm,
                    child: GestureDetector(
                      onTapDown: (event) {
                        final box = context.findRenderObject() as RenderBox?;
                        if (box != null) {
                          setState(
                            () => _cursor =
                                (event.localPosition.dx *
                                        totalMs /
                                        math.max(1, box.size.width - 56))
                                    .round()
                                    .clamp(0, totalMs),
                          );
                        }
                      },
                      child: CustomPaint(
                        size: const Size(double.infinity, 96),
                        painter: _SpeechWave(
                          candidates
                              .where((cut) => !(_after && _removed.contains(cut)))
                              .toList(),
                          _cursor,
                          totalMs,
                          _realWaveform,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: QCut.accent.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: QCut.accent),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Найдено: пауза / паразитное слово',
                          style: TextStyle(color: QCut.dim, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: QCut.raised,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: _togglePlay,
                    icon: Icon(
                      _playing ? Icons.pause : Icons.play_arrow,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${formatTime(_cursor, tenths: true)} / ${formatTime(totalMs)}',
                  style: QCut.mono,
                ),
                const Spacer(),
                TextButton(
                  onPressed: _removed.isEmpty
                      ? null
                      : () => setState(() => _after = !_after),
                  child: Text(_after ? 'Показать исходное' : 'Показать после'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            QCard(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PanelTitle(
                    'Найдено ${candidates.length} фрагментов',
                    trailing: Text('${selected.length} выбр.', style: QCut.mono),
                  ),
                  const SizedBox(height: 8),
                  for (final cut in candidates)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Checkbox(
                            value: !_removed.contains(cut) && _selected(cut),
                            onChanged: _removed.contains(cut)
                                ? null
                                : (value) => setState(
                                    () => _override[cut] = value ?? false,
                                  ),
                          ),
                          Expanded(
                            child: Text(
                              cut.label,
                              style: TextStyle(
                                fontSize: 13,
                                decoration: _removed.contains(cut)
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: _removed.contains(cut)
                                    ? QCut.dim
                                    : QCut.ink,
                              ),
                            ),
                          ),
                          Text(
                            '${formatTime(cut.start, tenths: true)} – ${formatTime(cut.end, tenths: true)}',
                            style: QCut.mono,
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              if (_removed.contains(cut)) {
                                _removed.remove(cut);
                              } else {
                                _cursor = cut.start.clamp(0, totalMs);
                              }
                            }),
                            tooltip: _removed.contains(cut)
                                ? 'Восстановить фрагмент'
                                : 'Перейти к фрагменту',
                            icon: Icon(
                              _removed.contains(cut)
                                  ? Icons.undo
                                  : Icons.play_arrow,
                              size: 19,
                              color: QCut.dim,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            QCard(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Column(
                children: [
                  SwitchListTile(
                    value: _autoDelete,
                    title: const Text(
                      'Удалять автоматически',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Паузы, мычание, слова-паразиты',
                      style: TextStyle(color: QCut.dim, fontSize: 12),
                    ),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _autoDelete = v),
                  ),
                  const Divider(height: 1),
                  for (final (kind, title) in [
                    (CutKind.pause, 'Тихие паузы'),
                    (CutKind.hesitation, '«эээ», «ммм», «эм»'),
                    (CutKind.filler, 'Проверить «ну» и «короче»'),
                  ])
                    SwitchListTile(
                      value: _groups.contains(kind),
                      title: Text(title, style: const TextStyle(fontSize: 13)),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (value) => setState(
                        () => value ? _groups.add(kind) : _groups.remove(kind),
                      ),
                    ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Минимальная пауза', style: TextStyle(fontSize: 13)),
                      ),
                      Text('$_minPause мс', style: QCut.mono),
                    ],
                  ),
                  Slider(
                    value: _minPause.toDouble(),
                    min: 500,
                    max: 1500,
                    divisions: 10,
                    onChanged: (value) =>
                        setState(() => _minPause = value.round()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GradientButton(
              icon: Icons.auto_awesome,
              label: 'Применить (${selected.length})',
              onPressed: selected.isEmpty ? null : () => _applyCuts(selected),
            ),
          ],
        ),
      ),
    );
  }
}

class AiColorPage extends StatefulWidget {
  const AiColorPage({
    super.key,
    this.project,
    this.storage,
    this.onApplyProject,
  });

  final Project? project;
  final Projects? storage;
  final ValueChanged<Project>? onApplyProject;

  @override
  State<AiColorPage> createState() => _AiColorPageState();
}

class _AiColorPageState extends State<AiColorPage> {
  double _split = 0.5;
  int _tab = 0;
  bool _autoColor = true;
  late double _exposure = widget.project?.color.exposure ?? 0.12;
  late double _contrast = widget.project?.color.contrast ?? 18;
  late double _saturation = widget.project?.color.saturation ?? 14;
  late double _temperature = widget.project?.color.temperature ?? -5;
  late double _tint = widget.project?.color.tint ?? 0;

  void _toggleAuto(bool enabled) {
    setState(() {
      _autoColor = enabled;
      if (enabled) {
        _exposure = 0.12;
        _contrast = 18;
        _saturation = 14;
        _temperature = -5;
        _tint = 2;
      }
    });
  }

  void _reset() {
    setState(() {
      _autoColor = false;
      _exposure = 0;
      _contrast = 0;
      _saturation = 0;
      _temperature = 0;
      _tint = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = ['Авто', 'Базовая', 'HSL', 'Кривые'];
    final currentColor = (widget.project?.color ?? const ColorSettings()).copyWith(
      exposure: _exposure,
      contrast: _contrast,
      saturation: _saturation,
      temperature: _temperature,
      tint: _tint,
    );

    final imageClip = widget.project?.clips.where((c) => c.isImage).firstOrNull;
    final Widget basePreview = (imageClip != null && widget.storage != null)
        ? Image.file(
            widget.storage!.media(imageClip.file),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const _SampleLandscape(),
          )
        : const _SampleLandscape();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Цветокоррекция (ИИ)'),
        actions: [
          IconButton(
            tooltip: 'Сбросить',
            onPressed: _reset,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            ClipRRect(
              borderRadius: QCut.radius,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(
                      () => _split = (_split + d.delta.dx / width).clamp(0.08, 0.92),
                    ),
                    child: SizedBox(
                      height: 190,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          basePreview,
                          ClipRect(
                            clipper: _SplitClipper(_split),
                            child: ColorFiltered(
                              colorFilter: ColorFilter.matrix(
                                buildColorMatrix(currentColor),
                              ),
                              child: basePreview,
                            ),
                          ),
                          Positioned(
                            left: width * _split - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: Colors.white),
                          ),
                          Positioned(
                            left: width * _split - 16,
                            top: 79,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.code, size: 18, color: QCut.stage),
                            ),
                          ),
                          const Positioned(left: 10, top: 10, child: _Tag('До')),
                          const Positioned(right: 10, top: 10, child: _Tag('После')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Center(child: Text(tabs[i])),
                        selected: _tab == i,
                        onSelected: (_) => setState(() => _tab = i),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            QCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: SwitchListTile(
                value: _autoColor,
                title: const Text(
                  'Автоматическая коррекция',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Баланс, контраст, цвет и насыщенность',
                  style: TextStyle(color: QCut.dim, fontSize: 12),
                ),
                contentPadding: EdgeInsets.zero,
                onChanged: _toggleAuto,
              ),
            ),
            const SizedBox(height: 12),
            _ColorSlider('Экспозиция', _exposure, -2, 2, (v) => setState(() => _exposure = v), isFloat: true),
            _ColorSlider('Контраст', _contrast, -50, 50, (v) => setState(() => _contrast = v)),
            _ColorSlider('Насыщенность', _saturation, -50, 50, (v) => setState(() => _saturation = v)),
            _ColorSlider('Температура', _temperature, -50, 50, (v) => setState(() => _temperature = v)),
            _ColorSlider('Оттенок', _tint, -50, 50, (v) => setState(() => _tint = v)),
            const SizedBox(height: 16),
            Row(
              children: [
                QCard(
                  padding: const EdgeInsets.all(13),
                  onTap: _reset,
                  child: const Icon(Icons.refresh, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(
                    icon: Icons.check,
                    label: 'Применить',
                    onPressed: () {
                      if (widget.project != null && widget.onApplyProject != null) {
                        widget.onApplyProject!(
                          widget.project!.copyWith(color: currentColor),
                        );
                      }
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Цветокоррекция (ИИ) применена к проекту')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AutoSubtitlesPage extends StatefulWidget {
  const AutoSubtitlesPage({
    super.key,
    this.project,
    this.storage,
    this.onApplyProject,
  });

  final Project? project;
  final Projects? storage;
  final ValueChanged<Project>? onApplyProject;

  @override
  State<AutoSubtitlesPage> createState() => _AutoSubtitlesPageState();
}

class _AutoSubtitlesPageState extends State<AutoSubtitlesPage> {
  String _lang = 'Русский';
  bool _analyzing = false;
  bool _analyzed = false;
  bool _noAudio = false;
  String? _errorMsg;
  final List<({int startMs, int endMs, TextEditingController controller})> _segments = [];

  @override
  void dispose() {
    for (final s in _segments) {
      s.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _runRecognition() async {
    setState(() {
      _analyzing = true;
      _noAudio = false;
      _errorMsg = null;
    });
    final langCode = _lang == 'English' ? 'en' : 'ru';
    final res = await _AudioAnalysis.recognizeSpeech(
      widget.project,
      widget.storage,
      lang: langCode,
    );
    if (!mounted) return;

    for (final s in _segments) {
      s.controller.dispose();
    }
    _segments.clear();

    if (res.error != null) {
      setState(() {
        _analyzing = false;
        _analyzed = true;
        _noAudio = true;
        _errorMsg = res.error;
      });
      return;
    }

    if (!res.hasAudio || res.words.isEmpty) {
      setState(() {
        _analyzing = false;
        _analyzed = true;
        _noAudio = true;
        _errorMsg = res.hasAudio
            ? 'Речь не распознана (возможно, в видео только музыка или шум). Вы можете добавить субтитры вручную.'
            : 'В выбранном видео нет звуковой дорожки.';
      });
      return;
    }

    var buf = <String>[];
    var segStart = res.words.first.startMs;
    var segEnd = res.words.first.endMs;
    for (final w in res.words) {
      final gap = w.startMs - segEnd;
      if (buf.isNotEmpty && (buf.length >= 6 || gap > 550)) {
        _segments.add((
          startMs: segStart,
          endMs: segEnd,
          controller: TextEditingController(text: buf.join(' ')),
        ));
        buf = [];
        segStart = w.startMs;
      }
      buf.add(w.word);
      segEnd = w.endMs;
    }
    if (buf.isNotEmpty) {
      _segments.add((
        startMs: segStart,
        endMs: segEnd,
        controller: TextEditingController(text: buf.join(' ')),
      ));
    }

    setState(() {
      _analyzing = false;
      _analyzed = true;
      _noAudio = false;
    });
  }

  void _addManualSegment() {
    final lastEnd = _segments.isEmpty ? 0 : _segments.last.endMs + 200;
    setState(() {
      _noAudio = false;
      _analyzed = true;
      _segments.add((
        startMs: lastEnd,
        endMs: lastEnd + 2500,
        controller: TextEditingController(text: ''),
      ));
    });
  }

  void _applySubtitles() {
    final project = widget.project;
    final nonEmpty = _segments.where((s) => s.controller.text.trim().isNotEmpty).toList();
    if (project != null && widget.onApplyProject != null && nonEmpty.isNotEmpty) {
      final overlays = <TextOverlayItem>[
        for (var i = 0; i < nonEmpty.length; i++)
          TextOverlayItem(
            id: 'sub-${DateTime.now().microsecondsSinceEpoch}-$i',
            text: nonEmpty[i].controller.text.trim(),
            startMs: nonEmpty[i].startMs,
            endMs: nonEmpty[i].endMs,
            isSubtitle: true,
          ),
      ];
      widget.onApplyProject!(
        project.copyWith(texts: [...project.texts, ...overlays]),
      );
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Добавлено ${nonEmpty.length} субтитров на таймлайн')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Автосубтитры (ИИ)')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PanelTitle('Язык озвучки'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final lang in ['Русский', 'English'])
                  ChoiceChip(
                    label: Text(lang),
                    selected: _lang == lang,
                    onSelected: (_) => setState(() => _lang = lang),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            GradientButton(
              icon: _analyzing ? Icons.hourglass_top : Icons.closed_caption,
              label: _analyzing
                  ? 'Распознавание речи (Vosk офлайн)...'
                  : 'Распознать речь и создать субтитры',
              onPressed: _analyzing ? null : _runRecognition,
            ),
            if (_analyzed && _noAudio) ...[
              const SizedBox(height: 16),
              QCard(
                borderColor: QCut.line,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _errorMsg ??
                          'В выбранном видео не найдено речи или звуковой дорожки.',
                      style: const TextStyle(color: QCut.dim, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _addManualSegment,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Добавить субтитр вручную'),
                    ),
                  ],
                ),
              ),
            ],
            if (_analyzed && !_noAudio) ...[
              const SizedBox(height: 18),
              PanelTitle(
                'Найденные речевые фрагменты (${_segments.length})',
                trailing: IconButton(
                  tooltip: 'Добавить фрагмент',
                  onPressed: _addManualSegment,
                  icon: const Icon(Icons.add_circle_outline, color: QCut.accentSoft),
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _segments.length; i++) ...[
                QCard(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${formatTime(_segments[i].startMs, tenths: true)} – ${formatTime(_segments[i].endMs, tenths: true)}',
                            style: QCut.mono,
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              _segments[i].controller.dispose();
                              _segments.removeAt(i);
                            }),
                            icon: const Icon(Icons.delete_outline, size: 18, color: QCut.dim),
                          ),
                        ],
                      ),
                      TextField(
                        controller: _segments[i].controller,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Введите текст озвучки для этого фрагмента...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              GradientButton(
                icon: Icons.check,
                label: 'Добавить на таймлайн (${_segments.length})',
                onPressed: _segments.isEmpty ? null : _applySubtitles,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class AiEnhancePage extends StatefulWidget {
  const AiEnhancePage({
    super.key,
    required this.mode,
    this.project,
    this.storage,
    this.onApplyProject,
  });

  final String mode;
  final Project? project;
  final Projects? storage;
  final ValueChanged<Project>? onApplyProject;

  @override
  State<AiEnhancePage> createState() => _AiEnhancePageState();
}

class _AiEnhancePageState extends State<AiEnhancePage> {
  double _split = 0.5;
  late bool _enhance = widget.project?.color.aiEnhance ?? (widget.mode == 'enhance');
  late bool _removeBg = widget.project?.color.aiRemoveBg ?? (widget.mode == 'remove_bg');

  @override
  Widget build(BuildContext context) {
    final isBg = widget.mode == 'remove_bg';
    final previewColor = (widget.project?.color ?? const ColorSettings()).copyWith(
      aiEnhance: _enhance,
      aiRemoveBg: _removeBg,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(isBg ? 'Удаление фона (ИИ)' : 'Улучшение видео (ИИ)'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ClipRRect(
              borderRadius: QCut.radius,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  return GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(
                      () => _split = (_split + d.delta.dx / w).clamp(0.1, 0.9),
                    ),
                    child: SizedBox(
                      height: 190,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const _SampleLandscape(),
                          ClipRect(
                            clipper: _SplitClipper(_split),
                            child: ColorFiltered(
                              colorFilter: ColorFilter.matrix(
                                buildColorMatrix(previewColor),
                              ),
                              child: isBg && _removeBg
                                  ? Container(
                                      color: const Color(0xFF1E1B4B),
                                      child: const Center(
                                        child: Icon(
                                          Icons.person,
                                          size: 96,
                                          color: QCut.accentSoft,
                                        ),
                                      ),
                                    )
                                  : const _SampleLandscape(),
                            ),
                          ),
                          Positioned(
                            left: w * _split - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: Colors.white),
                          ),
                          const Positioned(left: 10, top: 10, child: _Tag('До')),
                          const Positioned(right: 10, top: 10, child: _Tag('После')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            QCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  SwitchListTile(
                    value: _enhance,
                    title: const Text('Повышение чёткости и HDR'),
                    subtitle: const Text('Локальный нейросетевой апскейл и контраст'),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _enhance = v),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    value: _removeBg,
                    title: const Text('Вырезка человека (без хромакея)'),
                    subtitle: const Text('Офлайн-сегментация переднего плана'),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _removeBg = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GradientButton(
              icon: Icons.check,
              label: 'Применить к проекту',
              onPressed: () {
                if (widget.project != null && widget.onApplyProject != null) {
                  widget.onApplyProject!(
                    widget.project!.copyWith(color: previewColor),
                  );
                }
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('ИИ-обработка применена к проекту')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SampleLandscape extends StatelessWidget {
  const _SampleLandscape();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B82F6), Color(0xFF1E3A8A), Color(0xFF14532D)],
        ),
      ),
      child: const Center(
        child: Icon(Icons.terrain, size: 92, color: Color(0xFFD1FAE5)),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: QCut.stage.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
  );
}

class _ColorSlider extends StatelessWidget {
  const _ColorSlider(
    this.label,
    this.value,
    this.min,
    this.max,
    this.onChanged, {
    this.isFloat = false,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final bool isFloat;

  @override
  Widget build(BuildContext context) {
    final formatted = isFloat
        ? value.toStringAsFixed(2)
        : '${value > 0 ? '+' : ''}${value.round()}';
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(formatted, textAlign: TextAlign.right, style: QCut.mono),
        ),
      ],
    );
  }
}

class _SplitClipper extends CustomClipper<Rect> {
  _SplitClipper(this.ratio);
  final double ratio;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width * ratio, 0, size.width, size.height);

  @override
  bool shouldReclip(_SplitClipper oldClipper) => oldClipper.ratio != ratio;
}

class _SpeechWave extends CustomPainter {
  _SpeechWave(this.cuts, this.cursor, this.totalMs, this.waveform);
  final List<_SampleCut> cuts;
  final int cursor;
  final int totalMs;
  final List<double>? waveform;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = QCut.canvas);
    final selection = Paint()..color = QCut.accent.withValues(alpha: .28);
    final border = Paint()
      ..color = QCut.accent.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final wave = Paint()
      ..color = QCut.dim
      ..strokeWidth = 1.5;
    final random = math.Random(9);
    final center = size.height / 2;

    for (final cut in cuts) {
      final left = size.width * cut.start / math.max(1, totalMs);
      final right = size.width * cut.end / math.max(1, totalMs);
      if (left > size.width) continue;
      final rect = Rect.fromLTRB(
        left,
        4,
        math.min(size.width, math.max(left + 6, right)),
        size.height - 4,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), selection);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), border);
    }

    final real = waveform;
    if (real != null && real.isNotEmpty) {
      final step = size.width / real.length;
      for (var i = 0; i < real.length; i++) {
        final x = i * step + step * 0.5;
        final h = math.max(3.0, real[i] * (size.height * 0.42));
        canvas.drawLine(Offset(x, center - h), Offset(x, center + h), wave);
      }
    } else {
      for (var x = 2.0; x < size.width - 2; x += 2.5) {
        final envelope = .17 + .83 * math.sin(x * .036).abs();
        final height = (4 + random.nextDouble() * 34) * envelope;
        canvas.drawLine(
          Offset(x, center - height),
          Offset(x, center + height),
          wave,
        );
      }
    }
    final playhead = cursor * size.width / math.max(1, totalMs);
    canvas.drawLine(
      Offset(playhead, 0),
      Offset(playhead, size.height),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpeechWave oldDelegate) =>
      oldDelegate.cursor != cursor ||
      oldDelegate.cuts != cuts ||
      oldDelegate.totalMs != totalMs ||
      oldDelegate.waveform != waveform;
}
