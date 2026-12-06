import 'package:material_ui/material_ui.dart';

abstract final class QCut {
  static const canvas = Color(0xFF111112);
  static const stage = Color(0xFF080809);
  static const surface = Color(0xFF1A1A1B);
  static const raised = Color(0xFF252527);
  static const line = Color(0xFF323235);
  static const ink = Color(0xFFF5F5F5);
  static const dim = Color(0xFFA8A8AC);
  static const accent = Color(0xFFB698F7);
  static const onAccent = Color(0xFF211539);
  static const mono = TextStyle(
    fontFamily: 'monospace',
    fontSize: 12,
    color: dim,
  );
  static const radius = BorderRadius.all(Radius.circular(8));

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: onAccent,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: dim,
      outline: line,
      primaryContainer: raised,
      onPrimaryContainer: ink,
      secondaryContainer: raised,
      onSecondaryContainer: ink,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      dividerColor: line,
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
        ),
        showDragHandle: true,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: line,
        thumbColor: accent,
        trackHeight: 2,
      ),
    );
  }
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      ?trailing,
    ],
  );
}
