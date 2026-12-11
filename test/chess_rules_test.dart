import 'dart:convert';

import 'package:chess_go/games/chess/chess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/chess_vectors_data.dart';

void main() {
  final spec = jsonDecode(chessVectorsJson) as Map<String, Object?>;

  test('spec schemaVersion is 1', () {
    expect(spec['schemaVersion'], 1);
  });

  test('spec perft including extendedCounts', () {
    final entries = spec['perft']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final id = item['id']! as String;
      final pos = Position.fromFen(item['fen']! as String);
      expect(pos.perft(0), 1, reason: '$id depth 0');
      final counts = item['counts']! as List<Object?>;
      for (var d = 0; d < counts.length; d++) {
        expect(
          pos.perft(d + 1),
          counts[d]! as int,
          reason: '$id depth ${d + 1}',
        );
      }
      if (item['extendedCounts'] case final Map<String, Object?> ext) {
        for (final MapEntry(:key, :value) in ext.entries) {
          final depth = int.parse(key);
          expect(
            pos.perft(depth),
            value! as int,
            reason: '$id extended depth $depth',
          );
        }
      }
    }
  });

  test('spec fenRoundTrip', () {
    final fens = spec['fenRoundTrip']! as List<Object?>;
    expect(fens, isNotEmpty);
    for (final item in fens) {
      final fen = item! as String;
      expect(Position.fromFen(fen).fen, fen);
    }
  });

  test('spec invalidFens', () {
    final entries = spec['invalidFens']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final id = item['id']! as String;
      final fen = item['fen']! as String;
      expect(
        () => Position.fromFen(fen),
        throwsFormatException,
        reason: '$id: $fen',
      );
    }
  });

  test('spec uciParsing valid and invalid', () {
    final uci = spec['uciParsing']! as Map<String, Object?>;
    final valid = uci['valid']! as List<Object?>;
    final invalid = uci['invalid']! as List<Object?>;
    expect(valid, isNotEmpty);
    expect(invalid, isNotEmpty);

    for (final entry in valid) {
      final item = entry! as Map<String, Object?>;
      final raw = item['uci']! as String;
      final move = Move.fromUci(raw);
      expect(move.from, parseSquare(item['from']! as String), reason: raw);
      expect(move.to, parseSquare(item['to']! as String), reason: raw);
      final promo = item['promotion'] as String?;
      expect(
        move.promotion,
        promo == null ? null : Role.fromLetter(promo),
        reason: raw,
      );
      expect(move.uci, raw);
    }

    for (final entry in invalid) {
      final bad = entry! as String;
      expect(() => Move.fromUci(bad), throwsFormatException, reason: bad);
    }
  });

  test('spec moveGeneration and castlingRookHop', () {
    final entries = spec['moveGeneration']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final id = item['id']! as String;
      final pos = Position.fromFen(item['fen']! as String);
      final from = parseSquare(item['from']! as String);
      final moves = pos.movesFrom(from);
      final targets = {for (final m in moves) m.to.algebraic};

      if (item['expectedTargets'] case final List<Object?> expected) {
        expect(targets, {for (final t in expected) t! as String}, reason: id);
      }
      if (item['mustIncludeTargets'] case final List<Object?> included) {
        expect(
          targets,
          containsAll([for (final t in included) t! as String]),
          reason: id,
        );
      }
      if (item['mustExcludeTargets'] case final List<Object?> excluded) {
        for (final t in excluded) {
          final sq = t! as String;
          expect(targets.contains(sq), isFalse, reason: '$id must exclude $sq');
        }
      }
      if (item['rookHops'] case final Map<String, Object?> hops) {
        for (final MapEntry(key: uci, value: rawHop) in hops.entries) {
          final hopMap = rawHop! as Map<String, Object?>;
          final hop = pos.castlingRookHop(Move.fromUci(uci));
          expect(hop, isNotNull, reason: '$id rookHop $uci');
          expect(
            hop!.from,
            parseSquare(hopMap['from']! as String),
            reason: '$id rookHop.from $uci',
          );
          expect(
            hop.to,
            parseSquare(hopMap['to']! as String),
            reason: '$id rookHop.to $uci',
          );
        }
        for (final m in moves) {
          if (!hops.containsKey(m.uci)) {
            expect(
              pos.castlingRookHop(m),
              isNull,
              reason: '$id non-castling ${m.uci}',
            );
          }
        }
      }
    }
  });

  test('spec san formatting and parseSan aliases', () {
    final entries = spec['san']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final id = item['id']! as String;
      final pos = Position.fromFen(item['fen']! as String);
      final move = Move.fromUci(item['uci']! as String);
      expect(pos.san(move), item['san']! as String, reason: id);
      final aliases = item['aliases']! as List<Object?>;
      for (final rawAlias in aliases) {
        final alias = rawAlias! as String;
        expect(pos.parseSan(alias), move, reason: '$id alias $alias');
      }
    }
  });

  test('spec insufficientMaterial', () {
    final entries = spec['insufficientMaterial']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final fen = item['fen']! as String;
      final expected = item['expected']! as bool;
      expect(
        Position.fromFen(fen).isInsufficientMaterial,
        expected,
        reason: fen,
      );
    }
  });

  test('spec gameSequences', () {
    final entries = spec['gameSequences']! as List<Object?>;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final item = entry! as Map<String, Object?>;
      final id = item['id']! as String;
      final start = item['startFen'] as String?;
      final game = ChessGame(start == null ? null : Position.fromFen(start));
      for (final rawSan in item['sans']! as List<Object?>) {
        game.playSan(rawSan! as String);
      }
      if (item['expectedFinalFen'] case final String expectedFen) {
        expect(game.position.fen, expectedFen, reason: '$id finalFen');
      }
      if (item['expectedLastSan'] case final String expectedSan) {
        expect(game.sanHistory.last, expectedSan, reason: '$id lastSan');
      }
      final expectedOutcome = item['expectedOutcome'] as String?;
      expect(
        game.outcome,
        expectedOutcome == null ? null : Outcome.values.byName(expectedOutcome),
        reason: '$id outcome',
      );
      final expectedWinner = item['expectedWinner'] as String?;
      expect(
        game.winner,
        expectedWinner == null ? null : Side.values.byName(expectedWinner),
        reason: '$id winner',
      );
      if (item.containsKey('outcomeAfterUndo')) {
        expect(game.undo(), isTrue, reason: '$id undo');
        final afterUndo = item['outcomeAfterUndo'] as String?;
        expect(
          game.outcome,
          afterUndo == null ? null : Outcome.values.byName(afterUndo),
          reason: '$id outcomeAfterUndo',
        );
      }
    }
  });

  test('Square corner indices and coordinates', () {
    expect(Squares.a1, 0);
    expect(Squares.h1, 7);
    expect(Squares.a8, 56);
    expect(Squares.h8, 63);

    expect(parseSquare('a1'), const Square(0));
    expect(parseSquare('h1'), const Square(7));
    expect(parseSquare('a8'), const Square(56));
    expect(parseSquare('h8'), const Square(63));

    expect(
      (Squares.a1.file, Squares.a1.rank, Squares.a1.algebraic),
      (0, 0, 'a1'),
    );
    expect(
      (Squares.h1.file, Squares.h1.rank, Squares.h1.algebraic),
      (7, 0, 'h1'),
    );
    expect(
      (Squares.a8.file, Squares.a8.rank, Squares.a8.algebraic),
      (0, 7, 'a8'),
    );
    expect(
      (Squares.h8.file, Squares.h8.rank, Squares.h8.algebraic),
      (7, 7, 'h8'),
    );
  });

  test('CastlingRights methods and king move rights update', () {
    expect(CastlingRights.none.isEmpty, isTrue);
    expect(CastlingRights.none.toFen(), '-');
    expect(CastlingRights.none.has(0), isFalse);
    expect(CastlingRights.none.has(Castling.whiteKing), isFalse);

    expect(CastlingRights.all.isEmpty, isFalse);
    expect(CastlingRights.all.toFen(), 'KQkq');
    expect(CastlingRights.all.has(Castling.white), isTrue);
    expect(CastlingRights.all.has(Castling.black), isTrue);

    final mixed = Castling.none
        .withFlags(Castling.whiteKing)
        .withFlags(Castling.blackQueen);
    expect(mixed.isEmpty, isFalse);
    expect(mixed.has(Castling.whiteKing), isTrue);
    expect(mixed.has(Castling.whiteQueen), isFalse);
    expect(mixed.has(Castling.blackQueen), isTrue);
    expect(mixed.toFen(), 'Kq');

    final blackOnly = Castling.all.without(Castling.white);
    expect(blackOnly.has(Castling.whiteKing), isFalse);
    expect(blackOnly.has(Castling.black), isTrue);
    expect(blackOnly.toFen(), 'kq');
    expect(blackOnly.without(Castling.black).isEmpty, isTrue);

    final pos = Position.fromFen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    final after = pos.play(Move.fromUci('e1g1'));
    expect(after[Squares.f1], const Piece(Side.white, Role.rook));
    expect(after.castling, Castling.black);
    expect(after.castling.toFen(), 'kq');
  });

  test('capturedSquare handles quiet move, normal capture, and en passant', () {
    expect(Position.initial().capturedSquare(Move.fromUci('e2e4')), isNull);

    final normal = Position.fromFen('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1');
    expect(normal.capturedSquare(Move.fromUci('e4d5')), parseSquare('d5'));

    final whiteEp = Position.fromFen('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1');
    expect(whiteEp.capturedSquare(Move.fromUci('e5d6')), parseSquare('d5'));

    final blackEp = Position.fromFen('4k3/8/8/8/3pP3/8/8/4K3 b - e3 0 1');
    expect(blackEp.capturedSquare(Move.fromUci('d4e3')), parseSquare('e4'));
  });

  test('stalemate and illegal move rejection', () {
    final stalematePos = Position.fromFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
    expect(stalematePos.isStalemate, isTrue);
    expect(stalematePos.isCheckmate, isFalse);
    expect(ChessGame(stalematePos).outcome, Outcome.stalemate);

    expect(
      () => Position.initial().play(Move.fromUci('e2e5')),
      throwsArgumentError,
    );
    expect(() => Position.initial().parseSan('Nxe5'), throwsFormatException);
  });
}
