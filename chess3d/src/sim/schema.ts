import { Decode, Descriptor, Schema } from "@typeonce/ritmo"
import { COLORS, PIECE_SYMBOLS, PROMOTIONS, SQUARES, type Promotion, type Square } from "./rules.ts"

const ColorCodec = Decode.literal(...COLORS)
const PieceSymbolCodec = Decode.literal(...PIECE_SYMBOLS)
const PromotionCodec = Decode.literal(...PROMOTIONS)
const SquareCodec = Decode.literal(...SQUARES)

const AppliedMoveCodec = Decode.struct({
  san: Decode.string,
  from: SquareCodec,
  to: SquareCodec,
  color: ColorCodec,
  capturedAt: Decode.nullable(SquareCodec),
  rook: Decode.nullable(Decode.struct({ from: SquareCodec, to: SquareCodec })),
  promotion: Decode.nullable(PromotionCodec)
})

export const Piece = Descriptor.ConstructedComponent(
  Decode.struct({ color: ColorCodec, kind: PieceSymbolCodec })
)("Chess/Piece")

export const At = Descriptor.ConstructedComponent(SquareCodec)("Chess/At")

export const Record = Descriptor.ConstructedResource(
  Decode.struct({
    history: Decode.array(Decode.string),
    lastMove: Decode.nullable(AppliedMoveCodec)
  })
)("Chess/Record")

export const MoveIntent = Descriptor.Event<{
  readonly from: Square
  readonly to: Square
  readonly promotion: Promotion | null
}>()("Chess/MoveIntent")

export const Game = Schema.bind(
  Schema.fragment({
    components: { Piece, At },
    resources: { Record },
    events: { MoveIntent }
  })
)
