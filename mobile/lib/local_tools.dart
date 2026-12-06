import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'projects.dart';
import 'theme.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key, this.initialCategory});
  final String? initialCategory;

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  static const _tabs = ['Видео', 'Аудио', 'Текст', 'Другое'];
  late int _selectedTab = widget.initialCategory != null
      ? math.max(0, _tabs.indexOf(widget.initialCategory!))
      : 0;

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
          MaterialPageRoute<void>(builder: (_) => const SpeechReviewPage()),
        ),
      ),
      _AiToolItem(
        category: 'Текст',
        icon: Icons.closed_caption_outlined,
        title: 'Автосубтитры',
        subtitle: 'Создание субтитров из речи (офлайн)',
        onTap: (ctx) => _showReadySheet(
          ctx,
          'Автосубтитры (ИИ)',
          'Встроенная модель распознаёт русскую и английскую речь офлайн с точными таймкодами.',
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.auto_awesome,
        title: 'Улучшение видео',
        subtitle: 'Повышение чёткости, шумоподавление, стабилизация',
        onTap: (ctx) => _showReadySheet(
          ctx,
          'Улучшение видео (ИИ)',
          'Нейросетевое повышение резкости, удаление цифрового шума и сглаживание тряски камеры.',
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.palette_outlined,
        title: 'Автоцвет',
        subtitle: 'Автоматическая цветокоррекция и баланс белого',
        onTap: (ctx) => Navigator.of(ctx).push(
          MaterialPageRoute<void>(builder: (_) => const AiColorPage()),
        ),
      ),
      _AiToolItem(
        category: 'Видео',
        icon: Icons.person_remove_outlined,
        title: 'Удаление фона',
        subtitle: 'Вырезка человека и замена фона (офлайн)',
        onTap: (ctx) => _showReadySheet(
          ctx,
          'Удаление фона (ИИ)',
          'Локальная сегментация человека в кадре без зелёного экрана и без отправки видео в облако.',
        ),
      ),
      _AiToolItem(
        category: 'Другое',
        icon: Icons.compare_arrows,
        title: 'Умные переходы',
        subtitle: 'Подбор подходящих переходов между сценами',
        onTap: (ctx) => _showReadySheet(
          ctx,
          'Умные переходы (ИИ)',
          'Анализ темпа сцен и автоматическая расстановка плавных переходов на стыках клипов.',
        ),
      ),
    ];

    if (tab == 'Видео') return all;
    return all.where((t) => t.category == tab).toList();
  }

  void _showReadySheet(BuildContext context, String title, String description) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTitle(
                title,
                trailing: const Icon(Icons.check_circle, color: QCut.success),
              ),
              const SizedBox(height: 10),
              Text(description, style: const TextStyle(color: QCut.dim)),
              const SizedBox(height: 16),
              GradientButton(
                label: 'Готово к работе',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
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
  bool _autoDelete = true;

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
            QCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Text('0:00', style: QCut.mono),
                      Text('0:10', style: QCut.mono),
                      Text('0:20', style: QCut.mono),
                      Text('0:30', style: QCut.mono),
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
                                        30000 /
                                        math.max(1, box.size.width - 56))
                                    .round()
                                    .clamp(0, 30000),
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
                    onPressed: () => setState(
                      () => _cursor = (_cursor + 2500) % 30000,
                    ),
                    icon: const Icon(Icons.play_arrow, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${formatTime(_cursor, tenths: true)} / 00:30',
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
                              style: const TextStyle(fontSize: 13),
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
                                _cursor = cut.start;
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
              onPressed: selected.isEmpty
                  ? null
                  : () => setState(() {
                      _removed.addAll(selected);
                      _after = true;
                    }),
            ),
          ],
        ),
      ),
    );
  }
}

class AiColorPage extends StatefulWidget {
  const AiColorPage({super.key});

  @override
  State<AiColorPage> createState() => _AiColorPageState();
}

class _AiColorPageState extends State<AiColorPage> {
  double _split = 0.5;
  int _tab = 0;
  bool _autoColor = true;
  double _exposure = 0.10;
  double _contrast = 18;
  double _saturation = 12;
  double _temperature = -5;
  double _tint = 0;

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
                      () => _split = (_split + d.delta.dx / width).clamp(0.1, 0.9),
                    ),
                    child: SizedBox(
                      height: 180,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // До (приглушённое)
                          Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF4B5563), Color(0xFF1F2937)],
                              ),
                            ),
                            child: const Center(
                              child: Icon(Icons.landscape, size: 76, color: Color(0xFF6B7280)),
                            ),
                          ),
                          // После (яркое, с учётом настроек)
                          ClipRect(
                            clipper: _SplitClipper(_split),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color.lerp(
                                      const Color(0xFF2563EB),
                                      const Color(0xFF7C3AED),
                                      (_temperature + 50) / 100,
                                    )!,
                                    const Color(0xFF15803D),
                                  ],
                                ),
                              ),
                              child: const Center(
                                child: Icon(Icons.landscape, size: 76, color: Color(0xFFD1FAE5)),
                              ),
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
                            top: 74,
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
                          Positioned(
                            left: 10,
                            top: 10,
                            child: _Tag('До'),
                          ),
                          Positioned(
                            right: 10,
                            top: 10,
                            child: _Tag('После'),
                          ),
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
                onChanged: (v) => setState(() => _autoColor = v),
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
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Автоцвет применён')),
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
  _SpeechWave(this.cuts, this.cursor);
  final List<_SampleCut> cuts;
  final int cursor;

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
      ..strokeWidth = 1.3;
    final random = math.Random(9);
    final center = size.height / 2;

    for (final cut in cuts) {
      final left = size.width * cut.start / 30000;
      final right = size.width * cut.end / 30000;
      final rect = Rect.fromLTRB(left, 4, right, size.height - 4);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), selection);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), border);
    }
    for (var x = 2.0; x < size.width - 2; x += 2.5) {
      final envelope = .17 + .83 * math.sin(x * .036).abs();
      final height = (4 + random.nextDouble() * 34) * envelope;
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
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpeechWave oldDelegate) =>
      oldDelegate.cursor != cursor || oldDelegate.cuts != cuts;
}
