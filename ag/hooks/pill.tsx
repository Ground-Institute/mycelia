import type { SurfaceUi, View } from '../types'
import { drawn as surfaceDrawn, surfacesOf, type Sent } from './surface'

// "IN ELEMENTS THERE IS THE CHAT"
// "IT HAS PILLS"
// "WHY CANT IT BE LIKE THAT"
//
// 「[Opus 5.5] The band above the prompt: every surface ag holds, drawn by the A2UI renderer」
// 「[Opus 5.5] alone (surface.tsx), as rows of pieces. ./band.tsx draws the pieces and finds the」
// 「[Opus 5.5] one pressed in the same rows, so where a press lands is never written apart from」
// 「[Opus 5.5] what is drawn there.」

// What a press asks of the node: the act, on whom, and what it carries.
// `collection` is the one acted on: without it the node acts on every one it holds for `to`.
export type Press = { act: string; to: string; collection?: string; id?: string; until?: string; says?: string }

// 「[Opus 5.5] What the band is given: every surface, each with who said it, and what a press」
// 「[Opus 5.5] sends; the renderer's own state is kept in the view.」
export type Given = {
  view: View
  now: number // this clock when drawn, in milliseconds
  // 「[Opus 5.5] The renderer's own state written, and nothing else of the view with it.」
  setUi: (ui: SurfaceUi) => unknown
  said: Array<{ from: string; a2ui: unknown[] }>
  a2ui: (sent: Sent) => unknown
}

// "bg red when minus, bg green when plus, for like a sec"
// "decrease the wait to 20s"
// A time moved is held once FLASH_MS and WAIT_MS have passed since its last
// press (register.tsx).
export const FLASH_MS = 1000
export const WAIT_MS = 20000

// One piece of a row: what it says, how it is worn, and the press it is.
export type Piece = {
  text: string
  key?: string // pressed, this is what is done: Drawn.does[key]
  color?: string
  backgroundColor?: string
  bold?: boolean
  dim?: boolean
  inverse?: boolean
  rest?: boolean // what a message says: the rest of its row, each line of it a row of the screen
}

// A field typed into, in the engine's own.
export type Field = { key: string; label: string; value: string; rows: number; save: (says: string) => unknown }

// What is drawn: the rows, what each press does, and the fields under them.
export type Drawn = { rows: Piece[][]; does: Record<string, () => unknown>; fields: Field[] }

// 「[Opus 5.5] The pills of every surface in one row, what is open or holds no pill under it.」
export function pills(given: Given): Drawn {
  const { view, now } = given
  const shown = surfaceDrawn(surfacesOf(given.said).surfaces, view.a2ui ?? {}, now, ui => given.setUi(ui), sent => given.a2ui(sent))
  const rows = [...(shown.pills.length ? [shown.pills] : []), ...shown.rows.filter(r => r.length)]
  return { rows, does: shown.does, fields: shown.fields }
}
