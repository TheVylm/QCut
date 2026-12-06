import 'dart:async';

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

  Future<void> _create() async {
    final store = _store;
    if (store == null) return;
    var format = FrameFormat.portrait;
    final selected = await showModalBottomSheet<FrameFormat>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 0, 17, 17),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PanelTitle('Формат проекта'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 7,
                  children: [
                    for (final option in FrameFormat.values)
                      ChoiceChip(
                        label: Text(option.label),
                        selected: option == format,
                        onSelected: (_) => setModalState(() => format = option),
                      ),
                  ],
                ),
                const SizedBox(height: 13),
                FilledButton(
                  onPressed: () => Navigator.pop(context, format),
                  child: const Text('Создать'),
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
    _edit(project);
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

  void _edit(Project project) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EditorPage(project: project, storage: _store!, onChanged: _update),
      ),
    );
  }

  Future<void> _delete(Project project) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            _Logo(),
            SizedBox(width: 9),
            Text('QCut', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Локальные инструменты',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const ToolsPage())),
            icon: const Icon(Icons.tune),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(17, 12, 14, 11),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Мои проекты',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _store == null ? null : _create,
                        icon: const Icon(Icons.add, size: 19),
                        label: const Text('Создать проект'),
                      ),
                    ],
                  ),
                ),
                if (_loadError != null)
                  Expanded(
                    child: Center(
                      child: TextButton(
                        onPressed: _open,
                        child: const Text(
                          'Не удалось открыть проекты. Повторить',
                        ),
                      ),
                    ),
                  )
                else if (_store == null)
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_projects.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Нет проектов',
                        style: TextStyle(color: QCut.dim),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: _projects.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 17, endIndent: 17),
                      itemBuilder: (_, index) {
                        final project = _projects[index];
                        return ListTile(
                          onTap: () => _edit(project),
                          contentPadding: const EdgeInsets.fromLTRB(
                            17,
                            3,
                            10,
                            3,
                          ),
                          leading: Container(
                            width: 66,
                            height: 45,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: QCut.raised,
                              borderRadius: QCut.radius,
                            ),
                            child: Text(project.format.label, style: QCut.mono),
                          ),
                          title: Text(
                            project.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${formatTime(project.durationMs)} · ${project.clips.length} клип(ов)',
                            style: const TextStyle(
                              color: QCut.dim,
                              fontSize: 12,
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Действия с проектом',
                            onSelected: (_) => _delete(project),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Удалить проект'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Container(
    width: 29,
    height: 29,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: QCut.accent,
      borderRadius: QCut.radius,
    ),
    child: const Text(
      'Q',
      style: TextStyle(
        color: QCut.onAccent,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}
