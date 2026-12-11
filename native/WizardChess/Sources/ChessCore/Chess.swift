public enum Side: Sendable, Hashable {
  case white, black

  public var opposite: Side { self == .white ? .black : .white }
}

public enum Role: Character, Sendable, Hashable, CaseIterable {
  case pawn = "p", knight = "n", bishop = "b", rook = "r", queen = "q", king = "k"

  public static let promotionRoles: [Role] = [.queen, .rook, .bishop, .knight]

  public init?(letter: Character) {
    guard letter.isASCII, let lower = letter.lowercased().first else { return nil }
    self.init(rawValue: lower)
  }
}

public struct Piece: Sendable, Hashable {
  public let side: Side
  public let role: Role

  public init(_ side: Side, _ role: Role) {
    self.side = side
    self.role = role
  }

  public var fenChar: Character {
    side == .white ? Character(role.rawValue.uppercased()) : role.rawValue
  }

  public var unicodeSymbol: String {
    switch (side, role) {
    case (.white, .king): "♔"
    case (.white, .queen): "♕"
    case (.white, .rook): "♖"
    case (.white, .bishop): "♗"
    case (.white, .knight): "♘"
    case (.white, .pawn): "♙"
    case (.black, .king): "♚"
    case (.black, .queen): "♛"
    case (.black, .rook): "♜"
    case (.black, .bishop): "♝"
    case (.black, .knight): "♞"
    case (.black, .pawn): "♟"
    }
  }
}

public typealias Square = Int

public func fileOf(_ sq: Square) -> Int { sq & 7 }
public func rankOf(_ sq: Square) -> Int { sq >> 3 }
public func squareAt(_ file: Int, _ rank: Int) -> Square { rank * 8 + file }

public func squareName(_ sq: Square) -> String {
  let file = Character(UnicodeScalar(UInt8(97 + fileOf(sq))))
  return "\(file)\(rankOf(sq) + 1)"
}

public enum Squares {
  public static let a1: Square = 0
  public static let e1: Square = 4
  public static let h1: Square = 7
  public static let a8: Square = 56
  public static let e8: Square = 60
  public static let h8: Square = 63

  public static func kingHome(_ side: Side) -> Square {
    side == .white ? e1 : e8
  }
}

public enum CastleSide: Sendable, Hashable, CaseIterable {
  case kingSide, queenSide

  public var kingDelta: Int { self == .kingSide ? 2 : -2 }
  public var rookFromOffset: Int { self == .kingSide ? 3 : -4 }
  public var rookToOffset: Int { self == .kingSide ? 1 : -1 }
  public var kingTransitOffsets: [Int] { self == .kingSide ? [1, 2] : [-1, -2] }
  public var emptyBetweenOffsets: [Int] { self == .kingSide ? [1, 2] : [-1, -2, -3] }

  public init?(kingFrom: Square, kingTo: Square) {
    guard rankOf(kingFrom) == rankOf(kingTo) else { return nil }
    switch kingTo - kingFrom {
    case 2: self = .kingSide
    case -2: self = .queenSide
    default: return nil
    }
  }

  public func rookHop(kingFrom: Square) -> RookHop {
    RookHop(side: self, from: kingFrom + rookFromOffset, to: kingFrom + rookToOffset)
  }
}

public struct RookHop: Sendable, Hashable {
  public let side: CastleSide
  public let from: Square
  public let to: Square

  public init(side: CastleSide, from: Square, to: Square) {
    self.side = side
    self.from = from
    self.to = to
  }
}

public enum ChessError: Error, Equatable, Sendable {
  case badSquare(String)
  case badUci(String)
  case badFen(String)
  case illegalMove(String)
  case illegalSan(String)
}

public func parseSquare(_ s: String) throws(ChessError) -> Square {
  let bytes = Array(s.utf8)
  guard bytes.count == 2 else { throw .badSquare(s) }
  let f = Int(bytes[0]) - 97
  let r = Int(bytes[1]) - 49
  guard (0..<8).contains(f), (0..<8).contains(r) else { throw .badSquare(s) }
  return squareAt(f, r)
}

public struct Move: Sendable, Hashable, CustomStringConvertible {
  public let from: Square
  public let to: Square
  public let promotion: Role?

  public init(_ from: Square, _ to: Square, promotion: Role? = nil) {
    self.from = from
    self.to = to
    self.promotion = promotion
  }

  public var uci: String {
    squareName(from) + squareName(to) + (promotion.map { String($0.rawValue) } ?? "")
  }

  public init(uci s: String) throws(ChessError) {
    let chars = Array(s)
    guard chars.count == 4 || chars.count == 5,
      let from = try? parseSquare(String(chars[0...1])),
      let to = try? parseSquare(String(chars[2...3]))
    else {
      throw .badUci(s)
    }
    var promo: Role?
    if chars.count == 5 {
      guard let r = Role(letter: chars[4]), Role.promotionRoles.contains(r) else {
        throw .badUci(s)
      }
      promo = r
    }
    self.init(from, to, promotion: promo)
  }

  public var description: String { uci }
}

private let knightSteps = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
private let kingSteps = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
private let rookDirs = [(1, 0), (0, 1), (-1, 0), (0, -1)]
private let bishopDirs = [(1, 1), (-1, 1), (-1, -1), (1, -1)]

public let startFen = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

public struct Castling: OptionSet, Sendable, Hashable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }

  public static let whiteKing = Castling(rawValue: 1)
  public static let whiteQueen = Castling(rawValue: 2)
  public static let blackKing = Castling(rawValue: 4)
  public static let blackQueen = Castling(rawValue: 8)
}

public struct Position: Sendable, Hashable {
  public private(set) var board: [Piece?]
  public private(set) var turn: Side
  public private(set) var castling: Castling
  public private(set) var epSquare: Square?
  public private(set) var halfmoves: Int
  public private(set) var fullmoves: Int

  public static var initial: Position { try! Position(fen: startFen) }

  public init(fen: String) throws(ChessError) {
    let parts = fen.split(whereSeparator: \.isWhitespace).map(String.init)
    guard (4...6).contains(parts.count) else { throw .badFen(fen) }

    var board = [Piece?](repeating: nil, count: 64)
    let rows = parts[0].split(separator: "/", omittingEmptySubsequences: false)
    guard rows.count == 8 else { throw .badFen(fen) }
    for (i, row) in rows.enumerated() {
      let rank = 7 - i
      var file = 0
      var prevWasDigit = false
      for c in row {
        if let ascii = c.asciiValue, (49...56).contains(ascii) {
          guard !prevWasDigit else { throw .badFen(fen) }
          file += Int(ascii - 48)
          prevWasDigit = true
        } else {
          prevWasDigit = false
          guard c.isASCII, file < 8, let role = Role(letter: c) else { throw .badFen(fen) }
          board[squareAt(file, rank)] = Piece(c.isUppercase ? .white : .black, role)
          file += 1
        }
      }
      guard file == 8 else { throw .badFen(fen) }
    }

    let turn: Side
    switch parts[1] {
    case "w": turn = .white
    case "b": turn = .black
    default: throw .badFen(fen)
    }

    var castling: Castling = []
    if parts[2] != "-" {
      guard !parts[2].isEmpty else { throw .badFen(fen) }
      var seen: Set<Character> = []
      for c in parts[2] {
        guard seen.insert(c).inserted else { throw .badFen(fen) }
        switch c {
        case "K": castling.insert(.whiteKing)
        case "Q": castling.insert(.whiteQueen)
        case "k": castling.insert(.blackKing)
        case "q": castling.insert(.blackQueen)
        default: throw .badFen(fen)
        }
      }
    }

    let epSquare: Square?
    if parts[3] == "-" {
      epSquare = nil
    } else {
      guard let sq = try? parseSquare(parts[3]),
        rankOf(sq) == (turn == .white ? 5 : 2)
      else {
        throw .badFen(fen)
      }
      epSquare = sq
    }

    let halfmoves: Int
    if parts.count > 4 {
      guard parts[4].allSatisfy({ $0.isASCII && $0.isNumber }),
        let h = Int(parts[4]), h >= 0
      else {
        throw .badFen(fen)
      }
      halfmoves = h
    } else {
      halfmoves = 0
    }

    let fullmoves: Int
    if parts.count > 5 {
      guard parts[5].allSatisfy({ $0.isASCII && $0.isNumber }),
        let f = Int(parts[5]), f >= 1
      else {
        throw .badFen(fen)
      }
      fullmoves = f
    } else {
      fullmoves = 1
    }

    self.board = board
    self.turn = turn
    self.castling = castling
    self.epSquare = epSquare
    self.halfmoves = halfmoves
    self.fullmoves = fullmoves
  }

  public var fen: String {
    var rows: [String] = []
    rows.reserveCapacity(8)
    for rank in stride(from: 7, through: 0, by: -1) {
      var row = ""
      var empty = 0
      for file in 0..<8 {
        if let p = board[squareAt(file, rank)] {
          if empty > 0 { row += String(empty) }
          empty = 0
          row.append(p.fenChar)
        } else {
          empty += 1
        }
      }
      if empty > 0 { row += String(empty) }
      rows.append(row)
    }
    var c = ""
    if castling.contains(.whiteKing) { c += "K" }
    if castling.contains(.whiteQueen) { c += "Q" }
    if castling.contains(.blackKing) { c += "k" }
    if castling.contains(.blackQueen) { c += "q" }
    if c.isEmpty { c = "-" }
    let ep = epSquare.map(squareName) ?? "-"
    return "\(rows.joined(separator: "/")) \(turn == .white ? "w" : "b") \(c) \(ep) \(halfmoves) \(fullmoves)"
  }

  public var repetitionKey: String {
    fen.split(separator: " ").prefix(4).joined(separator: " ")
  }

  public subscript(sq: Square) -> Piece? { board[sq] }

  public func kingSquare(_ side: Side) -> Square? {
    board.firstIndex(of: Piece(side, .king))
  }

  public func isAttacked(_ sq: Square, by: Side) -> Bool {
    let f = fileOf(sq), r = rankOf(sq)
    func at(_ df: Int, _ dr: Int) -> Piece? {
      let nf = f + df, nr = r + dr
      guard (0..<8).contains(nf), (0..<8).contains(nr) else { return nil }
      return board[squareAt(nf, nr)]
    }
    let pawnDr = by == .white ? -1 : 1
    let pawn = Piece(by, .pawn)
    if at(-1, pawnDr) == pawn || at(1, pawnDr) == pawn { return true }
    let knight = Piece(by, .knight)
    for (df, dr) in knightSteps where at(df, dr) == knight { return true }
    let king = Piece(by, .king)
    for (df, dr) in kingSteps where at(df, dr) == king { return true }
    func slide(_ dirs: [(Int, Int)], _ a: Role, _ b: Role) -> Bool {
      for (df, dr) in dirs {
        var nf = f + df, nr = r + dr
        while (0..<8).contains(nf), (0..<8).contains(nr) {
          if let p = board[squareAt(nf, nr)] {
            if p.side == by && (p.role == a || p.role == b) { return true }
            break
          }
          nf += df
          nr += dr
        }
      }
      return false
    }
    return slide(rookDirs, .rook, .queen) || slide(bishopDirs, .bishop, .queen)
  }

  public var isCheck: Bool { isSideInCheck(turn) }

  public func isSideInCheck(_ side: Side) -> Bool {
    guard let k = kingSquare(side) else { return false }
    return isAttacked(k, by: side.opposite)
  }

  private func isEnPassant(_ m: Move) -> Bool {
    guard let ep = epSquare, m.to == ep,
      (0..<64).contains(m.from), (0..<64).contains(m.to),
      board[m.to] == nil, let mover = board[m.from], mover.role == .pawn
    else { return false }
    let dir = mover.side == .white ? 1 : -1
    guard abs(fileOf(m.to) - fileOf(m.from)) == 1,
      rankOf(m.to) - rankOf(m.from) == dir
    else { return false }
    let victimSq = squareAt(fileOf(m.to), rankOf(m.from))
    return board[victimSq] == Piece(mover.side.opposite, .pawn)
  }

  private func pseudoLegal() -> [Move] {
    var moves: [Move] = []
    moves.reserveCapacity(48)
    let us = turn, them = turn.opposite
    for from in 0..<64 {
      guard let p = board[from], p.side == us else { continue }
      let f = fileOf(from), r = rankOf(from)

      func addStep(_ df: Int, _ dr: Int) {
        let nf = f + df, nr = r + dr
        guard (0..<8).contains(nf), (0..<8).contains(nr) else { return }
        let to = squareAt(nf, nr)
        if board[to] == nil || board[to]?.side == them { moves.append(Move(from, to)) }
      }

      func addSlides(_ dirs: [(Int, Int)]) {
        for (df, dr) in dirs {
          var nf = f + df, nr = r + dr
          while (0..<8).contains(nf), (0..<8).contains(nr) {
            let to = squareAt(nf, nr)
            if let t = board[to] {
              if t.side == them { moves.append(Move(from, to)) }
              break
            }
            moves.append(Move(from, to))
            nf += df
            nr += dr
          }
        }
      }

      switch p.role {
      case .pawn:
        let dir = us == .white ? 1 : -1
        let startRank = us == .white ? 1 : 6
        let lastRank = us == .white ? 7 : 0
        func addPawn(_ to: Square) {
          if rankOf(to) == lastRank {
            for promo in Role.promotionRoles {
              moves.append(Move(from, to, promotion: promo))
            }
          } else {
            moves.append(Move(from, to))
          }
        }
        let one = from + 8 * dir
        if board[one] == nil {
          addPawn(one)
          let two = from + 16 * dir
          if r == startRank && board[two] == nil { moves.append(Move(from, two)) }
        }
        for df in stride(from: -1, through: 1, by: 2) {
          let nf = f + df
          guard (0..<8).contains(nf) else { continue }
          let to = squareAt(nf, r + dir)
          if board[to]?.side == them || isEnPassant(Move(from, to)) {
            addPawn(to)
          }
        }
      case .knight:
        for (df, dr) in knightSteps { addStep(df, dr) }
      case .bishop:
        addSlides(bishopDirs)
      case .rook:
        addSlides(rookDirs)
      case .queen:
        addSlides(rookDirs)
        addSlides(bishopDirs)
      case .king:
        for (df, dr) in kingSteps { addStep(df, dr) }
        addCastles(from, &moves)
      }
    }
    return moves
  }

  private func addCastles(_ kingFrom: Square, _ moves: inout [Move]) {
    let us = turn, them = turn.opposite
    let home = Squares.kingHome(us)
    guard kingFrom == home else { return }
    let kRight: Castling = us == .white ? .whiteKing : .blackKing
    let qRight: Castling = us == .white ? .whiteQueen : .blackQueen
    guard !castling.isDisjoint(with: [kRight, qRight]), !isAttacked(home, by: them) else { return }
    let rook = Piece(us, .rook)
    for side in CastleSide.allCases {
      let right = side == .kingSide ? kRight : qRight
      guard castling.contains(right),
        board[home + side.rookFromOffset] == rook,
        side.emptyBetweenOffsets.allSatisfy({ board[home + $0] == nil }),
        side.kingTransitOffsets.allSatisfy({ !isAttacked(home + $0, by: them) })
      else { continue }
      moves.append(Move(home, home + side.kingDelta))
    }
  }

  public var legalMoves: [Move] {
    pseudoLegal().filter { !applying($0).isSideInCheck(turn) }
  }

  public func moves(from: Square) -> [Move] {
    legalMoves.filter { $0.from == from }
  }

  public func isLegal(_ m: Move) -> Bool { legalMoves.contains(m) }

  public func isCapture(_ m: Move) -> Bool {
    ((0..<64).contains(m.to) && board[m.to] != nil) || isEnPassant(m)
  }

  public func castlingRookHop(_ m: Move) -> RookHop? {
    guard (0..<64).contains(m.from),
      let mover = board[m.from], mover.role == .king,
      m.from == Squares.kingHome(mover.side),
      let side = CastleSide(kingFrom: m.from, kingTo: m.to)
    else {
      return nil
    }
    return side.rookHop(kingFrom: m.from)
  }

  public func isCastle(_ m: Move) -> Bool {
    castlingRookHop(m) != nil
  }

  public func capturedSquare(_ m: Move) -> Square? {
    if (0..<64).contains(m.to), board[m.to] != nil { return m.to }
    if isEnPassant(m) {
      return squareAt(fileOf(m.to), rankOf(m.from))
    }
    return nil
  }

  public func play(_ m: Move) throws(ChessError) -> Position {
    guard isLegal(m) else { throw .illegalMove("\(m) in \(fen)") }
    return applying(m)
  }

  private static func stripCornerCastling(_ sq: Square, _ rights: inout Castling) {
    switch sq {
    case Squares.a1: rights.remove(.whiteQueen)
    case Squares.h1: rights.remove(.whiteKing)
    case Squares.a8: rights.remove(.blackQueen)
    case Squares.h8: rights.remove(.blackKing)
    default: break
    }
  }

  private func applying(_ m: Move) -> Position {
    var next = self
    guard let p = board[m.from] else { return next }
    let capture = isCapture(m)
    next.epSquare = nil
    if p.role == .pawn {
      if isEnPassant(m) {
        next.board[squareAt(fileOf(m.to), rankOf(m.from))] = nil
      }
      if abs(m.to - m.from) == 16 { next.epSquare = (m.from + m.to) / 2 }
    }
    if let hop = castlingRookHop(m) {
      next.board[hop.to] = board[hop.from]
      next.board[hop.from] = nil
    }
    if p.role == .king {
      next.castling.subtract(
        p.side == .white ? [.whiteKing, .whiteQueen] : [.blackKing, .blackQueen])
    }
    Self.stripCornerCastling(m.from, &next.castling)
    Self.stripCornerCastling(m.to, &next.castling)
    next.board[m.to] = m.promotion.map { Piece(p.side, $0) } ?? p
    next.board[m.from] = nil
    next.turn = turn.opposite
    next.halfmoves = (p.role == .pawn || capture) ? 0 : halfmoves + 1
    if turn == .black { next.fullmoves += 1 }
    return next
  }

  public var isCheckmate: Bool { isCheck && legalMoves.isEmpty }
  public var isStalemate: Bool { !isCheck && legalMoves.isEmpty }

  public var isInsufficientMaterial: Bool {
    var minors: [(Role, Int)] = []
    for sq in 0..<64 {
      guard let p = board[sq], p.role != .king else { continue }
      guard p.role == .bishop || p.role == .knight else { return false }
      minors.append((p.role, (fileOf(sq) + rankOf(sq)) % 2))
    }
    if minors.count <= 1 { return true }
    return minors.allSatisfy { $0.0 == .bishop } && Set(minors.map(\.1)).count == 1
  }

  private func sanBase(_ m: Move, candidates: [Move]) -> String {
    guard let p = board[m.from] else { return m.uci }
    if let hop = castlingRookHop(m) {
      return hop.side == .kingSide ? "O-O" : "O-O-O"
    }
    if p.role == .pawn {
      var s =
        isCapture(m)
        ? "\(squareName(m.from).prefix(1))x\(squareName(m.to))" : squareName(m.to)
      if let promo = m.promotion { s += "=" + promo.rawValue.uppercased() }
      return s
    }
    let others = candidates.filter { $0.to == m.to && $0.from != m.from && board[$0.from] == p }
    var dis = ""
    if !others.isEmpty {
      let name = squareName(m.from)
      if !others.contains(where: { fileOf($0.from) == fileOf(m.from) }) {
        dis = String(name.prefix(1))
      } else if !others.contains(where: { rankOf($0.from) == rankOf(m.from) }) {
        dis = String(name.suffix(1))
      } else {
        dis = name
      }
    }
    return p.role.rawValue.uppercased() + dis + (isCapture(m) ? "x" : "") + squareName(m.to)
  }

  public func san(_ m: Move, legalMoves candidates: [Move]? = nil) -> String {
    guard board[m.from] != nil else { return m.uci }
    let allLegal = candidates ?? legalMoves
    var s = sanBase(m, candidates: allLegal)
    let next = applying(m)
    if next.isCheck {
      s += next.legalMoves.isEmpty ? "#" : "+"
    }
    return s
  }

  public func parseSan(_ san: String) throws(ChessError) -> Move {
    let clean = String(san.filter { !"+#!?".contains($0) }.map { $0 == "0" ? "O" : $0 })
    let candidates = legalMoves
    for m in candidates where sanBase(m, candidates: candidates) == clean {
      return m
    }
    throw .illegalSan("\(san) in \(fen)")
  }

  public func perft(_ depth: Int) -> Int {
    if depth == 0 { return 1 }
    let moves = legalMoves
    if depth == 1 { return moves.count }
    return moves.reduce(0) { $0 + applying($1).perft(depth - 1) }
  }
}

public enum Outcome: Sendable, Hashable {
  case checkmate, stalemate, insufficientMaterial, fiftyMoves, threefold
}

public struct ChessGame: Sendable {
  public private(set) var positions: [Position]
  public private(set) var moves: [Move] = []
  public private(set) var sanHistory: [String] = []

  public init(_ start: Position = .initial) {
    positions = [start]
  }

  public var position: Position { positions[positions.count - 1] }
  public var lastMove: Move? { moves.last }

  public mutating func play(_ m: Move) throws(ChessError) {
    let candidates = position.legalMoves
    guard candidates.contains(m) else {
      throw .illegalMove("\(m) in \(position.fen)")
    }
    let sanText = position.san(m, legalMoves: candidates)
    let next = try position.play(m)
    sanHistory.append(sanText)
    positions.append(next)
    moves.append(m)
  }

  public mutating func playSan(_ san: String) throws(ChessError) {
    try play(position.parseSan(san))
  }

  @discardableResult
  public mutating func undo() -> Bool {
    guard !moves.isEmpty else { return false }
    positions.removeLast()
    moves.removeLast()
    sanHistory.removeLast()
    return true
  }

  public var outcome: Outcome? {
    let p = position
    if p.legalMoves.isEmpty {
      return p.isCheck ? .checkmate : .stalemate
    }
    if p.isInsufficientMaterial { return .insufficientMaterial }
    if p.halfmoves >= 100 { return .fiftyMoves }
    let key = p.repetitionKey
    if positions.filter({ $0.repetitionKey == key }).count >= 3 { return .threefold }
    return nil
  }

  public var winner: Side? { outcome == .checkmate ? position.turn.opposite : nil }
}
