import 'package:chess_go/board/board_widget.dart';
import 'package:chess_go/games/chess/chess.dart';
import 'package:chess_go/games/chess/chess_screen.dart';
import 'package:chess_go/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final Finder _board = find.byKey(ChessKeys.board);

Offset _screenCenter(WidgetTester t, String sq, {bool flipped = false}) {
  final rect = t.getRect(_board);
  final cell = rect.width / 8;
  final s = parseSquare(sq);
  final col = flipped ? 7 - s.file : s.file;
  final row = flipped ? s.rank : 7 - s.rank;
  return rect.topLeft + Offset((col + 0.5) * cell, (row + 0.5) * cell);
}

Future<void> _tap(WidgetTester t, String sq, {bool flipped = false}) async {
  await t.tapAt(_screenCenter(t, sq, flipped: flipped));
  await t.pumpAndSettle();
}

BoardWidget _boardWidget(WidgetTester t) => t.widget<BoardWidget>(_board);

String _status(WidgetTester t) =>
    t.widget<Text>(find.byKey(ChessKeys.status)).data!;

Future<void> _pumpScreen(WidgetTester t, {String? fen}) async {
  t.view.physicalSize = const Size(800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: ChessScreen(initialFen: fen)));
}

void main() {
  test('ensureLicensesRegistered registers cburnett GPLv2 license', () async {
    ensureLicensesRegistered();
    ensureLicensesRegistered();
    final entries = await LicenseRegistry.licenses
        .where((e) => e.packages.contains('cburnett chess pieces'))
        .toList();
    expect(entries, hasLength(1));
    final body = entries.single.paragraphs.map((p) => p.text).join('\n');
    expect(body, contains('Colin M.L. Burnett'));
    expect(body, contains('GPLv2'));
  });

  testWidgets(
    'every Piece cburnettAssetPath maps to unique SVG and renders ChessPieceView',
    (t) async {
      final pieces = <Piece>[
        for (final side in Side.values)
          for (final role in Role.values) Piece(side, role),
      ];
      final paths = {for (final p in pieces) p.cburnettAssetPath};
      expect(paths, hasLength(12));
      for (final path in paths) {
        expect(path, startsWith('assets/pieces/cburnett/'));
        expect(path, endsWith('.svg'));
      }
      await t.pumpWidget(
        MaterialApp(
          home: Wrap(
            children: [
              for (final p in pieces)
                SizedBox(width: 48, height: 48, child: ChessPieceView(p)),
            ],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(ChessPieceView), findsNWidgets(12));
    },
  );

  testWidgets('home lists chess and opens it', (t) async {
    await t.pumpWidget(const ChessGoApp());
    await t.tap(find.text('Chess'));
    await t.pumpAndSettle();
    expect(_board, findsOneWidget);
    expect(_status(t), 'White to move');
  });

  testWidgets('tap shows legal hints, second tap moves and sets slide', (
    t,
  ) async {
    await _pumpScreen(t);
    await _tap(t, 'e2');
    expect(_boardWidget(t).hints, {
      const BoardCoord(4, 2),
      const BoardCoord(4, 3),
    });
    await _tap(t, 'e4');
    expect(find.byKey(ChessKeys.pieceAt('e4')), findsOneWidget);
    expect(find.byKey(ChessKeys.pieceAt('e2')), findsNothing);
    expect(_boardWidget(t).lastMove, [
      const BoardCoord(4, 1),
      const BoardCoord(4, 3),
    ]);
    expect(_boardWidget(t).slides, {
      const BoardCoord(4, 3): const BoardCoord(4, 1),
    });
    expect(_status(t), 'Black to move');
  });

  testWidgets('illegal target clears selection, no move', (t) async {
    await _pumpScreen(t);
    await _tap(t, 'e2');
    await _tap(t, 'e5');
    expect(_boardWidget(t).selected, isNull);
    expect(find.byKey(ChessKeys.pieceAt('e2')), findsOneWidget);
  });

  testWidgets('cannot select opponent piece', (t) async {
    await _pumpScreen(t);
    await _tap(t, 'e7');
    expect(_boardWidget(t).selected, isNull);
  });

  testWidgets('drag and drop moves a piece without slide animation', (t) async {
    await _pumpScreen(t);
    final start = _screenCenter(t, 'g1');
    final g = await t.startGesture(start);
    await g.moveTo(start + const Offset(0, -20));
    await t.pump();
    await g.moveTo(_screenCenter(t, 'f3'));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(ChessKeys.pieceAt('f3')), findsOneWidget);
    expect(_boardWidget(t).slides, isEmpty);
    expect(_status(t), 'Black to move');
  });

  testWidgets('tap-castling populates king and rook slides, drag clears them', (
    t,
  ) async {
    await _pumpScreen(t, fen: 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    await _tap(t, 'e1');
    await _tap(t, 'g1');
    expect(find.byKey(ChessKeys.pieceAt('g1')), findsOneWidget);
    expect(find.byKey(ChessKeys.pieceAt('f1')), findsOneWidget);
    expect(_boardWidget(t).slides, {
      const BoardCoord(6, 0): const BoardCoord(4, 0),
      const BoardCoord(5, 0): const BoardCoord(7, 0),
    });

    final start = _screenCenter(t, 'e8');
    final g = await t.startGesture(start);
    await g.moveTo(start + const Offset(0, 20));
    await t.pump();
    await g.moveTo(_screenCenter(t, 'c8'));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(ChessKeys.pieceAt('c8')), findsOneWidget);
    expect(find.byKey(ChessKeys.pieceAt('d8')), findsOneWidget);
    expect(_boardWidget(t).slides, isEmpty);
  });

  testWidgets('dragging piece off-board does not move or crash', (t) async {
    await _pumpScreen(t);
    final start = _screenCenter(t, 'g1');
    final g = await t.startGesture(start);
    await g.moveTo(start + const Offset(0, -20));
    await t.pump();
    await g.moveTo(const Offset(-50, -50));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(ChessKeys.pieceAt('g1')), findsOneWidget);
    expect(_boardWidget(t).lastMove, isEmpty);
    expect(_boardWidget(t).slides, isEmpty);
    expect(_status(t), 'White to move');
  });

  testWidgets('promotion dialog picks piece', (t) async {
    await _pumpScreen(t, fen: '8/P6k/8/8/8/8/8/K7 w - - 0 1');
    await _tap(t, 'a7');
    await _tap(t, 'a8');
    expect(find.text('Promote to'), findsOneWidget);
    await t.tap(find.byKey(ChessKeys.promote(Role.knight)));
    await t.pumpAndSettle();
    final piece = t.widget<ChessPieceView>(find.byKey(ChessKeys.pieceAt('a8')));
    expect(piece.piece, const Piece(Side.white, Role.knight));
  });

  testWidgets('checkmate status and undo', (t) async {
    await _pumpScreen(t);
    for (final (a, b) in [
      ('f2', 'f3'),
      ('e7', 'e5'),
      ('g2', 'g4'),
      ('d8', 'h4'),
    ]) {
      await _tap(t, a);
      await _tap(t, b);
    }
    expect(_status(t), 'Checkmate. Black wins');
    expect(_boardWidget(t).check, const BoardCoord(4, 0));
    await t.tap(find.byTooltip('Undo'));
    await t.pumpAndSettle();
    expect(_status(t), 'Black to move');
  });

  testWidgets('flip inverts board screen coordinates', (t) async {
    await _pumpScreen(t);
    expect(_screenCenter(t, 'd7', flipped: true), _screenCenter(t, 'e2'));
    expect(_screenCenter(t, 'e2', flipped: true), _screenCenter(t, 'd7'));
    expect(_screenCenter(t, 'h8', flipped: true), _screenCenter(t, 'a1'));
    await t.tap(find.byTooltip('Flip board'));
    await t.pumpAndSettle();
    expect(_boardWidget(t).flipped, isTrue);
    await _tap(t, 'd7', flipped: true);
    expect(_boardWidget(t).selected, isNull);
    await _tap(t, 'e2', flipped: true);
    expect(_boardWidget(t).selected, const BoardCoord(4, 1));
  });
}
