enum Side {
  white,
  black;

  Side get opposite => this == white ? black : white;
}

enum Role {
  pawn('p'),
  knight('n'),
  bishop('b'),
  rook('r'),
  queen('q'),
  king('k');

  const Role(this.letter);
  final String letter;

  static const List<Role> promotionRoles = [
    Role.queen,
    Role.rook,
    Role.bishop,
    Role.knight,
  ];

  static Role? tryFromLetter(String c) {
    if (c.length != 1) return null;
    final lower = c.toLowerCase();
    for (final role in Role.values) {
      if (role.letter == lower) return role;
    }
    return null;
  }

  static Role fromLetter(String c) {
    final role = tryFromLetter(c);
    if (role == null) throw FormatException('bad piece role: $c');
    return role;
  }
}

class Piece {
  const Piece(this.side, this.role);
  final Side side;
  final Role role;

  String get fenChar =>
      side == Side.white ? role.letter.toUpperCase() : role.letter;

  @override
  bool operator ==(Object other) =>
      other is Piece && other.side == side && other.role == role;

  @override
  int get hashCode => side.index * 8 + role.index;

  @override
  String toString() => fenChar;
}

extension type const Square._(int index) implements int {
  const Square(this.index) : assert(index >= 0 && index < 64);

  int get file => index & 7;
  int get rank => index >> 3;
  String get algebraic => squareName(this);
}

abstract final class Squares {
  static const Square a1 = Square(0);
  static const Square c1 = Square(2);
  static const Square d1 = Square(3);
  static const Square e1 = Square(4);
  static const Square f1 = Square(5);
  static const Square g1 = Square(6);
  static const Square h1 = Square(7);
  static const Square a8 = Square(56);
  static const Square c8 = Square(58);
  static const Square d8 = Square(59);
  static const Square e8 = Square(60);
  static const Square f8 = Square(61);
  static const Square g8 = Square(62);
  static const Square h8 = Square(63);

  static Square kingHome(Side side) => side == Side.white ? e1 : e8;
}

int fileOf(int sq) => sq & 7;
int rankOf(int sq) => sq >> 3;

Square squareAt(int file, int rank) {
  assert(file >= 0 && file < 8 && rank >= 0 && rank < 8);
  return Square(rank * 8 + file);
}

String squareName(int sq) =>
    '${String.fromCharCode(97 + fileOf(sq))}${rankOf(sq) + 1}';

Square parseSquare(String s) {
  if (s.length != 2) throw FormatException('bad square: $s');
  final f = s.codeUnitAt(0) - 97;
  final r = s.codeUnitAt(1) - 49;
  if (f < 0 || f > 7 || r < 0 || r > 7) {
    throw FormatException('bad square: $s');
  }
  return squareAt(f, r);
}

class Move {
  const Move(int from, int to, {this.promotion})
    : assert(from >= 0 && from < 64 && to >= 0 && to < 64),
      from = from as Square,
      to = to as Square;

  final Square from;
  final Square to;
  final Role? promotion;

  String get uci =>
      '${squareName(from)}${squareName(to)}${promotion?.letter ?? ''}';

  static Move fromUci(String s) {
    if (s.length != 4 && s.length != 5) {
      throw FormatException('bad UCI move: $s');
    }
    final from = parseSquare(s.substring(0, 2));
    final to = parseSquare(s.substring(2, 4));
    Role? promotion;
    if (s.length == 5) {
      final role = Role.tryFromLetter(s[4]);
      if (role == null || !Role.promotionRoles.contains(role)) {
        throw FormatException('bad UCI promotion: $s');
      }
      promotion = role;
    }
    return Move(from, to, promotion: promotion);
  }

  @override
  bool operator ==(Object other) =>
      other is Move &&
      other.from == from &&
      other.to == to &&
      other.promotion == promotion;

  @override
  int get hashCode => Object.hash(from, to, promotion);

  @override
  String toString() => uci;
}

enum CastleSide {
  kingSide(
    kingDelta: 2,
    rookFromOffset: 3,
    rookToOffset: 1,
    emptyBetweenOffsets: [1, 2],
    kingTransitOffsets: [1, 2],
  ),
  queenSide(
    kingDelta: -2,
    rookFromOffset: -4,
    rookToOffset: -1,
    emptyBetweenOffsets: [-1, -2, -3],
    kingTransitOffsets: [-1, -2],
  );

  const CastleSide({
    required this.kingDelta,
    required this.rookFromOffset,
    required this.rookToOffset,
    required this.emptyBetweenOffsets,
    required this.kingTransitOffsets,
  });

  final int kingDelta;
  final int rookFromOffset;
  final int rookToOffset;
  final List<int> emptyBetweenOffsets;
  final List<int> kingTransitOffsets;

  static CastleSide? fromKingMove(int kingFrom, int kingTo) {
    if (kingFrom != Squares.e1 && kingFrom != Squares.e8) return null;
    return switch (kingTo - kingFrom) {
      2 => CastleSide.kingSide,
      -2 => CastleSide.queenSide,
      _ => null,
    };
  }

  RookHop rookHop(int kingFrom) => (
    side: this,
    from: Square(kingFrom + rookFromOffset),
    to: Square(kingFrom + rookToOffset),
  );
}

typedef RookHop = ({CastleSide side, Square from, Square to});

const List<(int, int)> _knightSteps = [
  (1, 2),
  (2, 1),
  (2, -1),
  (1, -2),
  (-1, -2),
  (-2, -1),
  (-2, 1),
  (-1, 2),
];

const List<(int, int)> _kingSteps = [
  (1, 0),
  (1, 1),
  (0, 1),
  (-1, 1),
  (-1, 0),
  (-1, -1),
  (0, -1),
  (1, -1),
];

const List<(int, int)> _rookDirs = [(1, 0), (0, 1), (-1, 0), (0, -1)];
const List<(int, int)> _bishopDirs = [(1, 1), (-1, 1), (-1, -1), (1, -1)];

const String startFen =
    'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

abstract final class Castling {
  static const CastlingRights none = CastlingRights(0);
  static const CastlingRights whiteKing = CastlingRights(1);
  static const CastlingRights whiteQueen = CastlingRights(2);
  static const CastlingRights blackKing = CastlingRights(4);
  static const CastlingRights blackQueen = CastlingRights(8);
  static const CastlingRights white = CastlingRights(3);
  static const CastlingRights black = CastlingRights(12);
  static const CastlingRights all = CastlingRights(15);
}

extension type const CastlingRights(int rawValue) implements int {
  static const CastlingRights none = Castling.none;
  static const CastlingRights all = Castling.all;

  bool get isEmpty => rawValue == 0;

  bool has(int flag) => flag != 0 && (rawValue & flag) == flag;

  CastlingRights withFlags(int flags) => CastlingRights(rawValue | flags);

  CastlingRights without(int flags) => CastlingRights(rawValue & ~flags);

  String toFen() {
    if (rawValue == 0) return '-';
    final sb = StringBuffer();
    if (has(Castling.whiteKing)) sb.write('K');
    if (has(Castling.whiteQueen)) sb.write('Q');
    if (has(Castling.blackKing)) sb.write('k');
    if (has(Castling.blackQueen)) sb.write('q');
    return sb.isEmpty ? '-' : sb.toString();
  }
}

class Position {
  Position._(
    this.board,
    this.turn,
    this.castling,
    this.epSquare,
    this.halfmoves,
    this.fullmoves,
  );

  static final RegExp _ws = RegExp(r'\s+');
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  final List<Piece?> board;
  final Side turn;
  final CastlingRights castling;
  final Square? epSquare;
  final int halfmoves;
  final int fullmoves;

  factory Position.initial() => Position.fromFen(startFen);

  factory Position.fromFen(String fen) {
    final trimmed = fen.trim();
    if (trimmed.isEmpty) throw FormatException('bad FEN: $fen');
    final parts = trimmed.split(_ws);
    if (parts.length < 4 || parts.length > 6) {
      throw FormatException('bad FEN: $fen');
    }

    final board = List<Piece?>.filled(64, null);
    final rows = parts[0].split('/');
    if (rows.length != 8) throw FormatException('bad FEN board: $fen');
    for (var i = 0; i < 8; i++) {
      final rank = 7 - i;
      final row = rows[i];
      var file = 0;
      var prevWasDigit = false;
      for (var j = 0; j < row.length; j++) {
        final code = row.codeUnitAt(j);
        if (code >= 49 && code <= 56) {
          if (prevWasDigit) throw FormatException('bad FEN row: $row');
          file += code - 48;
          prevWasDigit = true;
        } else {
          prevWasDigit = false;
          if (file >= 8) throw FormatException('bad FEN row: $row');
          final isUpper = code >= 65 && code <= 90;
          final isLower = code >= 97 && code <= 122;
          if (!isUpper && !isLower) {
            throw FormatException('bad FEN row: $row');
          }
          final role = Role.fromLetter(row[j]);
          board[squareAt(file, rank)] = Piece(
            isUpper ? Side.white : Side.black,
            role,
          );
          file++;
        }
      }
      if (file != 8) throw FormatException('bad FEN row: $row');
    }

    final Side turn;
    switch (parts[1]) {
      case 'w':
        turn = Side.white;
      case 'b':
        turn = Side.black;
      default:
        throw FormatException('bad FEN active color: ${parts[1]}');
    }

    var castling = Castling.none;
    if (parts[2] != '-') {
      if (parts[2].isEmpty) throw FormatException('bad FEN castling: $fen');
      final seen = <int>{};
      for (var i = 0; i < parts[2].length; i++) {
        final code = parts[2].codeUnitAt(i);
        if (!seen.add(code)) {
          throw FormatException('duplicate FEN castling: ${parts[2]}');
        }
        switch (parts[2][i]) {
          case 'K':
            castling = castling.withFlags(Castling.whiteKing);
          case 'Q':
            castling = castling.withFlags(Castling.whiteQueen);
          case 'k':
            castling = castling.withFlags(Castling.blackKing);
          case 'q':
            castling = castling.withFlags(Castling.blackQueen);
          default:
            throw FormatException('bad FEN castling: ${parts[2]}');
        }
      }
    }

    Square? ep;
    if (parts[3] != '-') {
      final sq = parseSquare(parts[3]);
      final expectedRank = turn == Side.white ? 5 : 2;
      if (rankOf(sq) != expectedRank) {
        throw FormatException('bad FEN ep square: ${parts[3]}');
      }
      ep = sq;
    }

    var half = 0;
    if (parts.length > 4) {
      if (!_digitsOnly.hasMatch(parts[4])) {
        throw FormatException('bad FEN halfmoves: ${parts[4]}');
      }
      half = int.parse(parts[4]);
    }

    var full = 1;
    if (parts.length > 5) {
      if (!_digitsOnly.hasMatch(parts[5])) {
        throw FormatException('bad FEN fullmoves: ${parts[5]}');
      }
      full = int.parse(parts[5]);
      if (full < 1) {
        throw FormatException('bad FEN fullmoves: ${parts[5]}');
      }
    }

    return Position._(List.unmodifiable(board), turn, castling, ep, half, full);
  }

  String get fen {
    final rows = <String>[];
    for (var rank = 7; rank >= 0; rank--) {
      final sb = StringBuffer();
      var empty = 0;
      for (var file = 0; file < 8; file++) {
        final p = board[squareAt(file, rank)];
        if (p == null) {
          empty++;
        } else {
          if (empty > 0) sb.write(empty);
          empty = 0;
          sb.write(p.fenChar);
        }
      }
      if (empty > 0) sb.write(empty);
      rows.add(sb.toString());
    }
    final ep = epSquare == null ? '-' : squareName(epSquare!);
    return '${rows.join('/')} ${turn == Side.white ? 'w' : 'b'} '
        '${castling.toFen()} $ep $halfmoves $fullmoves';
  }

  String get repetitionKey => fen.split(' ').take(4).join(' ');

  Piece? operator [](int sq) => board[sq];

  Square? kingSquare(Side side) {
    for (var sq = 0; sq < 64; sq++) {
      final p = board[sq];
      if (p != null && p.role == Role.king && p.side == side) {
        return Square(sq);
      }
    }
    return null;
  }

  bool _isEnPassant(Move m) {
    final ep = epSquare;
    if (ep == null || m.to != ep || board[m.to] != null) return false;
    final mover = board[m.from];
    if (mover == null || mover.role != Role.pawn) return false;
    final dir = mover.side == Side.white ? 1 : -1;
    if ((fileOf(m.to) - fileOf(m.from)).abs() != 1 ||
        rankOf(m.to) - rankOf(m.from) != dir) {
      return false;
    }
    final victimSq = squareAt(fileOf(m.to), rankOf(m.from));
    return board[victimSq] == Piece(mover.side.opposite, Role.pawn);
  }

  RookHop? castlingRookHop(Move m) {
    final king = board[m.from];
    if (king == null || king.role != Role.king) return null;
    if (m.from != Squares.kingHome(king.side)) return null;
    return CastleSide.fromKingMove(m.from, m.to)?.rookHop(m.from);
  }

  Square? capturedSquare(Move m) {
    if (board[m.to] != null) return m.to;
    if (_isEnPassant(m)) {
      return squareAt(fileOf(m.to), rankOf(m.from));
    }
    return null;
  }

  bool isAttacked(int sq, Side by) {
    final f = fileOf(sq), r = rankOf(sq);
    Piece? at(int df, int dr) {
      final nf = f + df, nr = r + dr;
      if (nf < 0 || nf > 7 || nr < 0 || nr > 7) return null;
      return board[squareAt(nf, nr)];
    }

    bool isA(Piece? p, Role role) =>
        p != null && p.side == by && p.role == role;

    final pawnDr = by == Side.white ? -1 : 1;
    if (isA(at(-1, pawnDr), Role.pawn) || isA(at(1, pawnDr), Role.pawn)) {
      return true;
    }
    for (final (df, dr) in _knightSteps) {
      if (isA(at(df, dr), Role.knight)) return true;
    }
    for (final (df, dr) in _kingSteps) {
      if (isA(at(df, dr), Role.king)) return true;
    }
    bool slide(List<(int, int)> dirs, Role a, Role b) {
      for (final (df, dr) in dirs) {
        var nf = f + df, nr = r + dr;
        while (nf >= 0 && nf < 8 && nr >= 0 && nr < 8) {
          final p = board[squareAt(nf, nr)];
          if (p != null) {
            if (p.side == by && (p.role == a || p.role == b)) return true;
            break;
          }
          nf += df;
          nr += dr;
        }
      }
      return false;
    }

    return slide(_rookDirs, Role.rook, Role.queen) ||
        slide(_bishopDirs, Role.bishop, Role.queen);
  }

  bool get isCheck {
    final k = kingSquare(turn);
    return k != null && isAttacked(k, turn.opposite);
  }

  List<Move> _pseudoLegal() {
    final moves = <Move>[];
    final us = turn, them = turn.opposite;
    for (var from = 0; from < 64; from++) {
      final p = board[from];
      if (p == null || p.side != us) continue;
      final f = fileOf(from), r = rankOf(from);

      void addStep(int df, int dr) {
        final nf = f + df, nr = r + dr;
        if (nf < 0 || nf > 7 || nr < 0 || nr > 7) return;
        final to = squareAt(nf, nr);
        final t = board[to];
        if (t == null || t.side == them) moves.add(Move(from, to));
      }

      void addSlides(List<(int, int)> dirs) {
        for (final (df, dr) in dirs) {
          var nf = f + df, nr = r + dr;
          while (nf >= 0 && nf < 8 && nr >= 0 && nr < 8) {
            final to = squareAt(nf, nr);
            final t = board[to];
            if (t == null) {
              moves.add(Move(from, to));
            } else {
              if (t.side == them) moves.add(Move(from, to));
              break;
            }
            nf += df;
            nr += dr;
          }
        }
      }

      switch (p.role) {
        case Role.pawn:
          final dir = us == Side.white ? 1 : -1;
          final startRank = us == Side.white ? 1 : 6;
          final lastRank = us == Side.white ? 7 : 0;
          void addPawn(int to) {
            if (rankOf(to) == lastRank) {
              for (final role in Role.promotionRoles) {
                moves.add(Move(from, to, promotion: role));
              }
            } else {
              moves.add(Move(from, to));
            }
          }

          final one = from + 8 * dir;
          if (board[one] == null) {
            addPawn(one);
            final two = from + 16 * dir;
            if (r == startRank && board[two] == null) {
              moves.add(Move(from, two));
            }
          }
          for (final df in const [-1, 1]) {
            final nf = f + df;
            if (nf < 0 || nf > 7) continue;
            final to = squareAt(nf, r + dir);
            final t = board[to];
            final candidate = Move(from, to);
            if ((t != null && t.side == them) || _isEnPassant(candidate)) {
              addPawn(to);
            }
          }
        case Role.knight:
          for (final (df, dr) in _knightSteps) {
            addStep(df, dr);
          }
        case Role.bishop:
          addSlides(_bishopDirs);
        case Role.rook:
          addSlides(_rookDirs);
        case Role.queen:
          addSlides(_rookDirs);
          addSlides(_bishopDirs);
        case Role.king:
          for (final (df, dr) in _kingSteps) {
            addStep(df, dr);
          }
          _addCastles(from, moves);
      }
    }
    return moves;
  }

  void _addCastles(int kingFrom, List<Move> moves) {
    final us = turn, them = turn.opposite;
    final home = Squares.kingHome(us);
    if (kingFrom != home) return;
    final kFlag = us == Side.white ? Castling.whiteKing : Castling.blackKing;
    final qFlag = us == Side.white ? Castling.whiteQueen : Castling.blackQueen;
    if (!castling.has(kFlag) && !castling.has(qFlag)) return;
    if (isAttacked(home, them)) return;
    final rookPiece = Piece(us, Role.rook);
    for (final (side, flag) in [
      (CastleSide.kingSide, kFlag),
      (CastleSide.queenSide, qFlag),
    ]) {
      if (castling.has(flag) &&
          board[home + side.rookFromOffset] == rookPiece &&
          side.emptyBetweenOffsets.every((d) => board[home + d] == null) &&
          side.kingTransitOffsets.every((d) => !isAttacked(home + d, them))) {
        moves.add(Move(home, home + side.kingDelta));
      }
    }
  }

  List<Move>? _legalCache;

  List<Move> get legalMoves => _legalCache ??= List.unmodifiable(
    _pseudoLegal().where((m) => !_play(m).isSideInCheck(turn)),
  );

  List<Move> movesFrom(int from) =>
      legalMoves.where((m) => m.from == from).toList();

  bool isLegal(Move m) => legalMoves.contains(m);

  bool isSideInCheck(Side side) {
    final k = kingSquare(side);
    return k != null && isAttacked(k, side.opposite);
  }

  bool isCapture(Move m) => board[m.to] != null || _isEnPassant(m);

  bool isCastle(Move m) => castlingRookHop(m) != null;

  Position play(Move m) {
    if (!isLegal(m)) throw ArgumentError('illegal move $m in $fen');
    return _play(m);
  }

  Position _play(Move m) {
    final b = List<Piece?>.of(board);
    final p = b[m.from]!;
    final capture = isCapture(m);
    Square? ep;
    var c = castling;

    if (_isEnPassant(m)) {
      b[squareAt(fileOf(m.to), rankOf(m.from))] = null;
    }
    if (p.role == Role.pawn && (m.to - m.from).abs() == 16) {
      ep = Square((m.from + m.to) ~/ 2);
    }
    if (castlingRookHop(m) case final hop?) {
      b[hop.to] = b[hop.from];
      b[hop.from] = null;
    }
    if (p.role == Role.king) {
      c = c.without(p.side == Side.white ? Castling.white : Castling.black);
    }
    for (final sq in [m.from, m.to]) {
      if (sq == Squares.a1) c = c.without(Castling.whiteQueen);
      if (sq == Squares.h1) c = c.without(Castling.whiteKing);
      if (sq == Squares.a8) c = c.without(Castling.blackQueen);
      if (sq == Squares.h8) c = c.without(Castling.blackKing);
    }
    b[m.to] = m.promotion != null ? Piece(p.side, m.promotion!) : p;
    b[m.from] = null;

    return Position._(
      List.unmodifiable(b),
      turn.opposite,
      c,
      ep,
      (p.role == Role.pawn || capture) ? 0 : halfmoves + 1,
      turn == Side.black ? fullmoves + 1 : fullmoves,
    );
  }

  bool get isCheckmate => legalMoves.isEmpty && isCheck;
  bool get isStalemate => legalMoves.isEmpty && !isCheck;

  bool get isInsufficientMaterial {
    final minors = <({Role role, int squareColor})>[];
    for (var sq = 0; sq < 64; sq++) {
      final p = board[sq];
      if (p == null || p.role == Role.king) continue;
      if (p.role != Role.bishop && p.role != Role.knight) return false;
      minors.add((role: p.role, squareColor: (fileOf(sq) + rankOf(sq)) % 2));
    }
    if (minors.length <= 1) return true;
    return minors.every((m) => m.role == Role.bishop) &&
        minors.map((m) => m.squareColor).toSet().length == 1;
  }

  String san(Move m) {
    final p = board[m.from]!;
    String s;
    if (isCastle(m)) {
      s = m.to > m.from ? 'O-O' : 'O-O-O';
    } else if (p.role == Role.pawn) {
      s = isCapture(m)
          ? '${squareName(m.from)[0]}x${squareName(m.to)}'
          : squareName(m.to);
      if (m.promotion != null) s += '=${m.promotion!.letter.toUpperCase()}';
    } else {
      final others = legalMoves.where(
        (o) => o.to == m.to && o.from != m.from && board[o.from] == p,
      );
      var dis = '';
      if (others.isNotEmpty) {
        final sameFile = others.any((o) => fileOf(o.from) == fileOf(m.from));
        final sameRank = others.any((o) => rankOf(o.from) == rankOf(m.from));
        if (!sameFile) {
          dis = squareName(m.from)[0];
        } else if (!sameRank) {
          dis = squareName(m.from)[1];
        } else {
          dis = squareName(m.from);
        }
      }
      s =
          '${p.role.letter.toUpperCase()}$dis${isCapture(m) ? 'x' : ''}'
          '${squareName(m.to)}';
    }
    final next = play(m);
    if (next.isCheckmate) {
      s += '#';
    } else if (next.isCheck) {
      s += '+';
    }
    return s;
  }

  Move parseSan(String san) {
    final clean = san.replaceAll(RegExp(r'[+#!?]'), '').replaceAll('0', 'O');
    for (final m in legalMoves) {
      if (this.san(m).replaceAll(RegExp(r'[+#]'), '') == clean) return m;
    }
    throw FormatException('illegal SAN "$san" in $fen');
  }

  int perft(int depth) {
    if (depth == 0) return 1;
    final moves = legalMoves;
    if (depth == 1) return moves.length;
    var n = 0;
    for (final m in moves) {
      n += _play(m).perft(depth - 1);
    }
    return n;
  }
}

enum Outcome {
  checkmate,
  stalemate,
  insufficientMaterial,
  fiftyMoves,
  threefold,
}

class ChessGame {
  ChessGame([Position? start]) : _positions = [start ?? Position.initial()];

  final List<Position> _positions;
  final List<Move> _moves = [];
  final List<String> _sans = [];

  Position get position => _positions.last;
  List<Move> get moves => List.unmodifiable(_moves);
  List<String> get sanHistory => List.unmodifiable(_sans);
  Move? get lastMove => _moves.isEmpty ? null : _moves.last;

  void play(Move m) {
    _sans.add(position.san(m));
    _positions.add(position.play(m));
    _moves.add(m);
  }

  void playSan(String san) => play(position.parseSan(san));

  bool undo() {
    if (_moves.isEmpty) return false;
    _positions.removeLast();
    _moves.removeLast();
    _sans.removeLast();
    return true;
  }

  Outcome? get outcome {
    final p = position;
    if (p.isCheckmate) return Outcome.checkmate;
    if (p.isStalemate) return Outcome.stalemate;
    if (p.isInsufficientMaterial) return Outcome.insufficientMaterial;
    if (p.halfmoves >= 100) return Outcome.fiftyMoves;
    final key = p.repetitionKey;
    if (_positions.where((q) => q.repetitionKey == key).length >= 3) {
      return Outcome.threefold;
    }
    return null;
  }

  Side? get winner =>
      outcome == Outcome.checkmate ? position.turn.opposite : null;
}
