import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'projects.dart';
import 'theme.dart';

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.project, this.storage});
  final Project project;
  final Projects? storage;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late Project _settings = widget.project;
  int _fps = 60;
  String _bitratePreset = 'Высокий (рекомендуется)';
  bool _hdr = false;
  bool _alpha = false;
  bool _hwAccel = true;

  @override
  Widget build(BuildContext context) {
    final estimate = math.max(
      1.2,
      _settings.durationMs * (_settings.bitrate + .3) / 8000,
    );
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.pop(context, _settings)),
        title: const Text('Экспорт'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _settings),
            child: const Text('Готово'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            QCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 68,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
                      ),
                      borderRadius: QCut.radiusSm,
                    ),
                    child: const Icon(Icons.movie_outlined, color: QCut.accentSoft),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _settings.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${formatTime(_settings.durationMs)} · ~${estimate.toStringAsFixed(0)} МБ · ${_settings.format.label}',
                          style: QCut.mono,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const PanelTitle('Качество'),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final option in ['720p', '1080p', '2K', '4K'])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _SegmentBtn(
                        label: option,
                        selected: option == _settings.resolution,
                        onTap: () => setState(
                          () => _settings = _settings.copyWith(resolution: option),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const PanelTitle('Частота кадров'),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final fps in [24, 30, 60])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _SegmentBtn(
                        label: '$fps',
                        selected: fps == _fps,
                        onTap: () => setState(() => _fps = fps),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            PanelTitle(
              'Битрейт',
              trailing: Text('${_settings.bitrate} Мбит/с', style: QCut.mono),
            ),
            const SizedBox(height: 8),
            QCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _bitratePreset,
                  isExpanded: true,
                  dropdownColor: QCut.raised,
                  items: const [
                    DropdownMenuItem(
                      value: 'Высокий (рекомендуется)',
                      child: Text('Высокий (рекомендуется)'),
                    ),
                    DropdownMenuItem(
                      value: 'Средний',
                      child: Text('Средний'),
                    ),
                    DropdownMenuItem(
                      value: 'Максимум (4K)',
                      child: Text('Максимум (4K)'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _bitratePreset = value;
                      final target = switch (value) {
                        'Средний' => 12,
                        'Максимум (4K)' => 45,
                        _ => 24,
                      };
                      _settings = _settings.copyWith(bitrate: target);
                    });
                  },
                ),
              ),
            ),
            Slider(
              value: _settings.bitrate.toDouble(),
              min: 5,
              max: 100,
              onChanged: (value) => setState(
                () => _settings = _settings.copyWith(bitrate: value.round()),
              ),
            ),
            const SizedBox(height: 8),
            const PanelTitle('Видеокодек'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final option in ['H.264', 'HEVC'])
                  ChoiceChip(
                    label: Text(option),
                    selected: option == _settings.codec,
                    onSelected: (_) => setState(
                      () => _settings = _settings.copyWith(codec: option),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const PanelTitle('Дополнительно'),
            const SizedBox(height: 8),
            QCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  SwitchListTile(
                    value: _hdr,
                    title: const Text('HDR', style: TextStyle(fontSize: 14)),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _hdr = v),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    value: _alpha,
                    title: const Text(
                      'Сохранить прозрачность (альфа)',
                      style: TextStyle(fontSize: 14),
                    ),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _alpha = v),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    value: _hwAccel,
                    title: const Text(
                      'Аппаратное ускорение',
                      style: TextStyle(fontSize: 14),
                    ),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _hwAccel = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            GradientButton(
              icon: Icons.download_rounded,
              label: 'Экспортировать в MP4',
              onPressed: () {
                if (_settings.clips.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Добавьте хотя бы один клип для экспорта.'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ExportDemoPage(
                      project: _settings,
                      storage: widget.storage,
                      estimateMb: estimate,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentBtn extends StatelessWidget {
  const _SegmentBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: QCut.radiusSm,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? QCut.accent.withValues(alpha: 0.16) : QCut.surface,
          borderRadius: QCut.radiusSm,
          border: Border.all(
            color: selected ? QCut.accent : QCut.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? QCut.ink : QCut.dim,
          ),
        ),
      ),
    );
  }
}

class ExportDemoPage extends StatefulWidget {
  const ExportDemoPage({
    super.key,
    this.project,
    this.storage,
    this.estimateMb = 72,
  });

  final Project? project;
  final Projects? storage;
  final double estimateMb;

  @override
  State<ExportDemoPage> createState() => _ExportDemoPageState();
}

class _ExportDemoPageState extends State<ExportDemoPage> {
  static const _channel = MethodChannel('com.qcut.studio/export');
  Timer? _pollTimer;
  String _state = 'running'; // running, saving, done, error
  int _progress = 0;
  String? _error;
  String? _savedUri;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final project = widget.project;
    final storage = widget.storage;
    if (project == null || storage == null || project.clips.isEmpty) {
      setState(() {
        _state = 'error';
        _error = 'Нет клипов или хранилища для экспорта.';
      });
      return;
    }

    try {
      await _channel.invokeMethod('startExport', {
        'name': project.name,
        'resolution': project.resolution,
        'ratio': project.format.ratio,
        'codec': project.codec,
        'bitrate': project.bitrate,
        'musicPath': project.musicFile != null
            ? storage.media(project.musicFile!).path
            : null,
        'color': project.color.toJson(),
        'texts': project.texts.map((t) => t.toJson()).toList(),
        'clips': [
          for (final c in project.clips)
            {
              'path': storage.media(c.file).path,
              'isImage': c.isImage,
              'inMs': c.inMs,
              'outMs': c.outMs,
              'speed': c.speed,
              'volume': c.volume,
            },
        ],
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _state = 'error';
          _error = 'Не удалось запустить рендер: $e';
        });
      }
      return;
    }

    _pollTimer = Timer.periodic(const Duration(milliseconds: 160), (timer) async {
      try {
        final res = await _channel.invokeMapMethod<String, dynamic>('getProgress');
        if (!mounted || res == null) return;
        final state = res['state'] as String? ?? 'running';
        final progress = (res['progress'] as num?)?.toInt() ?? 0;
        final err = res['error'] as String?;
        final uri = res['uri'] as String?;
        setState(() {
          _state = state;
          _progress = progress;
          _error = err;
          _savedUri = uri;
        });
        if (state == 'done' || state == 'error') {
          timer.cancel();
        }
      } catch (_) {}
    });
  }

  Future<void> _cancelAndClose() async {
    _pollTimer?.cancel();
    if (_state == 'running' || _state == 'saving') {
      try {
        await _channel.invokeMethod('cancelExport');
      } catch (_) {}
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _share() async {
    if (_savedUri == null) return;
    try {
      await _channel.invokeMethod('shareUri', {'uri': _savedUri});
    } catch (_) {}
  }

  Future<void> _openVideo() async {
    if (_savedUri == null) return;
    try {
      await _channel.invokeMethod('openUri', {'uri': _savedUri});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final projectName = widget.project?.name ?? 'Мой монтаж';
    final resolution = widget.project?.resolution ?? '1080p';
    final done = _state == 'done';
    final failed = _state == 'error';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _cancelAndClose,
        ),
        title: Text(done ? 'Готово!' : failed ? 'Ошибка экспорта' : 'Рендеринг'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: done
                ? _ExportDoneContent(
                    projectName: projectName,
                    resolution: resolution,
                    estimateMb: widget.estimateMb,
                    onShare: _share,
                    onOpen: _openVideo,
                    onClose: () => Navigator.pop(context),
                  )
                : failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent, size: 56),
                      const SizedBox(height: 12),
                      const Text(
                        'Не удалось экспортировать видео',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _error ?? 'Неизвестная ошибка кодировщика.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: QCut.dim, fontSize: 13),
                      ),
                      const SizedBox(height: 18),
                      GradientButton(
                        label: 'Вернуться в настройки',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 196,
                        child: CustomPaint(
                          painter: _ProgressRing(_progress / 100.0),
                          child: Center(
                            child: Text(
                              '$_progress%',
                              style: const TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _state == 'saving'
                            ? 'Сохранение в галерею...'
                            : 'Рендеринг MP4...',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      QCard(
                        child: Column(
                          children: [
                            const _StepRow(
                              Icons.check,
                              'Подготовка проекта',
                              trailing: Icon(Icons.check, color: QCut.success, size: 18),
                            ),
                            const SizedBox(height: 10),
                            _StepRow(
                              Icons.schedule,
                              'Аппаратный рендер (Media3 / AVFoundation)',
                              trailing: Text('$_progress%', style: QCut.mono),
                            ),
                            const SizedBox(height: 10),
                            _StepRow(
                              Icons.save_alt,
                              'Сохранение в галерею',
                              trailing: Text(
                                _state == 'saving' ? 'Сохраняю...' : 'Ожидание',
                                style: QCut.mono,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: _cancelAndClose,
                        child: const Text('Отменить экспорт'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.icon, this.label, {required this.trailing});
  final IconData icon;
  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: QCut.dim),
      const SizedBox(width: 10),
      Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
      trailing,
    ],
  );
}

class _ExportDoneContent extends StatelessWidget {
  const _ExportDoneContent({
    required this.projectName,
    required this.resolution,
    required this.estimateMb,
    required this.onShare,
    required this.onOpen,
    required this.onClose,
  });

  final String projectName;
  final String resolution;
  final double estimateMb;
  final VoidCallback onShare;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: QCut.primaryGradient,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: QCut.accent.withValues(alpha: 0.4),
                blurRadius: 18,
              ),
            ],
          ),
          child: const Icon(Icons.check, color: Colors.white, size: 34),
        ),
        const SizedBox(height: 14),
        const Text(
          'Готово!',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Видео сохранено в вашу галерею (Movies/QCut).',
          textAlign: TextAlign.center,
          style: TextStyle(color: QCut.dim, fontSize: 13),
        ),
        const SizedBox(height: 16),
        QCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 50,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
                  ),
                  borderRadius: QCut.radiusSm,
                ),
                child: const Icon(Icons.play_circle_fill, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      projectName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$resolution · ~${estimateMb.toStringAsFixed(0)} МБ · MP4',
                      style: QCut.mono,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GradientButton(
          icon: Icons.play_circle_outline,
          label: 'Открыть видео',
          onPressed: onOpen,
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onShare,
            icon: const Icon(Icons.share_outlined),
            label: const Text('Поделиться видео'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onClose,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Вернуться в редактор'),
          ),
        ),
      ],
    );
  }
}

class _ProgressRing extends CustomPainter {
  _ProgressRing(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .42;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = QCut.surface
        ..style = PaintingStyle.fill,
    );

    canvas.drawOval(
      rect,
      Paint()
        ..color = QCut.line
        ..strokeWidth = 8
        ..style = PaintingStyle.stroke,
    );

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..shader = const SweepGradient(
          colors: [Color(0xFF6D28D9), Color(0xFFA78BFA)],
        ).createShader(rect)
        ..strokeWidth = 8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ProgressRing oldDelegate) =>
      oldDelegate.progress != progress;
}
