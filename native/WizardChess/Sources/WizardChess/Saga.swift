import ChessCore

nonisolated enum StrikeStyle: Sendable {
  case lightning, beam, meteor
}

nonisolated struct HeroRoster: Sendable {
  let king: String
  let queen: String
  let rook: String
  let bishop: String
  let knight: String
  let pawn: String

  subscript(role: Role) -> String {
    switch role {
    case .king: king
    case .queen: queen
    case .rook: rook
    case .bishop: bishop
    case .knight: knight
    case .pawn: pawn
    }
  }
}

nonisolated struct Army: Sendable {
  let name: String
  let stone: StoneKind
  let tint: UInt32
  let roughness: Float
  let accent: UInt32
  let accentIsMetal: Bool
  let strike: StrikeStyle
  let strikeColor: UInt32
  let heroes: HeroRoster

  func hero(_ role: Role) -> String { heroes[role] }
}

nonisolated extension Role {
  var deed: String {
    switch self {
    case .pawn: "runs through"
    case .knight: "tramples"
    case .bishop: "banishes"
    case .rook: "crushes"
    case .queen: "unleashes the storm upon"
    case .king: "passes judgement on"
    }
  }
}

nonisolated enum AbyssStyle: Int32, CaseIterable, Sendable {
  case tempest = 0
  case wildfire = 1
  case celestialRiver = 2

  var shaderScalar: Float { Float(rawValue) }
}

nonisolated struct Abyss: Sendable {
  let style: AbyssStyle
  let speed: Float
  let dark: UInt32
  let bright: UInt32
  let mote: UInt32
  let moteRises: Bool
}

nonisolated enum Monument: Sendable {
  case columns, runestones, obelisks
}

nonisolated struct Saga: Identifiable, Hashable, Sendable {
  let id: SagaID
  let title: String
  let tagline: String
  let white: Army
  let black: Army
  let sky: UInt32
  let moon: UInt32
  let rim: UInt32
  let under: UInt32
  let lightSquare: UInt32
  let darkSquare: UInt32
  let abyss: Abyss
  let monument: Monument

  func army(_ side: Side) -> Army { side == .white ? white : black }

  static func == (a: Saga, b: Saga) -> Bool { a.id == b.id }
  func hash(into h: inout Hasher) { h.combine(id) }

  static let olympus = Saga(
    id: .olympus, title: "Olympus", tagline: "The Titanomachy: Olympians against Titans",
    white: Army(
      name: "Olympians", stone: .marble, tint: 0xF2ECDF, roughness: 0.55, accent: 0xE0B04A,
      accentIsMetal: true, strike: .lightning, strikeColor: 0xFFF3C4,
      heroes: HeroRoster(
        king: "Zeus", queen: "Hera", rook: "Hephaestus", bishop: "Apollo", knight: "Ares",
        pawn: "Hoplite")),
    black: Army(
      name: "Titans", stone: .slate, tint: 0x46424E, roughness: 0.45, accent: 0xFF4A1C,
      accentIsMetal: false, strike: .lightning, strikeColor: 0xFF3B2F,
      heroes: HeroRoster(
        king: "Cronus", queen: "Rhea", rook: "Typhon", bishop: "Hyperion", knight: "Atlas",
        pawn: "Gigas")),
    sky: 0x12071F, moon: 0xBFE9DA, rim: 0xC03CFF, under: 0x28E0C0, lightSquare: 0xD8D0BE,
    darkSquare: 0x564C6E,
    abyss: Abyss(
      style: .tempest, speed: 1, dark: 0x1A0A2E, bright: 0x9A4CFF, mote: 0xFFD98A,
      moteRises: true),
    monument: .columns)

  static let ragnarok = Saga(
    id: .ragnarok, title: "Ragnarök", tagline: "The twilight of the gods: Aesir against fire giants",
    white: Army(
      name: "Aesir", stone: .marble, tint: 0xDCE8F0, roughness: 0.35, accent: 0x8FE3FF,
      accentIsMetal: false, strike: .beam, strikeColor: 0xBFF4FF,
      heroes: HeroRoster(
        king: "Odin", queen: "Frigg", rook: "Tyr", bishop: "Heimdall", knight: "Thor",
        pawn: "Einherjar")),
    black: Army(
      name: "Jötnar", stone: .slate, tint: 0x3A2A26, roughness: 0.6, accent: 0xFF7A1A,
      accentIsMetal: false, strike: .meteor, strikeColor: 0xFF6A10,
      heroes: HeroRoster(
        king: "Surtr", queen: "Hel", rook: "Jörmungandr", bishop: "Loki", knight: "Fenrir",
        pawn: "Draugr")),
    sky: 0x03141A, moon: 0xE8F4FF, rim: 0x3CFFB0, under: 0xFF5A1F, lightSquare: 0xC9D6DC,
    darkSquare: 0x3C5260,
    abyss: Abyss(
      style: .wildfire, speed: 0.8, dark: 0x04131C, bright: 0x2EDFA8, mote: 0xFF7A1A,
      moteRises: true),
    monument: .runestones)

  static let duat = Saga(
    id: .duat, title: "Duat", tagline: "The weighing of the heart: Ra's court against Apep",
    white: Army(
      name: "Ra's court", stone: .marble, tint: 0xE9C98F, roughness: 0.7, accent: 0x2E5BFF,
      accentIsMetal: true, strike: .beam, strikeColor: 0xFFD25A,
      heroes: HeroRoster(
        king: "Ra", queen: "Isis", rook: "Anubis", bishop: "Thoth", knight: "Horus",
        pawn: "Medjay")),
    black: Army(
      name: "Serpents of Apep", stone: .slate, tint: 0x1E2A22, roughness: 0.3, accent: 0x5CFF6A,
      accentIsMetal: false, strike: .lightning, strikeColor: 0x7CFF4A,
      heroes: HeroRoster(
        king: "Apep", queen: "Ammit", rook: "Babi", bishop: "Set", knight: "Sobek",
        pawn: "Cultist")),
    sky: 0x1A0B05, moon: 0xFFB347, rim: 0xFF8A3C, under: 0x3CFF8A, lightSquare: 0xD9B98A,
    darkSquare: 0x2C4478,
    abyss: Abyss(
      style: .celestialRiver, speed: 1, dark: 0x120B2A, bright: 0xFFC65A, mote: 0xFFE2A0,
      moteRises: false),
    monument: .obelisks)

  static func of(_ id: SagaID) -> Saga {
    switch id {
    case .olympus: olympus
    case .ragnarok: ragnarok
    case .duat: duat
    }
  }

  static let all: [Saga] = SagaID.allCases.map(Saga.of)
}
