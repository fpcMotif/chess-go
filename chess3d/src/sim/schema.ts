import { Decode, Descriptor, Result, Schema } from "@typeonce/ritmo"
import {
  COLORS,
  PIECE_SYMBOLS,
  PROMOTIONS,
  isSquare,
  replayHistory,
  type AppliedMove,
  type Promotion,
  type Square
} from "./rules.ts"

const ColorCodec = Decode.literal(...COLORS)
const PieceSymbolCodec = Decode.literal(...PIECE_SYMBOLS)
const PromotionCodec = Decode.literal(...PROMOTIONS)

const decodeSquare = (raw: unknown): Result.Result<Square, Decode.DecodeError> =>
  isSquare(raw)
    ? Result.success(raw)
    : Result.failure({ _tag: "DecodeError", path: "$", expected: "chess square (a1-h8)", actual: raw })

const SquareCodec: Decode.Codec<Square> = {
  result: decodeSquare,
  decode: decodeSquare
}

const RookMoveCodec = Decode.struct({
  from: SquareCodec,
  to: SquareCodec
})

const AppliedMoveCodec = Decode.struct({
  san: Decode.string,
  from: SquareCodec,
  to: SquareCodec,
  color: ColorCodec,
  capturedAt: Decode.nullable(SquareCodec),
  rook: Decode.nullable(RookMoveCodec),
  promotion: Decode.nullable(PromotionCodec)
})

const BaseRecordCodec = Decode.struct({
  history: Decode.array(Decode.string),
  lastMove: Decode.nullable(AppliedMoveCodec)
})

export interface GameRecord {
  readonly history: ReadonlyArray<string>
  readonly lastMove: AppliedMove | null
}

const decodeRecord = (raw: unknown): Result.Result<GameRecord, Decode.DecodeError> => {
  const decoded = BaseRecordCodec.decode(raw)
  if (!decoded.ok) return decoded
  try {
    replayHistory(decoded.value.history)
  } catch {
    return Result.failure({
      _tag: "DecodeError",
      path: "$.history",
      expected: "valid chess move history",
      actual: decoded.value.history
    })
  }
  return Result.success(decoded.value)
}

const RecordCodec: Decode.Codec<GameRecord> = {
  result: decodeRecord,
  decode: decodeRecord
}

export const Piece = Descriptor.ConstructedComponent(
  Decode.struct({ color: ColorCodec, kind: PieceSymbolCodec })
)("Chess/Piece")

export const At = Descriptor.ConstructedComponent(SquareCodec)("Chess/At")

export const Record = Descriptor.ConstructedResource(RecordCodec)("Chess/Record")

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
