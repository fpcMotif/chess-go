import 'package:chess_go/board/board_widget.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {double width = 450, double height = 500}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(width: width, height: height, child: child),
      ),
    );

Offset _pointCenter(
  WidgetTester t,
  Finder board,
  int files,
  int ranks,
  int file,
  int rank,
) {
  final rect = t.getRect(board);
  final cell = rect.width / files;
  return rect.topLeft +
      Offset((file + 0.5) * cell, (ranks - 1 - rank + 0.5) * cell);
}

void main() {
  group('BoardMode.intersections', () {
    testWidgets('maps taps unflipped and flipped', (t) async {
      final tapped = <BoardCoord>[];
      const key = ValueKey('intersections');
      final board = find.byKey(key);

      await t.pumpWidget(
        _host(
          BoardWidget(
            key: key,
            files: 9,
            ranks: 9,
            mode: BoardMode.intersections,
            starPoints: const [BoardCoord(2, 2), BoardCoord(4, 4)],
            onTap: tapped.add,
          ),
        ),
      );
      await t.tapAt(_pointCenter(t, board, 9, 9, 0, 0));
      await t.tapAt(_pointCenter(t, board, 9, 9, 8, 8));
      expect(tapped, const [BoardCoord(0, 0), BoardCoord(8, 8)]);

      tapped.clear();
      await t.pumpWidget(
        _host(
          BoardWidget(
            key: key,
            files: 9,
            ranks: 9,
            mode: BoardMode.intersections,
            flipped: true,
            starPoints: const [BoardCoord(2, 2), BoardCoord(4, 4)],
            onTap: tapped.add,
          ),
        ),
      );
      await t.tapAt(_pointCenter(t, board, 9, 9, 0, 0));
      await t.tapAt(_pointCenter(t, board, 9, 9, 8, 8));
      expect(tapped, const [BoardCoord(8, 8), BoardCoord(0, 0)]);
    });

    testWidgets('drag and drop reports on-board and off-board drops', (
      t,
    ) async {
      final drops = <(BoardCoord, BoardCoord?)>[];
      const key = ValueKey('drag-intersections');
      final board = find.byKey(key);

      await t.pumpWidget(
        _host(
          BoardWidget(
            key: key,
            files: 9,
            ranks: 10,
            mode: BoardMode.intersections,
            xiangqiMarks: true,
            pieces: {
              const BoardCoord(1, 2): const SizedBox(key: ValueKey('p1')),
              const BoardCoord(4, 2): const SizedBox(key: ValueKey('p2')),
            },
            lastMove: const [BoardCoord(1, 0), BoardCoord(1, 2)],
            selected: const BoardCoord(1, 2),
            hints: {const BoardCoord(4, 2), const BoardCoord(1, 5)},
            check: const BoardCoord(4, 9),
            canDrag: (c) => c == const BoardCoord(1, 2),
            onDrop: (from, to) => drops.add((from, to)),
          ),
        ),
      );

      // Drag draggable piece to another intersection.
      final start = _pointCenter(t, board, 9, 10, 1, 2);
      final dest = _pointCenter(t, board, 9, 10, 4, 2);
      final g1 = await t.startGesture(start);
      await g1.moveTo(start + const Offset(20, 0));
      await t.pump();
      await g1.moveTo(dest);
      await t.pump();
      await g1.up();
      await t.pump();
      expect(drops, [(const BoardCoord(1, 2), const BoardCoord(4, 2))]);

      // Drag off-board yields null destination.
      drops.clear();
      final rect = t.getRect(board);
      final g2 = await t.startGesture(start);
      await g2.moveTo(start + const Offset(-20, 0));
      await t.pump();
      await g2.moveTo(rect.topLeft - const Offset(40, 40));
      await t.pump();
      await g2.up();
      await t.pump();
      expect(drops, [(const BoardCoord(1, 2), null)]);

      // Non-draggable piece ignores drag.
      drops.clear();
      final blocked = _pointCenter(t, board, 9, 10, 4, 2);
      final g3 = await t.startGesture(blocked);
      await g3.moveTo(blocked + const Offset(20, 0));
      await t.pump();
      await g3.up();
      await t.pump();
      expect(drops, isEmpty);
    });
  });

  group('BoardMode.squares', () {
    testWidgets('renders non-checkered grid, hints, and slide animation', (
      t,
    ) async {
      const key = ValueKey('squares-board');
      const pieceKey = ValueKey('sliding-piece');

      await t.pumpWidget(
        _host(
          BoardWidget(
            key: key,
            files: 9,
            ranks: 9,
            checkered: false,
            pieces: {
              const BoardCoord(4, 4): const SizedBox(key: pieceKey),
              const BoardCoord(4, 5): const SizedBox(
                key: ValueKey('target-piece'),
              ),
            },
            hints: {const BoardCoord(4, 5), const BoardCoord(4, 3)},
            slides: {const BoardCoord(4, 4): const BoardCoord(4, 2)},
            slideToken: 1,
            slideDuration: const Duration(milliseconds: 200),
          ),
        ),
      );

      expect(find.byType(TweenAnimationBuilder<Offset>), findsOneWidget);
      final startY = t.getTopLeft(find.byKey(pieceKey)).dy;
      await t.pump(const Duration(milliseconds: 100));
      final midY = t.getTopLeft(find.byKey(pieceKey)).dy;
      await t.pumpAndSettle();
      final endY = t.getTopLeft(find.byKey(pieceKey)).dy;

      // Rank 2 is lower on screen (larger dy) than rank 4.
      expect(midY, lessThan(startY));
      expect(endY, lessThan(midY));
    });
  });

  group('constructor assertions', () {
    test('rejects invalid dimensions and mode-incompatible options', () {
      expect(() => BoardWidget(files: 0, ranks: 8), throwsAssertionError);
      expect(() => BoardWidget(files: 8, ranks: 0), throwsAssertionError);
      expect(
        () => BoardWidget(
          files: 9,
          ranks: 9,
          mode: BoardMode.intersections,
          checkered: false,
        ),
        throwsAssertionError,
      );
      expect(
        () => BoardWidget(
          files: 8,
          ranks: 8,
          starPoints: const [BoardCoord(3, 3)],
        ),
        throwsAssertionError,
      );
      expect(
        () => BoardWidget(files: 9, ranks: 10, xiangqiMarks: true),
        throwsAssertionError,
      );
      expect(
        () => BoardWidget(
          files: 9,
          ranks: 9,
          mode: BoardMode.intersections,
          xiangqiMarks: true,
        ),
        throwsAssertionError,
      );
      expect(() => BoardCoord(-1, 0), throwsAssertionError);
      expect(() => BoardCoord(0, -1), throwsAssertionError);
    });
  });
}
