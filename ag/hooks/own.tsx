// "that is our contract, nothing should be outside of contract"
// "that means everything that can be A2UI in ag should be"
//
// 「[Opus 5.5] What ag has to show of its own, said as A2UI by ag's own agents, so the band」
// 「[Opus 5.5] draws nothing but surfaces (surface.tsx): what waits on the person to approve,」
// 「[Opus 5.5] each collection of messages, the sessions this one branched into, and what went」
// 「[Opus 5.5] wrong. A press on them comes back as A2UI's action, and register.tsx does it.」

import type { Fork, Line, Moving } from '../types'

const ELEMENTS = 'https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json'
export const APPROVALS = 'ag:approvals'
export const COLLECTED = 'ag:collected'
export const FORKS = 'ag:forks'
export const WRONG = 'ag:wrong'

type C = Record<string, unknown>
const surface = (surfaceId: string, components: C[], dataModel: C = {}) => ({ version: '1.0', createSurface: { surfaceId, catalogId: ELEMENTS, components, dataModel } })
const event = (name: string, context: C) => ({ event: { name, context } })

const two = (n: number) => String(n).padStart(2, '0')

// 「[Opus 5.5] A time as this clock reads it: HH:MM, with its MM-DD before it when that is not」
// 「[Opus 5.5] today, as one word: 11-29.12:24.」
export function whenOf(at: string, now: number): string {
  const t = new Date(at)
  if (Number.isNaN(t.getTime()) || t.getTime() <= 0) return ''
  const today = new Date(now)
  const clock = `${two(t.getHours())}:${two(t.getMinutes())}`
  const sameDay = t.getFullYear() === today.getFullYear() && t.getMonth() === today.getMonth() && t.getDate() === today.getDate()
  return sameDay ? clock : `${two(t.getMonth() + 1)}-${two(t.getDate())}.${clock}`
}

// 「[Opus 5.5] A time moved by minutes, RFC3339 in and out: days on, never around the clock.」
export function moved(at: string, minutes: number): string {
  return new Date(Date.parse(at) + minutes * 60000).toISOString().replace('.000Z', 'Z')
}

// 「[Opus 5.5] What waits on the person is one surface (elements' instructions): a Pill saying how」
// 「[Opus 5.5] many wait, holding a Roll, an Approval each; approve and deny, two presses each.」
export function approvalsSaid(lines: Line[]): unknown[] {
  const waiting = lines.filter(l => l.way === 'approve')
  if (waiting.length === 0) return []
  return [surface('approvals', [
    { id: 'root', component: 'Pill', title: `${waiting.length} to approve`, child: 'roll' },
    { id: 'roll', component: 'Roll', children: waiting.map(l => `a-${l.id}`) },
    ...waiting.map(l => ({
      id: `a-${l.id}`,
      component: 'Approval',
      title: l.says,
      options: [
        { label: 'approve', means: 'yes', steps: [{ says: 'press approve again to approve' }, { says: 'approve', settles: 'now' }] },
        { label: 'deny', means: 'no', steps: [{ says: 'press deny again to deny' }, { says: 'deny', settles: 'now' }] },
      ],
      value: { '@path': `/decided/${l.id}` },
      action: event('approval', { to: l.to, collection: l.collection ?? '', id: l.id, decided: { '@path': `/decided/${l.id}` } }),
    })),
  ])]
}

// 「[Opus 5.5] One pill is one collection: what one agent said to one other, with its own time」
// 「[Opus 5.5] (laye collected.rs). In is what was said to this session, out what it said.」
type Collection = { key: string; way: 'in' | 'out'; to: string; who: string; at: string; lines: Line[] }

function collectionsOf(lines: Line[]): Collection[] {
  const all: Collection[] = []
  for (const line of lines) {
    if (line.way === 'approve') continue
    const held = all.find(p => p.key === line.collection)
    if (held) held.lines.push(line)
    else all.push({ key: line.collection ?? '', way: line.way, to: line.to, who: line.who, at: line.at ?? '', lines: [line] })
  }
  const time = (at: string) => Date.parse(at) || Number.MAX_SAFE_INTEGER
  return all.sort((a, b) => time(a.at) - time(b.at))
}

// 「[Opus 5.5] A collection a surface: its Pill says when, which way and who; open, its time moved」
// 「[Opus 5.5] by -1h +1h -5m +5m and held once the moving stops, now and delete of two presses,」
// 「[Opus 5.5] edit in a Modal, and each message with its own arrow to cancel it.」
export function collectionsSaid(lines: Line[], moving: Record<string, Moving> | undefined, now: number): unknown[] {
  return collectionsOf(lines).map(p => {
    const at = moving?.[p.key]?.until ?? p.at
    const on = { collection: p.key, to: p.to }
    const nudge = (id: string, text: string, minutes: number): C => ({ id, component: 'Press', text, action: event('move', { ...on, until: moved(at || new Date(now).toISOString(), minutes) }) })
    return surface(`collection:${p.key}`, [
      { id: 'root', component: 'Pill', title: `${whenOf(at, now)}${p.way === 'in' ? '<-' : '->'}${p.who}`, child: 'held' },
      { id: 'held', component: 'Column', children: ['presses', ...p.lines.map(l => `line-${l.id}`), 'edit'] },
      { id: 'presses', component: 'Row', children: ['h-', 'h+', 'm-', 'm+', 'now', 'delete', 'esc'] },
      nudge('h-', '-1h', -60), nudge('h+', '+1h', 60), nudge('m-', '-5m', -5), nudge('m+', '+5m', 5),
      { id: 'now', component: 'Press', text: 'now', again: 'said now', creates: true, action: event('release', on) },
      { id: 'delete', component: 'Press', text: 'delete', again: 'deleted, every message in it', irrevocable: true, action: event('cancel', on) },
      { id: 'esc', component: 'Press', text: 'esc', action: event('esc', on) },
      ...p.lines.flatMap(l => [
        { id: `line-${l.id}`, component: 'Row', children: [`when-${l.id}`, `arrow-${l.id}`, `says-${l.id}`] },
        { id: `when-${l.id}`, component: 'Text', text: whenOf(at, now) },
        { id: `arrow-${l.id}`, component: 'Press', text: p.way === 'in' ? '<--' : '-->', again: 'this message is cancelled', irrevocable: true, action: event('cancel', { ...on, id: l.id }) },
        { id: `says-${l.id}`, component: 'Text', text: `${l.who}: ${l.says}` },
      ]),
      { id: 'edit', component: 'Modal', trigger: 'edit-t', content: 'edit-all' },
      { id: 'edit-t', component: 'Text', text: 'edit' },
      { id: 'edit-all', component: 'Column', children: p.lines.flatMap(l => [`field-${l.id}`, `save-${l.id}`]) },
      ...p.lines.flatMap(l => [
        { id: `field-${l.id}`, component: 'TextField', label: l.who, value: { '@path': `/says/${l.id}` }, variant: 'longText' },
        { id: `save-${l.id}`, component: 'Press', text: 'save', action: event('edit', { ...on, id: l.id, says: { '@path': `/says/${l.id}` } }) },
      ]),
    ], { says: Object.fromEntries(p.lines.map(l => [l.id, l.says])) })
  })
}

// 「[Opus 5.5] The sessions this one branched into: the name on the filled one; a press on a」
// 「[Opus 5.5] hollow one moves it there.」
export function forksSaid(forks: Fork[], name: string, here: boolean): unknown[] {
  if (forks.length === 0) return []
  const holder = forks.find(f => f.holds)
  const press = (id: string, text: string, act: string, session: string): C => ({ id, component: 'Press', text, action: event('fork', { act, session }) })
  const shown = (id: string, text: string): C => ({ id, component: 'Text', text })
  return [surface('forks', [
    { id: 'root', component: 'Row', children: ['name', 'here', ...forks.map(f => `f-${f.session}`)] },
    shown('name', `⑂ ${name || 'the name'} stays with`),
    here || !holder ? shown('here', `${here ? '●' : '○'} this session`) : press('here', '○ this session', 'take', holder.session),
    ...forks.map(f => {
      const label = `${f.holds ? '●' : '○'} ${f.title || f.name || f.session.slice(0, 8)}`
      return f.holds || !here ? shown(`f-${f.session}`, label) : press(`f-${f.session}`, label, f.running ? 'open' : 'give', f.session)
    }),
  ])]
}

// 「[Opus 5.5] What went wrong, each said as it was, a line of text each.」
export function wrongSaid(said: Array<string | null | undefined>): unknown[] {
  const lines = said.filter((s): s is string => typeof s === 'string' && s.length > 0)
  if (lines.length === 0) return []
  return [surface('wrong', [
    { id: 'root', component: 'Column', children: lines.map((_, n) => `w-${n}`) },
    ...lines.map((text, n) => ({ id: `w-${n}`, component: 'Text', text })),
  ])]
}
