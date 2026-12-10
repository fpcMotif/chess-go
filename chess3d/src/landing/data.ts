export interface Focus {
  readonly x: number
  readonly y: number
  readonly scale: number
}

export type FocusId = "hero" | "armies" | "towers" | "field" | "board"

export const FOCUS = {
  hero: { wide: { x: 560, y: 520, scale: 1 }, narrow: { x: 700, y: 440, scale: 1.1 } },
  armies: { wide: { x: 440, y: 560, scale: 1.5 }, narrow: { x: 700, y: 560, scale: 1.4 } },
  towers: { wide: { x: 900, y: 360, scale: 1.5 }, narrow: { x: 760, y: 360, scale: 1.3 } },
  field: { wide: { x: 480, y: 440, scale: 1.8 }, narrow: { x: 400, y: 440, scale: 1.6 } },
  board: { wide: { x: 540, y: 580, scale: 3.2 }, narrow: { x: 700, y: 690, scale: 2.4 } }
} as const satisfies Record<FocusId, { readonly wide: Focus; readonly narrow: Focus }>

export const isFocusId = (value: unknown): value is FocusId =>
  typeof value === "string" && Object.hasOwn(FOCUS, value)

export type Side = "gold" | "frost"

export interface Ply {
  readonly from: string
  readonly to: string
  readonly label: string
  readonly side: Side
}

export const OPENING: ReadonlyArray<Ply> = [
  { from: "e2", to: "e4", label: "e4", side: "gold" },
  { from: "e7", to: "e5", label: "e5", side: "frost" },
  { from: "g1", to: "f3", label: "Nf3", side: "gold" },
  { from: "b8", to: "c6", label: "Nc6", side: "frost" },
  { from: "f1", to: "c4", label: "Bc4", side: "gold" },
  { from: "f8", to: "c5", label: "Bc5", side: "frost" },
  { from: "c2", to: "c3", label: "c3", side: "gold" },
  { from: "g8", to: "f6", label: "Nf6", side: "frost" },
  { from: "d2", to: "d4", label: "d4", side: "gold" },
  { from: "e5", to: "d4", label: "exd4", side: "frost" },
  { from: "c3", to: "d4", label: "cxd4", side: "gold" },
  { from: "c5", to: "b4", label: "Bb4+", side: "frost" },
  { from: "b1", to: "c3", label: "Nc3", side: "gold" },
  { from: "f6", to: "e4", label: "Nxe4", side: "frost" },
  { from: "e1", to: "g1", label: "O-O", side: "gold" },
  { from: "b4", to: "c3", label: "Bxc3", side: "frost" },
  { from: "d4", to: "d5", label: "d5", side: "gold" },
  { from: "c3", to: "f6", label: "Bf6", side: "frost" }
]

export const INK_BY_SIDE = {
  gold: "#7a2e1a",
  frost: "#2d4a7a"
} as const satisfies Record<Side, string>
