import { Chess, type Color, type Move, type PieceSymbol, type Square } from "chess.js"

export type { Color, PieceSymbol, Square }

export type Promotion = Exclude<PieceSymbol, "p" | "k">

type File = "a" | "b" | "c" | "d" | "e" | "f" | "g" | "h"
type Rank = "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8"

export const COLORS = ["w", "b"] as const satisfies readonly [Color, Color]
export const PIECE_SYMBOLS = ["p", "n", "b", "r", "q", "k"] as const satisfies readonly [PieceSymbol, ...Array<PieceSymbol>]
export const PROMOTIONS = ["q", "r", "b", "n"] as const satisfies readonly [Promotion, ...Array<Promotion>]
export const FILES = ["a", "b", "c", "d", "e", "f", "g", "h"] as const satisfies readonly [File, ...Array<File>]
export const RANKS = ["1", "2", "3", "4", "5", "6", "7", "8"] as const satisfies readonly [Rank, ...Array<Rank>]

const allSquares = (): readonly [Square, ...Array<Square>] => {
  const rest: Array<Square> = []
  for (const file of FILES) {
    for (const rank of RANKS) {
      if (file === "a" && rank === "1") continue
      rest.push(`${file}${rank}`)
    }
  }
  return ["a1", ...rest]
}

export const SQUARES = allSquares()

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

const fileOf = (square: Square): File => FILES.find((file) => square.startsWith(file)) ?? "a"

const promotionOf = (move: { readonly promotion?: PieceSymbol | undefined }): Promotion | null =>
  move.promotion === "q" || move.promotion === "r" || move.promotion === "b" || move.promotion === "n"
    ? move.promotion
    : null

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
  const backRank = move.color === "w" ? "1" : "8"
  const enPassantRank = move.color === "w" ? "5" : "4"
  return {
    san: move.san,
    from: move.from,
    to: move.to,
    color: move.color,
    capturedAt: move.isEnPassant()
      ? `${fileOf(move.to)}${enPassantRank}`
      : move.isCapture()
        ? move.to
        : null,
    rook: move.isKingsideCastle()
      ? { from: `h${backRank}`, to: `f${backRank}` }
      : move.isQueensideCastle()
        ? { from: `a${backRank}`, to: `d${backRank}` }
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
