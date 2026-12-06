import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'projects.dart';
import 'theme.dart';

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.project});
  final Project project;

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
              label: 'Экспортировать',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ExportDemoPage(
                    projectName: _settings.name,
                    resolution: _settings.resolution,
                    estimateMb: estimate,
                  ),
                ),
              ),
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
    this.projectName = 'Мой монтаж',
    this.resolution = '1080p',
    this.estimateMb = 72,
  });

  final String projectName;
  final String resolution;
  final double estimateMb;

  @override
  State<ExportDemoPage> createState() => _ExportDemoPageState();
}

class _ExportDemoPageState extends State<ExportDemoPage>
    with TickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();
  late final AnimationController _demo =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _rotation.stop();
          }
        })
        ..forward();

  @override
  void dispose() {
    _demo.dispose();
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Рендеринг')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: AnimatedBuilder(
            animation: Listenable.merge([_rotation, _demo]),
            builder: (context, _) {
              final percent = (_demo.value * 100).round();
              final done = percent == 100;
              if (done) {
                return _ExportDoneContent(
                  projectName: widget.projectName,
                  resolution: widget.resolution,
                  estimateMb: widget.estimateMb,
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 196,
                    child: CustomPaint(
                      painter: _ProgressRing(
                        _rotation.value * math.pi * 2,
                        _demo.value,
                      ),
                      child: Center(
                        child: Text(
                          '$percent%',
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Рендеринг...',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Осталось ~${math.max(1, ((1 - _demo.value) * 12).round())} секунд',
                    style: const TextStyle(color: QCut.dim, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  QCard(
                    child: Column(
                      children: [
                        _StepRow(
                          Icons.check,
                          'Подготовка проекта',
                          trailing: const Icon(Icons.check, color: QCut.success, size: 18),
                        ),
                        const SizedBox(height: 10),
                        _StepRow(
                          Icons.schedule,
                          'Рендер видео',
                          trailing: Text('$percent%', style: QCut.mono),
                        ),
                        const SizedBox(height: 10),
                        const _StepRow(
                          Icons.save_alt,
                          'Сохранение файла',
                          trailing: Text('—', style: QCut.mono),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  QCard(
                    onTap: () => Navigator.pop(context),
                    child: const Row(
                      children: [
                        Icon(Icons.bolt, color: QCut.accentSoft),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Экспорт в фоне',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                'Можно продолжать работу в приложении',
                                style: TextStyle(color: QCut.dim, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: QCut.dim),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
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
  });

  final String projectName;
  final String resolution;
  final double estimateMb;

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
          'Видео успешно сохранено (демо-предпросмотр).',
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
                      '$resolution · ~${estimateMb.toStringAsFixed(0)} МБ',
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
          icon: Icons.share_outlined,
          label: 'Поделиться',
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.save_alt),
            label: const Text('Сохранить в галерею'),
          ),
        ),
      ],
    );
  }
}

class _ProgressRing extends CustomPainter {
  _ProgressRing(this.angle, this.progress);
  final double angle;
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
      oldDelegate.angle != angle || oldDelegate.progress != progress;
}
