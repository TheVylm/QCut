import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

enum FrameFormat {
  portrait('9:16', 9 / 16),
  landscape('16:9', 16 / 9),
  square('1:1', 1),
  tall('4:5', 4 / 5);

  const FrameFormat(this.label, this.ratio);
  final String label;
  final double ratio;
}

class TimelineClip {
  const TimelineClip({
    required this.id,
    required this.name,
    required this.file,
    required this.isImage,
    required this.sourceMs,
    required this.inMs,
    required this.outMs,
  });

  final String id;
  final String name;
  final String file;
  final bool isImage;
  final int sourceMs;
  final int inMs;
  final int outMs;

  int get durationMs => outMs - inMs;

  TimelineClip copyWith({String? id, int? inMs, int? outMs}) => TimelineClip(
    id: id ?? this.id,
    name: name,
    file: file,
    isImage: isImage,
    sourceMs: sourceMs,
    inMs: inMs ?? this.inMs,
    outMs: outMs ?? this.outMs,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'file': file,
    'image': isImage,
    'sourceMs': sourceMs,
    'inMs': inMs,
    'outMs': outMs,
  };

  factory TimelineClip.fromJson(Map<String, dynamic> json) => TimelineClip(
    id: json['id'] as String,
    name: json['name'] as String,
    file: json['file'] as String,
    isImage: json['image'] as bool,
    sourceMs: json['sourceMs'] as int,
    inMs: json['inMs'] as int,
    outMs: json['outMs'] as int,
  );
}

class Project {
  const Project({
    required this.id,
    required this.name,
    required this.format,
    this.clips = const [],
    this.resolution = '1080p',
    this.codec = 'H.264',
    this.bitrate = 12,
  });

  final String id;
  final String name;
  final FrameFormat format;
  final List<TimelineClip> clips;
  final String resolution;
  final String codec;
  final int bitrate;

  int get durationMs => clips.fold(0, (total, clip) => total + clip.durationMs);

  Project copyWith({
    String? name,
    List<TimelineClip>? clips,
    String? resolution,
    String? codec,
    int? bitrate,
  }) => Project(
    id: id,
    name: name ?? this.name,
    format: format,
    clips: clips ?? this.clips,
    resolution: resolution ?? this.resolution,
    codec: codec ?? this.codec,
    bitrate: bitrate ?? this.bitrate,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'format': format.name,
    'clips': clips.map((clip) => clip.toJson()).toList(),
    'resolution': resolution,
    'codec': codec,
    'bitrate': bitrate,
  };

  factory Project.fromJson(Map<String, dynamic> json) => Project(
    id: json['id'] as String,
    name: json['name'] as String,
    format: FrameFormat.values.byName(json['format'] as String),
    clips: (json['clips'] as List)
        .map((clip) => TimelineClip.fromJson(clip as Map<String, dynamic>))
        .toList(),
    resolution: json['resolution'] as String? ?? '1080p',
    codec: json['codec'] as String? ?? 'H.264',
    bitrate: json['bitrate'] as int? ?? 12,
  );
}

String formatTime(int milliseconds, {bool tenths = false}) {
  final seconds = milliseconds ~/ 1000;
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$remainder${tenths ? '.${milliseconds % 1000 ~/ 100}' : ''}';
}

class Projects {
  Projects(this.directory);
  final Directory directory;
  Future<void> _write = Future.value();
  int _serial = 0;

  File get _index => File('${directory.path}/projects.json');
  Directory get _media => Directory('${directory.path}/media');

  static Future<Projects> open() async =>
      Projects(await getApplicationDocumentsDirectory());

  Future<List<Project>> load() async {
    if (!await _index.exists()) return [];
    final data = jsonDecode(await _index.readAsString()) as List;
    return data
        .map((item) => Project.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  String newId() => '${DateTime.now().microsecondsSinceEpoch}-${_serial++}';

  File media(String name) => File('${_media.path}/$name');

  Future<String> keep(XFile input) async {
    await _media.create(recursive: true);
    final extension =
        RegExp(r'\.[a-zA-Z0-9]{1,6}$').firstMatch(input.name)?.group(0) ?? '';
    final filename = '${newId()}${extension.toLowerCase()}';
    await input.saveTo(media(filename).path);
    return filename;
  }

  Future<void> save(List<Project> entries) {
    final snapshot = jsonEncode(
      entries.map((project) => project.toJson()).toList(),
    );
    final next = _write.then((_) async {
      final staging = File('${directory.path}/projects.pending');
      await staging.writeAsString(snapshot, flush: true);
      await staging.rename(_index.path);
    });
    _write = next.catchError((Object _) {});
    return next;
  }
}
