import { expect, test } from 'claude-code/testing'

import type { Line, Pull, View } from '../types'
import { pills } from '../hooks/pill'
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

type Has = { lines?: Line[]; view?: View; pulls?: Pull[]; forks?: boolean; width?: number }
function band(has: Has) {
  const nothing = () => undefined
  return pills({
    lines: has.lines ?? [],
    forks: has.forks ? [{ session: 'fa8a1589', name: '', title: 'mycelia on k', holds: false }] : [],
    name: 'Mycelia',
    here: true,
    view: has.view ?? {},
    width: has.width,
    now: NOW,
    clock: async () => NOW,
    set: nothing,
    act: nothing,
    move: nothing,
    named: nothing,
    pulls: has.pulls ?? [],
    pull: nothing,
    open: nothing,
  })
}

// 「[Fable 5.2] As band.tsx lays a row out: its pieces, then what a message says beside them,」
// 「[Fable 5.2] each further line of it under the first.」
const drawn = (has: Has): string => {
  const b = band(has)
  const rows = b.rows.map(row => {
    const lead = row.filter(p => !p.rest).map(p => p.text).join('')
    return row.filter(p => p.rest).map(p => p.text).join('').split('\n').map((line, i) => ((i === 0 ? lead : ' '.repeat(lead.length)) + line).trimEnd())
  })
  // 「[Fable 5.2] A message being edited: its lead, then the field as ⟦its words⟧.」
  const edited = b.fields.map(f => [`${f.lead.map(p => p.text).join('')}⟦${f.value}⟧`])
  return [...rows.slice(0, b.over), ...edited, ...rows.slice(b.over)].flat().join('\n')
}

// 「[Fable 5.2] What each piece wears, a line a piece that wears anything: its words, then its」
// 「[Fable 5.2] colour, its background, and bold, dim or inverse.」
const worn = (has: Has): string =>
  band(has).rows.flat().filter(p => p.color || p.backgroundColor || p.bold || p.dim || p.inverse)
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
  'a repository open, under the one row': { lines: [IN], pulls: PULLS, view: { open: 'repo:Ground-Institute/laye' } },
  'three messages in a collection: its +- and presses stay on the line over the pills': { lines: [IN, IN2, IN3, OUT], view: { open: 'c-in' } },
  'something to approve, and pills: the row stays last, next to the prompt': { lines: [approve('k1', 'admit the key of ramen'), IN, OUT] },
  'a collection being edited: [edit] wears what an open pill wears': { lines: [IN, OUT], view: { open: 'c-in', editing: 'c-in' } },
  'a long message in a band 60 wide: read whole, its presses and the pills where they were': { lines: [{ ...IN, says: 'Provenance on k is slow to answer, and its answer says the mirrors were not fetched, so it waits.' }, OUT], view: { open: 'c-in' }, width: 60 },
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
