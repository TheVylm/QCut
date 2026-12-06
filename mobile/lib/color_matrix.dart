import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import 'projects.dart';

/// Строит 4x5 матрицу цвета для [ColorFilter.matrix] из настроек цветокоррекции и фильтра.
List<double> buildColorMatrix(ColorSettings settings) {
  var exp = settings.exposure;
  var con = settings.contrast;
  var sat = settings.saturation;
  var temp = settings.temperature;
  var tint = settings.tint;

  // Усиливаем чёткость и контраст при включённом ИИ-улучшении
  if (settings.aiEnhance) {
    con += 12;
    sat += 10;
    exp += 0.08;
  }

  // Примешиваем пресет фильтра с учётом интенсивности (0..100)
  final k = (settings.filterIntensity / 100.0).clamp(0.0, 1.0);
  switch (settings.filter) {
    case 'Кино':
      con += 18 * k;
      sat -= 12 * k;
      temp -= 14 * k;
      tint += 6 * k;
    case 'Пейзаж':
      sat += 26 * k;
      con += 10 * k;
      temp += 8 * k;
    case 'Ночь':
      exp -= 0.25 * k;
      con += 14 * k;
      temp -= 24 * k;
      sat -= 8 * k;
    case 'Аниме':
      sat += 34 * k;
      con += 15 * k;
      exp += 0.12 * k;
    case 'Ч/Б':
      sat -= 100 * k;
      con += 16 * k;
    case 'Винтаж':
      temp += 22 * k;
      sat -= 22 * k;
      con += 8 * k;
      tint += 8 * k;
  }

  // 1. Экспозиция (яркость/усиление)
  final eScale = math.pow(2.0, exp * 0.65).toDouble();

  // 2. Контраст (-50..+50 -> 0.5..1.5)
  final c = (1.0 + con / 100.0).clamp(0.3, 2.0);
  final cOffset = 128.0 * (1.0 - c);

  // 3. Насыщенность (-100..+50 -> 0.0..1.5)
  final s = (1.0 + sat / 100.0).clamp(0.0, 2.0);
  const rw = 0.2126;
  const gw = 0.7152;
  const bw = 0.0722;
  final sr = (1 - s) * rw;
  final sg = (1 - s) * gw;
  final sb = (1 - s) * bw;

  // 4. Температура и оттенок (сдвиг каналов)
  final rShift = temp * 0.65 + tint * 0.25;
  final gShift = -tint * 0.45;
  final bShift = -temp * 0.65 + tint * 0.25;

  final m = <double>[
    (sr + s) * c * eScale, sg * c * eScale, sb * c * eScale, 0, cOffset + rShift,
    sr * c * eScale, (sg + s) * c * eScale, sb * c * eScale, 0, cOffset + gShift,
    sr * c * eScale, sg * c * eScale, (sb + s) * c * eScale, 0, cOffset + bShift,
    0, 0, 0, 1, 0,
  ];
  return m;
}
