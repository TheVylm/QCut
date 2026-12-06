import 'dart:async';

import 'package:animations/animations.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'editor.dart';
import 'local_tools.dart';
import 'projects.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QCutApp());
}

class QCutApp extends StatelessWidget {
  const QCutApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'QCut',
    debugShowCheckedModeBanner: false,
    theme: QCut.theme(),
    home: const ProjectsPage(),
  );
}

class ProjectsPage extends StatefulWidget {
  const ProjectsPage({super.key});

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  Projects? _store;
  Object? _loadError;
  List<Project> _projects = [];
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final store = await Projects.open();
      final projects = await store.load();
      if (mounted) {
        setState(() {
          _store = store;
          _projects = projects;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  void _save() {
    unawaited(
      _store!.save(_projects).catchError((Object error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить проекты.')),
          );
        }
      }),
    );
  }

  Future<void> _create({String? initialTool}) async {
    final store = _store;
    if (store == null) return;
    var format = FrameFormat.portrait;
    final selected = await showModalBottomSheet<FrameFormat>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PanelTitle('Выберите формат видео'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (final option in FrameFormat.values)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _FormatIconCard(
                            format: option,
                            selected: option == format,
                            onTap: () =>
                                setModalState(() => format = option),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                GradientButton(
                  label: 'Создать проект',
                  icon: Icons.add_circle_outline,
                  onPressed: () => Navigator.pop(context, format),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final usedNames = _projects.map((item) => item.name).toSet();
    var number = 1;
    while (usedNames.contains('Проект $number')) {
      number++;
    }
    final project = Project(
      id: store.newId(),
      name: 'Проект $number',
      format: selected,
    );
    _update(project);
    _edit(project, initialTool: initialTool);
  }

  void _update(Project project) {
    setState(
      () => _projects = [
        project,
        ..._projects.where((item) => item.id != project.id),
      ],
    );
    _save();
  }

  void _edit(Project project, {String? initialTool}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorPage(
          project: project,
          storage: _store!,
          onChanged: _update,
          initialTool: initialTool,
        ),
      ),
    );
  }

  Future<void> _rename(Project project) async {
    final controller = TextEditingController(text: project.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: QCut.surface,
        title: const Text('Переименовать проект'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Название проекта',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || nextName == null || nextName.isEmpty) return;
    _update(project.copyWith(name: nextName));
  }

  Future<void> _delete(Project project) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: QCut.surface,
        title: const Text('Удалить проект?'),
        content: Text(
          '«${project.name}» будет удалён из списка. Оригиналы останутся на устройстве.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(
      () =>
          _projects = _projects.where((item) => item.id != project.id).toList(),
    );
    _save();
  }

  void _openTools({String? category}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ToolsPage(initialCategory: category),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: PageTransitionSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim, secondAnim) =>
                  FadeThroughTransition(
                    animation: anim,
                    secondaryAnimation: secondAnim,
                    fillColor: QCut.canvas,
                    child: child,
                  ),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  0 => _buildHome(),
                  1 => _buildProjectsTab(),
                  2 => _buildResourcesTab(),
                  _ => _buildProfileTab(),
                },
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Главная',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder),
            label: 'Проекты',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_download_outlined),
            selectedIcon: Icon(Icons.cloud_download),
            label: 'Ресурсы',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          const _Logo(),
          const SizedBox(width: 10),
          const Text(
            'QCut',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: QCut.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: QCut.accent.withValues(alpha: 0.45)),
            ),
            child: const Text(
              'ИИ встроен',
              style: TextStyle(
                color: QCut.accentSoft,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'ИИ-инструменты',
            onPressed: () => _openTools(),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            tooltip: 'Настройки',
            onPressed: () => setState(() => _tab = 3),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
    );
  }

  Widget _buildHome() {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _buildHeader()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GradientButton(
                  label: 'Новый проект',
                  icon: Icons.add_circle,
                  height: 54,
                  onPressed: _store == null ? null : () => _create(),
                ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.06),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.folder_copy_outlined,
                        label: 'Проекты',
                        onTap: () => setState(() => _tab = 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.local_fire_department_outlined,
                        label: 'Шаблоны',
                        onTap: () => setState(() => _tab = 2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.auto_awesome,
                        label: 'ИИ-инструменты',
                        onTap: () => _openTools(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const PanelTitle('Инструменты'),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.94,
                  children: [
                    _ToolGridItem(
                      icon: Icons.content_cut,
                      label: 'Монтаж',
                      onTap: () => _create(),
                    ),
                    _ToolGridItem(
                      icon: Icons.auto_fix_high,
                      label: 'Эффекты',
                      onTap: () => _create(initialTool: 'effects'),
                    ),
                    _ToolGridItem(
                      icon: Icons.palette_outlined,
                      label: 'Цвет',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiColorPage(),
                        ),
                      ),
                    ),
                    _ToolGridItem(
                      icon: Icons.music_note_outlined,
                      label: 'Аудио',
                      onTap: () => _openTools(category: 'Аудио'),
                    ),
                    _ToolGridItem(
                      icon: Icons.title,
                      label: 'Текст',
                      onTap: () => _create(initialTool: 'text'),
                    ),
                    _ToolGridItem(
                      icon: Icons.emoji_emotions_outlined,
                      label: 'Стикеры',
                      onTap: () => _create(initialTool: 'stickers'),
                    ),
                    _ToolGridItem(
                      icon: Icons.compare_arrows,
                      label: 'Переходы',
                      onTap: () => _create(initialTool: 'transitions'),
                    ),
                    _ToolGridItem(
                      icon: Icons.graphic_eq,
                      label: 'Очистка речи',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SpeechReviewPage(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                PanelTitle(
                  'Недавние проекты',
                  trailing: _projects.isNotEmpty
                      ? TextButton(
                          onPressed: () => setState(() => _tab = 1),
                          child: const Text('См. все'),
                        )
                      : null,
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
        ..._buildProjectsSliver(limit: 4),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Widget _buildProjectsTab() {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Мои проекты',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _store == null ? null : () => _create(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Создать'),
                ),
              ],
            ),
          ),
        ),
        ..._buildProjectsSliver(),
      ],
    );
  }

  List<Widget> _buildProjectsSliver({int? limit}) {
    if (_loadError != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: TextButton(
              onPressed: _open,
              child: const Text('Не удалось открыть проекты. Повторить'),
            ),
          ),
        ),
      ];
    }
    if (_store == null) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_projects.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: QCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(Icons.movie_creation_outlined,
                      size: 36, color: QCut.dim),
                  const SizedBox(height: 10),
                  const Text(
                    'Пока нет проектов',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Нажмите «Новый проект», чтобы начать монтаж в 4K.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: QCut.dim, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _create(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Создать первый проект'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    final visible =
        limit == null ? _projects : _projects.take(limit).toList();
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: visible.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, index) {
            final project = visible[index];
            return QCard(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              onTap: () => _edit(project),
              child: Row(
                children: [
                  Container(
                    width: 82,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2B2448), Color(0xFF1A192A)],
                      ),
                      borderRadius: QCut.radiusSm,
                      border: Border.all(
                        color: QCut.accent.withValues(alpha: 0.35),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_circle_outline,
                            size: 18, color: QCut.accentSoft),
                        const SizedBox(height: 2),
                        Text(project.format.label, style: QCut.mono),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatTime(project.durationMs)} · ${project.resolution} · ${project.clips.length} клип(ов)',
                          style: const TextStyle(
                            color: QCut.dim,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия с проектом',
                    color: QCut.raised,
                    onSelected: (action) {
                      if (action == 'rename') {
                        unawaited(_rename(project));
                      } else if (action == 'delete') {
                        unawaited(_delete(project));
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text('Переименовать'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Удалить проект'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ];
  }

  void _createFromTemplate({
    required String name,
    required FrameFormat format,
    required String filter,
    required String transition,
    String keyframe = 'Нет',
    String effect = 'Нет',
  }) {
    final store = _store;
    if (store == null) return;
    final project = Project(
      id: store.newId(),
      name: name,
      format: format,
      color: ColorSettings(filter: filter, filterIntensity: 80),
      transition: transition,
      keyframeAnim: keyframe,
      effect: effect,
    );
    _update(project);
    _edit(project);
  }

  Widget _buildResourcesTab() {
    final templates = [
      (
        'Reels / Shorts Кино',
        '9:16 · Кино-фильтр · Плавное приближение',
        Icons.movie_filter_outlined,
        () => _createFromTemplate(
          name: 'Reels Кино',
          format: FrameFormat.portrait,
          filter: 'Кино',
          transition: 'Растворение',
          keyframe: 'Приближение',
        ),
      ),
      (
        'YouTube Влог 4K',
        '16:9 · Пейзаж · Переход «Сдвиг»',
        Icons.ondemand_video,
        () => _createFromTemplate(
          name: 'YouTube Влог',
          format: FrameFormat.landscape,
          filter: 'Пейзаж',
          transition: 'Сдвиг',
        ),
      ),
      (
        'Динамичный Эдит',
        '9:16 · Аниме · Эффект «Глитч» + Пульс',
        Icons.flash_on_outlined,
        () => _createFromTemplate(
          name: 'Динамичный Эдит',
          format: FrameFormat.portrait,
          filter: 'Аниме',
          transition: 'Зум',
          keyframe: 'Пульс',
          effect: 'Глитч',
        ),
      ),
    ];
    final packs = [
      ('Встроенные переходы', 'Растворение, сдвиг, зум, размытие', Icons.compare_arrows, true),
      ('Локальные шрифты и титры', 'Анимированные пресеты текста и эмодзи', Icons.text_fields, true),
      ('Цветовые LUT-профили', 'Кино, пейзаж, ночь, аниме, Ч/Б, винтаж', Icons.palette_outlined, true),
      ('Встроенный ИИ (Vosk RU/EN)', 'Автосубтитры и очистка речи офлайн', Icons.memory, true),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Шаблоны и ресурсы',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Выберите готовый шаблон для быстрого старта или используйте встроенные пакеты.',
          style: TextStyle(color: QCut.dim, fontSize: 13),
        ),
        const SizedBox(height: 16),
        const PanelTitle('Готовые шаблоны'),
        const SizedBox(height: 10),
        for (final (title, subtitle, icon, onTap) in templates) ...[
          QCard(
            onTap: _store == null ? null : onTap,
            borderColor: QCut.accent.withValues(alpha: 0.35),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: QCut.primaryGradient,
                    borderRadius: QCut.radiusSm,
                  ),
                  child: Icon(icon, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(color: QCut.dim, fontSize: 12)),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios, size: 15, color: QCut.accentSoft),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        const PanelTitle('Встроенные ресурсы'),
        const SizedBox(height: 10),
        for (final (title, subtitle, icon, builtIn) in packs) ...[
          QCard(
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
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
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: QCut.dim, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (builtIn)
                  const Icon(Icons.check_circle, color: QCut.success, size: 20),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Профиль и система',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        QCard(
          borderColor: QCut.accent.withValues(alpha: 0.45),
          child: Row(
            children: [
              const _Logo(size: 46),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QCut Studio',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Бесплатно · Без водяных знаков · Офлайн ИИ',
                      style: TextStyle(color: QCut.dim, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: QCut.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '4K Ready',
                  style: TextStyle(
                    color: QCut.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        QCard(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ModelsPage()),
          ),
          child: const Row(
            children: [
              Icon(Icons.memory, color: QCut.accentSoft),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Предустановленный локальный ИИ',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Речь, автосубтитры, цветокоррекция и удаление фона уже встроены',
                      style: TextStyle(color: QCut.dim, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.check_circle, color: QCut.success, size: 20),
            ],
          ),
        ),
        const SizedBox(height: 10),
        QCard(
          onTap: () => _openTools(),
          child: const Row(
            children: [
              Icon(Icons.auto_awesome, color: QCut.accentSoft),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Открыть ИИ-инструменты',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Очистка речи, автоцвет, субтитры и эффекты',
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
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return QCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: QCut.accentSoft, size: 22),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ToolGridItem extends StatelessWidget {
  const _ToolGridItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return QCard(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: QCut.ink, size: 22),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: QCut.ink),
          ),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      gradient: QCut.primaryGradient,
      borderRadius: QCut.radiusSm,
      boxShadow: [
        BoxShadow(
          color: QCut.accent.withValues(alpha: 0.35),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Icon(Icons.play_arrow_rounded, color: QCut.onAccent, size: size * 0.68),
  );
}

class _FormatIconCard extends StatelessWidget {
  const _FormatIconCard({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final FrameFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (w, h, hint) = switch (format) {
      FrameFormat.portrait => (18.0, 30.0, 'Shorts'),
      FrameFormat.landscape => (30.0, 18.0, 'YouTube'),
      FrameFormat.square => (24.0, 24.0, 'Пост'),
      FrameFormat.tall => (20.0, 26.0, 'Лента'),
    };
    return QCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      borderColor: selected ? QCut.accent : QCut.line,
      color: selected ? QCut.accent.withValues(alpha: 0.18) : QCut.raised,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 34,
            child: Center(
              child: Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: selected ? QCut.accentSoft : QCut.dim,
                    width: 2,
                  ),
                  color: selected
                      ? QCut.accent.withValues(alpha: 0.28)
                      : Colors.transparent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            format.label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: selected ? QCut.ink : QCut.dim,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: QCut.dim),
          ),
        ],
      ),
    );
  }
}
