import { describe, expect, test } from "bun:test"
import { resolve } from "node:path"
import { FOCUS, OPENING } from "../landing/data.ts"
import { COLORS, isSquare } from "../sim/rules.ts"
import { Board, MoveIntent, makeSimulation, update } from "../simulation.ts"
import { LEVELS, type Strength } from "./engine.ts"
import { OPPONENT_MODES, PIECE_SETS } from "./options.ts"

const ROOT = resolve(import.meta.dir, "../..")

const readText = (relativePath: string): Promise<string> => Bun.file(resolve(ROOT, relativePath)).text()

const findTagById = (html: string, id: string): string | null => {
  const escaped = id.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  const match = new RegExp(`<([a-zA-Z0-9-]+)\\b[^>]*\\bid="${escaped}"[^>]*>`, "i").exec(html)
  return match?.[1]?.toLowerCase() ?? null
}

const extractContainer = (html: string, id: string, tag: string): string => {
  const escaped = id.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  const open = new RegExp(`<${tag}\\b[^>]*\\bid="${escaped}"[^>]*>`, "i").exec(html)
  if (open === null) throw new Error(`Missing <${tag} id="${id}">`)
  const start = open.index + open[0].length
  const token = new RegExp(`<\\/?${tag}\\b[^>]*>`, "gi")
  token.lastIndex = start
  let depth = 1
  for (;;) {
    const next = token.exec(html)
    if (next === null) throw new Error(`Unclosed <${tag} id="${id}">`)
    if (next[0].startsWith("</")) depth -= 1
    else depth += 1
    if (depth === 0) return html.slice(start, next.index)
  }
}

const buttonDataValues = (fragment: string): Array<string> =>
  [...fragment.matchAll(/<button\b[^>]*\bdata-value="([^"]+)"[^>]*>/gi)].flatMap((match) =>
    match[1] === undefined ? [] : [match[1]]
  )

const buttonInnerHtmlByDataValue = (fragment: string, value: string): string | null => {
  const escaped = value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  const match = new RegExp(`<button\\b[^>]*\\bdata-value="${escaped}"[^>]*>([\\s\\S]*?)<\\/button>`, "i").exec(fragment)
  return match?.[1] ?? null
}

const expectedLevelDetail = (strength: Strength): string => {
  const movetime = /^go movetime (\d+)$/.exec(strength.search)
  if (movetime?.[1] !== undefined) {
    const ms = Number(movetime[1])
    const duration = ms >= 1000 ? `${ms / 1000} s` : `${ms} ms`
    return `${duration} · skill ${strength.skill}`
  }
  return strength.search
}

const localAssetRefs = (html: string): Array<string> =>
  [...html.matchAll(/\b(?:src|href)="(\.\/[^"]+)"/gi)].flatMap((match) =>
    match[1] === undefined ? [] : [match[1]]
  )

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value)

describe("DOM and asset contracts", () => {
  test("index.html declares every ID and exact tag queried by app.ts", async () => {
    const html = await readText("index.html")
    const expectedTags = {
      board: "canvas",
      status: "div",
      moves: "ol",
      promotion: "div",
      reset: "button",
      opponent: "div",
      side: "div",
      "side-choice": "fieldset",
      "panel-style": "div"
    } as const
    for (const [id, tag] of Object.entries(expectedTags)) {
      expect(findTagById(html, id)).toBe(tag)
    }
  })

  test("index.html button data-value sets form exact bijections with closed TS tables", async () => {
    const html = await readText("index.html")

    const opponentButtons = buttonDataValues(extractContainer(html, "opponent", "div"))
    expect(opponentButtons).toEqual(["friend", ...Object.keys(LEVELS), "demo"])
    expect(new Set(opponentButtons)).toEqual(new Set(Object.keys(OPPONENT_MODES)))

    const sideButtons = buttonDataValues(extractContainer(html, "side", "div"))
    expect(sideButtons).toEqual([...COLORS])

    const styleButtons = buttonDataValues(extractContainer(html, "panel-style", "div"))
    expect(styleButtons).toEqual(Object.keys(PIECE_SETS))
  })

  test("index.html opponent labels and search details match LEVELS in engine.ts", async () => {
    const html = await readText("index.html")
    const opponents = extractContainer(html, "opponent", "div")

    for (const [id, strength] of Object.entries(LEVELS)) {
      const inner = buttonInnerHtmlByDataValue(opponents, id)
      expect(inner).not.toBeNull()
      if (inner === null) continue
      const plain = /<span class="plain">([^<]+)<\/span>/.exec(inner)?.[1]
      const detail = /<span class="detail">([^<]+)<\/span>/.exec(inner)?.[1]
      expect(plain).toBe(strength.label)
      expect(detail).toBe(expectedLevelDetail(strength))
    }
  })

  test("landing.html declares every ID queried by map.ts and matches FOCUS keys bijectively", async () => {
    const html = await readText("landing.html")
    const requiredIds = [
      "water",
      "grass",
      "merlons",
      "hatch",
      "board",
      "forest",
      "scorch",
      "world",
      "prints",
      "trail",
      "road-mid",
      "blots",
      "tower",
      "tree",
      "pine",
      "print"
    ] as const
    for (const id of requiredIds) {
      expect(findTagById(html, id)).not.toBeNull()
    }

    const focusValues = [...html.matchAll(/\bdata-focus="([^"]+)"/gi)].flatMap((match) =>
      match[1] === undefined ? [] : [match[1]]
    )
    expect(focusValues.length).toBe(Object.keys(FOCUS).length)
    expect(new Set(focusValues)).toEqual(new Set(Object.keys(FOCUS)))
  })

  test("every local asset referenced by index.html and landing.html exists on disk", async () => {
    const indexHtml = await readText("index.html")
    const landingHtml = await readText("landing.html")
    const refs = [...new Set([...localAssetRefs(indexHtml), ...localAssetRefs(landingHtml)])]
    expect(refs.length).toBeGreaterThan(0)
    for (const ref of refs) {
      expect(await Bun.file(resolve(ROOT, ref)).exists()).toBe(true)
    }
  })

  test("wrangler.jsonc assets directory matches package.json build --outdir", async () => {
    const pkg: unknown = JSON.parse(await readText("package.json"))
    const wrangler: unknown = JSON.parse(await readText("wrangler.jsonc"))
    expect(isRecord(pkg) && isRecord(pkg["scripts"])).toBe(true)
    expect(isRecord(wrangler) && isRecord(wrangler["assets"])).toBe(true)
    if (!isRecord(pkg) || !isRecord(pkg["scripts"]) || !isRecord(wrangler) || !isRecord(wrangler["assets"])) return

    const buildScript = pkg["scripts"]["build"]
    const assetsDir = wrangler["assets"]["directory"]
    expect(typeof buildScript).toBe("string")
    expect(typeof assetsDir).toBe("string")
    if (typeof buildScript !== "string" || typeof assetsDir !== "string") return

    const outdir = /--outdir\s+([^\s]+)/.exec(buildScript)?.[1]
    expect(outdir).toBeDefined()
    if (outdir === undefined) return
    expect(assetsDir.replace(/^\.\//, "")).toBe(outdir)
  })

  test("landing page OPENING sequence is legal and matches simulation SAN labels", () => {
    const runtime = makeSimulation()
    for (const ply of OPENING) {
      expect(isSquare(ply.from)).toBe(true)
      expect(isSquare(ply.to)).toBe(true)
      if (!isSquare(ply.from) || !isSquare(ply.to)) return
      runtime.send(MoveIntent, { from: ply.from, to: ply.to, promotion: null })
      const ticked = runtime.tick(update)
      expect(ticked.ok).toBe(true)
      const view = runtime.inspect(Board)
      expect(view.history.at(-1)).toBe(ply.label)
    }
  })
})
