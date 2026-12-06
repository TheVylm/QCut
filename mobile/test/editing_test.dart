import 'package:flutter_test/flutter_test.dart';
import 'package:studio/local_tools.dart';
import 'package:studio/native_timeline.dart';
import 'package:studio/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('clip boundaries prevent invalid or tiny edits', () {
    final timeline = NativeTimeline.open();
    expect(timeline.validRange(200, 1900, 2000), isTrue);
    expect(timeline.validRange(200, 2100, 2000), isFalse);
    expect(timeline.canSplit(200, 1900, 1200), isTrue);
    expect(timeline.canSplit(200, 1900, 300), isFalse);
    expect(timeline.canSplit(200, 1900, 1900), isFalse);
  });

  testWidgets('ambiguous words in the demo require individual confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: QCut.theme(), home: const SpeechReviewPage()),
    );
    final words = find.text('Проверить «ну» и «короче»');
    await tester.scrollUntilVisible(words, 100);
    await tester.ensureVisible(words);
    await tester.pumpAndSettle();
    await tester.tap(words);
    await tester.pumpAndSettle();
    final candidate = find.text('«ну»');
    await tester.scrollUntilVisible(candidate, -100);
    await tester.ensureVisible(candidate);
    final row = find.ancestor(of: candidate, matching: find.byType(Row)).first;
    final checkbox = tester.widget<Checkbox>(
      find.descendant(of: row, matching: find.byType(Checkbox)).first,
    );
    expect(checkbox.value, isFalse);
  });
}
