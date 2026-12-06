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

  @override
  Widget build(BuildContext context) {
    final estimate = _settings.durationMs * (_settings.bitrate + .3) / 8000;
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
          padding: const EdgeInsets.all(17),
          children: [
            Text(
              _settings.name,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            ),
            const SizedBox(height: 4),
            Text(
              'MP4 · ${_settings.format.label} · ${formatTime(_settings.durationMs)}',
              style: QCut.mono,
            ),
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 13),
            const PanelTitle('Разрешение'),
            Wrap(
              spacing: 7,
              children: [
                for (final option in ['720p', '1080p', '2K', '4K'])
                  ChoiceChip(
                    label: Text(option),
                    selected: option == _settings.resolution,
                    onSelected: (_) => setState(
                      () => _settings = _settings.copyWith(resolution: option),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const PanelTitle('Видеокодек'),
            Wrap(
              spacing: 7,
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
            const SizedBox(height: 12),
            PanelTitle(
              'Битрейт',
              trailing: Text('${_settings.bitrate} Мбит/с', style: QCut.mono),
            ),
            Slider(
              value: _settings.bitrate.toDouble(),
              min: 5,
              max: 100,
              onChanged: (value) => setState(
                () => _settings = _settings.copyWith(bitrate: value.round()),
              ),
            ),
            Text(
              'Примерно ${estimate.toStringAsFixed(1)} МБ',
              style: const TextStyle(color: QCut.dim),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 17),
            const Text(
              'В этой сборке доступен предпросмотр экрана экспорта.',
              style: TextStyle(color: QCut.dim, fontSize: 13),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ExportDemoPage()),
              ),
              icon: const Icon(Icons.play_circle_outline, size: 19),
              label: const Text('Запустить демо экспорта'),
            ),
          ],
        ),
      ),
    );
  }
}

class ExportDemoPage extends StatefulWidget {
  const ExportDemoPage({super.key});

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
      AnimationController(vsync: this, duration: const Duration(seconds: 5))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _rotation.stop();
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
    appBar: AppBar(title: const Text('Демо экспорта')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: AnimatedBuilder(
          animation: Listenable.merge([_rotation, _demo]),
          builder: (context, _) {
            final percent = (_demo.value * 100).round();
            final done = percent == 100;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 213,
                  child: CustomPaint(
                    painter: _Sphere(
                      _rotation.value * math.pi * 2,
                      _demo.value,
                    ),
                    child: Center(
                      child: Text(
                        '$percent%',
                        style: const TextStyle(
                          fontSize: 31,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  done ? 'Демонстрация завершена' : 'Предпросмотр рендера',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(done ? 'Готово' : 'Закрыть'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Sphere extends CustomPainter {
  _Sphere(this.angle, this.progress);
  final double angle;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .39;
    final sphere = Rect.fromCircle(center: center, radius: radius);
    final glass = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-.32, -.38),
        colors: [QCut.raised, QCut.stage],
      ).createShader(sphere);
    canvas.drawCircle(center, radius, glass);
    canvas.save();
    canvas.clipPath(Path()..addOval(sphere));
    final front = Paint()
      ..color = QCut.accent.withValues(alpha: .64)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65;
    for (var index = 0; index < 12; index++) {
      final longitude = angle + index * math.pi / 6;
      final path = Path();
      for (var step = 0; step <= 42; step++) {
        final latitude = step * math.pi / 42 - math.pi / 2;
        final x = math.cos(latitude) * math.cos(longitude);
        final y =
            math.sin(latitude) * .94 -
            math.cos(latitude) * math.sin(longitude) * .34;
        if (step == 0) {
          path.moveTo(center.dx + x * radius, center.dy + y * radius);
        } else {
          path.lineTo(center.dx + x * radius, center.dy + y * radius);
        }
      }
      canvas.drawPath(path, front);
    }
    for (var index = -3; index <= 3; index++) {
      final latitude = index * math.pi / 9;
      final y = center.dy + math.sin(latitude) * radius * .94;
      final width = math.cos(latitude) * radius;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, y),
          width: 2 * width,
          height: .68 * width,
        ),
        front,
      );
    }
    canvas.restore();
    final orbit = Rect.fromCircle(
      center: center,
      radius: size.shortestSide * .47,
    );
    final ring = Paint()
      ..strokeWidth = 2.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(orbit, ring..color = QCut.line);
    canvas.drawArc(
      orbit,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      ring..color = QCut.accent,
    );
  }

  @override
  bool shouldRepaint(_Sphere oldDelegate) =>
      oldDelegate.angle != angle || oldDelegate.progress != progress;
}
