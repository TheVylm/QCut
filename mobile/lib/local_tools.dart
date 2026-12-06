import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'projects.dart';
import 'theme.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Локальные инструменты')),
    body: ListView(
      children: [
        _ToolRow(
          Icons.graphic_eq,
          'Очистка речи',
          'Проверка пауз и слов-паразитов',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SpeechReviewPage()),
          ),
        ),
        const Divider(height: 1, indent: 18, endIndent: 18),
        _ToolRow(
          Icons.storage_outlined,
          'Модели',
          'Отдельные пакеты для обработки на устройстве',
          () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const ModelsPage())),
        ),
      ],
    ),
  );
}

class _ToolRow extends StatelessWidget {
  const _ToolRow(this.icon, this.label, this.hint, this.open);
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => ListTile(
    minVerticalPadding: 13,
    leading: Icon(icon, color: QCut.accent),
    title: Text(label),
    subtitle: Text(hint, style: const TextStyle(color: QCut.dim)),
    trailing: const Icon(Icons.chevron_right, color: QCut.dim),
    onTap: open,
  );
}

class ModelsPage extends StatelessWidget {
  const ModelsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Модели')),
    body: ListView(
      padding: const EdgeInsets.all(17),
      children: const [
        Text(
          'Модели устанавливаются отдельно. Обработка выполняется без сети.',
          style: TextStyle(color: QCut.dim),
        ),
        SizedBox(height: 13),
        ListTile(
          leading: Icon(Icons.subtitles_outlined),
          title: Text('Распознавание речи'),
          subtitle: Text('Субтитры и слова с временными метками'),
        ),
        Divider(height: 1),
        ListTile(
          leading: Icon(Icons.hearing),
          title: Text('Улучшение голоса'),
          subtitle: Text('Локальное шумоподавление'),
        ),
        Divider(height: 1),
        ListTile(
          leading: Icon(Icons.person_outline),
          title: Text('Разделение фона'),
          subtitle: Text('Сегментация человека в кадре'),
        ),
        SizedBox(height: 12),
        Text(
          'Установка моделей станет доступна после подключения движка.',
          style: TextStyle(color: QCut.dim),
        ),
      ],
    ),
  );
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
  const SpeechReviewPage({super.key});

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

  bool _selected(_SampleCut cut) =>
      _override[cut] ?? cut.kind != CutKind.filler;

  @override
  Widget build(BuildContext context) {
    final visible = _samples.where(
      (cut) =>
          _groups.contains(cut.kind) &&
          (cut.kind != CutKind.pause || cut.end - cut.start >= _minPause),
    );
    final candidates = visible.toList();
    final selected = candidates
        .where((cut) => !_removed.contains(cut) && _selected(cut))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Очистка речи')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(17, 8, 17, 18),
          children: [
            const Text(
              'Демо на условной записи · 00:30',
              style: TextStyle(color: QCut.dim, fontSize: 13),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: QCut.radius,
              child: GestureDetector(
                onTapDown: (event) {
                  final box = context.findRenderObject() as RenderBox?;
                  if (box != null) {
                    setState(
                      () => _cursor =
                          (event.localPosition.dx *
                                  30000 /
                                  math.max(1, box.size.width - 34))
                              .round()
                              .clamp(0, 30000),
                    );
                  }
                },
                child: CustomPaint(
                  size: const Size(double.infinity, 92),
                  painter: _SpeechWave(
                    candidates
                        .where((cut) => !(_after && _removed.contains(cut)))
                        .toList(),
                    _cursor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(formatTime(_cursor, tenths: true), style: QCut.mono),
                const Spacer(),
                TextButton(
                  onPressed: _removed.isEmpty
                      ? null
                      : () => setState(() => _after = !_after),
                  child: Text(_after ? 'Показать исходное' : 'Показать после'),
                ),
              ],
            ),
            const Divider(height: 1),
            for (final (kind, title) in [
              (CutKind.pause, 'Тихие паузы'),
              (CutKind.hesitation, '«эээ», «ммм», «эм»'),
              (CutKind.filler, 'Проверить «ну» и «короче»'),
            ])
              SwitchListTile(
                value: _groups.contains(kind),
                title: Text(title),
                contentPadding: EdgeInsets.zero,
                onChanged: (value) => setState(
                  () => value ? _groups.add(kind) : _groups.remove(kind),
                ),
              ),
            Row(
              children: [
                const Expanded(child: Text('Минимальная пауза')),
                Text('$_minPause мс', style: QCut.mono),
              ],
            ),
            Slider(
              value: _minPause.toDouble(),
              min: 500,
              max: 1500,
              divisions: 10,
              onChanged: (value) => setState(() => _minPause = value.round()),
            ),
            PanelTitle(
              'Найденные фрагменты',
              trailing: Text('${candidates.length}', style: QCut.mono),
            ),
            for (final cut in candidates)
              Row(
                children: [
                  Checkbox(
                    value: !_removed.contains(cut) && _selected(cut),
                    onChanged: _removed.contains(cut)
                        ? null
                        : (value) =>
                              setState(() => _override[cut] = value ?? false),
                  ),
                  Expanded(child: Text(cut.label)),
                  Text(formatTime(cut.start, tenths: true), style: QCut.mono),
                  IconButton(
                    onPressed: () => setState(() {
                      if (_removed.contains(cut)) {
                        _removed.remove(cut);
                      } else {
                        _cursor = cut.start;
                      }
                    }),
                    tooltip: _removed.contains(cut)
                        ? 'Восстановить фрагмент'
                        : 'Перейти к фрагменту',
                    icon: Icon(
                      _removed.contains(cut) ? Icons.undo : Icons.my_location,
                      size: 19,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => setState(() {
                      _removed.addAll(selected);
                      _after = true;
                    }),
              child: Text('Применить (${selected.length}) в демо'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeechWave extends CustomPainter {
  _SpeechWave(this.cuts, this.cursor);
  final List<_SampleCut> cuts;
  final int cursor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = QCut.surface);
    final selection = Paint()..color = QCut.accent.withValues(alpha: .23);
    final wave = Paint()
      ..color = QCut.dim
      ..strokeWidth = 1;
    final random = math.Random(9);
    final center = size.height / 2;

    for (final cut in cuts) {
      final left = size.width * cut.start / 30000;
      final right = size.width * cut.end / 30000;
      canvas.drawRect(
        Rect.fromLTRB(left, 4, right, size.height - 4),
        selection,
      );
    }
    for (var x = 0.0; x < size.width; x += 2) {
      final envelope = .17 + .83 * math.sin(x * .036).abs();
      final height = (3 + random.nextDouble() * 33) * envelope;
      canvas.drawLine(
        Offset(x, center - height),
        Offset(x, center + height),
        wave,
      );
    }
    final playhead = cursor * size.width / 30000;
    canvas.drawLine(
      Offset(playhead, 0),
      Offset(playhead, size.height),
      Paint()
        ..color = QCut.accent
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpeechWave oldDelegate) =>
      oldDelegate.cursor != cursor || oldDelegate.cuts != cuts;
}
