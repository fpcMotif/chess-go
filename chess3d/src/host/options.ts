import { LEVELS, type Level } from "./engine.ts"

export type PieceSet = "classic" | "astral"

export const PIECE_SETS = {
  classic: { label: "Classic" },
  astral: { label: "Astral" }
} as const satisfies Record<PieceSet, { readonly label: string }>

export const isPieceSet = (value: unknown): value is PieceSet =>
  typeof value === "string" && Object.hasOwn(PIECE_SETS, value)

export type OpponentMode = "friend" | Level | "demo"

export type OpponentConfig =
  | { readonly kind: "human"; readonly label: string }
  | { readonly kind: "engine"; readonly level: Level; readonly label: string }
  | { readonly kind: "demo"; readonly label: string }

export const OPPONENT_MODES = {
  friend: { kind: "human", label: "Friend" },
  easy: { kind: "engine", level: "easy", label: LEVELS.easy.label },
  tricky: { kind: "engine", level: "tricky", label: LEVELS.tricky.label },
  hard: { kind: "engine", level: "hard", label: LEVELS.hard.label },
  demo: { kind: "demo", label: "Demo" }
} as const satisfies Record<OpponentMode, OpponentConfig>

export const isOpponentMode = (value: unknown): value is OpponentMode =>
  typeof value === "string" && Object.hasOwn(OPPONENT_MODES, value)
