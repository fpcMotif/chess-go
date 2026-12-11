const String chessVectorsJson = r'''
{
  "schemaVersion": 1,
  "perft": [
    {
      "id": "initial",
      "fen": "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
      "counts": [20, 400, 8902],
      "extendedCounts": { "4": 197281 }
    },
    {
      "id": "kiwipete",
      "fen": "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
      "counts": [48, 2039, 97862]
    },
    {
      "id": "ep_pin_endgame",
      "fen": "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
      "counts": [14, 191, 2812],
      "extendedCounts": { "4": 43238 }
    },
    {
      "id": "promotions_and_checks",
      "fen": "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
      "counts": [6, 264, 9467]
    },
    {
      "id": "discovered_check_promotions",
      "fen": "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
      "counts": [44, 1486, 62379]
    }
  ],
  "fenRoundTrip": [
    "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
    "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
    "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq e6 0 2",
    "8/8/4k3/8/8/2K5/8/8 b - - 99 50"
  ],
  "invalidFens": [
    { "id": "too_few_fields", "fen": "8/8/8/8/8/8/8/8 w -" },
    { "id": "too_many_fields", "fen": "8/8/8/8/8/8/8/8 w - - 0 1 extra" },
    { "id": "seven_ranks", "fen": "8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "short_rank", "fen": "7/8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "long_rank", "fen": "9/8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "zero_digit_in_rank", "fen": "404/8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "adjacent_digits_in_rank", "fen": "44/8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "invalid_piece_char", "fen": "x7/8/8/8/8/8/8/8 w - - 0 1" },
    { "id": "invalid_active_color", "fen": "8/8/8/8/8/8/8/8 x - - 0 1" },
    { "id": "uppercase_active_color", "fen": "8/8/8/8/8/8/8/8 W - - 0 1" },
    { "id": "invalid_castling_chars", "fen": "8/8/8/8/8/8/8/8 w Kx - 0 1" },
    { "id": "duplicate_castling_chars", "fen": "8/8/8/8/8/8/8/8 w KK - 0 1" },
    { "id": "invalid_ep_square_name", "fen": "8/8/8/8/8/8/8/8 w - e9 0 1" },
    { "id": "invalid_ep_rank_for_white", "fen": "4k3/8/8/8/8/8/2PQ4/4K3 w - d3 0 1" },
    { "id": "invalid_ep_rank_for_black", "fen": "4k3/8/8/8/8/8/8/4K3 b - e6 0 1" },
    { "id": "non_numeric_halfmoves", "fen": "8/8/8/8/8/8/8/8 w - - abc 1" },
    { "id": "negative_halfmoves", "fen": "8/8/8/8/8/8/8/8 w - - -1 1" },
    { "id": "zero_fullmoves", "fen": "8/8/8/8/8/8/8/8 w - - 0 0" }
  ],
  "uciParsing": {
    "valid": [
      { "uci": "e2e4", "from": "e2", "to": "e4", "promotion": null },
      { "uci": "e7e8q", "from": "e7", "to": "e8", "promotion": "q" },
      { "uci": "a2a1n", "from": "a2", "to": "a1", "promotion": "n" }
    ],
    "invalid": [
      "e2",
      "e2e4extra",
      "e7e8qEXTRA",
      "e9e4",
      "e7e8x",
      "e7e8k",
      "e7e8p"
    ]
  },
  "moveGeneration": [
    {
      "id": "castle_both_sides",
      "fen": "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1",
      "from": "e1",
      "expectedTargets": ["d1", "f1", "d2", "e2", "f2", "g1", "c1"],
      "rookHops": {
        "e1g1": { "from": "h1", "to": "f1" },
        "e1c1": { "from": "a1", "to": "d1" }
      }
    },
    {
      "id": "cannot_castle_through_check",
      "fen": "4k3/8/8/8/8/8/5r2/R3K2R w KQ - 0 1",
      "from": "e1",
      "mustIncludeTargets": ["c1"],
      "mustExcludeTargets": ["g1"]
    },
    {
      "id": "can_castle_queenside_when_b1_attacked",
      "fen": "4k3/8/8/8/8/8/1r6/R3K2R w KQ - 0 1",
      "from": "e1",
      "mustIncludeTargets": ["c1", "g1"]
    },
    {
      "id": "ep_horizontal_pin_forbidden",
      "fen": "8/8/3p4/KPp4r/1R3p1k/8/4P1P1/8 w - c6 0 1",
      "from": "b5",
      "expectedTargets": ["b6"],
      "mustExcludeTargets": ["c6"]
    },
    {
      "id": "ep_requires_enemy_pawn_on_captured_square",
      "fen": "4k3/8/8/3Pr3/8/8/8/K7 w - e6 0 1",
      "from": "d5",
      "expectedTargets": ["d6"],
      "mustExcludeTargets": ["e6"]
    },
    {
      "id": "pinned_bishop_immobilized",
      "fen": "4k3/4r3/8/8/8/8/4B3/4K3 w - - 0 1",
      "from": "e2",
      "expectedTargets": []
    }
  ],
  "san": [
    {
      "id": "file_disambiguation",
      "fen": "4k3/8/8/8/8/K7/8/R6R w - - 0 1",
      "uci": "a1d1",
      "san": "Rad1",
      "aliases": ["Rad1"]
    },
    {
      "id": "rank_disambiguation",
      "fen": "4k3/8/8/R7/8/8/8/R3K3 w - - 0 1",
      "uci": "a1a3",
      "san": "R1a3",
      "aliases": ["R1a3"]
    },
    {
      "id": "full_square_disambiguation_three_queens",
      "fen": "8/8/7k/8/Q7/8/8/Q2QK3 w - - 0 1",
      "uci": "a1d4",
      "san": "Qa1d4",
      "aliases": ["Qa1d4", "Qa1d4!"]
    },
    {
      "id": "queenside_castle_zero_alias",
      "fen": "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1",
      "uci": "e1c1",
      "san": "O-O-O",
      "aliases": ["O-O-O", "0-0-0"]
    },
    {
      "id": "pawn_promotion",
      "fen": "8/P6k/8/8/8/8/8/K7 w - - 0 1",
      "uci": "a7a8q",
      "san": "a8=Q",
      "aliases": ["a8=Q"]
    }
  ],
  "insufficientMaterial": [
    { "fen": "8/8/4k3/8/8/2K5/8/8 w - - 0 1", "expected": true },
    { "fen": "8/8/4k3/8/8/2KN4/8/8 w - - 0 1", "expected": true },
    { "fen": "8/8/4k3/8/8/2KB4/8/8 w - - 0 1", "expected": true },
    { "fen": "8/5b2/4k3/8/8/2KB4/8/8 w - - 0 1", "expected": true },
    { "fen": "8/4b3/4k3/8/8/2KB4/8/8 w - - 0 1", "expected": false },
    { "fen": "8/8/4k3/8/8/2KR4/8/8 w - - 0 1", "expected": false }
  ],
  "gameSequences": [
    {
      "id": "fools_mate",
      "startFen": null,
      "sans": ["f3", "e5", "g4", "Qh4"],
      "expectedLastSan": "Qh4#",
      "expectedOutcome": "checkmate",
      "expectedWinner": "black"
    },
    {
      "id": "opera_game",
      "startFen": null,
      "sans": [
        "e4", "e5", "Nf3", "d6", "d4", "Bg4", "dxe5", "Bxf3", "Qxf3", "dxe5", "Bc4",
        "Nf6", "Qb3", "Qe7", "Nc3", "c6", "Bg5", "b5", "Nxb5", "cxb5", "Bxb5+",
        "Nbd7", "O-O-O", "Rd8", "Rxd7", "Rxd7", "Rd1", "Qe6", "Bxd7+", "Nxd7",
        "Qb8+", "Nxb8", "Rd8#"
      ],
      "expectedFinalFen": "1n1Rkb1r/p4ppp/4q3/4p1B1/4P3/8/PPP2PPP/2K5 b k - 1 17",
      "expectedLastSan": "Rd8#",
      "expectedOutcome": "checkmate",
      "expectedWinner": "white"
    },
    {
      "id": "en_passant_capture",
      "startFen": "rnbqkbnr/ppp1pppp/8/4P3/3p4/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
      "sans": ["f5", "exf6"],
      "expectedFinalFen": "rnbqkbnr/ppp1p1pp/5P2/8/3p4/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2",
      "expectedOutcome": null,
      "expectedWinner": null
    },
    {
      "id": "threefold_repetition",
      "startFen": null,
      "sans": ["Nf3", "Nf6", "Ng1", "Ng8", "Nf3", "Nf6", "Ng1", "Ng8"],
      "expectedOutcome": "threefold",
      "expectedWinner": null,
      "outcomeAfterUndo": null
    },
    {
      "id": "checkmate_beats_fifty_move_rule_on_100th_halfmove",
      "startFen": "6k1/5ppp/8/8/8/8/8/R3K3 w - - 99 50",
      "sans": ["Ra8#"],
      "expectedOutcome": "checkmate",
      "expectedWinner": "white"
    },
    {
      "id": "fifty_move_draw_on_100th_halfmove",
      "startFen": "6k1/5ppp/8/8/8/8/8/R3K3 w - - 99 50",
      "sans": ["Ra7"],
      "expectedOutcome": "fiftyMoves",
      "expectedWinner": null
    }
  ]
}
''';
