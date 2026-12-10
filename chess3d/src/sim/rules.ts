import { Chess, type Color, type Move, type PieceSymbol, type Square } from "chess.js"

export type { Color, PieceSymbol, Square }

export type Promotion = Exclude<PieceSymbol, "p" | "k">

export const COLORS = ["w", "b"] as const satisfies ReadonlyArray<Color>
export const PIECE_SYMBOLS = ["p", "n", "b", "r", "q", "k"] as const satisfies ReadonlyArray<PieceSymbol>
export const PROMOTIONS = ["q", "r", "b", "n"] as const satisfies ReadonlyArray<Promotion>
export const FILES = ["a", "b", "c", "d", "e", "f", "g", "h"] as const
export const RANKS = ["1", "2", "3", "4", "5", "6", "7", "8"] as const

export type File = (typeof FILES)[number]
export type Rank = (typeof RANKS)[number]

export const SQUARES: ReadonlyArray<Square> = FILES.flatMap((file) =>
  RANKS.map((rank): Square => `${file}${rank}`)
)

const SQUARE_BY_NAME = new Map<string, Square>(SQUARES.map((square) => [square, square]))
const COLOR_MAP = { w: "w", b: "b" } as const satisfies Record<Color, Color>
const PROMOTION_MAP = { q: "q", r: "r", b: "b", n: "n" } as const satisfies Record<Promotion, Promotion>

export const isColor = (value: unknown): value is Color =>
  typeof value === "string" && Object.hasOwn(COLOR_MAP, value)

export const isSquare = (value: unknown): value is Square =>
  typeof value === "string" && SQUARE_BY_NAME.has(value)

export const isPromotion = (value: unknown): value is Promotion =>
  typeof value === "string" && Object.hasOwn(PROMOTION_MAP, value)

export type Outcome =
  | { readonly kind: "playing"; readonly check: boolean }
  | { readonly kind: "checkmate"; readonly winner: Color }
  | { readonly kind: "draw"; readonly reason: DrawReason }

export type DrawReason = "stalemate" | "insufficient material" | "threefold repetition" | "fifty-move rule"

export interface LegalMove {
  readonly from: Square
  readonly to: Square
  readonly promotion: Promotion | null
}

export interface AppliedMove {
  readonly san: string
  readonly from: Square
  readonly to: Square
  readonly color: Color
  readonly capturedAt: Square | null
  readonly rook: { readonly from: Square; readonly to: Square } | null
  readonly promotion: Promotion | null
}

const fileOf = (square: Square): string => square.charAt(0)
const rankOf = (square: Square): string => square.charAt(1)
const squareAt = (file: string, rank: string): Square => {
  const found = SQUARE_BY_NAME.get(`${file}${rank}`)
  if (found === undefined) throw new Error(`Invalid square: ${file}${rank}`)
  return found
}
const promotionOf = (move: { readonly promotion?: PieceSymbol | undefined }): Promotion | null =>
  isPromotion(move.promotion) ? move.promotion : null

export const replayHistory = (history: ReadonlyArray<string>): Chess => {
  const game = new Chess()
  for (const san of history) game.move(san)
  return game
}

export const tryMove = (
  game: Chess,
  intent: { readonly from: Square; readonly to: Square; readonly promotion: Promotion | null }
): AppliedMove | null => {
  let move: Move
  try {
    move = game.move(
      intent.promotion === null
        ? { from: intent.from, to: intent.to }
        : { from: intent.from, to: intent.to, promotion: intent.promotion }
    )
  } catch {
    return null
  }
  const rank = rankOf(move.from)
  return {
    san: move.san,
    from: move.from,
    to: move.to,
    color: move.color,
    capturedAt: move.isEnPassant()
      ? squareAt(fileOf(move.to), rank)
      : move.isCapture()
        ? move.to
        : null,
    rook: move.isKingsideCastle()
      ? { from: squareAt("h", rank), to: squareAt("f", rank) }
      : move.isQueensideCastle()
        ? { from: squareAt("a", rank), to: squareAt("d", rank) }
        : null,
    promotion: promotionOf(move)
  }
}

export const legalMoves = (game: Chess): ReadonlyArray<LegalMove> =>
  game.moves({ verbose: true }).map((move) => ({ from: move.from, to: move.to, promotion: promotionOf(move) }))

export const outcomeOf = (game: Chess): Outcome => {
  if (game.isCheckmate()) return { kind: "checkmate", winner: game.turn() === "w" ? "b" : "w" }
  if (game.isStalemate()) return { kind: "draw", reason: "stalemate" }
  if (game.isInsufficientMaterial()) return { kind: "draw", reason: "insufficient material" }
  if (game.isThreefoldRepetition()) return { kind: "draw", reason: "threefold repetition" }
  if (game.isDrawByFiftyMoves()) return { kind: "draw", reason: "fifty-move rule" }
  return { kind: "playing", check: game.inCheck() }
}

export const startingPieces = (): ReadonlyArray<{ readonly square: Square; readonly color: Color; readonly kind: PieceSymbol }> =>
  new Chess()
    .board()
    .flat()
    .flatMap((cell) => (cell === null ? [] : [{ square: cell.square, color: cell.color, kind: cell.type }]))
