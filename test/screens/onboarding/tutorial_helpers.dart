import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/engine/commands.dart' as cmd;
import 'package:jadewell_flutter_app/ui/board/board_tile.dart';
import 'package:jadewell_flutter_app/ui/board/board_view.dart';

/// The tutorial's glowing pair loops, so `pumpAndSettle` never returns there.
Future<void> settle(WidgetTester tester, [int ms = 900]) async {
  await tester.pump();
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

BoardView board(WidgetTester tester) => tester.widget<BoardView>(find.byType(BoardView));

/// The tile at canonical position [pos].
Finder tileAt(int pos) => find.byWidgetPredicate((w) => w is BoardTile && w.key.toString().contains('tile$pos]'));

/// Taps the next pair on the practice board, as a player would.
Future<void> matchPair(WidgetTester tester) async {
  final (a, b) = cmd.findHint(board(tester).game)!;
  await tester.tap(tileAt(a));
  await tester.pump(const Duration(milliseconds: 60));
  await tester.tap(tileAt(b));
  await settle(tester);
}
