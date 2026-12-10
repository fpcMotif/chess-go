import { HostClock } from "@typeonce/ritmo"
import type { Lint } from "@typeonce/ritmo-devtools"
import { Game, MoveIntent } from "./sim/schema.ts"
import { setup, update } from "./sim/systems.ts"

export { Game, MoveIntent, setup, update }
export { Board } from "./sim/view.ts"

const makePlainRuntime = () => {
  const created = Game.Runtime.make({
    services: Game.Runtime.services(),
    resources: { Record: { history: [], lastMove: null } }
  })
  if (!created.ok) throw new Error(`Chess runtime failed: ${JSON.stringify(created.error)}`)
  const ticked = created.value.tick(setup)
  if (!ticked.ok) throw new Error(`Chess setup failed: ${JSON.stringify(ticked.error)}`)
  return created.value
}

const makeDebugRuntime = (hostClock: HostClock.HostClock) => {
  const created = Game.Runtime.make({
    services: Game.Runtime.services(),
    resources: { Record: { history: [], lastMove: null } },
    debug: { hostClock }
  })
  if (!created.ok) throw new Error(`Chess runtime failed: ${JSON.stringify(created.error)}`)
  const ticked = created.value.tick(setup)
  if (!ticked.ok) throw new Error(`Chess setup failed: ${JSON.stringify(ticked.error)}`)
  return created.value
}

export type Simulation = ReturnType<typeof makePlainRuntime>

export function makeSimulation(options: { readonly hostClock: HostClock.HostClock }): ReturnType<typeof makeDebugRuntime>
export function makeSimulation(): Simulation
export function makeSimulation(
  options?: { readonly hostClock?: HostClock.HostClock }
): Simulation | ReturnType<typeof makeDebugRuntime> {
  return options?.hostClock === undefined ? makePlainRuntime() : makeDebugRuntime(options.hostClock)
}

export const lintTarget = (): Lint.Target<typeof Game.schema, typeof Game.schema> => ({
  runtime: makeSimulation({ hostClock: HostClock.test() }),
  schedules: { setup, update },
  hostEvents: [MoveIntent]
})
