import { describe, expect, test } from "bun:test"
import { HostClock } from "@typeonce/ritmo"
import { Determinism, Lint } from "@typeonce/ritmo-devtools"
import { NAMES, PROMOTION_LABELS, REQUIRED_DOM_ELEMENTS } from "./host/app.ts"
import { BACKS, PALETTES, PIECE_SETS, SOURCES } from "./host/characters.ts"
import { LEVELS, LEVEL_IDS, OPPONENT_MODES } from "./host/engine.ts"
import * as SimulationPublic from "./simulation.ts"
import {
  Board,
  COLORS,
  MoveIntent,
  PIECE_SYMBOLS,
  PROMOTIONS,
  SQUARES,
  lintTarget,
  makeSimulation,
  setup,
  update,
  type Promotion,
  type Square
} from "./simulation.ts"

const ROOT = new URL("../", import.meta.url).pathname
const transpiler = new Bun.Transpiler({ loader: "ts" })

const readText = (relativePath: string): Promise<string> => Bun.file(`${ROOT}${relativePath}`).text()

const globFiles = async (pattern: string): Promise<ReadonlyArray<string>> => {
  const matches: Array<string> = []
  for await (const path of new Bun.Glob(pattern).scan({ cwd: ROOT })) {
    matches.push(path)
  }
  return matches.sort()
}

const stripCommentsAndStrings = (source: string): string =>
  source
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/\/\/.*$/gm, "")
    .replace(/(["'`])(?:\\.|(?!\1)[^\\])*\1/g, '""')

const topLevelStatements = (source: string): ReadonlyArray<string> => {
  const clean = stripCommentsAndStrings(source)
  const lines: Array<string> = []
  let depth = 0
  let current = ""
  for (const char of clean) {
    if (char === "{" || char === "(" || char === "[") {
      depth += 1
      current += char
    } else if (char === "}" || char === ")" || char === "]") {
      depth = Math.max(0, depth - 1)
      current += char
    } else if (char === "\n" && depth === 0) {
      const trimmed = current.trim()
      if (trimmed.length > 0) lines.push(trimmed)
      current = ""
    } else {
      current += char
    }
  }
  const trailing = current.trim()
  if (trailing.length > 0) lines.push(trailing)
  return lines
}

describe("chess3d mechanical architecture & toolchain invariants", () => {
  test("package.json, tsconfig.json, wrangler.jsonc, and lockfiles enforce Bun + strict TypeScript", async () => {
    const pkg = JSON.parse(await readText("package.json")) as {
      readonly name: string
      readonly module: string
      readonly engines?: { readonly bun?: string }
      readonly scripts: Record<string, string>
    }
    expect(pkg.name).toBe("chess3d")
    expect(pkg.module).toBe("server.ts")
    expect(await Bun.file(`${ROOT}${pkg.module}`).exists()).toBe(true)
    expect(pkg.engines?.bun).toBeDefined()

    const checkScript = pkg.scripts["check"] ?? ""
    expect(checkScript).toContain("tsc --noEmit")
    expect(checkScript).not.toMatch(/\bbun check\b/)
    expect(checkScript).toContain("oxlint --deny-warnings src server.ts")
    expect(checkScript).toContain("ritmo-devtools lint src/simulation.ts")
    expect(checkScript).toContain("bun test")

    for (const [name, command] of Object.entries(pkg.scripts)) {
      expect({ name, forbidden: /\b(node|ts-node|npm|npx|yarn|pnpm)\b/.test(command) }).toEqual({
        name,
        forbidden: false
      })
    }

    for (const competingLock of ["package-lock.json", "yarn.lock", "pnpm-lock.yaml"]) {
      expect(await Bun.file(`${ROOT}${competingLock}`).exists()).toBe(false)
    }

    const tsconfig = JSON.parse(await readText("tsconfig.json")) as {
      readonly compilerOptions: Record<string, unknown>
    }
    for (const flag of [
      "strict",
      "exactOptionalPropertyTypes",
      "noUnusedLocals",
      "noUnusedParameters",
      "noPropertyAccessFromIndexSignature",
      "noUncheckedIndexedAccess",
      "noImplicitReturns",
      "noImplicitOverride",
      "noFallthroughCasesInSwitch",
      "erasableSyntaxOnly",
      "verbatimModuleSyntax"
    ]) {
      expect({ flag, value: tsconfig.compilerOptions[flag] }).toEqual({ flag, value: true })
    }
    expect(tsconfig.compilerOptions["allowJs"]).toBe(false)

    const wranglerRaw = (await readText("wrangler.jsonc")).replace(/^\s*\/\/.*$/gm, "")
    const wrangler = JSON.parse(wranglerRaw) as {
      readonly name: string
      readonly assets: { readonly directory: string }
    }
    expect(wrangler.name).toBe(pkg.name)
    expect(pkg.scripts["build"]).toContain(`--outdir ${wrangler.assets.directory.replace(/^\.\//, "")}`)

    const bunfig = await readText("bunfig.toml")
    const timeoutMatch = bunfig.match(/^\s*timeout\s*=\s*(\d+)/m)
    expect(timeoutMatch).not.toBeNull()
    expect(Number(timeoutMatch?.[1] ?? "999999")).toBeLessThanOrEqual(5000)

    for (const prunedProse of ["CLAUDE.md", "AGENTS.md", "README.md", ".agents", ".claude", ".cursor", ".cursorrules"]) {
      expect({ prunedProse, exists: await Bun.file(`${ROOT}${prunedProse}`).exists() }).toEqual({
        prunedProse,
        exists: false
      })
    }
    const strayMarkdown = (await globFiles("**/*.md")).filter((path) => !path.startsWith("node_modules/"))
    expect(strayMarkdown).toEqual([])
  })

  test("no source file uses type-safety or linter suppression directives, unsafe double-casts, or setTimeout sleeps in tests", async () => {
    const files = [...(await globFiles("src/**/*.ts")), "server.ts"]
    expect(files.length).toBeGreaterThan(0)
    for (const file of files) {
      if (file === "src/architecture.test.ts") continue
      const text = await readText(file)
      expect({ file, directive: /@ts-(ignore|expect-error|nocheck)|oxlint-disable|eslint-disable/.test(text) }).toEqual({
        file,
        directive: false
      })
      expect({ file, unsafeCast: /\bas\s+any\b|\bas\s+unknown\s+as\b/.test(text) }).toEqual({
        file,
        unsafeCast: false
      })
      if (file.endsWith(".test.ts")) {
        expect({ file, timerSleep: /\bsetTimeout\s*\(/.test(stripCommentsAndStrings(text)) }).toEqual({
          file,
          timerSleep: false
        })
      }
    }
  })

  test("simulation stays headless, cast-free, free of module-level mutable state, and sealed behind src/simulation.ts", async () => {
    const exportedKeys = Object.keys(SimulationPublic)
    for (const internalSymbol of ["Game", "Piece", "At", "Record", "SetupBoard", "ApplyMove"]) {
      expect(exportedKeys).not.toContain(internalSymbol)
    }

    const simFiles = [...(await globFiles("src/sim/**/*.ts")), "src/simulation.ts"]
    for (const file of simFiles) {
      const source = await readText(file)
      for (const line of topLevelStatements(source)) {
        expect({ file, mutableTopLevel: /^(export\s+)?(let|var)\b/.test(line), line }).toEqual({
          file,
          mutableTopLevel: false,
          line
        })
      }
      const scanned = transpiler.scan(source)
      for (const imp of scanned.imports) {
        if (imp.kind === "import-statement") {
          const allowed =
            imp.path === "@typeonce/ritmo" ||
            imp.path === "chess.js" ||
            imp.path.startsWith("./")
          expect({ file, importPath: imp.path, allowed }).toEqual({ file, importPath: imp.path, allowed: true })
        }
      }
    }
  })

  test("host modules respect the single-adapter boundary: only src/host/app.ts imports simulation runtime values", async () => {
    const hostFiles = [...(await globFiles("src/host/**/*.ts")), "src/main.ts"]
    for (const file of hostFiles) {
      const source = await readText(file)
      const scanned = transpiler.scan(source)
      for (const imp of scanned.imports) {
        expect(imp.path.includes("/sim/") || imp.path.startsWith("../sim/") || imp.path.startsWith("./sim/")).toBe(false)
        expect(imp.path.startsWith("@typeonce/ritmo")).toBe(false)
        expect(imp.path).not.toBe("chess.js")
        if (file !== "src/host/app.ts" && imp.kind === "import-statement") {
          expect({ file, runtimeSimImport: imp.path.endsWith("simulation.ts") }).toEqual({
            file,
            runtimeSimImport: false
          })
        }
      }
    }
  })

  test("ritmo-devtools schedule & event lints report zero warnings", () => {
    const report = Lint.run(lintTarget())
    expect(report.data.warnings).toBe(0)
    expect(report.data.ok).toBe(true)
  })

  test("saved world state round-trips through JSON snapshot/restore, rejects invalid saves, and isolates runtimes", () => {
    const first = makeSimulation()
    const second = makeSimulation()
    const moves: ReadonlyArray<readonly [Square, Square, Promotion | null]> = [
      ["e2", "e4", null],
      ["d7", "d5", null],
      ["e4", "d5", null],
      ["g8", "f6", null],
      ["f1", "b5", null],
      ["c7", "c6", null],
      ["d5", "c6", null]
    ]
    for (const [from, to, promotion] of moves) {
      first.send(MoveIntent, { from, to, promotion })
      const ticked = first.tick(update)
      expect(ticked.ok).toBe(true)
    }

    // Independent runtime in the same process is unaffected (proves zero shared module state).
    expect(second.inspect(Board).history).toEqual([])
    expect(second.inspect(Board).pieces).toHaveLength(32)

    const expectedView = first.inspect(Board)
    const serialized = JSON.stringify(first.snapshot())
    const restoredRuntime = makeSimulation()
    const restored = restoredRuntime.restore(JSON.parse(serialized) as unknown)
    expect(restored.ok).toBe(true)
    expect(restoredRuntime.inspect(Board)).toEqual(expectedView)

    // Invalid component data is rejected by Decode validators without corrupting world state.
    const corrupted = JSON.parse(serialized) as {
      entities: Array<{ components: Record<string, unknown> }>
    }
    if (corrupted.entities[0] !== undefined) {
      corrupted.entities[0].components["Chess/At"] = "z9"
    }
    const rejected = restoredRuntime.restore(corrupted)
    expect(rejected.ok).toBe(false)
    expect(restoredRuntime.inspect(Board)).toEqual(expectedView)
  })

  test("scripted gameplay with captures, castling, and promotion is deterministic across runs", () => {
    const scriptedMoves: ReadonlyArray<readonly [Square, Square, Promotion | null]> = [
      ["a2", "a4", null],
      ["b7", "b5", null],
      ["a4", "b5", null],
      ["a7", "a6", null],
      ["b5", "a6", null],
      ["g8", "f6", null],
      ["a6", "a7", null],
      ["e7", "e5", null],
      ["a7", "b8", "q"],
      ["f8", "c5", null],
      ["g1", "f3", null],
      ["e8", "g8", null]
    ]
    const completedHistories: Array<ReadonlyArray<string>> = []
    const result = Determinism.check(
      ({ hostClock }) => {
        const base = makeSimulation({ hostClock })
        let stepIndex = 0
        const runtime: Pick<typeof base, "debug" | "tryTick"> = {
          debug: base.debug,
          tryTick(schedule) {
            const move = scriptedMoves[stepIndex]
            stepIndex += 1
            if (move !== undefined) {
              base.send(MoveIntent, { from: move[0], to: move[1], promotion: move[2] })
            }
            const ticked = base.tryTick(schedule)
            if (stepIndex === scriptedMoves.length) {
              completedHistories.push(base.inspect(Board).history)
            }
            return ticked
          }
        }
        return { runtime, schedules: { setup, update } }
      },
      {
        schedule: "update",
        frames: scriptedMoves.length + 2,
        hostClock: HostClock.test()
      }
    )
    expect(result).toEqual({ ok: true, frames: scriptedMoves.length + 2 })
    expect(completedHistories).toHaveLength(2)
    expect(completedHistories[0]).toContain("axb8=Q")
    expect(completedHistories[0]).toContain("O-O")
    expect(completedHistories[0]).toEqual(completedHistories[1])
  })

  test("closed sets in TypeScript match index.html DOM ids, data-value buttons, CSS styles, and disk assets", async () => {
    expect(SQUARES).toHaveLength(64)
    expect(Object.keys(PALETTES).sort()).toEqual([...COLORS].sort())
    expect(Object.keys(NAMES).sort()).toEqual([...PIECE_SYMBOLS].sort())
    expect(Object.keys(PROMOTION_LABELS).sort()).toEqual([...PROMOTIONS].sort())
    expect(Object.keys(LEVELS).sort()).toEqual([...LEVEL_IDS].sort())

    const html = await readText("index.html")
    const foundIds = new Map<string, string>()
    const groupButtons = {
      opponent: [] as Array<string>,
      side: [] as Array<string>,
      "panel-style": [] as Array<string>
    }
    const localAssets = new Set<string>()

    const rewriter = new HTMLRewriter()
      .on("[id]", {
        element(el) {
          const id = el.getAttribute("id")
          if (id !== null) foundIds.set(id, el.tagName.toLowerCase())
        }
      })
      .on("#opponent button[data-value]", {
        element(el) {
          const val = el.getAttribute("data-value")
          if (val !== null) groupButtons.opponent.push(val)
        }
      })
      .on("#side button[data-value]", {
        element(el) {
          const val = el.getAttribute("data-value")
          if (val !== null) groupButtons.side.push(val)
        }
      })
      .on("#panel-style button[data-value]", {
        element(el) {
          const val = el.getAttribute("data-value")
          if (val !== null) groupButtons["panel-style"].push(val)
        }
      })
      .on("link[href], script[src], img[src]", {
        element(el) {
          const ref = el.getAttribute("href") ?? el.getAttribute("src")
          if (ref !== null && ref.startsWith("./")) localAssets.add(ref.slice(2))
        }
      })

    rewriter.transform(html)

    for (const [id, expectedTag] of Object.entries(REQUIRED_DOM_ELEMENTS)) {
      expect({ id, actualTag: foundIds.get(id) }).toEqual({ id, actualTag: expectedTag })
    }
    const appSource = await readText("src/host/app.ts")
    for (const match of appSource.matchAll(/\belement\(\s*["']([^"']+)["']/g)) {
      const queriedId = match[1]
      if (queriedId !== undefined) {
        expect({ queriedId, presentInHtml: foundIds.has(queriedId) }).toEqual({ queriedId, presentInHtml: true })
      }
    }
    expect(groupButtons.opponent).toEqual([...OPPONENT_MODES])
    expect(groupButtons.side).toEqual([...COLORS])
    expect(groupButtons["panel-style"]).toEqual([...PIECE_SETS])

    const css = await readText("src/style.css")
    expect(css).toContain(':root[data-style="astral"]')

    for (const assetPath of localAssets) {
      const file = Bun.file(`${ROOT}${assetPath}`)
      expect({ assetPath, exists: await file.exists() }).toEqual({ assetPath, exists: true })
      expect(file.size).toBeGreaterThan(0)
    }

    for (const set of PIECE_SETS) {
      for (const color of COLORS) {
        for (const piece of PIECE_SYMBOLS) {
          for (const importedPath of [SOURCES[set][color][piece], BACKS[set][color][piece]]) {
            const file = Bun.file(importedPath)
            expect({ set, color, piece, exists: await file.exists() }).toEqual({ set, color, piece, exists: true })
            expect(file.size).toBeGreaterThan(0)
          }
        }
      }
    }
  })

  test("bun build bundles index.html, stylesheets, character textures, and Stockfish WASM cleanly", async () => {
    const result = await Bun.build({
      entrypoints: [`${ROOT}index.html`],
      minify: true,
      sourcemap: "none"
    })
    const errors = result.logs.filter((log) => log.level === "error")
    expect(errors).toEqual([])
    expect(result.success).toBe(true)
    expect(result.outputs.length).toBeGreaterThanOrEqual(50)
  })
})
