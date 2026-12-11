import { HostClock } from "@typeonce/ritmo"
import type { Lint } from "@typeonce/ritmo-devtools"
import { Game, MoveIntent } from "./sim/schema.ts"
import { setup, update } from "./sim/systems.ts"

export { MoveIntent, setup, update }
export {
  COLORS,
  FILES,
  PIECE_SYMBOLS,
  PROMOTIONS,
  RANKS,
  SQUARES,
  type AppliedMove,
  type Color,
  type DrawReason,
  type LegalMove,
  type Outcome,
  type PieceSymbol,
  type Promotion,
  type Square
} from "./sim/rules.ts"
export { Board, type BoardView, type PieceView } from "./sim/view.ts"

const makeDebugRuntime = (hostClock: HostClock.HostClock) => {
  const made = Game.Runtime.make({
    services: Game.Runtime.services(),
    resources: { Record: { history: [], lastMove: null } },
    debug: { hostClock }
  })
  if (!made.ok) throw new Error(`Chess runtime init failed: ${JSON.stringify(made.error)}`)
  return made.value
}

const makeLiveRuntime = () => {
  const made = Game.Runtime.make({
    services: Game.Runtime.services(),
    resources: { Record: { history: [], lastMove: null } }
  })
  if (!made.ok) throw new Error(`Chess runtime init failed: ${JSON.stringify(made.error)}`)
  return made.value
}

export function makeSimulation(options: { readonly hostClock: HostClock.HostClock }): ReturnType<typeof makeDebugRuntime>
export function makeSimulation(options?: { readonly hostClock?: undefined }): ReturnType<typeof makeLiveRuntime>
export function makeSimulation(options: { readonly hostClock?: HostClock.HostClock | undefined } = {}) {
  const runtime = options.hostClock === undefined ? makeLiveRuntime() : makeDebugRuntime(options.hostClock)
  const ticked = runtime.tick(setup)
  if (!ticked.ok) throw new Error(`Chess setup failed: ${JSON.stringify(ticked.error)}`)
  return runtime
}

export const lintTarget = (): Lint.Target<typeof Game.schema, typeof Game.schema> => ({
  runtime: makeSimulation({ hostClock: HostClock.test() }),
  schedules: { setup, update },
  hostEvents: [MoveIntent]
})
