import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:flutter_shaders/flutter_shaders.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'color_matrix.dart';
import 'export.dart';
import 'local_tools.dart';
import 'native_timeline.dart';
import 'projects.dart';
import 'theme.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.project,
    required this.storage,
    required this.onChanged,
    this.initialTool,
  });

  final Project project;
  final Projects storage;
  final ValueChanged<Project> onChanged;
  final String? initialTool;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late Project _project = widget.project;
  final _core = NativeTimeline.open();
  final _picker = ImagePicker();
  final List<Project> _undo = [];
  final List<Project> _redo = [];
  String? _selected;
  VideoPlayerController? _player;
  VideoPlayerController? _musicPlayer;
  String? _loadedMusicFile;
  Timer? _photoTimer;
  int _playhead = 0;
  int _loaded = -1;
  int _generation = 0;
  double _zoom = 68;
  bool _playing = false;
  bool _importing = false;
  bool _fullscreen = false;
  bool _loading = false;

  // Активная встроенная панель инструментов ('color', 'filters', 'transitions', 'keyframes', 'masks', 'text', 'effects', 'speed', 'volume')
  String? _activePanel;
  int _colorTab = 0;
  int _selectedCurve = 1;
  int _effectTab = 0;

  final Set<String> _hiddenTracks = {};
  final Set<String> _lockedTracks = {};

  Offset _gestureBaseOffset = Offset.zero;
  double _gestureBaseScale = 1.0;
  Offset _gestureFocalStart = Offset.zero;
  double _reorderAccumDx = 0.0;
  ui.FragmentProgram? _fxProgram;

  static const _audioChannel = MethodChannel('com.qcut.studio/audio');
  final Map<String, List<String>> _clipThumbs = {};
  List<double>? _realAudioWave;

  TimelineClip? get _selectedClip {
    for (final clip in _project.clips) {
      if (clip.id == _selected) return clip;
    }
    return _project.clips.firstOrNull;
  }

  int _startOf(int index) => _project.clips
      .take(index)
      .fold(0, (total, clip) => total + clip.durationMs);

  int _indexAt(int position) {
    var end = 0;
    for (var index = 0; index < _project.clips.length; index++) {
      end += _project.clips[index].durationMs;
      if (position < end) return index;
    }
    return _project.clips.length - 1;
  }

  @override
  void initState() {
    super.initState();
    _activePanel = widget.initialTool;
    _selected = _project.clips.firstOrNull?.id;
    unawaited(_loadShader());
    unawaited(_loadMediaVisuals());
    unawaited(_syncMusicPlayer());
    if (_project.clips.isNotEmpty) unawaited(_seek(0));
  }

  Future<void> _syncMusicPlayer() async {
    final file = _project.musicFile;
    if (file == _loadedMusicFile) return;
    _loadedMusicFile = file;
    final prev = _musicPlayer;
    _musicPlayer = null;
    await prev?.dispose();
    if (file == null || !mounted) return;
    try {
      final ctrl = VideoPlayerController.file(widget.storage.media(file));
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(_hiddenTracks.contains('audio') ? 0.0 : 0.7);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _musicPlayer = ctrl;
    } catch (_) {}
  }

  Future<void> _loadMediaVisuals() async {
    for (final clip in _project.clips) {
      if (clip.isImage || _clipThumbs.containsKey(clip.id)) continue;
      try {
        final path = widget.storage.media(clip.file).path;
        final res = await _audioChannel.invokeListMethod<String>(
          'extractThumbnails',
          {'path': path, 'inMs': clip.inMs, 'outMs': clip.outMs, 'count': 5},
        );
        if (mounted && res != null && res.isNotEmpty) {
          setState(() => _clipThumbs[clip.id] = res);
        }
      } catch (_) {}
    }

    final firstVideo = _project.clips.where((c) => !c.isImage).firstOrNull;
    if (firstVideo != null && _realAudioWave == null) {
      try {
        final path = widget.storage.media(firstVideo.file).path;
        final res = await _audioChannel.invokeMapMethod<String, dynamic>(
          'analyzeAudio',
          {
            'path': path,
            'inMs': firstVideo.inMs,
            'outMs': firstVideo.outMs,
            'minPauseMs': 600,
          },
        );
        final wave = (res?['waveform'] as List?)
            ?.map((e) => (e as num).toDouble())
            .toList();
        if (mounted && wave != null && wave.isNotEmpty) {
          setState(() => _realAudioWave = wave);
        }
      } catch (_) {}
    }
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/fx.frag');
      if (mounted) setState(() => _fxProgram = program);
    } catch (_) {
      // В тестовом окружении шейдеры могут отсутствовать; используется fallback.
    }
  }

  @override
  void dispose() {
    _generation++;
    _photoTimer?.cancel();
    _player?.removeListener(_readPlayer);
    unawaited(_player?.dispose());
    unawaited(_musicPlayer?.dispose());
    super.dispose();
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _readPlayer() {
    final player = _player;
    if (!mounted ||
        !_playing ||
        player == null ||
        _loaded < 0 ||
        _loaded >= _project.clips.length) {
      return;
    }
    final clip = _project.clips[_loaded];
    final source = player.value.position.inMilliseconds;
    if (source >= clip.outMs || player.value.isCompleted) {
      final next = _loaded + 1;
      if (next < _project.clips.length) {
        unawaited(_seek(_startOf(next), play: true));
      } else {
        _pause();
        setState(() => _playhead = _project.durationMs);
      }
    } else {
      final timelineOffset = ((source - clip.inMs) / clip.speed).round();
      setState(
        () => _playhead = _startOf(_loaded) + math.max(0, timelineOffset),
      );
    }
  }

  void _pause() {
    _photoTimer?.cancel();
    unawaited(_player?.pause());
    unawaited(_musicPlayer?.pause());
    if (_playing && mounted) setState(() => _playing = false);
  }

  Future<void> _applyPlayerSettings(TimelineClip clip) async {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final muted = _hiddenTracks.contains('audio');
    await player.setVolume(muted ? 0.0 : clip.volume);
    await player.setPlaybackSpeed(clip.speed);
  }

  Future<void> _seek(int position, {bool play = false}) async {
    _photoTimer?.cancel();
    unawaited(_player?.pause());
    unawaited(_musicPlayer?.pause());
    if (!mounted) return;
    final value = position.clamp(0, _project.durationMs).toInt();
    final index = _indexAt(value);
    final ticket = ++_generation;
    setState(() {
      _playhead = value;
      _playing = false;
    });
    if (index < 0) {
      final previous = _player;
      previous?.removeListener(_readPlayer);
      _player = null;
      _loaded = -1;
      unawaited(previous?.dispose());
      return;
    }
    final clip = _project.clips[index];
    if (index != _loaded || (!clip.isImage && _player == null)) {
      final previous = _player;
      previous?.removeListener(_readPlayer);
      _player = null;
      _loaded = index;
      setState(() => _loading = !clip.isImage);
      unawaited(previous?.dispose());
      if (!clip.isImage) {
        final next = VideoPlayerController.file(
          widget.storage.media(clip.file),
        );
        try {
          await next.initialize();
          if (!mounted || ticket != _generation) {
            await next.dispose();
            return;
          }
          _player = next;
          next.addListener(_readPlayer);
          setState(() => _loading = false);
        } catch (_) {
          await next.dispose();
          if (mounted && ticket == _generation) {
            setState(() => _loading = false);
            _message('Не удалось открыть этот видеофайл.');
          }
          return;
        }
      }
    }
    final player = _player;
    if (player != null) {
      await _applyPlayerSettings(clip);
      final sourcePos = clip.inMs + ((value - _startOf(index)) * clip.speed).round();
      await player.seekTo(
        Duration(
          milliseconds: sourcePos.clamp(clip.inMs, math.max(clip.inMs, clip.outMs - 1)).toInt(),
        ),
      );
    }
    if (!mounted || ticket != _generation || !play) return;
    final music = _musicPlayer;
    if (music != null && music.value.isInitialized) {
      await music.setVolume(_hiddenTracks.contains('audio') ? 0.0 : 0.7);
      await music.seekTo(Duration(milliseconds: value % math.max(1, music.value.duration.inMilliseconds)));
      await music.play();
    }
    if (clip.isImage) {
      final elapsed = Stopwatch()..start();
      final end = _startOf(index) + clip.durationMs;
      _photoTimer = Timer.periodic(const Duration(milliseconds: 35), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        final now = value + (elapsed.elapsedMilliseconds * clip.speed).round();
        if (now >= end) {
          timer.cancel();
          if (index + 1 < _project.clips.length) {
            unawaited(_seek(end, play: true));
          } else {
            setState(() {
              _playing = false;
              _playhead = end;
            });
          }
        } else {
          setState(() => _playhead = now);
        }
      });
    } else {
      await player?.play();
    }
    if (mounted && ticket == _generation) setState(() => _playing = true);
  }

  bool _clipsNeedReload(List<TimelineClip> a, List<TimelineClip> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].file != b[i].file) return true;
    }
    return false;
  }

  void _update(Project next, {bool history = true}) {
    if (history) {
      if (_undo.length == 32) _undo.removeAt(0);
      _undo.add(_project);
      _redo.clear();
    }
    final clipsChanged = _clipsNeedReload(next.clips, _project.clips);
    final musicChanged = next.musicFile != _project.musicFile;
    setState(() => _project = next);
    widget.onChanged(next);
    if (musicChanged) unawaited(_syncMusicPlayer());
    if (clipsChanged) {
      _loaded = -1;
      _realAudioWave = null;
      unawaited(_seek(_playhead));
      unawaited(_loadMediaVisuals());
    } else if (_selectedClip != null) {
      unawaited(_applyPlayerSettings(_selectedClip!));
    }
  }

  Future<void> _import() async {
    if (_importing) return;
    _pause();
    setState(() => _importing = true);
    try {
      final media = await _picker.pickMultipleMedia();
      final added = <TimelineClip>[];
      for (final input in media) {
        final image =
            input.mimeType?.startsWith('image/') ??
            RegExp(
              r'\.(?:png|jpe?g|heic|heif|webp|gif|bmp)$',
              caseSensitive: false,
            ).hasMatch(input.name);
        final copy = await widget.storage.keep(input);
        final File local = widget.storage.media(copy);
        var duration = 3000;
        if (!image) {
          final metadata = VideoPlayerController.file(local);
          try {
            await metadata.initialize();
            duration = metadata.value.duration.inMilliseconds;
          } catch (_) {
            await local.delete();
            _message('Не удалось импортировать ${input.name}.');
            continue;
          } finally {
            await metadata.dispose();
          }
        }
        if (duration <= 0) {
          await local.delete();
          continue;
        }
        added.add(
          TimelineClip(
            id: widget.storage.newId(),
            name: input.name,
            file: copy,
            isImage: image,
            sourceMs: duration,
            inMs: 0,
            outMs: duration,
          ),
        );
      }
      if (!mounted || added.isEmpty) return;
      _selected = added.first.id;
      _playhead = _project.durationMs;
      _update(_project.copyWith(clips: [..._project.clips, ...added]));
    } catch (_) {
      _message('Не удалось открыть медиатеку.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _replace(TimelineClip clip, List<TimelineClip> next) {
    final index = _project.clips.indexOf(clip);
    if (index < 0) return;
    final clips = _project.clips.toList()..replaceRange(index, index + 1, next);
    _selected = next.firstOrNull?.id ?? clips.firstOrNull?.id;
    _update(_project.copyWith(clips: clips));
  }

  Future<void> _trim(TimelineClip clip) async {
    _pause();
    var range = RangeValues(clip.inMs.toDouble(), clip.outMs.toDouble());
    final result = await showModalBottomSheet<RangeValues>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 0, 17, 17),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PanelTitle('Обрезать клип'),
                const SizedBox(height: 8),
                Text(
                  '${formatTime(range.start.round(), tenths: true)} – ${formatTime(range.end.round(), tenths: true)}',
                  style: QCut.mono,
                ),
                RangeSlider(
                  values: range,
                  max: clip.sourceMs.toDouble(),
                  onChanged: (value) => update(() => range = value),
                ),
                GradientButton(
                  label: 'Применить',
                  onPressed:
                      range.end - range.start >= math.min(150, clip.sourceMs)
                      ? () => Navigator.pop(context, range)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    final start = result.start.round();
    final end = result.end.round();
    if (_core.validRange(start, end, clip.sourceMs)) {
      _replace(clip, [clip.copyWith(inMs: start, outMs: end)]);
    }
  }

  Future<void> _addTextDialog() async {
    final controller = TextEditingController();
    var selectedColor = const Color(0xFFFFFFFF);
    var selectedFont = 'Обычный';
    var selectedAnim = 'Появление';
    final fonts = ['Обычный', 'Жирный', 'Моно', 'Заглавный'];
    final anims = ['Нет', 'Появление', 'Печатная машинка', 'Неон', 'Волна'];

    final result = await showDialog<TextOverlayItem>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModal) => AlertDialog(
          backgroundColor: QCut.surface,
          title: const Text('Добавить текст'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Введите текст титра...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Шрифт', style: TextStyle(color: QCut.dim, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final f in fonts)
                      ChoiceChip(
                        label: Text(f, style: const TextStyle(fontSize: 12)),
                        selected: selectedFont == f,
                        onSelected: (_) => setModal(() => selectedFont = f),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Анимация', style: TextStyle(color: QCut.dim, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final a in anims)
                      ChoiceChip(
                        label: Text(a, style: const TextStyle(fontSize: 12)),
                        selected: selectedAnim == a,
                        onSelected: (_) => setModal(() => selectedAnim = a),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Цвет', style: TextStyle(color: QCut.dim, fontSize: 12)),
                const SizedBox(height: 6),
                BlockPicker(
                  pickerColor: selectedColor,
                  availableColors: const [
                    Colors.white,
                    Color(0xFFFACC15),
                    Color(0xFFA78BFA),
                    Color(0xFFFB7185),
                    Color(0xFF38BDF8),
                    Color(0xFF34D399),
                    Color(0xFFF97316),
                    Colors.black,
                  ],
                  layoutBuilder: (ctx, colors, child) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final c in colors) child(c)],
                  ),
                  itemBuilder: (c, isCurrent, changeColor) => GestureDetector(
                    onTap: changeColor,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCurrent ? QCut.accent : QCut.line,
                          width: isCurrent ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                  onColorChanged: (c) => setModal(() => selectedColor = c),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final txt = controller.text.trim();
                if (txt.isEmpty) return;
                final start = _playhead;
                final end = math.min(
                  math.max(3000, _project.durationMs),
                  start + 3000,
                );
                Navigator.pop(
                  context,
                  TextOverlayItem(
                    id: widget.storage.newId(),
                    text: txt,
                    startMs: start,
                    endMs: math.max(start + 1000, end),
                    colorValue: selectedColor.toARGB32(),
                    fontFamily: selectedFont,
                    animation: selectedAnim,
                  ),
                );
              },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (!mounted || result == null) return;
    _update(_project.copyWith(texts: [..._project.texts, result]));
  }

  Future<void> _export() async {
    _pause();
    final settings = await Navigator.of(context).push<Project>(
      MaterialPageRoute(
        builder: (_) => ExportPage(project: _project, storage: widget.storage),
      ),
    );
    if (mounted && settings != null) _update(settings, history: false);
  }

  void _openAiTools({String? category}) {
    _pause();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ToolsPage(
          initialCategory: category,
          project: _project,
          storage: widget.storage,
          onApplyProject: (updated) => _update(updated),
        ),
      ),
    );
  }

  void _restore(List<Project> from, List<Project> to) {
    if (from.isEmpty) return;
    to.add(_project);
    final next = from.removeLast();
    _update(next, history: false);
  }

  void _togglePanel(String panel) {
    setState(() => _activePanel = _activePanel == panel ? null : panel);
  }

  Future<void> _renameProjectDialog() async {
    final ctrl = TextEditingController(text: _project.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: QCut.surface,
        title: const Text('Название проекта'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (!mounted || nextName == null || nextName.isEmpty) return;
    _update(_project.copyWith(name: nextName), history: false);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedClip;
    final index = selected == null ? -1 : _project.clips.indexOf(selected);
    final splitAt = selected == null
        ? 0
        : selected.inMs + ((_playhead - _startOf(index)) * selected.speed).round();
    final canSplit =
        selected != null &&
        _core.canSplit(selected.inMs, selected.outMs, splitAt);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Flexible(
              child: GestureDetector(
                onTap: _renameProjectDialog,
                child: Text(
                  _project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'О проекте',
              visualDensity: VisualDensity.compact,
              onPressed: () => _message(
                'Формат ${_project.format.label} · ${_project.resolution} · ${_project.clips.length} клип(ов)',
              ),
              icon: const Icon(Icons.help_outline, size: 19, color: QCut.dim),
            ),
          ],
        ),
        actions: [
          InkWell(
            onTap: _export,
            borderRadius: QCut.radiusSm,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: QCut.raised,
                borderRadius: QCut.radiusSm,
                border: Border.all(color: QCut.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${_project.resolution} · ${_project.format.label}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.keyboard_arrow_down, size: 16, color: QCut.dim),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              onTap: _export,
              borderRadius: QCut.radiusSm,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  gradient: QCut.primaryGradient,
                  borderRadius: QCut.radiusSm,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.ios_share, size: 16, color: QCut.onAccent),
                    SizedBox(width: 5),
                    Text(
                      'Экспорт',
                      style: TextStyle(
                        color: QCut.onAccent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final preview = _preview();
            final workspace = _workspace();
            return Column(
              children: [
                Expanded(
                  child:
                      constraints.maxWidth > 640 &&
                          constraints.maxWidth > constraints.maxHeight &&
                          !_fullscreen
                      ? Row(
                          children: [
                            Expanded(child: preview),
                            Expanded(child: workspace),
                          ],
                        )
                      : Column(
                          children: [
                            Expanded(child: preview),
                            SizedBox(
                              height: _fullscreen
                                  ? 50
                                  : _activePanel != null
                                  ? math.min(200.0, constraints.maxHeight * .32)
                                  : math.min(265.0, constraints.maxHeight * .42),
                              child: workspace,
                            ),
                          ],
                        ),
                ),
                if (!_fullscreen) ...[
                  const Divider(height: 1),
                  if (_activePanel != null)
                    _buildActivePanel()
                  else
                    _buildToolbar(selected, splitAt, canSplit),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildToolbar(TimelineClip? selected, int splitAt, bool canSplit) {
    return ColoredBox(
      color: QCut.surface,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          children: [
            _Tool(
              Icons.add_box_outlined,
              'Импорт',
              _importing ? null : _import,
            ),
            _Tool(
              Icons.content_cut,
              'Разделить',
              selected == null || !canSplit
                  ? null
                  : () {
                      _replace(selected, [
                        selected.copyWith(outMs: splitAt),
                        selected.copyWith(
                          id: widget.storage.newId(),
                          inMs: splitAt,
                        ),
                      ]);
                    },
            ),
            _Tool(
              Icons.timelapse_outlined,
              'Обрезать',
              selected == null ? null : () => _trim(selected),
            ),
            _Tool(
              Icons.speed,
              'Скорость',
              selected == null ? null : () => _togglePanel('speed'),
            ),
            _Tool(
              Icons.volume_up_outlined,
              'Громкость',
              selected == null ? null : () => _togglePanel('volume'),
            ),
            _Tool(Icons.palette_outlined, 'Цвет', () => _togglePanel('color')),
            _Tool(Icons.auto_awesome_motion, 'Фильтры', () => _togglePanel('filters')),
            _Tool(Icons.auto_fix_high, 'Эффекты', () => _togglePanel('effects')),
            _Tool(Icons.compare_arrows, 'Переходы', () => _togglePanel('transitions')),
            _Tool(Icons.title, 'Текст', () => _togglePanel('text')),
            _Tool(Icons.emoji_emotions_outlined, 'Стикеры', () => _togglePanel('stickers')),
            _Tool(Icons.diamond_outlined, 'Ключ. кадры', () => _togglePanel('keyframes')),
            _Tool(Icons.crop_free, 'Маски', () => _togglePanel('masks')),
            _Tool(
              Icons.copy_all_outlined,
              'Копия',
              selected == null
                  ? null
                  : () {
                      final copy = selected.copyWith(id: widget.storage.newId());
                      final idx = _project.clips.indexOf(selected);
                      final list = _project.clips.toList()..insert(idx + 1, copy);
                      _selected = copy.id;
                      _update(_project.copyWith(clips: list));
                    },
            ),
            _Tool(Icons.psychology_outlined, 'ИИ', () => _openAiTools()),
            _Tool(
              Icons.delete_outline,
              'Удалить',
              selected == null ? null : () => _replace(selected, []),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivePanel() {
    return Container(
      color: QCut.surface,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _activePanel = null),
                icon: const Icon(Icons.arrow_back, size: 20),
              ),
              const SizedBox(width: 4),
              Text(
                switch (_activePanel) {
                  'color' => 'Цветокоррекция',
                  'filters' => 'Фильтры',
                  'transitions' => 'Переходы',
                  'keyframes' => 'Ключевые кадры',
                  'masks' => 'Маски',
                  'text' => 'Текст и субтитры',
                  'stickers' => 'Стикеры',
                  'speed' => 'Скорость клипа',
                  'volume' => 'Громкость и музыка',
                  _ => 'Эффекты',
                },
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (_activePanel == 'color' || _activePanel == 'filters')
                TextButton(
                  onPressed: () => _update(
                    _project.copyWith(color: const ColorSettings()),
                  ),
                  child: const Text('Сбросить', style: TextStyle(color: QCut.dim)),
                ),
              TextButton(
                onPressed: () => setState(() => _activePanel = null),
                child: const Text('Готово'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          switch (_activePanel) {
            'color' => _buildColorPanel(),
            'filters' => _buildFiltersPanel(),
            'transitions' => _buildTransitionsPanel(),
            'keyframes' => _buildKeyframesPanel(),
            'masks' => _buildMasksPanel(),
            'speed' => _buildSpeedPanel(),
            'volume' => _buildVolumePanel(),
            'text' => _buildTextPanel(),
            'stickers' => _buildStickersPanel(),
            _ => _buildEffectsPanel(),
          },
        ],
      ),
    );
  }

  Widget _buildColorPanel() {
    final tabs = ['Основные', 'Кривые', 'HSL', 'Колёса'];
    final c = _project.color;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: InkWell(
                    onTap: () => setState(() => _colorTab = i),
                    borderRadius: QCut.radiusSm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _colorTab == i ? QCut.accent : QCut.raised,
                        borderRadius: QCut.radiusSm,
                      ),
                      child: Text(
                        tabs[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _colorTab == i ? QCut.onAccent : QCut.dim,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _SliderRow(
          'Экспозиция',
          c.exposure,
          -2,
          2,
          (v) => _update(_project.copyWith(color: c.copyWith(exposure: v)), history: false),
          isFloat: true,
        ),
        _SliderRow(
          'Контраст',
          c.contrast,
          -50,
          50,
          (v) => _update(_project.copyWith(color: c.copyWith(contrast: v)), history: false),
        ),
        _SliderRow(
          'Насыщенность',
          c.saturation,
          -50,
          50,
          (v) => _update(_project.copyWith(color: c.copyWith(saturation: v)), history: false),
        ),
        _SliderRow(
          'Температура',
          c.temperature,
          -50,
          50,
          (v) => _update(_project.copyWith(color: c.copyWith(temperature: v)), history: false),
        ),
        _SliderRow(
          'Оттенок',
          c.tint,
          -50,
          50,
          (v) => _update(_project.copyWith(color: c.copyWith(tint: v)), history: false),
        ),
      ],
    );
  }

  Widget _buildFiltersPanel() {
    final filters = [
      ('Оригинал', const [Color(0xFF3A3A4A), Color(0xFF1F1F2B)]),
      ('Кино', const [Color(0xFF6D28D9), Color(0xFF1E1B4B)]),
      ('Пейзаж', const [Color(0xFF0EA5E9), Color(0xFF065F46)]),
      ('Ночь', const [Color(0xFF312E81), Color(0xFF0F172A)]),
      ('Аниме', const [Color(0xFFEC4899), Color(0xFF6366F1)]),
      ('Ч/Б', const [Color(0xFF9CA3AF), Color(0xFF111827)]),
      ('Винтаж', const [Color(0xFFD97706), Color(0xFF451A03)]),
    ];
    final c = _project.color;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (name, colors) = filters[i];
              final selected = c.filter == name;
              return GestureDetector(
                onTap: () => _update(
                  _project.copyWith(color: c.copyWith(filter: name)),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors),
                        borderRadius: QCut.radiusSm,
                        border: Border.all(
                          color: selected ? QCut.accent : QCut.line,
                          width: selected ? 2 : 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 11,
                        color: selected ? QCut.accentSoft : QCut.dim,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        _SliderRow(
          'Интенсивность',
          c.filterIntensity,
          0,
          100,
          (v) => _update(_project.copyWith(color: c.copyWith(filterIntensity: v)), history: false),
        ),
      ],
    );
  }

  Widget _buildTransitionsPanel() {
    final items = ['Нет', 'Растворение', 'Сдвиг', 'Зум', 'Размытие', 'Свет', 'Вытеснение'];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in items)
              ChoiceChip(
                label: Text(item),
                selected: _project.transition == item,
                onSelected: (_) => _update(_project.copyWith(transition: item)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        _SliderRow(
          'Длительность (с)',
          _project.transitionDuration,
          0.1,
          2.0,
          (v) => _update(_project.copyWith(transitionDuration: v), history: false),
          isFloat: true,
        ),
      ],
    );
  }

  Widget _buildEffectsPanel() {
    final tabs = ['Ввод', 'Вывод', 'Комбо'];
    final items = ['Нет', 'Затемнение', 'Свечение', 'Глитч', 'Размытие', 'Раскачивание', 'Ретро VHS'];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text(tabs[i])),
                    selected: _effectTab == i,
                    onSelected: (_) => setState(() => _effectTab = i),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in items)
              ChoiceChip(
                label: Text(item),
                selected: _project.effect == item,
                onSelected: (_) => _update(_project.copyWith(effect: item)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSpeedPanel() {
    final clip = _selectedClip;
    if (clip == null) return const Text('Выберите клип');
    final speeds = [0.25, 0.5, 1.0, 1.5, 2.0];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final s in speeds)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Center(child: Text('${s}x')),
                    selected: (clip.speed - s).abs() < 0.05,
                    onSelected: (_) => _replace(clip, [clip.copyWith(speed: s)]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Длительность клипа: ${formatTime(clip.durationMs, tenths: true)}',
          style: QCut.mono,
        ),
      ],
    );
  }

  Future<void> _pickMusicFromMedia() async {
    _pause();
    try {
      final picked = await _picker.pickVideo(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      final saved = await widget.storage.keep(picked);
      _update(_project.copyWith(musicFile: saved, musicName: picked.name));
      _message('Аудиодорожка «${picked.name}» добавлена для микширования при экспорте');
    } catch (_) {
      _message('Не удалось выбрать медиафайл для музыки.');
    }
  }

  Widget _buildVolumePanel() {
    final clip = _selectedClip;
    if (clip == null) return const Text('Выберите клип');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SliderRow(
          'Громкость %',
          clip.volume * 100,
          0,
          100,
          (v) => _replace(clip, [clip.copyWith(volume: v / 100.0)]),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _replace(clip, [clip.copyWith(volume: 0.0)]),
                icon: const Icon(Icons.volume_off, size: 17),
                label: const Text('Без звука'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _replace(clip, [clip.copyWith(volume: 1.0)]),
                icon: const Icon(Icons.volume_up, size: 17),
                label: const Text('100%'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _pickMusicFromMedia,
                icon: const Icon(Icons.music_note, size: 17),
                label: Text(
                  _project.musicName == null
                      ? 'Музыка'
                      : _project.musicName!,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_project.musicFile != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Убрать музыку',
                  onPressed: () => _update(_project.copyWith(clearMusic: true)),
                  icon: const Icon(Icons.close, size: 18, color: QCut.dim),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTextPanel() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _addTextDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить текст'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openAiTools(category: 'Текст'),
                icon: const Icon(Icons.closed_caption, size: 18),
                label: const Text('Автосубтитры'),
              ),
            ),
          ],
        ),
        if (_project.texts.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _project.texts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final t = _project.texts[i];
                return Chip(
                  label: Text(
                    t.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () {
                    final next = _project.texts.toList()..removeAt(i);
                    _update(_project.copyWith(texts: next));
                  },
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStickersPanel() {
    const stickers = ['🔥', '✨', '❤️', '🎬', '🚀', '💥', '👑', '😎', '⚡', '🎵', '💯', '👀'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final emoji in stickers)
          InkWell(
            onTap: () {
              final start = _playhead;
              final end = math.min(math.max(3000, _project.durationMs), start + 3000);
              final item = TextOverlayItem(
                id: widget.storage.newId(),
                text: emoji,
                startMs: start,
                endMs: math.max(start + 1000, end),
                fontSize: 40,
                animation: 'Появление',
              );
              _update(_project.copyWith(texts: [..._project.texts, item]));
            },
            borderRadius: QCut.radiusSm,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: QCut.raised,
                borderRadius: QCut.radiusSm,
                border: Border.all(color: QCut.line),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 24)),
            ),
          ),
      ],
    );
  }

  Widget _buildKeyframesPanel() {
    final anims = ['Нет', 'Приближение', 'Отдаление', 'Панорама', 'Пульс'];
    final curves = ['Линейно', 'Плавный старт', 'Плавный стоп', 'S-кривая', 'Пружина'];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final a in anims) ...[
                ChoiceChip(
                  label: Text(a, style: const TextStyle(fontSize: 12)),
                  selected: _project.keyframeAnim == a,
                  onSelected: (_) => _update(_project.copyWith(keyframeAnim: a)),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 54,
          width: double.infinity,
          child: CustomPaint(painter: _CurvePainter(_selectedCurve)),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < curves.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () => setState(() => _selectedCurve = i),
                    borderRadius: QCut.radiusSm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _selectedCurve == i ? QCut.accent.withValues(alpha: 0.25) : QCut.raised,
                        borderRadius: QCut.radiusSm,
                        border: Border.all(
                          color: _selectedCurve == i ? QCut.accent : QCut.line,
                        ),
                      ),
                      child: Text(
                        curves[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildMasksPanel() {
    final masks = [
      ('Нет', Icons.block),
      ('Линейная', Icons.horizontal_rule),
      ('Круг', Icons.circle_outlined),
      ('Прямоуг.', Icons.crop_square),
      ('Перо', Icons.draw_outlined),
    ];
    return Row(
      children: [
        for (final (name, icon) in masks)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: QCard(
                padding: const EdgeInsets.symmetric(vertical: 10),
                borderColor: _project.mask == name ? QCut.accent : QCut.line,
                color: _project.mask == name ? QCut.accent.withValues(alpha: 0.16) : QCut.raised,
                onTap: () => _update(_project.copyWith(mask: name)),
                child: Column(
                  children: [
                    Icon(icon, size: 20, color: _project.mask == name ? QCut.accentSoft : QCut.ink),
                    const SizedBox(height: 4),
                    Text(name, style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _preview() {
    final index = _indexAt(_playhead);
    final clip = index >= 0 ? _project.clips[index] : null;
    final player = _player;
    Widget content;
    if (_hiddenTracks.contains('video')) {
      content = const Center(
        child: Text('Видео-дорожка скрыта', style: TextStyle(color: QCut.dim)),
      );
    } else if (clip?.isImage ?? false) {
      content = Image.file(
        widget.storage.media(clip!.file),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Center(child: Text('Фото недоступно')),
      );
    } else if (player != null && player.value.isInitialized) {
      content = Center(
        child: AspectRatio(
          aspectRatio: player.value.aspectRatio,
          child: VideoPlayer(player),
        ),
      );
    } else if (_loading || _importing) {
      content = const Center(
        child: SizedBox.square(
          dimension: 23,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (clip == null) {
      content = Center(
        child: TextButton.icon(
          onPressed: _import,
          icon: const Icon(Icons.add_photo_alternate_outlined, color: QCut.accentSoft),
          label: const Text('Добавить медиа', style: TextStyle(color: QCut.ink)),
        ),
      );
    } else {
      content = const Center(
        child: Text(
          'Предпросмотр недоступен',
          style: TextStyle(color: QCut.dim),
        ),
      );
    }

    // Применяем цветокоррекцию, фильтры и эффекты в реальном времени!
    final fxVisible = !_hiddenTracks.contains('fx');
    if (fxVisible && clip != null) {
      if (!_project.color.isNeutral) {
        content = ColorFiltered(
          colorFilter: ColorFilter.matrix(buildColorMatrix(_project.color)),
          child: content,
        );
      }

      if (_project.effect == 'Размытие') {
        content = ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: content,
        );
      } else if (_project.effect == 'Затемнение') {
        content = ColorFiltered(
          colorFilter: ColorFilter.mode(
            Colors.black.withValues(alpha: 0.35),
            BlendMode.darken,
          ),
          child: content,
        );
      } else if (_project.effect == 'Раскачивание') {
        final angle = math.sin(_playhead * 0.012) * 0.035;
        content = Transform.rotate(angle: angle, child: content);
      } else if (_project.effect == 'Глитч' ||
          _project.effect == 'Ретро VHS' ||
          _project.effect == 'Свечение') {
        final program = _fxProgram;
        final mode = _project.effect == 'Глитч'
            ? 1.0
            : _project.effect == 'Ретро VHS'
            ? 2.0
            : 3.0;
        if (program != null) {
          content = AnimatedSampler(
            (ui.Image image, Size size, Canvas canvas) {
              final shader = program.fragmentShader()
                ..setFloat(0, size.width)
                ..setFloat(1, size.height)
                ..setFloat(2, _playhead / 1000.0)
                ..setFloat(3, mode)
                ..setImageSampler(0, image);
              canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
            },
            child: content,
          );
        } else {
          content = ColorFiltered(
            colorFilter: ColorFilter.mode(
              (_project.effect == 'Свечение'
                      ? QCut.accent
                      : const Color(0xFF9333EA))
                  .withValues(alpha: 0.18),
              BlendMode.screen,
            ),
            child: content,
          );
        }
      }

      // Живой переход на стыке клипов (в пределах transitionDuration)
      if (_project.transition != 'Нет' && _project.clips.length > 1 && index >= 0) {
        final transMs = (_project.transitionDuration * 1000).round();
        final clipStart = _startOf(index);
        final clipEnd = clipStart + clip.durationMs;
        double? t;
        if (index > 0 && _playhead - clipStart < transMs) {
          t = ((_playhead - clipStart) / math.max(1, transMs)).clamp(0.0, 1.0);
        } else if (index + 1 < _project.clips.length && clipEnd - _playhead < transMs) {
          t = ((clipEnd - _playhead) / math.max(1, transMs)).clamp(0.0, 1.0);
        }
        if (t != null) {
          if (_project.transition == 'Зум') {
            content = Transform.scale(scale: 0.85 + 0.15 * t, child: content);
          } else if (_project.transition == 'Сдвиг') {
            content = Transform.translate(
              offset: Offset((1 - t) * 40, 0),
              child: content,
            );
          } else if (_project.transition == 'Размытие') {
            content = ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: (1 - t) * 6,
                sigmaY: (1 - t) * 6,
              ),
              child: content,
            );
          } else {
            content = Opacity(opacity: t.clamp(0.15, 1.0), child: content);
          }
        }
      }

      // Применяем маску, если выбрана
      if (_project.mask == 'Круг') {
        content = ClipOval(child: content);
      } else if (_project.mask == 'Прямоуг.') {
        content = ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: content,
        );
      }
    }

    // Активные текстовые титры и субтитры на текущий момент времени
    final activeTexts = _hiddenTracks.contains('text')
        ? const <TextOverlayItem>[]
        : _project.texts
            .where((t) => _playhead >= t.startMs && _playhead <= t.endMs)
            .toList();

    return ColoredBox(
      color: QCut.stage,
      child: Stack(
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              final width = math.min(
                bounds.maxWidth,
                bounds.maxHeight * _project.format.ratio,
              );
              return Center(
                child: Container(
                  width: width,
                  height: width / _project.format.ratio,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    border: Border.all(color: QCut.line.withValues(alpha: 0.6)),
                  ),
                  child: GestureDetector(
                    onDoubleTap: clip == null
                        ? null
                        : () => _replace(
                            clip,
                            [clip.copyWith(offsetX: 0, offsetY: 0, scale: 1.0)],
                          ),
                    onScaleStart: clip == null
                        ? null
                        : (details) {
                            _gestureBaseOffset =
                                Offset(clip.offsetX, clip.offsetY);
                            _gestureBaseScale = clip.scale;
                            _gestureFocalStart = details.focalPoint;
                          },
                    onScaleUpdate: clip == null
                        ? null
                        : (details) {
                            final delta =
                                details.focalPoint - _gestureFocalStart;
                            final nextScale = (_gestureBaseScale * details.scale)
                                .clamp(0.35, 4.0);
                            final nextOffset = _gestureBaseOffset + delta;
                            final idx = _project.clips.indexOf(clip);
                            if (idx < 0) return;
                            final updated = _project.clips.toList()
                              ..[idx] = clip.copyWith(
                                offsetX: nextOffset.dx,
                                offsetY: nextOffset.dy,
                                scale: nextScale,
                              );
                            _update(
                              _project.copyWith(clips: updated),
                              history: false,
                            );
                          },
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (clip != null)
                            Builder(
                              builder: (context) {
                                var kScale = 1.0;
                                var kDx = 0.0;
                                if (_project.keyframeAnim != 'Нет' && index >= 0) {
                                  final raw = ((_playhead - _startOf(index)) /
                                          math.max(1, clip.durationMs))
                                      .clamp(0.0, 1.0);
                                  final eased = switch (_selectedCurve) {
                                    1 => Curves.easeIn.transform(raw),
                                    2 => Curves.easeOut.transform(raw),
                                    3 => Curves.easeInOut.transform(raw),
                                    4 => Curves.elasticOut.transform(raw).clamp(0.0, 1.15),
                                    _ => raw,
                                  };
                                  switch (_project.keyframeAnim) {
                                    case 'Приближение':
                                      kScale = 1.0 + 0.35 * eased;
                                    case 'Отдаление':
                                      kScale = 1.35 - 0.35 * eased;
                                    case 'Панорама':
                                      kScale = 1.15;
                                      kDx = (eased - 0.5) * 44;
                                    case 'Пульс':
                                      kScale = 1.0 + 0.14 * math.sin(eased * math.pi * 4).abs();
                                  }
                                }
                                return Transform.translate(
                                  offset: Offset(clip.offsetX + kDx, clip.offsetY),
                                  child: Transform.scale(
                                    scale: clip.scale * kScale,
                                    child: content,
                                  ),
                                );
                              },
                            )
                          else
                            content,
                          for (final t in activeTexts)
                            Positioned(
                              left: 16 + t.offsetX,
                              right: 16 - t.offsetX,
                              bottom: 20 - t.offsetY,
                              child: GestureDetector(
                                onPanUpdate: (d) {
                                  final idx = _project.texts.indexOf(t);
                                  if (idx < 0) return;
                                  final list = _project.texts.toList()
                                    ..[idx] = t.copyWith(
                                      offsetX: t.offsetX + d.delta.dx,
                                      offsetY: t.offsetY + d.delta.dy,
                                    );
                                  _update(
                                    _project.copyWith(texts: list),
                                    history: false,
                                  );
                                },
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: _buildAnimatedOverlayText(t),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (!_fullscreen)
            Positioned(
              left: 8,
              top: 0,
              bottom: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  decoration: BoxDecoration(
                    color: QCut.surface.withValues(alpha: 0.85),
                    borderRadius: QCut.radius,
                    border: Border.all(color: QCut.line),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MiniPreviewBtn(Icons.title, 'Текст', () => _togglePanel('text')),
                      _MiniPreviewBtn(Icons.subtitles_outlined, 'Субтитры (ИИ)', () => _openAiTools(category: 'Текст')),
                      _MiniPreviewBtn(Icons.auto_fix_high, 'Эффекты', () => _togglePanel('effects')),
                      _MiniPreviewBtn(Icons.palette_outlined, 'Цвет', () => _togglePanel('color')),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _workspace() => Column(
    children: [
      const Divider(height: 1),
      ColoredBox(
        color: QCut.surface,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Предпросмотр',
              icon: Icon(
                _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                size: 20,
              ),
              onPressed: () => setState(() => _fullscreen = !_fullscreen),
            ),
            Expanded(
              child: Text(
                '${formatTime(_playhead, tenths: true)} / ${formatTime(_project.durationMs)}',
                overflow: TextOverflow.ellipsis,
                style: QCut.mono,
              ),
            ),
            IconButton(
              tooltip: 'В начало',
              onPressed: _project.clips.isEmpty ? null : () => unawaited(_seek(0)),
              icon: const Icon(Icons.fast_rewind, size: 20),
            ),
            IconButton(
              tooltip: _playing ? 'Пауза' : 'Воспроизвести',
              onPressed: _project.clips.isEmpty
                  ? null
                  : () {
                      if (_playing) {
                        _pause();
                      } else {
                        unawaited(
                          _seek(
                            _playhead >= _project.durationMs ? 0 : _playhead,
                            play: true,
                          ),
                        );
                      }
                    },
              icon: Icon(
                _playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
                size: 28,
                color: QCut.ink,
              ),
            ),
            IconButton(
              tooltip: 'В конец',
              onPressed: _project.clips.isEmpty
                  ? null
                  : () => unawaited(_seek(_project.durationMs)),
              icon: const Icon(Icons.fast_forward, size: 20),
            ),
            if (!_fullscreen) ...[
              IconButton(
                tooltip: 'Отменить',
                onPressed: _undo.isEmpty ? null : () => _restore(_undo, _redo),
                icon: const Icon(Icons.undo, size: 19),
              ),
              IconButton(
                tooltip: 'Повторить',
                onPressed: _redo.isEmpty ? null : () => _restore(_redo, _undo),
                icon: const Icon(Icons.redo, size: 19),
              ),
            ],
          ],
        ),
      ),
      if (!_fullscreen) Expanded(child: _timeline()),
    ],
  );

  Widget _timeline() => LayoutBuilder(
    builder: (context, box) {
      const headerWidth = 54.0;
      final trackAreaLeft = headerWidth;
      final playheadX = trackAreaLeft + (box.maxWidth - trackAreaLeft) * .35;
      final origin = playheadX - _playhead * _zoom / 1000;

      var start = 0;
      final tiles = <Widget>[];
      for (var clipIndex = 0; clipIndex < _project.clips.length; clipIndex++) {
        final clip = _project.clips[clipIndex];
        final offset = start;
        final left = origin + start * _zoom / 1000;
        final width = math.max(24.0, clip.durationMs * _zoom / 1000);
        start += clip.durationMs;
        if (left + width <= trackAreaLeft || left >= box.maxWidth) continue;
        final isSelected = clip.id == _selected;
        final locked = _lockedTracks.contains('video');
        tiles.add(
          Positioned(
            left: left,
            top: 28,
            width: width,
            height: 46,
            child: GestureDetector(
              onTap: () {
                setState(() => _selected = clip.id);
                unawaited(_seek(offset));
              },
              onLongPressStart: locked
                  ? null
                  : (_) {
                      setState(() => _selected = clip.id);
                      _reorderAccumDx = 0;
                    },
              onLongPressMoveUpdate: locked
                  ? null
                  : (details) {
                      _reorderAccumDx += details.offsetFromOrigin.dx - _reorderAccumDx;
                      final idx = _project.clips.indexOf(clip);
                      if (idx < 0) return;
                      if (details.offsetFromOrigin.dx > 44 &&
                          idx + 1 < _project.clips.length) {
                        final list = _project.clips.toList();
                        final tmp = list[idx];
                        list[idx] = list[idx + 1];
                        list[idx + 1] = tmp;
                        _update(_project.copyWith(clips: list));
                      } else if (details.offsetFromOrigin.dx < -44 && idx > 0) {
                        final list = _project.clips.toList();
                        final tmp = list[idx];
                        list[idx] = list[idx - 1];
                        list[idx - 1] = tmp;
                        _update(_project.copyWith(clips: list));
                      }
                    },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: QCut.raised,
                  borderRadius: QCut.radiusSm,
                  border: Border.all(
                    color: isSelected ? Colors.white : QCut.line,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: QCut.radiusSm,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (clip.isImage)
                        Image.file(
                          widget.storage.media(clip.file),
                          fit: BoxFit.cover,
                        )
                      else if (_clipThumbs[clip.id]?.isNotEmpty ?? false)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final thumb in _clipThumbs[clip.id]!)
                              Expanded(
                                child: Image.file(
                                  File(thumb),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const SizedBox(),
                                ),
                              ),
                          ],
                        ),
                      Positioned(
                        bottom: 1,
                        left: isSelected ? 14 : 3,
                        right: isSelected ? 14 : 3,
                        child: ColoredBox(
                          color: QCut.stage.withValues(alpha: .72),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            child: Text(
                              clip.speed == 1.0
                                  ? clip.name
                                  : '${clip.speed}x · ${clip.name}',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                        ),
                      ),
                      if (isSelected && !locked) ...[
                        // Левая белая ручка CapCut (изменение inMs от 0 до outMs - 200)
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: 14,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (d) {
                              final deltaMs = (d.delta.dx * 1000 / _zoom * clip.speed).round();
                              final nextIn = (clip.inMs + deltaMs).clamp(0, clip.outMs - 200);
                              final idx = _project.clips.indexOf(clip);
                              if (idx < 0 || nextIn == clip.inMs) return;
                              final list = _project.clips.toList()
                                ..[idx] = clip.copyWith(inMs: nextIn);
                              _update(_project.copyWith(clips: list), history: false);
                            },
                            child: Container(
                              color: Colors.white,
                              alignment: Alignment.center,
                              child: Container(
                                width: 2,
                                height: 16,
                                color: QCut.stage,
                              ),
                            ),
                          ),
                        ),
                        // Правая белая ручка CapCut (изменение outMs от inMs + 200 до sourceMs)
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: 14,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (d) {
                              final deltaMs = (d.delta.dx * 1000 / _zoom * clip.speed).round();
                              final nextOut = (clip.outMs + deltaMs)
                                  .clamp(clip.inMs + 200, clip.sourceMs);
                              final idx = _project.clips.indexOf(clip);
                              if (idx < 0 || nextOut == clip.outMs) return;
                              final list = _project.clips.toList()
                                ..[idx] = clip.copyWith(outMs: nextOut);
                              _update(_project.copyWith(clips: list), history: false);
                            },
                            child: Container(
                              color: Colors.white,
                              alignment: Alignment.center,
                              child: Container(
                                width: 2,
                                height: 16,
                                color: QCut.stage,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }

      final end = origin + _project.durationMs * _zoom / 1000;
      final total = _project.durationMs;
      final firstTick = math.max(0, ((trackAreaLeft - origin) / _zoom).floor());
      final lastTick = math.min(
        (total / 1000).ceil() + 3,
        ((box.maxWidth - origin) / _zoom).ceil(),
      );

      final textSummary = _project.texts.isEmpty
          ? 'Т  Нажмите, чтобы добавить текст или субтитры'
          : 'Т  ${_project.texts.map((t) => t.text).join(' · ')}';
      final fxSummary = _project.effect != 'Нет'
          ? '✦  Эффект: ${_project.effect}'
          : _project.color.filter != 'Оригинал'
          ? '✦  Фильтр: ${_project.color.filter}'
          : '✦  Эффекты и фильтры';

      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _pause(),
        onHorizontalDragUpdate: total == 0
            ? null
            : (event) => setState(
                () => _playhead = (_playhead - event.delta.dx * 1000 / _zoom)
                    .round()
                    .clamp(0, total)
                    .toInt(),
              ),
        onHorizontalDragEnd: total == 0
            ? null
            : (_) => unawaited(_seek(_playhead)),
        child: ColoredBox(
          color: QCut.canvas,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              for (var tick = firstTick; tick <= lastTick; tick++)
                Positioned(
                  left: origin + tick * _zoom,
                  top: 4,
                  child: Text(formatTime(tick * 1000), style: QCut.mono),
                ),
              const Positioned(
                top: 24,
                left: 0,
                right: 0,
                child: Divider(height: 1),
              ),
              ...tiles,
              if (end > trackAreaLeft - 40 && end < box.maxWidth)
                Positioned(
                  left: math.max(trackAreaLeft + 6, end + 6),
                  top: 31,
                  child: InkWell(
                    onTap: _importing ? null : _import,
                    borderRadius: QCut.radiusSm,
                    child: Container(
                      width: 36,
                      height: 38,
                      decoration: BoxDecoration(
                        color: QCut.raised,
                        borderRadius: QCut.radiusSm,
                        border: Border.all(color: QCut.line),
                      ),
                      child: const Icon(Icons.add, size: 20, color: QCut.ink),
                    ),
                  ),
                ),
              Positioned(
                top: 80,
                left: trackAreaLeft + 6,
                right: 24,
                height: 28,
                child: GestureDetector(
                  onTap: () => _togglePanel('text'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: QCut.textTrack.withValues(alpha: 0.45),
                      borderRadius: QCut.radiusSm,
                      border: Border.all(color: QCut.textTrack),
                    ),
                    child: Text(
                      textSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: QCut.ink),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 114,
                left: trackAreaLeft + 6,
                right: 48,
                height: 26,
                child: GestureDetector(
                  onTap: () => _togglePanel('filters'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: QCut.fxTrack.withValues(alpha: 0.28),
                      borderRadius: QCut.radiusSm,
                      border: Border.all(color: QCut.fxTrack.withValues(alpha: 0.7)),
                    ),
                    child: Text(
                      fxSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: QCut.accentSoft),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 146,
                left: trackAreaLeft + 6,
                right: 16,
                height: 30,
                child: GestureDetector(
                  onTap: () => _togglePanel('volume'),
                  child: Container(
                    decoration: BoxDecoration(
                      color: QCut.audioTrack.withValues(alpha: 0.22),
                      borderRadius: QCut.radiusSm,
                      border: Border.all(color: QCut.audioTrack.withValues(alpha: 0.65)),
                    ),
                    child: CustomPaint(
                      painter: _MiniAudioWavePainter(_realAudioWave),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 24,
                bottom: 0,
                width: headerWidth,
                child: ColoredBox(
                  color: QCut.surface,
                  child: Column(
                    children: [
                      _trackHeader('video', Icons.videocam_outlined, 52),
                      _trackHeader('text', Icons.title, 34),
                      _trackHeader('fx', Icons.auto_fix_high, 32),
                      _trackHeader('audio', Icons.music_note_outlined, 36),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: playheadX,
                top: 18,
                bottom: 0,
                child: IgnorePointer(
                  child: Column(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(child: Container(width: 1.5, color: Colors.white)),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: 2,
                right: 4,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Уменьшить масштаб',
                      visualDensity: VisualDensity.compact,
                      onPressed: _zoom <= 30
                          ? null
                          : () => setState(
                              () => _zoom = math.max(30.0, _zoom / 1.5),
                            ),
                      icon: const Icon(Icons.zoom_out, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Увеличить масштаб',
                      visualDensity: VisualDensity.compact,
                      onPressed: _zoom >= 220
                          ? null
                          : () => setState(
                              () => _zoom = math.min(220.0, _zoom * 1.5),
                            ),
                      icon: const Icon(Icons.zoom_in, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _trackHeader(String id, IconData icon, double height) {
    final hidden = _hiddenTracks.contains(id);
    final locked = _lockedTracks.contains(id);
    return SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: () {
              setState(() {
                hidden ? _hiddenTracks.remove(id) : _hiddenTracks.add(id);
              });
              if (id == 'audio' && _selectedClip != null) {
                unawaited(_applyPlayerSettings(_selectedClip!));
              }
            },
            child: Icon(
              hidden ? Icons.visibility_off : Icons.visibility,
              size: 14,
              color: hidden ? QCut.dim.withValues(alpha: 0.4) : QCut.dim,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => setState(() {
              locked ? _lockedTracks.remove(id) : _lockedTracks.add(id);
            }),
            child: Icon(
              locked ? Icons.lock : icon,
              size: 14,
              color: locked ? QCut.accentSoft : QCut.dim,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedOverlayText(TextOverlayItem t) {
    final displayText = t.fontFamily == 'Заглавный' ? t.text.toUpperCase() : t.text;
    final style = TextStyle(
      color: Color(t.colorValue),
      fontSize: t.isSubtitle ? 14 : t.fontSize,
      fontWeight: t.fontFamily == 'Жирный' ? FontWeight.w900 : FontWeight.w700,
      fontFamily: t.fontFamily == 'Моно' ? 'monospace' : null,
      shadows: t.animation == 'Неон'
          ? [
              Shadow(color: QCut.accent, blurRadius: 12),
              Shadow(color: Color(t.colorValue), blurRadius: 6),
            ]
          : null,
    );

    if (t.animation == 'Печатная машинка') {
      return DefaultTextStyle(
        style: style,
        child: AnimatedTextKit(
          key: ValueKey('tw-${t.id}-${t.text}'),
          isRepeatingAnimation: false,
          animatedTexts: [
            TypewriterAnimatedText(
              displayText,
              speed: const Duration(milliseconds: 55),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    if (t.animation == 'Волна') {
      return DefaultTextStyle(
        style: style,
        child: AnimatedTextKit(
          key: ValueKey('wave-${t.id}-${t.text}'),
          repeatForever: true,
          animatedTexts: [
            WavyAnimatedText(displayText, textAlign: TextAlign.center),
          ],
        ),
      );
    }
    final widgetText = Text(displayText, textAlign: TextAlign.center, style: style);
    if (t.animation == 'Появление') {
      return widgetText.animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.9, 0.9));
    }
    return widgetText;
  }
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, this.action);
  final IconData icon;
  final String label;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    final color = action == null ? QCut.dim.withValues(alpha: .42) : QCut.ink;
    return InkWell(
      onTap: action,
      borderRadius: QCut.radiusSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}

class _MiniPreviewBtn extends StatelessWidget {
  const _MiniPreviewBtn(this.icon, this.tooltip, this.onTap);
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
    onPressed: onTap,
    icon: Icon(icon, size: 17, color: QCut.ink),
  );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow(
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
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: QCut.dim),
            ),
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
            width: 44,
            child: Text(
              formatted,
              textAlign: TextAlign.right,
              style: QCut.mono,
            ),
          ),
        ],
      ),
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.preset);
  final int preset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      Paint()..color = QCut.canvas,
    );
    final grid = Paint()
      ..color = QCut.line
      ..strokeWidth = 0.7;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final path = Path()..moveTo(12, size.height - 12);
    final c1 = switch (preset) {
      1 => Offset(size.width * .45, size.height - 12),
      2 => Offset(size.width * .15, 14),
      3 => Offset(size.width * .5, size.height - 8),
      4 => Offset(size.width * .3, 6),
      _ => Offset(size.width * .33, size.height * .66),
    };
    final c2 = switch (preset) {
      1 => Offset(size.width * .75, 14),
      2 => Offset(size.width * .55, 14),
      3 => Offset(size.width * .5, 12),
      4 => Offset(size.width * .7, size.height * .4),
      _ => Offset(size.width * .66, size.height * .33),
    };
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, size.width - 12, 12);

    canvas.drawPath(
      path,
      Paint()
        ..color = QCut.accentSoft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    final dot = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(12, size.height - 12), 4, dot);
    canvas.drawCircle(Offset(size.width - 12, 12), 4, dot);
  }

  @override
  bool shouldRepaint(_CurvePainter oldDelegate) => oldDelegate.preset != preset;
}

class _MiniAudioWavePainter extends CustomPainter {
  _MiniAudioWavePainter(this.wave);
  final List<double>? wave;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = QCut.audioTrack
      ..strokeWidth = 1.6;
    final mid = size.height / 2;
    final data = wave;
    if (data != null && data.isNotEmpty) {
      final step = (size.width - 8) / data.length;
      for (var i = 0; i < data.length; i++) {
        final x = 4.0 + i * step;
        final h = math.max(2.0, data[i] * (size.height * 0.42));
        canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
      }
      return;
    }
    final rand = math.Random(42);
    for (var x = 4.0; x < size.width - 4; x += 3) {
      final h = 2 + rand.nextDouble() * (size.height * 0.36);
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
    }
  }

  @override
  bool shouldRepaint(_MiniAudioWavePainter oldDelegate) => oldDelegate.wave != wave;
}
