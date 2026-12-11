public enum SagaID: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {
  case olympus
  case ragnarok
  case duat

  public var id: String { rawValue }

  public var backdropSeed: UInt64 {
    switch self {
    case .olympus: 0x0174_9051_A6A1
    case .ragnarok: 0x2A64_A20C_5EED
    case .duat: 0xD0A7_7E97_5EED
    }
  }

  public var worldSeed: UInt64 {
    switch self {
    case .olympus: 0x63_0174_9051
    case .ragnarok: 0x63_2A64_A20C
    case .duat: 0x63_D0A7_7E97
    }
  }
}

public struct ChoreographedScene: Sendable, Equatable {
  public let id: String
  public let setupSans: [String]
  public let actionSans: [String]

  public init(id: String, setupSans: [String], actionSans: [String]) {
    self.id = id
    self.setupSans = setupSans
    self.actionSans = actionSans
  }

  public static let operaGameMoves: [String] = [
    "e4", "e5", "Nf3", "d6", "d4", "Bg4", "dxe5", "Bxf3", "Qxf3", "dxe5", "Bc4", "Nf6", "Qb3",
    "Qe7", "Nc3", "c6", "Bg5", "b5", "Nxb5", "cxb5", "Bxb5+", "Nbd7", "O-O-O", "Rd8", "Rxd7",
    "Rxd7", "Rd1", "Qe6", "Bxd7+", "Nxd7", "Qb8+", "Nxb8", "Rd8#",
  ]

  public static let trailerScenes: [ChoreographedScene] = [
    ChoreographedScene(
      id: "scandinavian_queen", setupSans: ["e4", "d5"], actionSans: ["exd5", "Qxd5"]),
    ChoreographedScene(
      id: "knight_capture", setupSans: ["e4", "d5", "Nf3", "e5"], actionSans: ["Nxe5"]),
    ChoreographedScene(
      id: "bishop_check", setupSans: ["e4", "e5", "Bc4", "Nc6"], actionSans: ["Bxf7+"]),
    ChoreographedScene(
      id: "rook_lift", setupSans: ["h4", "g5", "hxg5", "h5"], actionSans: ["Rxh5"]),
    ChoreographedScene(id: "fools_mate", setupSans: ["f3", "e5", "g4"], actionSans: ["Qh4#"]),
  ]
}

public enum LaunchMode: Sendable, Equatable {
  case interactive
  case demo
  case film(outputPath: String)
}

public enum LaunchOptionsError: Error, Equatable, Sendable {
  case unknownSaga(String)
  case missingValue(flag: String)
  case emptyFilmPath
  case conflictingModes
  case unknownFlag(String)
}

public struct LaunchOptions: Sendable, Equatable {
  public let saga: SagaID
  public let mode: LaunchMode

  public init(saga: SagaID = .olympus, mode: LaunchMode = .interactive) {
    self.saga = saga
    self.mode = mode
  }

  public static func parse(_ arguments: [String]) throws(LaunchOptionsError) -> LaunchOptions {
    var saga: SagaID = .olympus
    var sawDemo = false
    var filmPath: String?

    let args = Array(arguments.dropFirst())
    var i = 0
    while i < args.count {
      let arg = args[i]
      if arg == "--demo" {
        sawDemo = true
      } else if let rawSaga = arg.removingPrefix("--saga=") {
        guard let parsed = SagaID(rawValue: rawSaga) else { throw .unknownSaga(rawSaga) }
        saga = parsed
      } else if arg == "--saga" {
        guard i + 1 < args.count, !args[i + 1].hasPrefix("-") else {
          throw .missingValue(flag: "--saga")
        }
        i += 1
        guard let parsed = SagaID(rawValue: args[i]) else { throw .unknownSaga(args[i]) }
        saga = parsed
      } else if let rawPath = arg.removingPrefix("--film=") {
        guard !rawPath.isEmpty else { throw .emptyFilmPath }
        filmPath = rawPath
      } else if arg == "--film" {
        guard i + 1 < args.count else { throw .missingValue(flag: "--film") }
        i += 1
        guard !args[i].isEmpty else { throw .emptyFilmPath }
        filmPath = args[i]
      } else if arg.hasPrefix("-NS") || arg.hasPrefix("-Apple") || arg.hasPrefix("-psn_") {
        if !arg.hasPrefix("-psn_"), i + 1 < args.count, !args[i + 1].hasPrefix("-") {
          i += 1
        }
      } else if arg.hasPrefix("-") {
        throw .unknownFlag(arg)
      }
      i += 1
    }

    if sawDemo && filmPath != nil {
      throw .conflictingModes
    }
    let mode: LaunchMode =
      if let filmPath {
        .film(outputPath: filmPath)
      } else if sawDemo {
        .demo
      } else {
        .interactive
      }
    return LaunchOptions(saga: saga, mode: mode)
  }
}

extension String {
  fileprivate func removingPrefix(_ prefix: String) -> String? {
    guard hasPrefix(prefix) else { return nil }
    return String(dropFirst(prefix.count))
  }
}
