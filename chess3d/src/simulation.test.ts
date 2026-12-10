import { describe, expect, test } from "bun:test"
import { HostClock, type Snapshot } from "@typeonce/ritmo"
import { Determinism } from "@typeonce/ritmo-devtools"
import { Board, MoveIntent, makeSimulation, setup, update, type Game } from "./simulation.ts"
import type { Promotion, Square } from "./sim/rules.ts"

type MoveSpec = readonly [Square, Square] | readonly [Square, Square, Promotion]

const step = (runtime: ReturnType<typeof makeSimulation>, move: MoveSpec): void => {
  runtime.send(MoveIntent, { from: move[0], to: move[1], promotion: move[2] ?? null })
  const ticked = runtime.tick(update)
  if (!ticked.ok) throw new Error(JSON.stringify(ticked.error))
}

const play = (moves: ReadonlyArray<MoveSpec>) => {
  const runtime = makeSimulation()
  for (const move of moves) step(runtime, move)
  return runtime.inspect(Board)
}

const pieceAt = (view: ReturnType<typeof play>, square: Square) => view.pieces.find((piece) => piece.square === square)

const INSUFFICIENT_MATERIAL_GAME: ReadonlyArray<MoveSpec> = [
  ["b1", "c3"], ["b7", "b5"], ["c3", "b5"], ["d7", "d6"],
  ["b5", "d6"], ["d8", "d6"], ["g2", "g4"], ["d6", "d2"],
  ["e1", "d2"], ["c8", "g4"], ["h2", "h3"], ["g4", "e2"],
  ["g1", "e2"], ["e8", "d8"], ["c2", "c4"], ["g7", "g5"],
  ["e2", "f4"], ["g5", "f4"], ["d2", "e2"], ["b8", "d7"],
  ["d1", "d7"], ["d8", "d7"], ["c1", "f4"], ["g8", "h6"],
  ["f4", "c7"], ["d7", "c7"], ["b2", "b4"], ["a7", "a5"],
  ["b4", "a5"], ["a8", "a5"], ["c4", "c5"], ["a5", "a2"],
  ["a1", "a2"], ["h6", "g4"], ["h3", "g4"], ["f7", "f5"],
  ["h1", "h7"], ["f5", "g4"], ["h7", "e7"], ["f8", "e7"],
  ["f1", "h3"], ["e7", "c5"], ["h3", "g4"], ["c5", "f2"],
  ["e2", "f2"], ["h8", "c8"], ["g4", "c8"], ["c7", "c8"],
  ["f2", "e1"], ["c8", "b7"], ["a2", "a8"], ["b7", "a8"]
]

const REAL_MOVE_DETERMINISM_SEQUENCE: ReadonlyArray<MoveSpec> = [
  ["a2", "a4"], ["b7", "b5"],
  ["a4", "b5"], ["a7", "a6"],
  ["b5", "a6"], ["d7", "d5"],
  ["e2", "e4"], ["d5", "d4"],
  ["c2", "c4"], ["d4", "c3"],
  ["b2", "c3"], ["g8", "f6"],
  ["g1", "f3"], ["e7", "e6"],
  ["f1", "e2"], ["f8", "e7"],
  ["e1", "g1"], ["e8", "g8"],
  ["a6", "a7"], ["h7", "h6"],
  ["a7", "b8", "q"]
]

describe("chess simulation", () => {
  test("starts with 32 pieces and white to move", () => {
    const view = play([])
    expect(view.pieces).toHaveLength(32)
    expect(view.turn).toBe("w")
    expect(view.legal).toHaveLength(20)
  })

  test("an illegal move changes nothing", () => {
    const view = play([["e2", "e5"]])
    expect(view.history).toEqual([])
    expect(pieceAt(view, "e2")?.kind).toBe("p")
  })

  test("a capture removes the taken piece", () => {
    const view = play([["e2", "e4"], ["d7", "d5"], ["e4", "d5"]])
    expect(view.pieces).toHaveLength(31)
    expect(pieceAt(view, "d5")).toMatchObject({ color: "w", kind: "p" })
    expect(view.history).toEqual(["e4", "d5", "exd5"])
  })

  test("en passant removes the pawn behind the landing square", () => {
    const view = play([["e2", "e4"], ["a7", "a6"], ["e4", "e5"], ["d7", "d5"], ["e5", "d6"]])
    expect(pieceAt(view, "d5")).toBeUndefined()
    expect(pieceAt(view, "d6")).toMatchObject({ color: "w", kind: "p" })
    expect(view.pieces).toHaveLength(31)
  })

  test("black en passant removes the white pawn behind the landing square", () => {
    const view = play([["a2", "a3"], ["e7", "e5"], ["a3", "a4"], ["e5", "e4"], ["d2", "d4"], ["e4", "d3"]])
    expect(pieceAt(view, "d4")).toBeUndefined()
    expect(pieceAt(view, "d3")).toMatchObject({ color: "b", kind: "p" })
    expect(view.pieces).toHaveLength(31)
    expect(view.history.at(-1)).toBe("exd3")
  })

  test("castling moves the rook too", () => {
    const view = play([["e2", "e4"], ["e7", "e5"], ["g1", "f3"], ["b8", "c6"], ["f1", "c4"], ["f8", "c5"], ["e1", "g1"]])
    expect(pieceAt(view, "g1")?.kind).toBe("k")
    expect(pieceAt(view, "f1")?.kind).toBe("r")
    expect(pieceAt(view, "h1")).toBeUndefined()
  })

  test("queenside castling moves both king and a-file rook for both sides", () => {
    const view = play([
      ["d2", "d4"], ["d7", "d5"],
      ["b1", "c3"], ["b8", "c6"],
      ["c1", "f4"], ["c8", "f5"],
      ["d1", "d2"], ["d8", "d7"],
      ["e1", "c1"], ["e8", "c8"]
    ])
    expect(pieceAt(view, "c1")).toMatchObject({ color: "w", kind: "k" })
    expect(pieceAt(view, "d1")).toMatchObject({ color: "w", kind: "r" })
    expect(pieceAt(view, "a1")).toBeUndefined()
    expect(pieceAt(view, "c8")).toMatchObject({ color: "b", kind: "k" })
    expect(pieceAt(view, "d8")).toMatchObject({ color: "b", kind: "r" })
    expect(pieceAt(view, "a8")).toBeUndefined()
    expect(view.history.slice(-2)).toEqual(["O-O-O", "O-O-O"])
  })

  test("promotion changes the pawn's kind", () => {
    const view = play([["a2", "a4"], ["b7", "b5"], ["a4", "b5"], ["a7", "a6"], ["b5", "a6"], ["h7", "h6"], ["a6", "a7"], ["h6", "h5"], ["a7", "b8", "q"]])
    expect(pieceAt(view, "b8")).toMatchObject({ color: "w", kind: "q" })
    expect(view.history.at(-1)).toBe("axb8=Q")
  })

  test("under-promotion supports knight, rook, and bishop", () => {
    const setupMoves: ReadonlyArray<MoveSpec> = [
      ["a2", "a4"], ["b7", "b5"],
      ["a4", "b5"], ["a7", "a6"],
      ["b5", "a6"], ["h7", "h6"],
      ["a6", "a7"], ["h6", "h5"]
    ]
    const cases: ReadonlyArray<readonly [Promotion, string]> = [
      ["n", "axb8=N"],
      ["r", "axb8=R"],
      ["b", "axb8=B"]
    ]
    for (const [kind, san] of cases) {
      const view = play([...setupMoves, ["a7", "b8", kind]])
      expect(pieceAt(view, "b8")).toMatchObject({ color: "w", kind })
      expect(view.history.at(-1)).toBe(san)
    }
  })

  test("fool's mate ends the game", () => {
    const view = play([["f2", "f3"], ["e7", "e5"], ["g2", "g4"], ["d8", "h4"]])
    expect(view.outcome).toEqual({ kind: "checkmate", winner: "b" })
    expect(view.legal).toHaveLength(0)
  })

  test("a check names the king's square", () => {
    const view = play([["e2", "e4"], ["f7", "f5"], ["d1", "h5"]])
    expect(view.outcome).toEqual({ kind: "playing", check: true })
    expect(view.checked).toBe("e8")
    expect(play([["e2", "e4"]]).checked).toBeNull()
  })

  test("a move that leaves the king in check is refused", () => {
    const view = play([["e2", "e4"], ["f7", "f5"], ["d1", "h5"], ["a7", "a6"]])
    expect(view.history).toEqual(["e4", "f5", "Qh5+"])
    expect(view.legal.map((move) => `${move.from}${move.to}`).sort()).toEqual(["g7g6"])
  })

  test("a pinned piece cannot leave the pin line", () => {
    const view = play([["e2", "e4"], ["d7", "d6"], ["f1", "b5"], ["c7", "c6"], ["a2", "a3"], ["c6", "b5"], ["b1", "c3"], ["b8", "d7"], ["c3", "b5"], ["e7", "e5"], ["b5", "c7"]])
    expect(view.legal.some((move) => move.from === "d7")).toBe(false)
  })

  test("castling through an attacked square is refused", () => {
    const castles = (view: ReturnType<typeof play>) => view.legal.some((move) => move.from === "e1" && move.to === "g1")
    expect(castles(play([["e2", "e4"], ["b7", "b6"], ["g1", "f3"], ["c8", "b7"], ["g2", "g3"], ["h7", "h6"], ["f1", "g2"], ["h6", "h5"]]))).toBe(true)
    expect(castles(play([["e2", "e4"], ["b7", "b6"], ["g1", "f3"], ["c8", "a6"], ["g2", "g3"], ["h7", "h6"], ["f1", "g2"], ["h6", "h5"]]))).toBe(false)
  })

  test("a pawn reaching the last rank offers all four promotions", () => {
    const view = play([["a2", "a4"], ["b7", "b5"], ["a4", "b5"], ["a7", "a6"], ["b5", "a6"], ["h7", "h6"], ["a6", "a7"], ["h6", "h5"]])
    const promotions = view.legal.filter((move) => move.from === "a7" && move.to === "b8").map((move) => move.promotion)
    expect(promotions.sort()).toEqual(["b", "n", "q", "r"])
  })

  test("stalemate is a draw", () => {
    const view = play([["e2", "e3"], ["a7", "a5"], ["d1", "h5"], ["a8", "a6"], ["h5", "a5"], ["h7", "h5"], ["h2", "h4"], ["a6", "h6"], ["a5", "c7"], ["f7", "f6"], ["c7", "d7"], ["e8", "f7"], ["d7", "b7"], ["d8", "d3"], ["b7", "b8"], ["d3", "h7"], ["b8", "c8"], ["f7", "g6"], ["c8", "e6"]])
    expect(view.outcome).toEqual({ kind: "draw", reason: "stalemate" })
    expect(view.legal).toHaveLength(0)
  })

  test("the same position three times is a draw", () => {
    const view = play([["g1", "f3"], ["g8", "f6"], ["f3", "g1"], ["f6", "g8"], ["g1", "f3"], ["g8", "f6"], ["f3", "g1"], ["f6", "g8"]])
    expect(view.outcome).toEqual({ kind: "draw", reason: "threefold repetition" })
    // Pin pre-existing claimable-draw semantics: legal moves remain available and playable.
    expect(view.legal.length).toBeGreaterThan(0)
    const runtime = makeSimulation()
    for (const move of [
      ["g1", "f3"], ["g8", "f6"], ["f3", "g1"], ["f6", "g8"],
      ["g1", "f3"], ["g8", "f6"], ["f3", "g1"], ["f6", "g8"]
    ] as const) {
      step(runtime, move)
    }
    step(runtime, ["e2", "e4"])
    expect(runtime.inspect(Board).history.at(-1)).toBe("e4")
  })

  test("untouched pieces preserve entity ids across moves, captures, and castling", () => {
    const runtime = makeSimulation()
    const initial = runtime.inspect(Board)
    const idOf = (view: ReturnType<typeof play>, sq: Square) => pieceAt(view, sq)?.id
    const whiteKingId = idOf(initial, "e1")
    const whiteKRookId = idOf(initial, "h1")
    const whiteQRookId = idOf(initial, "a1")
    const blackKingId = idOf(initial, "e8")
    for (const move of [
      ["e2", "e4"], ["d7", "d5"], ["e4", "d5"], ["d8", "d5"],
      ["g1", "f3"], ["b8", "c6"], ["f1", "c4"], ["g8", "f6"], ["e1", "g1"]
    ] as const) {
      step(runtime, move)
    }
    const after = runtime.inspect(Board)
    expect(idOf(after, "g1")).toBe(whiteKingId)
    expect(idOf(after, "f1")).toBe(whiteKRookId)
    expect(idOf(after, "a1")).toBe(whiteQRookId)
    expect(idOf(after, "e8")).toBe(blackKingId)
  })

  test("insufficient material is a draw", () => {
    const view = play(INSUFFICIENT_MATERIAL_GAME)
    expect(view.pieces).toHaveLength(2)
    expect(view.outcome).toEqual({ kind: "draw", reason: "insufficient material" })
  })

  test("fifty full moves without pawn move or capture is a draw", () => {
    const setupMoves: ReadonlyArray<MoveSpec> = [
      ["c2", "c4"], ["c7", "c5"],
      ["d2", "d4"], ["d7", "d5"],
      ["e2", "e4"], ["e7", "e5"],
      ["f2", "f4"], ["f7", "f5"]
    ]
    const whiteCycle: ReadonlyArray<MoveSpec> = [
      ["d1", "c2"], ["c2", "d3"], ["d3", "e3"], ["e3", "f3"], ["f3", "e2"], ["e2", "d2"], ["d2", "d1"]
    ]
    const blackCycle: ReadonlyArray<MoveSpec> = [
      ["d8", "c7"], ["c7", "c6"], ["c6", "d6"], ["d6", "e6"], ["e6", "f6"], ["f6", "e7"], ["e7", "d7"], ["d7", "d8"]
    ]
    const moves: Array<MoveSpec> = [...setupMoves]
    for (let index = 0; index < 50; index++) {
      const whiteMove = whiteCycle[index % whiteCycle.length]
      const blackMove = blackCycle[index % blackCycle.length]
      if (whiteMove !== undefined) moves.push(whiteMove)
      if (blackMove !== undefined) moves.push(blackMove)
    }
    const view = play(moves)
    expect(view.outcome).toEqual({ kind: "draw", reason: "fifty-move rule" })
  })

  test("multiple queued MoveIntent events apply cleanly in a single tick", () => {
    const runtime = makeSimulation()
    runtime.send(MoveIntent, { from: "e2", to: "e4", promotion: null })
    runtime.send(MoveIntent, { from: "d7", to: "d5", promotion: null })
    runtime.send(MoveIntent, { from: "e4", to: "d5", promotion: null })
    runtime.send(MoveIntent, { from: "d8", to: "d5", promotion: null })
    const ticked = runtime.tick(update)
    expect(ticked.ok).toBe(true)
    const view = runtime.inspect(Board)
    expect(view.pieces).toHaveLength(30)
    expect(pieceAt(view, "d5")).toMatchObject({ color: "b", kind: "q" })
    expect(view.history).toEqual(["e4", "d5", "exd5", "Qxd5"])
  })

  test("the view lists the moves in engine notation", () => {
    const view = play([["e2", "e4"], ["e7", "e5"], ["g1", "f3"]])
    expect(view.uci).toEqual(["e2e4", "e7e5", "g1f3"])
  })

  test("snapshot and restore round-trips exact world state and entity ids", () => {
    const runtime = makeSimulation()
    const opening: ReadonlyArray<MoveSpec> = [
      ["e2", "e4"], ["a7", "a6"],
      ["e4", "e5"], ["d7", "d5"],
      ["e5", "d6"], ["c7", "d6"],
      ["g1", "f3"], ["b8", "c6"],
      ["f1", "c4"], ["g8", "f6"],
      ["e1", "g1"]
    ]
    for (const move of opening) step(runtime, move)
    const expected = runtime.inspect(Board)
    const serialized: unknown = JSON.parse(JSON.stringify(runtime.snapshot()))

    step(runtime, ["e7", "e6"])
    step(runtime, ["d2", "d4"])
    step(runtime, ["f8", "e7"])
    expect(runtime.inspect(Board).history.length).toBe(expected.history.length + 3)

    const restored = runtime.restore(serialized)
    expect(restored.ok).toBe(true)
    expect(runtime.inspect(Board)).toEqual(expected)

    step(runtime, ["e7", "e6"])
    const after = runtime.inspect(Board)
    expect(after.history).toEqual([...expected.history, "e6"])
    expect(after.turn).toBe("w")
  })

  test("restores committed v0 snapshot fixture cleanly (guards schema migrations)", () => {
    const v0Fixture: unknown = {
      version: 2,
      gameVersion: 0,
      nextEntity: 33,
      entities: [
        { id: 1, components: { "Chess/Piece": { color: "b", kind: "r" }, "Chess/At": "a8" } },
        { id: 2, components: { "Chess/Piece": { color: "b", kind: "n" }, "Chess/At": "b8" } },
        { id: 3, components: { "Chess/Piece": { color: "b", kind: "b" }, "Chess/At": "c8" } },
        { id: 4, components: { "Chess/Piece": { color: "b", kind: "q" }, "Chess/At": "d8" } },
        { id: 5, components: { "Chess/Piece": { color: "b", kind: "k" }, "Chess/At": "e8" } },
        { id: 6, components: { "Chess/Piece": { color: "b", kind: "b" }, "Chess/At": "f8" } },
        { id: 7, components: { "Chess/Piece": { color: "b", kind: "n" }, "Chess/At": "g8" } },
        { id: 8, components: { "Chess/Piece": { color: "b", kind: "r" }, "Chess/At": "h8" } },
        { id: 9, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "a7" } },
        { id: 10, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "b7" } },
        { id: 11, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "c7" } },
        { id: 13, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "e7" } },
        { id: 14, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "f7" } },
        { id: 15, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "g7" } },
        { id: 16, components: { "Chess/Piece": { color: "b", kind: "p" }, "Chess/At": "h7" } },
        { id: 17, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "a2" } },
        { id: 18, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "b2" } },
        { id: 19, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "c2" } },
        { id: 20, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "d2" } },
        { id: 21, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "d5" } },
        { id: 22, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "f2" } },
        { id: 23, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "g2" } },
        { id: 24, components: { "Chess/Piece": { color: "w", kind: "p" }, "Chess/At": "h2" } },
        { id: 25, components: { "Chess/Piece": { color: "w", kind: "r" }, "Chess/At": "a1" } },
        { id: 26, components: { "Chess/Piece": { color: "w", kind: "n" }, "Chess/At": "b1" } },
        { id: 27, components: { "Chess/Piece": { color: "w", kind: "b" }, "Chess/At": "c1" } },
        { id: 28, components: { "Chess/Piece": { color: "w", kind: "q" }, "Chess/At": "d1" } },
        { id: 29, components: { "Chess/Piece": { color: "w", kind: "k" }, "Chess/At": "e1" } },
        { id: 30, components: { "Chess/Piece": { color: "w", kind: "b" }, "Chess/At": "f1" } },
        { id: 31, components: { "Chess/Piece": { color: "w", kind: "n" }, "Chess/At": "g1" } },
        { id: 32, components: { "Chess/Piece": { color: "w", kind: "r" }, "Chess/At": "h1" } }
      ],
      relations: {},
      resources: {
        "Chess/Record": {
          history: ["e4", "d5", "exd5"],
          lastMove: { san: "exd5", from: "e4", to: "d5", color: "w", capturedAt: "d5", rook: null, promotion: null }
        }
      },
      machines: {},
      scopes: {}
    }
    const runtime = makeSimulation()
    const restored = runtime.restore(v0Fixture)
    expect(restored.ok).toBe(true)
    const view = runtime.inspect(Board)
    expect(view.pieces).toHaveLength(31)
    expect(view.turn).toBe("b")
    expect(view.history).toEqual(["e4", "d5", "exd5"])
    expect(pieceAt(view, "d5")).toEqual({ id: 21, color: "w", kind: "p", square: "d5" })
    step(runtime, ["d8", "d5"])
    expect(runtime.inspect(Board).history).toEqual(["e4", "d5", "exd5", "Qxd5"])
  })

  test("invalid snapshots fail restore and leave the world untouched", () => {
    const runtime = makeSimulation()
    step(runtime, ["e2", "e4"])
    step(runtime, ["d7", "d5"])
    step(runtime, ["e4", "d5"])
    const before = runtime.inspect(Board)
    const valid: Snapshot.WorldSnapshot = runtime.snapshot()

    expect(runtime.restore({ bogus: true }).ok).toBe(false)
    expect(runtime.inspect(Board)).toEqual(before)

    const badSquareSnapshot: Snapshot.WorldSnapshot = {
      ...valid,
      entities: valid.entities.map((entity, index) =>
        index === 0 ? { ...entity, components: { ...entity.components, "Chess/At": "z9" } } : entity
      )
    }
    const badSquare = runtime.restore(badSquareSnapshot)
    expect(badSquare.ok).toBe(false)
    if (!badSquare.ok) expect(badSquare.error._tag).toBe("InvalidComponent")
    expect(runtime.inspect(Board)).toEqual(before)

    const badPieceSnapshot: Snapshot.WorldSnapshot = {
      ...valid,
      entities: valid.entities.map((entity, index) =>
        index === 0
          ? { ...entity, components: { ...entity.components, "Chess/Piece": { color: "w", kind: "x" } } }
          : entity
      )
    }
    const badPiece = runtime.restore(badPieceSnapshot)
    expect(badPiece.ok).toBe(false)
    if (!badPiece.ok) expect(badPiece.error._tag).toBe("InvalidComponent")
    expect(runtime.inspect(Board)).toEqual(before)

    const badRecordSquare: Snapshot.WorldSnapshot = {
      ...valid,
      resources: {
        ...valid.resources,
        "Chess/Record": {
          history: ["e4", "d5", "exd5"],
          lastMove: {
            san: "exd5",
            from: "z9",
            to: "d5",
            color: "w",
            capturedAt: "d5",
            rook: null,
            promotion: null
          }
        }
      }
    }
    const badResourceSquare = runtime.restore(badRecordSquare)
    expect(badResourceSquare.ok).toBe(false)
    if (!badResourceSquare.ok) expect(badResourceSquare.error._tag).toBe("InvalidResource")
    expect(runtime.inspect(Board)).toEqual(before)

    const badHistorySnapshot: Snapshot.WorldSnapshot = {
      ...valid,
      resources: {
        ...valid.resources,
        "Chess/Record": {
          history: ["e4", "not-a-legal-san"],
          lastMove: null
        }
      }
    }
    const badHistory = runtime.restore(badHistorySnapshot)
    expect(badHistory.ok).toBe(false)
    if (!badHistory.ok) expect(badHistory.error._tag).toBe("InvalidResource")
    expect(runtime.inspect(Board)).toEqual(before)
  })

  test("concurrent runtimes stay completely isolated with no shared module state", () => {
    const italian = makeSimulation()
    const foolsMate = makeSimulation()

    step(italian, ["e2", "e4"])
    step(foolsMate, ["f2", "f3"])
    step(italian, ["e7", "e5"])
    step(foolsMate, ["e7", "e5"])
    step(italian, ["g1", "f3"])
    step(foolsMate, ["g2", "g4"])
    step(italian, ["b8", "c6"])
    step(foolsMate, ["d8", "h4"])
    step(italian, ["f1", "c4"])
    step(italian, ["d7", "d5"])
    step(italian, ["e4", "d5"])

    const italianView = italian.inspect(Board)
    const foolsView = foolsMate.inspect(Board)

    expect(foolsView.outcome).toEqual({ kind: "checkmate", winner: "b" })
    expect(foolsView.history).toEqual(["f3", "e5", "g4", "Qh4#"])
    expect(foolsView.pieces).toHaveLength(32)
    expect(foolsView.legal).toHaveLength(0)

    expect(italianView.outcome).toEqual({ kind: "playing", check: false })
    expect(italianView.history).toEqual(["e4", "e5", "Nf3", "Nc6", "Bc4", "d5", "exd5"])
    expect(italianView.pieces).toHaveLength(31)
    expect(italianView.turn).toBe("b")
    expect(italianView.legal.length).toBeGreaterThan(0)
  })

  test("the simulation is deterministic across capture, en passant, castling, and promotion", () => {
    const endView = play(REAL_MOVE_DETERMINISM_SEQUENCE)
    expect(pieceAt(endView, "b8")).toMatchObject({ color: "w", kind: "q" })
    expect(pieceAt(endView, "f1")).toMatchObject({ color: "w", kind: "r" })
    expect(pieceAt(endView, "f8")).toMatchObject({ color: "b", kind: "r" })
    expect(endView.history).toContain("dxc3")
    expect(endView.history).toContain("O-O")
    expect(endView.history.at(-1)).toBe("axb8=Q")

    const result = Determinism.check<typeof Game.schema, typeof Game.schema, "setup" | "update">(
      ({ hostClock }) => {
        const runtime = makeSimulation({ hostClock })
        let cursor = 0
        const tryTick: typeof runtime.tryTick = (schedule) => {
          const move = REAL_MOVE_DETERMINISM_SEQUENCE[cursor]
          cursor += 1
          if (move !== undefined) {
            runtime.send(MoveIntent, { from: move[0], to: move[1], promotion: move[2] ?? null })
          }
          return runtime.tryTick(schedule)
        }
        return {
          runtime: { debug: runtime.debug, tryTick },
          schedules: { setup, update }
        }
      },
      {
        schedule: "update",
        frames: REAL_MOVE_DETERMINISM_SEQUENCE.length + 2,
        hostClock: HostClock.test()
      }
    )
    expect(result.ok).toBe(true)
  })
})
