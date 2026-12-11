import 'package:chess_go/games/go/go.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('go', () {
    test('captures a surrounded stone', () {
      final g = GoGame(size: 9);
      // B c(1,1) is surrounded by white on four sides.
      for (final (c, r) in [(1, 1), (1, 2), (8, 8), (0, 1), (8, 7), (2, 1)]) {
        expect(g.play(g.index(c, r)), isNull);
      }
      expect(g.board[g.index(1, 1)], Stone.black);
      g.pass(); // black
      expect(g.play(g.index(1, 0)), isNull); // white captures
      expect(g.board[g.index(1, 1)], isNull);
      expect(g.captures[Stone.white.index], 1);
    });

    test('suicide is illegal, capturing is not suicide', () {
      final g = GoGame(size: 9);
      // White stones around (0,0): (1,0) and (0,1).
      g.play(g.index(5, 5)); // B
      g.play(g.index(1, 0)); // W
      g.play(g.index(5, 6)); // B
      g.play(g.index(0, 1)); // W
      expect(g.whyIllegal(g.index(0, 0)), GoIllegal.suicide);
      expect(g.whyIllegal(g.index(1, 0)), GoIllegal.occupied);

      // Black surrounds both white stones so (0,0) has 0 liberties on its own
      // but captures (1,0) and (0,1).
      g.play(g.index(2, 0)); // B
      g.pass(); // W
      g.play(g.index(1, 1)); // B
      g.pass(); // W
      g.play(g.index(0, 2)); // B
      g.pass(); // W
      expect(g.play(g.index(0, 0)), isNull);
      expect(g.board[g.index(0, 0)], Stone.black);
      expect(g.board[g.index(1, 0)], isNull);
      expect(g.board[g.index(0, 1)], isNull);
      expect(g.captures[Stone.black.index], 2);
    });

    test('superko forbids immediate ko recapture', () {
      final g = GoGame(size: 9);
      for (final m in [
        (1, 2), (2, 2), (0, 1), (1, 1), (1, 0), (3, 1), null, (2, 0), //
      ]) {
        if (m == null) {
          g.pass();
        } else {
          expect(g.play(g.index(m.$1, m.$2)), isNull, reason: '$m');
        }
      }
      expect(g.play(g.index(2, 1)), isNull); // black takes the ko
      expect(g.board[g.index(1, 1)], isNull);
      expect(g.play(g.index(1, 1)), GoIllegal.superko);
      // After a ko threat elsewhere white may retake.
      g.play(g.index(7, 7));
      g.play(g.index(7, 6));
      expect(g.play(g.index(1, 1)), isNull);
      expect(g.board[g.index(2, 1)], isNull);
    });

    test('positional superko forbids multi-move cycle across two kos', () {
      final g = GoGame(size: 9);
      // Ko 1 at (1,1)/(2,1): W at (1,1) ready to be captured by B at (2,1).
      // Ko 2 at (1,6)/(2,6): B at (2,6) ready to be captured by W at (1,6).
      final blacks = [
        (1, 2), (0, 1), (1, 0), // Ko 1 surround
        (1, 7), (0, 6), (1, 5), (2, 6), // Ko 2 surround + stone
      ];
      final whites = [
        (2, 2), (3, 1), (2, 0), (1, 1), // Ko 1 surround + stone
        (2, 7), (3, 6), (2, 5), // Ko 2 surround
      ];
      for (var i = 0; i < blacks.length; i++) {
        expect(g.play(g.index(blacks[i].$1, blacks[i].$2)), isNull);
        expect(g.play(g.index(whites[i].$1, whites[i].$2)), isNull);
      }
      // S0: (W@(1,1), B@(2,6)), black to move.
      expect(g.play(g.index(2, 1)), isNull); // S1: (B@(2,1), B@(2,6))
      expect(g.play(g.index(1, 6)), isNull); // S2: (B@(2,1), W@(1,6))
      g.pass(); // S2 with white to move
      expect(g.play(g.index(1, 1)), isNull); // S4: (W@(1,1), W@(1,6))
      // Playing (2,6) would capture (1,6) and recreate S0 from 5 plies ago.
      expect(g.play(g.index(2, 6)), GoIllegal.superko);
    });

    test('resign ends game and undo clears resignation', () {
      final g = GoGame(size: 9);
      g.play(g.index(4, 4));
      g.resign();
      expect(g.resigned, Stone.white);
      expect(g.over, isTrue);
      expect(g.scoring, isFalse);
      expect(g.play(g.index(3, 3)), GoIllegal.gameOver);

      expect(g.undo(), isTrue);
      expect(g.resigned, isNull);
      expect(g.over, isFalse);
      expect(g.turn, Stone.white);
      expect(g.play(g.index(3, 3)), isNull);
    });

    test('undo restores board and superko history', () {
      final g = GoGame(size: 9);
      g.play(g.index(4, 4));
      g.play(g.index(3, 3));
      expect(g.undo(), isTrue);
      expect(g.board[g.index(3, 3)], isNull);
      expect(g.turn, Stone.white);
      expect(g.play(g.index(3, 3)), isNull);
    });

    test('area scoring with komi and dead stones', () {
      final g = GoGame(size: 9);
      for (var r = 0; r < 9; r++) {
        g.play(g.index(3, r));
        g.play(g.index(5, r));
      }
      // A lone white stone inside black's area.
      g.pass();
      g.play(g.index(0, 0));
      g.pass();
      g.pass();
      expect(g.scoring, isTrue);
      // White (0,0) has 2 liberties so it is not guessed dead.
      expect(g.dead, isEmpty);
      var s = g.score();
      expect(s.black, 9); // area at cols 0..2 is shared, so neutral
      expect(s.white, 36 + 1);
      g.toggleDead(g.index(0, 0));
      s = g.score();
      expect(s.black, 36);
      expect(s.white, 36);
      expect(s.result, 'W+7.5');
      g.toggleDead(g.index(0, 0));
      expect(g.dead, isEmpty);
    });

    test('empty board goes to white by komi', () {
      final g = GoGame(size: 9)
        ..pass()
        ..pass();
      expect(g.score().result, 'W+7.5');
      expect(g.play(0), GoIllegal.gameOver);
    });

    test('star points and invalid board size assertion', () {
      expect(GoGame(size: 19).starPoints.length, 9);
      expect(GoGame(size: 13).starPoints.length, 9);
      expect(GoGame(size: 9).starPoints.length, 5);
      expect(() => GoGame(size: 4), throwsAssertionError);
    });
  });
}
