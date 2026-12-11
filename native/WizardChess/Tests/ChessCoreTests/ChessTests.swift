import ChessCore
import Foundation
import Testing

private struct VectorSpec: Decodable {
  struct PerftVector: Decodable {
    let id: String
    let fen: String
    let counts: [Int]
    let extendedCounts: [String: Int]?
  }

  struct InvalidFenVector: Decodable {
    let id: String
    let fen: String
  }

  struct UciSection: Decodable {
    struct ValidUci: Decodable {
      let uci: String
      let from: String
      let to: String
      let promotion: String?
    }
    let valid: [ValidUci]
    let invalid: [String]
  }

  struct RookHopExpectation: Decodable {
    let from: String
    let to: String
  }

  struct MoveGenVector: Decodable {
    let id: String
    let fen: String
    let from: String
    let expectedTargets: [String]?
    let mustIncludeTargets: [String]?
    let mustExcludeTargets: [String]?
    let rookHops: [String: RookHopExpectation]?
  }

  struct SanVector: Decodable {
    let id: String
    let fen: String
    let uci: String
    let san: String
    let aliases: [String]
  }

  struct InsufficientMaterialVector: Decodable {
    let fen: String
    let expected: Bool
  }

  struct GameSequenceVector: Decodable {
    let id: String
    let startFen: String?
    let sans: [String]
    let expectedFinalFen: String?
    let expectedLastSan: String?
    let expectedOutcome: String?
    let expectedWinner: String?
    let outcomeAfterUndo: String?
    let hasOutcomeAfterUndo: Bool

    enum CodingKeys: String, CodingKey {
      case id, startFen, sans, expectedFinalFen, expectedLastSan, expectedOutcome, expectedWinner,
        outcomeAfterUndo
    }

    init(from decoder: any Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      id = try c.decode(String.self, forKey: .id)
      startFen = try c.decodeIfPresent(String.self, forKey: .startFen)
      sans = try c.decode([String].self, forKey: .sans)
      expectedFinalFen = try c.decodeIfPresent(String.self, forKey: .expectedFinalFen)
      expectedLastSan = try c.decodeIfPresent(String.self, forKey: .expectedLastSan)
      expectedOutcome = try c.decodeIfPresent(String.self, forKey: .expectedOutcome)
      expectedWinner = try c.decodeIfPresent(String.self, forKey: .expectedWinner)
      hasOutcomeAfterUndo = c.contains(.outcomeAfterUndo)
      outcomeAfterUndo = try c.decodeIfPresent(String.self, forKey: .outcomeAfterUndo)
    }
  }

  let schemaVersion: Int
  let perft: [PerftVector]
  let fenRoundTrip: [String]
  let invalidFens: [InvalidFenVector]
  let uciParsing: UciSection
  let moveGeneration: [MoveGenVector]
  let san: [SanVector]
  let insufficientMaterial: [InsufficientMaterialVector]
  let gameSequences: [GameSequenceVector]
}

private func loadSharedSpec() throws -> VectorSpec {
  let repoRoot = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
  let data = try Data(contentsOf: repoRoot.appending(path: "spec/chess_vectors.json"))
  return try JSONDecoder().decode(VectorSpec.self, from: data)
}

private func parseOutcome(_ raw: String?) -> Outcome? {
  guard let raw else { return nil }
  switch raw {
  case "checkmate": return .checkmate
  case "stalemate": return .stalemate
  case "insufficientMaterial": return .insufficientMaterial
  case "fiftyMoves": return .fiftyMoves
  case "threefold": return .threefold
  default:
    Issue.record("Unknown outcome in spec: \(raw)")
    return nil
  }
}

private func parseSide(_ raw: String?) -> Side? {
  guard let raw else { return nil }
  switch raw {
  case "white": return .white
  case "black": return .black
  default:
    Issue.record("Unknown side in spec: \(raw)")
    return nil
  }
}

@Suite("Shared Cross-Engine Vectors")
struct SharedSpecVectorTests {
  @Test func `perft counts and extendedCounts match spec`() throws {
    let spec = try loadSharedSpec()
    #expect(spec.schemaVersion == 1)
    #expect(!spec.perft.isEmpty)
    for item in spec.perft {
      let pos = try Position(fen: item.fen)
      #expect(pos.perft(0) == 1, "\(item.id) depth 0")
      for (idx, expected) in item.counts.enumerated() {
        let depth = idx + 1
        #expect(pos.perft(depth) == expected, "\(item.id) depth \(depth)")
      }
      if let extended = item.extendedCounts {
        for (depthKey, expected) in extended.sorted(by: { $0.key < $1.key }) {
          let depth = try #require(Int(depthKey))
          #expect(pos.perft(depth) == expected, "\(item.id) extended depth \(depth)")
        }
      }
    }
  }

  @Test func `FEN round trip and invalid FEN rejection match spec`() throws {
    let spec = try loadSharedSpec()
    #expect(!spec.fenRoundTrip.isEmpty)
    for fen in spec.fenRoundTrip {
      #expect(try Position(fen: fen).fen == fen)
    }
    #expect(!spec.invalidFens.isEmpty)
    for bad in spec.invalidFens {
      #expect(throws: ChessError.self, "\(bad.id): \(bad.fen)") {
        _ = try Position(fen: bad.fen)
      }
    }
  }

  @Test func `UCI parsing valid and invalid vectors match spec`() throws {
    let spec = try loadSharedSpec()
    for u in spec.uciParsing.valid {
      let m = try Move(uci: u.uci)
      #expect(m.uci == u.uci)
      #expect(squareName(m.from) == u.from)
      #expect(squareName(m.to) == u.to)
      #expect(m.promotion.map { String($0.rawValue) } == u.promotion)
    }
    for badUci in spec.uciParsing.invalid {
      #expect(throws: ChessError.self, "Expected bad UCI \(badUci) to throw") {
        _ = try Move(uci: badUci)
      }
    }
  }

  @Test func `move generation targets and castling rookHops match spec`() throws {
    let spec = try loadSharedSpec()
    for mg in spec.moveGeneration {
      let pos = try Position(fen: mg.fen)
      let fromSq = try parseSquare(mg.from)
      let targets = Set(pos.moves(from: fromSq).map { squareName($0.to) })
      if let expected = mg.expectedTargets {
        #expect(targets == Set(expected), "\(mg.id) expectedTargets")
      }
      if let include = mg.mustIncludeTargets {
        for sq in include {
          #expect(targets.contains(sq), "\(mg.id) must include \(sq)")
        }
      }
      if let exclude = mg.mustExcludeTargets {
        for sq in exclude {
          #expect(!targets.contains(sq), "\(mg.id) must exclude \(sq)")
        }
      }
      if let hops = mg.rookHops {
        for (uci, expectedHop) in hops {
          let move = try Move(uci: uci)
          let hop = try #require(pos.castlingRookHop(move), "\(mg.id) rookHop for \(uci)")
          #expect(squareName(hop.from) == expectedHop.from)
          #expect(squareName(hop.to) == expectedHop.to)
        }
      }
    }
  }

  @Test func `SAN formatting and alias parsing match spec`() throws {
    let spec = try loadSharedSpec()
    for sv in spec.san {
      let pos = try Position(fen: sv.fen)
      let move = try Move(uci: sv.uci)
      #expect(pos.san(move) == sv.san, "\(sv.id) san")
      for alias in sv.aliases {
        #expect(try pos.parseSan(alias) == move, "\(sv.id) alias \(alias)")
      }
    }
  }

  @Test func `insufficient material matches spec`() throws {
    let spec = try loadSharedSpec()
    for im in spec.insufficientMaterial {
      #expect(try Position(fen: im.fen).isInsufficientMaterial == im.expected, im.fen)
    }
  }

  @Test func `game sequences outcomes winners and undo match spec`() throws {
    let spec = try loadSharedSpec()
    for seq in spec.gameSequences {
      var game: ChessGame
      if let fen = seq.startFen {
        game = ChessGame(try Position(fen: fen))
      } else {
        game = ChessGame()
      }
      for san in seq.sans {
        try game.playSan(san)
      }
      if let expectedFen = seq.expectedFinalFen {
        #expect(game.position.fen == expectedFen, "\(seq.id) finalFen")
      }
      if let expectedSan = seq.expectedLastSan {
        #expect(game.sanHistory.last == expectedSan, "\(seq.id) lastSan")
      }
      #expect(game.outcome == parseOutcome(seq.expectedOutcome), "\(seq.id) outcome")
      #expect(game.winner == parseSide(seq.expectedWinner), "\(seq.id) winner")
      if seq.hasOutcomeAfterUndo {
        #expect(game.undo(), "\(seq.id) undo")
        #expect(game.outcome == parseOutcome(seq.outcomeAfterUndo), "\(seq.id) outcomeAfterUndo")
      }
    }
  }

  @Test func `stalemate castling rights capturedSquare and illegal move`() throws {
    #expect(Squares.a1 == 0)
    #expect(Squares.h1 == 7)
    #expect(Squares.a8 == 56)
    #expect(Squares.h8 == 63)

    let stale = try Position(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
    #expect(stale.isStalemate)
    #expect(!stale.isCheckmate)

    let castlePos = try Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
    let afterCastle = try castlePos.play(Move(Squares.e1, try parseSquare("g1")))
    #expect(afterCastle[try parseSquare("f1")] == Piece(.white, .rook))
    #expect(afterCastle.fen.split(separator: " ")[2] == "kq")

    var epGame = ChessGame(
      try Position(fen: "rnbqkbnr/ppp1pppp/8/4P3/3p4/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"))
    try epGame.playSan("f5")
    let epMove = try epGame.position.parseSan("exf6")
    #expect(epGame.position.capturedSquare(epMove) == (try parseSquare("f5")))

    #expect(throws: ChessError.self) {
      _ = try Position.initial.play(try Move(uci: "e2e5"))
    }
  }
}

@Suite("LaunchOptions CLI Parsing")
struct LaunchOptionsTests {
  @Test func `parses default interactive and explicit saga demo and film flags`() throws {
    #expect(
      try LaunchOptions.parse(["WizardChess"])
        == LaunchOptions(saga: .olympus, mode: .interactive))
    #expect(
      try LaunchOptions.parse(["WizardChess", "--saga=ragnarok", "--demo"])
        == LaunchOptions(saga: .ragnarok, mode: .demo))
    #expect(
      try LaunchOptions.parse(["WizardChess", "--saga", "duat", "--film=/tmp/frames"])
        == LaunchOptions(saga: .duat, mode: .film(outputPath: "/tmp/frames")))
    #expect(
      try LaunchOptions.parse(["WizardChess", "--film", "/tmp/shots"])
        == LaunchOptions(saga: .olympus, mode: .film(outputPath: "/tmp/shots")))
    #expect(
      try LaunchOptions.parse([
        "WizardChess", "-NSDocumentRevisionsDebugMode", "YES", "-psn_0_42", "--saga=duat",
      ]) == LaunchOptions(saga: .duat, mode: .interactive))
  }

  @Test func `rejects malformed conflicting and unknown flags`() {
    #expect(throws: LaunchOptionsError.unknownSaga("atlantis")) {
      _ = try LaunchOptions.parse(["WizardChess", "--saga=atlantis"])
    }
    #expect(throws: LaunchOptionsError.missingValue(flag: "--saga")) {
      _ = try LaunchOptions.parse(["WizardChess", "--saga"])
    }
    #expect(throws: LaunchOptionsError.missingValue(flag: "--film")) {
      _ = try LaunchOptions.parse(["WizardChess", "--film"])
    }
    #expect(throws: LaunchOptionsError.emptyFilmPath) {
      _ = try LaunchOptions.parse(["WizardChess", "--film="])
    }
    #expect(throws: LaunchOptionsError.conflictingModes) {
      _ = try LaunchOptions.parse(["WizardChess", "--demo", "--film=/tmp/out"])
    }
    #expect(throws: LaunchOptionsError.unknownFlag("--bogus")) {
      _ = try LaunchOptions.parse(["WizardChess", "--bogus"])
    }
  }

  @Test func `SagaID seeds are distinct across all sagas`() {
    let backdropSeeds = Set(SagaID.allCases.map(\.backdropSeed))
    let worldSeeds = Set(SagaID.allCases.map(\.worldSeed))
    #expect(backdropSeeds.count == SagaID.allCases.count)
    #expect(worldSeeds.count == SagaID.allCases.count)
  }
}

@Suite("ChoreographedScene Presets")
struct ChoreographedSceneTests {
  @Test func `operaGameMoves plays cleanly to white checkmate`() throws {
    var game = ChessGame()
    for san in ChoreographedScene.operaGameMoves {
      try game.playSan(san)
    }
    #expect(game.outcome == .checkmate)
    #expect(game.winner == .white)
    #expect(game.sanHistory.last == "Rd8#")
  }

  @Test func `all trailerScenes have unique IDs and legal SAN sequences`() throws {
    let scenes = ChoreographedScene.trailerScenes
    #expect(!scenes.isEmpty)
    #expect(Set(scenes.map(\.id)).count == scenes.count)
    for scene in scenes {
      #expect(!scene.id.isEmpty)
      #expect(!scene.actionSans.isEmpty)
      var game = ChessGame()
      for san in scene.setupSans + scene.actionSans {
        try game.playSan(san)
      }
    }
  }
}
