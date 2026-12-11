import 'package:chess_go/games/chess/chess.dart';
import 'package:chess_go/games/chess/chess_screen.dart';
import 'package:chess_go/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('open chess, play e4 by tap and Nf6 by drag', (t) async {
    app.main();
    await t.pumpAndSettle();
    await t.tap(find.text('Chess'));
    await t.pumpAndSettle();

    final board = find.byKey(ChessKeys.board);
    Offset at(String sq) {
      final r = t.getRect(board);
      final cell = r.width / 8;
      final s = parseSquare(sq);
      return r.topLeft +
          Offset((fileOf(s) + 0.5) * cell, (7 - rankOf(s) + 0.5) * cell);
    }

    await t.tapAt(at('e2'));
    await t.pumpAndSettle();
    await t.tapAt(at('e4'));
    await t.pumpAndSettle();
    expect(find.byKey(ChessKeys.pieceAt('e4')), findsOneWidget);

    final g = await t.startGesture(at('g8'));
    await g.moveTo(at('g8') + const Offset(0, 20));
    await t.pump();
    await g.moveTo(at('f6'));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(ChessKeys.pieceAt('f6')), findsOneWidget);
    expect(find.text('White to move'), findsOneWidget);
  });
}
