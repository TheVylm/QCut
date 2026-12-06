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
    this.speed = 1.0,
    this.volume = 1.0,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.scale = 1.0,
  });

  final String id;
  final String name;
  final String file;
  final bool isImage;
  final int sourceMs;
  final int inMs;
  final int outMs;
  final double speed;
  final double volume;
  final double offsetX;
  final double offsetY;
  final double scale;

  int get durationMs => ((outMs - inMs) / speed).round().clamp(100, 36000000);

  TimelineClip copyWith({
    String? id,
    int? inMs,
    int? outMs,
    double? speed,
    double? volume,
    double? offsetX,
    double? offsetY,
    double? scale,
  }) => TimelineClip(
    id: id ?? this.id,
    name: name,
    file: file,
    isImage: isImage,
    sourceMs: sourceMs,
    inMs: inMs ?? this.inMs,
    outMs: outMs ?? this.outMs,
    speed: speed ?? this.speed,
    volume: volume ?? this.volume,
    offsetX: offsetX ?? this.offsetX,
    offsetY: offsetY ?? this.offsetY,
    scale: scale ?? this.scale,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'file': file,
    'image': isImage,
    'sourceMs': sourceMs,
    'inMs': inMs,
    'outMs': outMs,
    'speed': speed,
    'volume': volume,
    'offsetX': offsetX,
    'offsetY': offsetY,
    'scale': scale,
  };

  factory TimelineClip.fromJson(Map<String, dynamic> json) => TimelineClip(
    id: json['id'] as String,
    name: json['name'] as String,
    file: json['file'] as String,
    isImage: json['image'] as bool,
    sourceMs: json['sourceMs'] as int,
    inMs: json['inMs'] as int,
    outMs: json['outMs'] as int,
    speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
    volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
    offsetX: (json['offsetX'] as num?)?.toDouble() ?? 0.0,
    offsetY: (json['offsetY'] as num?)?.toDouble() ?? 0.0,
    scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
  );
}

class TextOverlayItem {
  const TextOverlayItem({
    required this.id,
    required this.text,
    required this.startMs,
    required this.endMs,
    this.colorValue = 0xFFFFFFFF,
    this.fontSize = 22,
    this.isSubtitle = false,
    this.fontFamily = 'Обычный',
    this.animation = 'Появление',
    this.offsetX = 0.0,
    this.offsetY = 0.0,
  });

  final String id;
  final String text;
  final int startMs;
  final int endMs;
  final int colorValue;
  final double fontSize;
  final bool isSubtitle;
  final String fontFamily;
  final String animation;
  final double offsetX;
  final double offsetY;

  TextOverlayItem copyWith({
    String? text,
    int? startMs,
    int? endMs,
    int? colorValue,
    double? fontSize,
    String? fontFamily,
    String? animation,
    double? offsetX,
    double? offsetY,
  }) => TextOverlayItem(
    id: id,
    text: text ?? this.text,
    startMs: startMs ?? this.startMs,
    endMs: endMs ?? this.endMs,
    colorValue: colorValue ?? this.colorValue,
    fontSize: fontSize ?? this.fontSize,
    isSubtitle: isSubtitle,
    fontFamily: fontFamily ?? this.fontFamily,
    animation: animation ?? this.animation,
    offsetX: offsetX ?? this.offsetX,
    offsetY: offsetY ?? this.offsetY,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'text': text,
    'startMs': startMs,
    'endMs': endMs,
    'colorValue': colorValue,
    'fontSize': fontSize,
    'isSubtitle': isSubtitle,
    'fontFamily': fontFamily,
    'animation': animation,
    'offsetX': offsetX,
    'offsetY': offsetY,
  };

  factory TextOverlayItem.fromJson(Map<String, dynamic> json) => TextOverlayItem(
    id: json['id'] as String,
    text: json['text'] as String,
    startMs: json['startMs'] as int,
    endMs: json['endMs'] as int,
    colorValue: json['colorValue'] as int? ?? 0xFFFFFFFF,
    fontSize: (json['fontSize'] as num?)?.toDouble() ?? 22,
    isSubtitle: json['isSubtitle'] as bool? ?? false,
    fontFamily: json['fontFamily'] as String? ?? 'Обычный',
    animation: json['animation'] as String? ?? 'Появление',
    offsetX: (json['offsetX'] as num?)?.toDouble() ?? 0.0,
    offsetY: (json['offsetY'] as num?)?.toDouble() ?? 0.0,
  );
}

class ColorSettings {
  const ColorSettings({
    this.exposure = 0.0,
    this.contrast = 0.0,
    this.saturation = 0.0,
    this.temperature = 0.0,
    this.tint = 0.0,
    this.filter = 'Оригинал',
    this.filterIntensity = 75.0,
    this.aiEnhance = false,
    this.aiRemoveBg = false,
  });

  final double exposure;
  final double contrast;
  final double saturation;
  final double temperature;
  final double tint;
  final String filter;
  final double filterIntensity;
  final bool aiEnhance;
  final bool aiRemoveBg;

  bool get isNeutral =>
      exposure == 0 &&
      contrast == 0 &&
      saturation == 0 &&
      temperature == 0 &&
      tint == 0 &&
      filter == 'Оригинал' &&
      !aiEnhance;

  ColorSettings copyWith({
    double? exposure,
    double? contrast,
    double? saturation,
    double? temperature,
    double? tint,
    String? filter,
    double? filterIntensity,
    bool? aiEnhance,
    bool? aiRemoveBg,
  }) => ColorSettings(
    exposure: exposure ?? this.exposure,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    temperature: temperature ?? this.temperature,
    tint: tint ?? this.tint,
    filter: filter ?? this.filter,
    filterIntensity: filterIntensity ?? this.filterIntensity,
    aiEnhance: aiEnhance ?? this.aiEnhance,
    aiRemoveBg: aiRemoveBg ?? this.aiRemoveBg,
  );

  Map<String, Object> toJson() => {
    'exposure': exposure,
    'contrast': contrast,
    'saturation': saturation,
    'temperature': temperature,
    'tint': tint,
    'filter': filter,
    'filterIntensity': filterIntensity,
    'aiEnhance': aiEnhance,
    'aiRemoveBg': aiRemoveBg,
  };

  factory ColorSettings.fromJson(Map<String, dynamic> json) => ColorSettings(
    exposure: (json['exposure'] as num?)?.toDouble() ?? 0.0,
    contrast: (json['contrast'] as num?)?.toDouble() ?? 0.0,
    saturation: (json['saturation'] as num?)?.toDouble() ?? 0.0,
    temperature: (json['temperature'] as num?)?.toDouble() ?? 0.0,
    tint: (json['tint'] as num?)?.toDouble() ?? 0.0,
    filter: json['filter'] as String? ?? 'Оригинал',
    filterIntensity: (json['filterIntensity'] as num?)?.toDouble() ?? 75.0,
    aiEnhance: json['aiEnhance'] as bool? ?? false,
    aiRemoveBg: json['aiRemoveBg'] as bool? ?? false,
  );
}

class Project {
  const Project({
    required this.id,
    required this.name,
    required this.format,
    this.clips = const [],
    this.texts = const [],
    this.color = const ColorSettings(),
    this.effect = 'Нет',
    this.transition = 'Растворение',
    this.transitionDuration = 0.5,
    this.mask = 'Нет',
    this.keyframeAnim = 'Нет',
    this.musicFile,
    this.musicName,
    this.resolution = '1080p',
    this.codec = 'H.264',
    this.bitrate = 12,
  });

  final String id;
  final String name;
  final FrameFormat format;
  final List<TimelineClip> clips;
  final List<TextOverlayItem> texts;
  final ColorSettings color;
  final String effect;
  final String transition;
  final double transitionDuration;
  final String mask;
  final String keyframeAnim;
  final String? musicFile;
  final String? musicName;
  final String resolution;
  final String codec;
  final int bitrate;

  int get durationMs => clips.fold(0, (total, clip) => total + clip.durationMs);

  Project copyWith({
    String? name,
    List<TimelineClip>? clips,
    List<TextOverlayItem>? texts,
    ColorSettings? color,
    String? effect,
    String? transition,
    double? transitionDuration,
    String? mask,
    String? keyframeAnim,
    String? musicFile,
    String? musicName,
    bool clearMusic = false,
    String? resolution,
    String? codec,
    int? bitrate,
  }) => Project(
    id: id,
    name: name ?? this.name,
    format: format,
    clips: clips ?? this.clips,
    texts: texts ?? this.texts,
    color: color ?? this.color,
    effect: effect ?? this.effect,
    transition: transition ?? this.transition,
    transitionDuration: transitionDuration ?? this.transitionDuration,
    mask: mask ?? this.mask,
    keyframeAnim: keyframeAnim ?? this.keyframeAnim,
    musicFile: clearMusic ? null : (musicFile ?? this.musicFile),
    musicName: clearMusic ? null : (musicName ?? this.musicName),
    resolution: resolution ?? this.resolution,
    codec: codec ?? this.codec,
    bitrate: bitrate ?? this.bitrate,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'format': format.name,
    'clips': clips.map((clip) => clip.toJson()).toList(),
    'texts': texts.map((t) => t.toJson()).toList(),
    'color': color.toJson(),
    'effect': effect,
    'transition': transition,
    'transitionDuration': transitionDuration,
    'mask': mask,
    'keyframeAnim': keyframeAnim,
    'musicFile': musicFile,
    'musicName': musicName,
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
    texts: (json['texts'] as List?)
            ?.map((t) => TextOverlayItem.fromJson(t as Map<String, dynamic>))
            .toList() ??
        const [],
    color: json['color'] is Map<String, dynamic>
        ? ColorSettings.fromJson(json['color'] as Map<String, dynamic>)
        : const ColorSettings(),
    effect: json['effect'] as String? ?? 'Нет',
    transition: json['transition'] as String? ?? 'Растворение',
    transitionDuration:
        (json['transitionDuration'] as num?)?.toDouble() ?? 0.5,
    mask: json['mask'] as String? ?? 'Нет',
    keyframeAnim: json['keyframeAnim'] as String? ?? 'Нет',
    musicFile: json['musicFile'] as String?,
    musicName: json['musicName'] as String?,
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
