import { expect, test } from 'claude-code/testing'

import type { Decided, Line, Pull, View } from '../types'
import { pills, type Piece } from '../hooks/pill'
import { pressedAt } from '../hooks/band'
import { DRAWINGS, WORN } from './drawings'

// 「[Fable 5.2] ag draws each situation exactly as its drawing in drawings.ts, to the character.」
const NOW = new Date(2026, 10, 14, 15, 0).getTime()
const at = (h: number, m: number) => new Date(2026, 10, 14, h, m).toISOString()
const ME = 'did:key:z6MkMe'

const IN: Line = { way: 'in', to: ME, due: '15:40', at: at(15, 40), collection: 'c-in', who: 'Shiitake', says: 'hello', id: 'i1' }
const IN2: Line = { ...IN, says: 'and again', id: 'i2' }
const IN3: Line = { ...IN, says: 'and once more', id: 'i3' }
const OUT: Line = { way: 'out', to: 'did:key:z6MkOther', due: '16:00', at: at(16, 0), collection: 'c-out', who: 'Shiitake', says: 'Mycelia here', id: 'o1' }
const KEEPER: Line = { way: 'out', to: 'did:key:z6MkKeeper', due: '08:00', at: new Date(2026, 10, 15, 8, 0).toISOString(), collection: 'c-keeper', who: 'Keeper', says: 'for Keeper', id: 'k1' }
const approve = (id: string, says: string): Line => ({ way: 'approve', to: 'did:key:z6MkRamen', due: '', at: at(9, 40), collection: 'c-ramen', who: '', says, id })

const pull = (number: number, title: string, more: Partial<Pull>): Pull => ({ repo: 'Ground-Institute/laye', number, title, url: '', draft: false, createdAt: '', waiting: false, checks: [], base: 'main', head: `b${number}`, ...more })
const PULLS: Pull[] = [
  pull(48, 'A wake in the person\'s night rolls over to their 08:00', { checks: [{ name: 'checks', state: 'done' }, { name: 'ios', state: 'done' }] }),
  pull(47, 'What is done to a Live Activity is told to Provenance', { waiting: true, checks: [{ name: 'checks', state: 'running' }, { name: 'ci/x', state: 'failed' }] }),
  pull(46, 'a draft', { draft: true, base: 'b47' }),
]

type Has = { lines?: Line[]; view?: View; pulls?: Pull[]; forks?: boolean; decided?: Decided[]; sky?: string }
function band(has: Has) {
  const nothing = () => undefined
  return pills({
    lines: has.lines ?? [],
    forks: has.forks ? [{ session: 'fa8a1589', name: '', title: 'mycelia on k', holds: false }] : [],
    name: 'Mycelia',
    here: true,
    view: has.view ?? {},
    now: NOW,
    clock: async () => NOW,
    set: nothing,
    act: nothing,
    move: nothing,
    named: nothing,
    pulls: has.pulls ?? [],
    decided: has.decided ?? [],
    pull: nothing,
    open: nothing,
    sky: has.sky ?? '',
  })
}

// 「[Fable 5.2] As band.tsx lays a row out: its pieces, then what a message says beside them,」
// 「[Fable 5.2] each further line of it under the first.」
const laid = (rows: Piece[][], beside: string[] = []): string[] => rows.flatMap((row, n) => {
  const lead = row.filter(p => !p.rest).map(p => p.text).join('')
  const words = row.filter(p => p.rest).map(p => p.text).join('').split('\n')
  const lines = words.map((line, i) => ((i === 0 ? lead : ' '.repeat(lead.length)) + line + (i === 0 && beside[n] !== undefined ? `⟦${beside[n]}⟧` : '')).trimEnd())
  // 「[Fable 5.2] What a piece holds under it: on the next line, from that piece's own column.」
  let x = 0
  for (const p of row) {
    if (p.under) { lines.push((' '.repeat(x) + [...p.under, ...(p.beside ?? [])].map(u => u.text).join('')).trimEnd()); break }
    x += p.text.length
  }
  return lines
})
// 「[Fable 5.2] Edited, the left column with each field beside its message as ⟦its words⟧.」
const drawn = (has: Has): string => {
  const b = band(has)
  return [...laid(b.rows.slice(0, b.over)), ...laid(b.left, b.fields.map(f => f.value)), ...laid(b.rows.slice(b.over))].join('\n')
}

// 「[Fable 5.2] What each piece wears, a line a piece that wears anything: its words, then its」
// 「[Fable 5.2] colour, its background, and bold, dim or inverse.」
const worn = (has: Has): string =>
  [band(has)].flatMap(b => [...b.rows.slice(0, b.over), ...b.left, ...b.rows.slice(b.over)]).flatMap(row => [...row, ...row.flatMap(p => [...(p.under ?? []), ...(p.beside ?? [])])]).filter(p => p.color || p.backgroundColor || p.bold || p.dim || p.inverse)
    .map(p => [JSON.stringify(p.text), p.color ?? '-', p.backgroundColor ?? '-', p.bold ? 'bold' : '', p.dim ? 'dim' : '', p.inverse ? 'inverse' : ''].filter(Boolean).join(' '))
    .join('\n')


const SITUATIONS: Record<string, Has> = {
  'two collections at rest': { lines: [IN, OUT] },
  'a collection of today, open': { lines: [IN, OUT], view: { open: 'c-in' } },
  'a collection of another day, open: a +- over month, day, hours and minutes': { lines: [IN, KEEPER], view: { open: 'c-keeper' } },
  'now pressed once': { lines: [IN, OUT], view: { open: 'c-in', armed: { id: 'now:c-in', at: NOW } } },
  'delete pressed once': { lines: [IN, OUT], view: { open: 'c-in', armed: { id: 'delete:c-in', at: NOW } } },
  'the arrow of a message pressed once': { lines: [IN, OUT], view: { open: 'c-in', armed: { id: 'arrow:i1', at: NOW } } },
  'two things to approve': { lines: [approve('r1', "REACH is 'lines:scene' of TOKEN on kapteyn, for ramen"), approve('k1', 'admit the key of ramen')] },
  'a session that branched from this one': { forks: true },
  'a repository beside a collection, in the one row': { lines: [IN], pulls: PULLS },
  'sky behind by nine days: the last pill of the one row': { lines: [IN], pulls: PULLS, sky: '[SKY]]]]]]]]]' },
  'sky behind by two days, and nothing else': { sky: '[SKY]]' },
  'a repository open, under the one row': { lines: [IN], pulls: PULLS, view: { open: 'repo:Ground-Institute/laye' } },
  'three messages in a collection: its +- and presses stay on the line over the pills': { lines: [IN, IN2, IN3, OUT], view: { open: 'c-in' } },
  'something to approve, and pills: the row stays last, next to the prompt': { lines: [approve('k1', 'admit the key of ramen'), IN, OUT] },
  'a collection being edited: [edit] wears what an open pill wears': { lines: [IN, OUT], view: { open: 'c-in', editing: 'c-in' } },
  'a long message: on one line, its time directly over its +-': { lines: [{ ...IN, says: 'Provenance on k is slow to answer, and its answer says the mirrors were not fetched, so it waits.' }, OUT], view: { open: 'c-in' } },
  'a pull request merged from here says merged, and one closed says closed': { lines: [IN], pulls: [{ ...PULLS[0], landed: 'merged' }, PULLS[1], { ...PULLS[2], landed: 'closed' }], view: { open: 'repo:Ground-Institute/laye' } },
  'an approval approved here stands on, saying so, on the line it had': { lines: [approve('k1', 'admit the key of ramen')], decided: [{ line: approve('r1', "REACH is 'lines:scene' of TOKEN on kapteyn, for ramen"), said: 'approved', at: NOW }] },
  'an approval pressed here, not answered yet, says for how long': { lines: [approve('k1', 'admit the key of ramen')], decided: [{ line: approve('k1', 'admit the key of ramen'), said: 'approving', at: NOW - 12000 }] },
  'a repository whose pull requests all landed, at rest': { lines: [IN], pulls: [{ ...PULLS[0], landed: 'merged' }, { ...PULLS[2], landed: 'closed' }] },
  'a repository whose pull requests all landed, open': { lines: [IN], pulls: [{ ...PULLS[0], landed: 'merged' }, { ...PULLS[2], landed: 'closed' }], view: { open: 'repo:Ground-Institute/laye' } },
  'the hours + just pressed': { lines: [IN, OUT], view: { open: 'c-in', moving: { 'c-in': { to: ME, until: at(16, 40), at: NOW, up: true, pair: 0 } } } },
  'the minutes - pressed two seconds ago': { lines: [IN, OUT], view: { open: 'c-in', moving: { 'c-in': { to: ME, until: at(15, 35), at: NOW - 2000, up: false, pair: 1 } } } },
}

for (const [name, drawing] of Object.entries(DRAWINGS))
  test(`drawn as it is drawn: ${name}`, () => {
    expect(drawn(SITUATIONS[name])).toBe(drawing.slice(1, -1))
  })

for (const [name, wear] of Object.entries(WORN))
  test(`worn as it is worn: ${name}`, () => {
    expect(worn(SITUATIONS[name])).toBe(wear.slice(1, -1))
  })

// "i cant click it"
// 「[Opus 5.5] Where each press stands as laid() lays the rows out, as band.tsx draws them (seen」
// 「[Opus 5.5] in a terminal, 2026-12-02: a message of three lines, its +- on the fourth).」
const placed = (rows: Piece[][]): Array<{ key: string; x: number; y: number; wide: number }> => {
  const at: Array<{ key: string; x: number; y: number; wide: number }> = []
  let top = 0
  for (const row of rows) {
    const high = row.filter(p => p.rest).map(p => p.text).join('').split('\n').length
    let x = 0
    let under: { x: number; pieces: Piece[] } | undefined
    for (const p of row) {
      if (p.key) at.push({ key: p.key, x, y: top, wide: p.text.length })
      if (p.under && !under) under = { x, pieces: [...p.under, ...(p.beside ?? [])] }
      x += p.text.length
    }
    if (under) {
      let ux = under.x
      for (const p of under.pieces) {
        if (p.key) at.push({ key: p.key, x: ux, y: top + high, wide: p.text.length })
        ux += p.text.length
      }
    }
    top += high + (under ? 1 : 0)
  }
  return at
}

// 「[Opus 5.5] A message that says its own line breaks, as Weft's to Deequ did.」
const PRESSED: Record<string, Has> = {
  ...SITUATIONS,
  'a message of three lines, open': { lines: [{ ...IN, says: 'first line\n\nthird line' }, OUT], view: { open: 'c-in' } },
}
for (const [name, has] of Object.entries(PRESSED))
  test(`pressed where it is drawn: ${name}`, () => {
    const b = band(has)
    if (b.fields.length > 0) return
    for (const { key, x, y, wide } of placed(b.rows))
      for (let i = 0; i < wide; i++) expect(`${pressedAt(b.rows, x + i, y)} at ${x + i},${y}`).toBe(`${key} at ${x + i},${y}`)
  })
