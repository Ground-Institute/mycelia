import type { EngineInterface } from 'claude-code'

// "the pills bar should just stay at one row position"
// "it has to be in one position, closest tot he normal prompt input area"
// "i think ag isn t aware of scrolling, maybe that is why i cant seem to be able to release things"
// 「[Opus 5.5] A band taller than its room opens at its top (seen in a terminal, 2026-12-03: a」
// 「[Opus 5.5] pill of forty messages pressed open, `↓ 35 more`, and the pill gone from under the」
// 「[Opus 5.5] mouse), while the +-, [now] and the row of pills stand at its bottom. Each time」
// 「[Opus 5.5] what such a band holds changes, its window is moved to its end; between changes」
// 「[Opus 5.5] the person scrolls it, and a band that fits is never moved.」

// 「[Opus 5.5] What the band holds, as far as where it opens goes: what is open, what is edited, how many rows.」
export function heldOf(open: string | undefined, editing: string | undefined, rows: number): string {
  return `${open ?? ''}\n${editing ?? ''}\n${rows}`
}

// 「[Opus 5.5] Whether the band's window goes to its end: it is taller than its room, and what」
// 「[Opus 5.5] it holds is not what it held when last asked.」
export function toEnd(was: string, held: string, high: number, room: number): boolean {
  return high > room && held !== was
}

let was = ''

// 「[Opus 5.5] The band's window moved to its end when toEnd says so. A deny is why nothing」
// 「[Opus 5.5] moved, which is no failure; a failure is handed to said.」
export function toItsEnd($: EngineInterface, band: string, held: string, high: number, room: number, said: (why: string) => unknown): void {
  const moving = toEnd(was, held, high, room)
  was = held
  if (!moving) return
  void $.ui.scroll({ in: band, to: 'end' }).then(
    () => undefined,
    (failure: unknown) => said(`the band was not moved to its end: ${String(failure)}`),
  )
}
