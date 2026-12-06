import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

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
  });

  final Project project;
  final Projects storage;
  final ValueChanged<Project> onChanged;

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
  Timer? _photoTimer;
  int _playhead = 0;
  int _loaded = -1;
  int _generation = 0;
  double _zoom = 68;
  bool _playing = false;
  bool _importing = false;
  bool _fullscreen = false;
  bool _loading = false;

  TimelineClip? get _selectedClip {
    for (final clip in _project.clips) {
      if (clip.id == _selected) return clip;
    }
    return null;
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
    if (_project.clips.isNotEmpty) unawaited(_seek(0));
  }

  @override
  void dispose() {
    _generation++;
    _photoTimer?.cancel();
    _player?.removeListener(_readPlayer);
    unawaited(_player?.dispose());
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
      setState(
        () => _playhead = _startOf(_loaded) + math.max(0, source - clip.inMs),
      );
    }
  }

  void _pause() {
    _photoTimer?.cancel();
    unawaited(_player?.pause());
    if (_playing && mounted) setState(() => _playing = false);
  }

  Future<void> _seek(int position, {bool play = false}) async {
    _photoTimer?.cancel();
    unawaited(_player?.pause());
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
      await player.seekTo(
        Duration(
          milliseconds: (clip.inMs + value - _startOf(index))
              .clamp(clip.inMs, clip.outMs - 1)
              .toInt(),
        ),
      );
    }
    if (!mounted || ticket != _generation || !play) return;
    if (clip.isImage) {
      final elapsed = Stopwatch()..start();
      final end = _startOf(index) + clip.durationMs;
      _photoTimer = Timer.periodic(const Duration(milliseconds: 35), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        final now = value + elapsed.elapsedMilliseconds;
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

  void _update(Project next, {bool history = true}) {
    if (history) {
      if (_undo.length == 32) _undo.removeAt(0);
      _undo.add(_project);
      _redo.clear();
    }
    final clipsChanged = !identical(next.clips, _project.clips);
    setState(() => _project = next);
    widget.onChanged(next);
    if (clipsChanged) {
      _loaded = -1;
      unawaited(_seek(_playhead));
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
    _selected = next.firstOrNull?.id;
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
                FilledButton(
                  onPressed:
                      range.end - range.start >= math.min(150, clip.sourceMs)
                      ? () => Navigator.pop(context, range)
                      : null,
                  child: const Text('Применить'),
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

  Future<void> _export() async {
    _pause();
    final settings = await Navigator.of(context).push<Project>(
      MaterialPageRoute(builder: (_) => ExportPage(project: _project)),
    );
    if (mounted && settings != null) _update(settings, history: false);
  }

  void _restore(List<Project> from, List<Project> to) {
    if (from.isEmpty) return;
    to.add(_project);
    final next = from.removeLast();
    _update(_project.copyWith(clips: next.clips), history: false);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedClip;
    final index = selected == null ? -1 : _project.clips.indexOf(selected);
    final splitAt = selected == null
        ? 0
        : selected.inMs + _playhead - _startOf(index);
    final canSplit =
        selected != null &&
        _core.canSplit(selected.inMs, selected.outMs, splitAt);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          _project.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _export,
            child: Text(
              _project.resolution,
              style: const TextStyle(color: QCut.ink),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(
              onPressed: _export,
              child: const Text('Экспорт'),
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
                                  ? 52
                                  : math.min(
                                      260.0,
                                      constraints.maxHeight * .42,
                                    ),
                              child: workspace,
                            ),
                          ],
                        ),
                ),
                if (!_fullscreen) ...[
                  const Divider(height: 1),
                  ColoredBox(
                    color: QCut.surface,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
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
                            !canSplit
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
                            Icons.delete_outline,
                            'Удалить клип',
                            selected == null
                                ? null
                                : () => _replace(selected, []),
                          ),
                          _Tool(
                            Icons.tune,
                            'Инструменты',
                            () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ToolsPage(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _preview() {
    final index = _indexAt(_playhead);
    final clip = index >= 0 ? _project.clips[index] : null;
    final player = _player;
    final Widget content;
    if (clip?.isImage ?? false) {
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
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Добавить медиа'),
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
    return ColoredBox(
      color: QCut.stage,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = math.min(
            bounds.maxWidth,
            bounds.maxHeight * _project.format.ratio,
          );
          return Center(
            child: SizedBox(
              width: width,
              height: width / _project.format.ratio,
              child: ColoredBox(color: Colors.black, child: content),
            ),
          );
        },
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
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            ),
            Expanded(
              child: Text(
                '${formatTime(_playhead, tenths: true)} / ${formatTime(_project.durationMs)}',
                overflow: TextOverflow.ellipsis,
                style: QCut.mono,
              ),
            ),
            if (!_fullscreen) ...[
              IconButton(
                tooltip: 'Отменить',
                onPressed: _undo.isEmpty ? null : () => _restore(_undo, _redo),
                icon: const Icon(Icons.undo, size: 20),
              ),
              IconButton(
                tooltip: 'Повторить',
                onPressed: _redo.isEmpty ? null : () => _restore(_redo, _undo),
                icon: const Icon(Icons.redo, size: 20),
              ),
            ],
            IconButton(
              tooltip: 'Предпросмотр',
              icon: Icon(
                _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
              onPressed: () => setState(() => _fullscreen = !_fullscreen),
            ),
          ],
        ),
      ),
      if (!_fullscreen) Expanded(child: _timeline()),
    ],
  );

  Widget _timeline() => LayoutBuilder(
    builder: (context, box) {
      final origin = box.maxWidth * .38 - _playhead * _zoom / 1000;
      var start = 0;
      final tiles = <Widget>[];
      for (final clip in _project.clips) {
        final offset = start;
        final left = origin + start * _zoom / 1000;
        final width = clip.durationMs * _zoom / 1000;
        start += clip.durationMs;
        if (left + width <= 0 || left >= box.maxWidth) continue;
        tiles.add(
          Positioned(
            left: left,
            top: 29,
            width: width,
            height: 57,
            child: GestureDetector(
              onTap: () {
                setState(() => _selected = clip.id);
                unawaited(_seek(offset));
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: QCut.raised,
                  borderRadius: QCut.radius,
                  border: Border.all(
                    color: clip.id == _selected ? QCut.accent : QCut.line,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: QCut.radius,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (clip.isImage)
                        Image.file(
                          widget.storage.media(clip.file),
                          fit: BoxFit.cover,
                        ),
                      Positioned(
                        bottom: 1,
                        left: 3,
                        right: 3,
                        child: ColoredBox(
                          color: clip.isImage
                              ? QCut.stage.withValues(alpha: .75)
                              : QCut.raised,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Text(
                              clip.name,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ),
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
      final firstTick = math.max(0, ((-origin / _zoom).floor()));
      final lastTick = math.min(
        (total / 1000).ceil() + 2,
        ((box.maxWidth - origin) / _zoom).ceil(),
      );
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
                  top: 3,
                  child: Text(formatTime(tick * 1000), style: QCut.mono),
                ),
              const Positioned(
                top: 25,
                left: 0,
                right: 0,
                child: Divider(height: 1),
              ),
              const Positioned(
                top: 94,
                left: 0,
                right: 0,
                height: 34,
                child: ColoredBox(
                  color: QCut.surface,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text(
                      'Видео',
                      style: TextStyle(color: QCut.dim, fontSize: 12),
                    ),
                  ),
                ),
              ),
              ...tiles,
              if (end > -40 && end < box.maxWidth)
                Positioned(
                  left: end + 4,
                  top: 33,
                  child: IconButton.filledTonal(
                    tooltip: 'Добавить клип',
                    onPressed: _importing ? null : _import,
                    icon: const Icon(Icons.add, size: 19),
                  ),
                ),
              Positioned(
                left: box.maxWidth * .38,
                top: 21,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(width: 1.5, color: QCut.accent),
                ),
              ),
              Positioned(
                bottom: 3,
                right: 5,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Уменьшить масштаб',
                      onPressed: _zoom <= 30
                          ? null
                          : () => setState(
                              () => _zoom = math.max(30.0, _zoom / 1.5),
                            ),
                      icon: const Icon(Icons.zoom_out, size: 19),
                    ),
                    IconButton(
                      tooltip: 'Увеличить масштаб',
                      onPressed: _zoom >= 220
                          ? null
                          : () => setState(
                              () => _zoom = math.min(220.0, _zoom * 1.5),
                            ),
                      icon: const Icon(Icons.zoom_in, size: 19),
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
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, this.action);
  final IconData icon;
  final String label;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    final color = action == null ? QCut.dim.withValues(alpha: .48) : QCut.ink;
    return InkWell(
      onTap: action,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}
