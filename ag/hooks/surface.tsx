// "i want A2UI"
// "yes, the whole thing, it can only be A2UI"
// "that is our contract, nothing should be outside of contract"
//
// 「[Opus 5.5] ag as an A2UI v1.0 renderer, in a terminal, for A2UI's basic catalog and」
// 「[Opus 5.5] elements' (both pinned in ../parity, where what is read of them is measured). A」
// 「[Opus 5.5] surface is what its messages leave standing, in the order said. One whose root is」
// 「[Opus 5.5] elements' Pill stands in the row of pills saying its title and opens to what it」
// 「[Opus 5.5] holds. A press goes back to whoever said the surface as A2UI's action; openUrl is」
// 「[Opus 5.5] ag's to do. What a person chooses or types is kept on the surface (Ui.written).」

import type { SurfaceUi } from '../types'
import type { Field, Piece } from './pill'

type Component = { id: string; component: string; [key: string]: unknown }
export type Surface = { id: string; from: string; catalogId: string; components: Map<string, Component>; data: unknown }

// 「[Opus 5.5] What a press sends: A2UI's action to whoever said the surface, or a url opened.」
export type Sent = { from: string; message: unknown; says: string } | { from: string; openUrl: string }

export type Ui = SurfaceUi

// 「[Opus 5.5] How long a two-stage press stays armed (elements ARMED_FOR_MS).」
export const ARMED_FOR_MS = 5000

export const BASIC = 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json'
export const ELEMENTS = 'https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json'

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)

const keysOf = (pointer: string): string[] =>
  pointer.split('/').filter(Boolean).map(k => k.split('~1').join('/').split('~0').join('~'))

function at(data: unknown, pointer: string): unknown {
  let here = data
  for (const key of keysOf(pointer)) {
    if (Array.isArray(here)) here = here[Number(key)]
    else if (isObject(here)) here = here[key]
    else return undefined
  }
  return here
}

function put(data: unknown, pointer: string | undefined, value: unknown): unknown {
  const keys = keysOf(pointer ?? '')
  if (keys.length === 0) return value
  const root: Record<string, unknown> = isObject(data) ? { ...data } : {}
  let here = root
  for (const key of keys.slice(0, -1)) {
    const next = isObject(here[key]) ? { ...(here[key] as Record<string, unknown>) } : {}
    here[key] = next
    here = next
  }
  here[keys[keys.length - 1]] = value
  return root
}

// 「[Opus 5.5] A path as it stands where it is read: an absolute one as itself, a relative one」
// 「[Opus 5.5] under the list item a template is drawn for.」
const pathIn = (scope: string, path: string): string => (path.startsWith('/') ? path : `${scope.endsWith('/') ? scope.slice(0, -1) : scope}/${path}`)

// 「[Opus 5.5] Every surface the messages leave standing, each with who said it; and what ag」
// 「[Opus 5.5] answers them: a function the agent called, done, or A2UI's error for what could」
// 「[Opus 5.5] not be applied.」
export type Answer = { from: string; message: unknown }
export function surfacesOf(said: Array<{ from: string; a2ui: unknown[] }>): { surfaces: Surface[]; answers: Answer[] } {
  const surfaces = new Map<string, Surface>()
  const answers: Answer[] = []
  const refuse = (from: string, surfaceId: string, path: string, message: string) =>
    answers.push({ from, message: { version: '1.0', error: { code: 'VALIDATION_FAILED', surfaceId, path, message } } })
  const failed = (from: string, functionCallId: string, code: string, message: string) =>
    answers.push({ from, message: { version: '1.0', error: { code, message, functionCallId } } })
  const components = (s: Surface, list: unknown) => {
    if (Array.isArray(list)) for (const c of list) if (isObject(c) && typeof c.id === 'string' && typeof c.component === 'string') s.components.set(c.id, c as Component)
  }
  for (const { from, a2ui } of said)
    a2ui.forEach((m, i) => {
      if (!isObject(m)) return refuse(from, '', `/${i}`, 'an A2UI message is a JSON object')
      if (isObject(m.createSurface) && typeof m.createSurface.surfaceId === 'string') {
        const id = m.createSurface.surfaceId
        if (surfaces.has(`${from}\n${id}`)) return refuse(from, id, `/${i}/createSurface/surfaceId`, `${id} is created already, and was not deleted`)
        const catalogId = typeof m.createSurface.catalogId === 'string' ? m.createSurface.catalogId : BASIC
        if (catalogId !== BASIC && catalogId !== ELEMENTS) return refuse(from, id, `/${i}/createSurface/catalogId`, `ag draws A2UI's basic catalog and elements', not ${catalogId}`)
        const s: Surface = { id, from, catalogId, components: new Map(), data: m.createSurface.dataModel ?? {} }
        components(s, m.createSurface.components)
        // 「[Opus 5.5] A surface is its sayer's: two sessions may each name one 'main'.」
        surfaces.set(`${from}\n${id}`, s)
        return
      }
      for (const kind of ['updateComponents', 'updateDataModel', 'deleteSurface']) {
        const body = m[kind]
        if (!isObject(body) || typeof body.surfaceId !== 'string') continue
        const s = surfaces.get(`${from}\n${body.surfaceId}`)
        if (!s) return refuse(from, body.surfaceId, `/${i}/${kind}/surfaceId`, `${kind} for ${body.surfaceId}, which was never created`)
        if (kind === 'updateComponents') components(s, body.components)
        else if (kind === 'updateDataModel') s.data = put(s.data, typeof body.path === 'string' ? body.path : undefined, body.value)
        else surfaces.delete(`${from}\n${s.id}`)
        return
      }
      // 「[Opus 5.5] A function the agent calls: done on the surface's data, or said why not.」
      const call = m.callRendererFunction
      if (isObject(call) && typeof call.functionCallId === 'string' && isObject(call.callFunction)) {
        const name = String(call.callFunction['@call'])
        if (name === 'openUrl') return failed(from, call.functionCallId, 'USER_ACTIVATION_REQUIRED', 'openUrl is done only at a press of the person')
        if (!DONE.has(name)) return failed(from, call.functionCallId, 'FUNCTION_NOT_FOUND', `ag does not do ${name}`)
        const s = typeof call.surfaceId === 'string' ? surfaces.get(`${from}\n${call.surfaceId}`) : undefined
        const value = evaluated(call.callFunction, s?.data ?? {}, '')
        return void answers.push({ from, message: { version: '1.0', rendererFunctionResponse: { functionCallId: call.functionCallId, value: value ?? null } } })
      }
      refuse(from, '', `/${i}`, `${Object.keys(m).filter(k => k !== 'version').join(', ') || 'an empty message'} is not drawn by ag`)
    })
  return { surfaces: [...surfaces.values()], answers }
}

// 「[Opus 5.5] Whether a surface stands as a pill: its root is elements' Pill.」
export const isPill = (s: Surface): boolean => s.components.get('root')?.component === 'Pill'

type Lines = Piece[][]
const textOf = (line: Piece[]): string => line.map(p => p.text).join('')
const plain = (lines: string[], worn: Partial<Piece> = {}): Lines => lines.map(text => [{ text, ...worn }])
const indent = (lines: Lines, by: string): Lines => lines.map(l => [{ text: by }, ...l])

function beside(columns: Lines[]): Lines {
  const height = Math.max(0, ...columns.map(c => c.length))
  const widths = columns.map(c => Math.max(0, ...c.map(l => textOf(l).length)))
  const lines: Lines = []
  for (let i = 0; i < height; i++) {
    const line: Piece[] = []
    columns.forEach((c, j) => {
      const here = c[i] ?? []
      line.push(...here)
      if (j < columns.length - 1) line.push({ text: ' '.repeat(widths[j] - textOf(here).length + 2) })
    })
    while (line.length && line[line.length - 1].key === undefined && line[line.length - 1].text.trim() === '') line.pop()
    lines.push(line)
  }
  return lines
}

// 「[Opus 5.5] A check as its segment, worn: done green, failed red (elements segments.ts).」
const SEGMENT: Record<string, Piece> = {
  waiting: { text: '░', color: 'gray' },
  running: { text: '▒', color: 'yellow' },
  done: { text: '█', color: 'green' },
  failed: { text: '█', color: 'red' },
}

// 「[Opus 5.5] The basic catalog's icons a terminal has a sign for; any other is said by name.」
const ICON: Record<string, string> = {
  add: '+', arrowBack: '←', arrowForward: '→', check: '✓', close: '✕', delete: '✕', edit: '✎', error: '✕', help: '?',
  info: 'ℹ', mail: '✉', menu: '≡', moreHoriz: '…', moreVert: '⋮', pause: '⏸', play: '▶', refresh: '↻', search: '⌕',
  send: '➤', settings: '⚙', star: '★', starOff: '☆', stop: '■', warning: '⚠', lock: '🔒', lockOpen: '🔓',
}

// 「[Opus 5.5] A Unicode TR35 date pattern, its tokens of the basic catalog's formatDate.」
function dated(value: unknown, format: string): string {
  const d = new Date(typeof value === 'number' || typeof value === 'string' ? value : NaN)
  if (Number.isNaN(d.getTime())) return ''
  const two = (n: number) => String(n).padStart(2, '0')
  const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
  const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
  const tokens: Array<[string, () => string]> = [
    ['yyyy', () => String(d.getFullYear())], ['yy', () => two(d.getFullYear() % 100)],
    ['MMMM', () => months[d.getMonth()]], ['MMM', () => months[d.getMonth()].slice(0, 3)], ['MM', () => two(d.getMonth() + 1)], ['M', () => String(d.getMonth() + 1)],
    ['EEEE', () => days[d.getDay()]], ['E', () => days[d.getDay()].slice(0, 3)], ['dd', () => two(d.getDate())], ['d', () => String(d.getDate())],
    ['HH', () => two(d.getHours())], ['H', () => String(d.getHours())], ['hh', () => two(d.getHours() % 12 || 12)], ['h', () => String(d.getHours() % 12 || 12)],
    ['mm', () => two(d.getMinutes())], ['ss', () => two(d.getSeconds())], ['a', () => (d.getHours() < 12 ? 'AM' : 'PM')],
  ]
  let out = ''
  for (let i = 0; i < format.length; ) {
    if (format[i] === "'") {
      const end = format.indexOf("'", i + 1)
      out += format.slice(i + 1, end < 0 ? format.length : end)
      i = end < 0 ? format.length : end + 1
      continue
    }
    const t = tokens.find(([k]) => format.startsWith(k, i))
    if (t) { out += t[1](); i += t[0].length } else { out += format[i]; i++ }
  }
  return out
}

// 「[Opus 5.5] A value of the data model or a call, as it stands at scope; the functions of the」
// 「[Opus 5.5] basic catalog ag does are done here, any other is said not done.」
function evaluated(v: unknown, data: unknown, scope: string): unknown {
  if (isObject(v) && typeof v['@path'] === 'string') return at(data, pathIn(scope, v['@path']))
  if (!(isObject(v) && typeof v['@call'] === 'string')) return v
  if (!DONE.has(v['@call'])) return undefined
  // 「[Opus 5.5] What an agent says wrong (a currency that is no ISO 4217 code) is said where」
  // 「[Opus 5.5] the value stands, and nothing else on the surface stops being drawn.」
  try {
    return called(v['@call'], isObject(v.args) ? v.args : {}, data, scope)
  } catch (wrong) {
    return `[${v['@call']}: ${String(wrong)}]`
  }
}

function called(call: string, args: Record<string, unknown>, data: unknown, scope: string): unknown {
  const arg = (k: string) => evaluated(args[k], data, scope)
  const ok = (valid: boolean) => ({ valid })
  switch (call) {
    case 'required': { const x = arg('value'); return ok(x !== undefined && x !== null && x !== '' && !(Array.isArray(x) && x.length === 0)) }
    case 'length': { const n = String(arg('value') ?? '').length; return ok((args.min === undefined || n >= Number(args.min)) && (args.max === undefined || n <= Number(args.max))) }
    case 'numeric': { const n = Number(arg('value')); return ok(!Number.isNaN(n) && (args.min === undefined || n >= Number(args.min)) && (args.max === undefined || n <= Number(args.max))) }
    case 'email': { const s = String(arg('value') ?? ''); const a = s.indexOf('@'); return ok(a > 0 && a === s.lastIndexOf('@') && s.indexOf('.', a) > a + 1 && !s.endsWith('.') && !s.includes(' ')) }
    case 'formatString': return formatted(String(arg('value') ?? ''), data, scope)
    case 'formatNumber': { const d = arg('decimals'); return new Intl.NumberFormat(undefined, { useGrouping: arg('grouping') !== false, ...(d === undefined ? {} : { minimumFractionDigits: Number(d), maximumFractionDigits: Number(d) }) }).format(Number(arg('value'))) }
    case 'formatCurrency': { const d = arg('decimals'); return new Intl.NumberFormat(undefined, { style: 'currency', currency: String(arg('currency')), useGrouping: arg('grouping') !== false, ...(d === undefined ? {} : { minimumFractionDigits: Number(d), maximumFractionDigits: Number(d) }) }).format(Number(arg('value'))) }
    case 'formatDate': return dated(arg('value'), String(arg('format') ?? ''))
    case 'pluralize': { const n = Number(arg('value')); const k = n === 0 && args.zero !== undefined ? 'zero' : new Intl.PluralRules().select(n); return arg(args[k] !== undefined ? k : 'other') }
    case 'and': return Array.isArray(args.values) && args.values.every(x => truthy(evaluated(x, data, scope)))
    case 'or': return Array.isArray(args.values) && args.values.some(x => truthy(evaluated(x, data, scope)))
    case 'not': return !truthy(arg('value'))
    default: return undefined
  }
}

// 「[Opus 5.5] The basic catalog's functions ag does; regex is not one of them yet.」
const DONE = new Set(['required', 'length', 'numeric', 'email', 'formatString', 'formatNumber', 'formatCurrency', 'formatDate', 'pluralize', 'and', 'or', 'not'])

const truthy = (v: unknown): boolean => (isObject(v) && 'valid' in v ? v.valid === true : v === true)

// 「[Opus 5.5] formatString: each ${expression}, a path or a call by name, put in its place; \\${」
// 「[Opus 5.5] stands for itself.」
function formatted(template: string, data: unknown, scope: string): string {
  let out = ''
  for (let i = 0; i < template.length; ) {
    if (template.startsWith('\\${', i)) { out += '${'; i += 3; continue }
    if (!template.startsWith('${', i)) { out += template[i]; i++; continue }
    let depth = 1, j = i + 2
    for (; j < template.length && depth > 0; j++) if (template.startsWith('${', j)) { depth++; j++ } else if (template[j] === '}') depth--
    const inner = template.slice(i + 2, j - 1).trim()
    const open = inner.indexOf('(')
    if (open > 0 && inner.endsWith(')')) {
      const args: Record<string, unknown> = {}
      for (const part of split(inner.slice(open + 1, -1))) {
        const colon = part.indexOf(':')
        if (colon < 0) continue
        const raw = part.slice(colon + 1).trim()
        args[part.slice(0, colon).trim()] = raw.startsWith('${') ? formatted(raw, data, scope) : raw.startsWith("'") ? raw.slice(1, -1) : Number.isNaN(Number(raw)) ? raw : Number(raw)
      }
      const v = evaluated({ '@call': inner.slice(0, open), args }, data, scope)
      out += v === undefined ? '' : String(v)
    } else {
      const v = at(data, pathIn(scope, inner))
      out += v === undefined || v === null ? '' : typeof v === 'string' ? v : JSON.stringify(v)
    }
    i = j
  }
  return out
}

// 「[Opus 5.5] A call's arguments, split at commas that stand outside ${ } and quotes.」
function split(s: string): string[] {
  const parts: string[] = []
  let depth = 0, quoted = false, from = 0
  for (let i = 0; i < s.length; i++) {
    if (s[i] === "'") quoted = !quoted
    else if (!quoted && s.startsWith('${', i)) depth++
    else if (!quoted && s[i] === '}') depth--
    else if (!quoted && depth === 0 && s[i] === ',') { parts.push(s.slice(from, i)); from = i + 1 }
  }
  parts.push(s.slice(from))
  return parts
}

// 「[Opus 5.5] The surfaces drawn: the row of pills, the rows under it of what is open or holds」
// 「[Opus 5.5] no pill, what each press does, and the fields a person types into.」
export function drawn(
  surfaces: Surface[],
  ui: Ui,
  now: number,
  set: (ui: Ui) => unknown,
  send: (sent: Sent) => unknown,
): { pills: Piece[]; rows: Lines; does: Record<string, () => unknown>; fields: Field[] } {
  const does: Record<string, () => unknown> = {}
  const fields: Field[] = []
  const armed = ui.armed !== undefined && now - ui.armed.at <= ARMED_FOR_MS ? ui.armed.key : undefined
  const press = (key: string, text: string, did: () => unknown, worn: Partial<Piece> = {}): Piece => {
    does[key] = did
    return { text, key, ...worn }
  }
  const toggle = (map: 'open', key: string) => set({ ...ui, [map]: { ...ui[map], [key]: !ui[map]?.[key] } })

  const surfaceDrawn = (s: Surface): Lines => {
    const written = ui.written?.[s.id] ?? {}
    let data = s.data
    for (const [path, value] of Object.entries(written)) data = put(data, path, value)
    const write = (path: string, value: unknown, also: Partial<Ui> = {}) => set({ ...ui, ...also, editing: undefined, written: { ...ui.written, [s.id]: { ...written, [path]: value } } })
    const said = (v: unknown, scope: string): string => {
      const x = evaluated(v, data, scope)
      return x === undefined || x === null ? '' : typeof x === 'string' ? x : JSON.stringify(x)
    }

    // 「[Opus 5.5] An action, its context read from the data as it stands, writing first.」
    // 「[Opus 5.5] What the press changes of the renderer's own (an option's step) is written with」
    // 「[Opus 5.5] it, in one, so neither is lost to the other.」
    const act = (c: Component, action: unknown, scope: string, writing?: { path: string; value: unknown }, also: Partial<Ui> = {}) => {
      let d = data
      if (writing) { d = put(d, writing.path, writing.value); write(writing.path, writing.value, also) }
      else if (Object.keys(also).length) set({ ...ui, ...also })
      if (isObject(action) && isObject(action.event) && typeof action.event.name === 'string') {
        const context: Record<string, unknown> = {}
        if (isObject(action.event.context)) for (const [k, v] of Object.entries(action.event.context)) context[k] = evaluated(v, d, scope)
        const userMessage = action.event.userMessage === undefined ? '' : String(evaluated(action.event.userMessage, d, scope) ?? '')
        return send({ from: s.from, says: userMessage || action.event.name, message: { version: '1.0', action: { name: action.event.name, ...(userMessage ? { userMessage } : {}), surfaceId: s.id, sourceComponentId: c.id, timestamp: new Date(now).toISOString(), context } } })
      }
      if (isObject(action) && isObject(action.functionCall) && action.functionCall['@call'] === 'openUrl') {
        const args = isObject(action.functionCall.args) ? action.functionCall.args : {}
        return send({ from: s.from, openUrl: String(evaluated(args.url, d, scope) ?? '') })
      }
    }

    // 「[Opus 5.5] A component's checks that fail, by their message (common_types Checkable).」
    const failing = (c: Component, scope: string): string[] =>
      Array.isArray(c['@checks']) ? c['@checks'].filter(isObject).filter(r => !truthy(evaluated(r.condition, data, scope))).map(r => String(r.message ?? 'a check fails')) : []

    // 「[Opus 5.5] A field a person types into, in the engine's own: Enter writes it at its path.」
    const typed = (c: Component, key: string, scope: string, label: string, value: unknown, shown: string): Lines => {
      const path = isObject(value) && typeof value['@path'] === 'string' ? pathIn(scope, value['@path']) : undefined
      if (path && ui.editing === key) fields.push({ key, label: label || c.id, value: said(value, scope), rows: c.variant === 'longText' ? 4 : 1, save: (v: string) => write(path, c.variant === 'number' ? Number(v) : v) })
      const line: Piece[] = [{ text: label ? `${label}: ` : '' }, path ? press(key, `[${shown}]`, () => set({ ...ui, editing: key })) : { text: shown }]
      const fails = failing(c, scope)
      return [line, ...plain(fails.map(f => `  ${f}`), { color: 'red' })]
    }

    const one = (id: string, seen: Set<string>, scope: string, at$ = ''): Lines => {
      const c = s.components.get(id)
      if (!c) return plain([`[no component ${id} on ${s.id}]`])
      if (seen.has(id)) return plain([`[${id} holds itself]`])
      const inner = new Set(seen).add(id)
      const key = `a2ui:${s.from}:${s.id}:${id}${at$}`
      const child = (k: unknown) => one(String(k), inner, scope, at$)
      // 「[Opus 5.5] Children by id, or a template drawn for each item of a list in the data.」
      const kids = (): Lines[] => {
        const list = c.children
        if (Array.isArray(list)) return list.map(child)
        if (isObject(list) && typeof list.componentId === 'string' && typeof list.path === 'string') {
          const where = pathIn(scope, list.path)
          const items = at(data, where)
          return Array.isArray(items) ? items.map((_, n) => one(String(list.componentId), inner, `${where}/${n}`, `${at$}/${n}`)) : []
        }
        return []
      }
      switch (c.component) {
        case 'Text':
          return plain(said(c.text, scope).split('\n'), c.variant === 'caption' ? { dim: true } : {})
        case 'Image':
          return [[press(key, `[${said(c.description, scope) || 'image'}${c.variant === 'icon' || c.variant === 'avatar' ? '' : ' ↗'}]`, () => send({ from: s.from, openUrl: said(c.url, scope) }), { dim: true })]]
        case 'Icon': {
          const name = isObject(c.name) && typeof c.name['@path'] === 'string' ? said(c.name, scope) : isObject(c.name) ? '' : String(c.name ?? '')
          return plain([ICON[name] ?? `(${name || 'icon'})`])
        }
        case 'Video':
          return [[press(key, `[▶ ${said(c.url, scope)}]`, () => send({ from: s.from, openUrl: said(c.url, scope) }))]]
        case 'AudioPlayer':
          return [[press(key, `[♪ ${said(c.description, scope) || said(c.url, scope)}]`, () => send({ from: s.from, openUrl: said(c.url, scope) }))]]
        case 'Row':
          return beside(kids())
        case 'Column':
        case 'Roll':
          return kids().flat()
        case 'List':
          return c.direction === 'horizontal' ? beside(kids()) : kids().flat()
        case 'Card':
          return [[{ text: '┌' }], ...indent(child(c.child), '│ '), [{ text: '└' }]]
        case 'Tabs': {
          const tabs = Array.isArray(c.tabs) ? c.tabs.filter(isObject) : []
          const chosen = ui.tabs?.[key] ?? 0
          const row = tabs.flatMap((t, n) => [press(`${key}:${n}`, `[${said(t.title, scope)}]`, () => set({ ...ui, tabs: { ...ui.tabs, [key]: n } }), n === chosen ? { inverse: true } : {}), { text: ' ' }])
          return [row, ...(tabs[chosen] ? child(tabs[chosen].child) : [])]
        }
        case 'Modal': {
          const open = ui.open?.[key] === true
          const trigger = child(c.trigger)
          const head = [press(key, open ? '[×]' : '[…]', () => toggle('open', key)), { text: ' ' }, ...(trigger[0] ?? [])]
          return [head, ...trigger.slice(1), ...(open ? indent(child(c.content), '  ') : [])]
        }
        case 'Divider':
          return plain([c.axis === 'vertical' ? '│' : '─'.repeat(24)], { dim: true })
        case 'Button': {
          const label = child(c.child).map(textOf).join(' ')
          const fails = failing(c, scope)
          const text = c.variant === 'borderless' ? label : `[${label}]`
          if (fails.length) return [[{ text, dim: true }], ...plain(fails.map(f => `  ${f}`), { color: 'red' })]
          return [[press(key, text, () => act(c, c.action, scope), c.variant === 'primary' ? { bold: true } : {})]]
        }
        case 'TextField': {
          const v = said(c.value, scope)
          return typed(c, key, scope, said(c.label, scope), c.value, c.variant === 'obscured' ? '•'.repeat(v.length) : v || said(c.placeholder, scope))
        }
        case 'DateTimeInput': {
          const v = said(c.value, scope)
          const what = c.enableDate && c.enableTime ? 'date and time' : c.enableTime ? 'time' : 'date'
          const min = said(c.min, scope), max = said(c.max, scope)
          const out = v && ((min && v < min) || (max && v > max)) ? [[{ text: `  ${v} is outside ${min || '…'} to ${max || '…'}`, color: 'red' }]] : []
          return [...typed(c, key, scope, said(c.label, scope), c.value, v || `(${what}, ISO 8601)`), ...out]
        }
        case 'CheckBox': {
          const on = truthy(evaluated(c.value, data, scope))
          const path = isObject(c.value) && typeof c.value['@path'] === 'string' ? pathIn(scope, c.value['@path']) : undefined
          const box = `[${on ? 'x' : ' '}] ${said(c.label, scope)}`
          return [[path ? press(key, box, () => write(path, !on)) : { text: box }], ...plain(failing(c, scope).map(f => `  ${f}`), { color: 'red' })]
        }
        case 'ChoicePicker': {
          const chosen = evaluated(c.value, data, scope)
          const list = Array.isArray(chosen) ? chosen.map(String) : []
          const path = isObject(c.value) && typeof c.value['@path'] === 'string' ? pathIn(scope, c.value['@path']) : undefined
          const many = c.variant === 'multipleSelection'
          const filter = (ui.filters?.[key] ?? '').toLowerCase()
          const options = (Array.isArray(c.options) ? c.options.filter(isObject) : []).filter(o => !filter || said(o.label, scope).toLowerCase().includes(filter))
          const row: Piece[] = c.label === undefined ? [] : [{ text: `${said(c.label, scope)}: ` }]
          // 「[Opus 5.5] Filterable: what is typed in its field narrows the options to those saying it.」
          if (c.filterable === true) {
            if (ui.editing === `${key}:filter`) fields.push({ key: `${key}:filter`, label: 'filter', value: ui.filters?.[key] ?? '', rows: 1, save: (v: string) => set({ ...ui, editing: undefined, filters: { ...ui.filters, [key]: v } }) })
            row.push(press(`${key}:filter`, `[⌕ ${ui.filters?.[key] ?? ''}]`, () => set({ ...ui, editing: `${key}:filter` })), { text: ' ' })
          }
          for (const o of options) {
            const v = String(o.value)
            const on = list.includes(v)
            const mark = c.displayStyle === 'chips' ? (on ? `(${said(o.label, scope)})` : ` ${said(o.label, scope)} `) : `${many ? (on ? '[x]' : '[ ]') : on ? '(•)' : '( )'} ${said(o.label, scope)}`
            row.push(path ? press(`${key}:${v}`, mark, () => write(path, many ? (on ? list.filter(x => x !== v) : [...list, v]) : [v]), on ? { bold: true } : {}) : { text: mark }, { text: '  ' })
          }
          return [row, ...plain(failing(c, scope).map(f => `  ${f}`), { color: 'red' })]
        }
        case 'Slider': {
          const min = Number(c.min ?? 0), max = Number(c.max)
          const v = Number(evaluated(c.value, data, scope) ?? min)
          const step = c.steps ? (max - min) / Number(c.steps) : 1
          const path = isObject(c.value) && typeof c.value['@path'] === 'string' ? pathIn(scope, c.value['@path']) : undefined
          const width = 20, filled = Math.round(((v - min) / (max - min || 1)) * width)
          const bar = `${'█'.repeat(Math.max(0, filled))}${'░'.repeat(Math.max(0, width - filled))}`
          return [[
            { text: c.label === undefined ? '' : `${said(c.label, scope)}: ` },
            path ? press(`${key}:-`, '[-]', () => write(path, Math.max(min, v - step))) : { text: '' },
            { text: ` ${bar} ${v} ` },
            path ? press(`${key}:+`, '[+]', () => write(path, Math.min(max, v + step))) : { text: '' },
          ], ...plain(failing(c, scope).map(f => `  ${f}`), { color: 'red' })]
        }
        case 'Table': {
          const heads = Array.isArray(c.heads) ? c.heads.map(String) : []
          const rows = Array.isArray(c.rows) ? c.rows.map(r => (Array.isArray(r) ? r.map(String) : [])) : []
          const widths = heads.map((h, n) => Math.max(h.length, ...rows.map(r => (r[n] ?? '').length)))
          const line = (r: string[]) => r.map((v, n) => v.padEnd(widths[n] ?? 0)).join('  ').trimEnd()
          return [[{ text: line(heads), bold: true }], ...rows.map(r => [{ text: line(r) }])]
        }
        case 'Press': {
          const text = said(c.text, scope)
          if (typeof c.again !== 'string') return [[press(key, `[${text}]`, () => act(c, c.action, scope))]]
          // 「[Opus 5.5] Two stages: the first arms it and says what the second does; armed, red」
          // 「[Opus 5.5] when it cannot be undone, green when it creates.」
          const worn = c.irrevocable ? 'red' : c.creates ? 'green' : 'yellow'
          if (armed === key) return [[press(key, `[${text.toUpperCase()}]`, () => { set({ ...ui, armed: undefined }); return act(c, c.action, scope) }, { color: worn, bold: true }), { text: `  ${c.again}`, dim: true }]]
          return [[press(key, `[${text}]`, () => set({ ...ui, armed: { key, at: now } }))]]
        }
        case 'Pill': {
          const open = ui.open?.[key] === true
          const head = [press(key, `[${said(c.title, scope)}]`, () => toggle('open', key), open ? { bold: true, inverse: true } : {})]
          return open ? [head, ...indent(child(c.child), '  ')] : [head]
        }
        case 'Approval':
          return approval(c, key, inner, scope)
        default:
          return plain([`[${c.component} is not drawn yet]`])
      }
    }

    // 「[Opus 5.5] elements' Approval: its options a press each, the option pressed again saying its」
    // 「[Opus 5.5] next step; what stands worn in what it means; its checks a segment each; its」
    // 「[Opus 5.5] link opening it; its asides opening in place. Settled, or its time run out, nothing」
    // 「[Opus 5.5] more is sent.」
    const approval = (c: Component, key: string, seen: Set<string>, scope: string): Lines => {
      const valuePath = isObject(c.value) && typeof c.value['@path'] === 'string' ? pathIn(scope, c.value['@path']) : undefined
      const stands = (valuePath ? at(data, valuePath) : undefined) as { option?: string; says?: string; settles?: string } | undefined
      const ago = typeof c.arrivedMinutesAgo === 'number' ? c.arrivedMinutesAgo : undefined
      const closed = typeof c.openForSeconds === 'number' && ago !== undefined && ago * 60 >= c.openForSeconds
      const settled = truthy(evaluated(c.settled, data, scope)) || closed
      const options = Array.isArray(c.options) ? c.options.filter(isObject) : []
      const row: Piece[] = []
      for (const o of options) {
        const label = String(o.label ?? '')
        const steps = Array.isArray(o.steps) ? o.steps.filter(isObject) : []
        const k = `${key}:${label}`
        const step = ui.steps?.[k] ?? -1
        const standing = stands?.option === label
        const mark = o.mark === 'merge' ? 'merge' : o.mark === 'later' ? 'later' : o.mark === 'yes' ? '✓' : o.mark === 'no' ? '✕' : label
        const worn: Partial<Piece> = standing ? { color: o.means === 'no' ? 'red' : o.means === 'yes' ? 'green' : 'yellow', bold: true } : {}
        const shown = standing ? `[${mark.toUpperCase()}]` : `[${mark}]`
        if (settled) row.push({ text: shown, dim: !standing, ...worn })
        else
          row.push(press(k, shown, () => {
            const next = steps.length ? Math.min(step + 1, steps.length - 1) : 0
            const says = steps.length ? String(steps[next].says) : label
            const settles = steps.length && typeof steps[next].settles === 'string' ? { settles: steps[next].settles } : {}
            const value = { option: label, says, ...settles }
            return act(c, c.action, scope, valuePath ? { path: valuePath, value } : undefined, { steps: { ...ui.steps, [k]: next } })
          }, worn))
        row.push({ text: ' ' })
      }
      const checks = Array.isArray(c.checks) ? c.checks.filter(isObject) : []
      const link = isObject(c.link) ? c.link : undefined
      if (link) {
        const strip = checks.length ? `[${checks.map(ch => (SEGMENT[said(ch.state, scope)] ?? { text: '?' }).text).join('')}]` : String(link.label)
        const open = () => send({ from: s.from, openUrl: String(link.href) })
        row.push(press(`${key}:link`, strip, open))
        // 「[Opus 5.5] The link's label opens it too, beside the strip of its checks.」
        if (checks.length) row.push({ text: ' ' }, press(`${key}:label`, String(link.label), open))
      } else if (checks.length) row.push({ text: '[' }, ...checks.map(ch => ({ ...(SEGMENT[said(ch.state, scope)] ?? { text: '?' }) })), { text: ']' })
      row.push({ text: ` ${said(c.title, scope)}`, bold: true })
      if (ago !== undefined) row.push({ text: `  ${ago}m ago`, dim: true })
      const lines: Lines = [row]
      // 「[Opus 5.5] The checks' colours drawn under, a segment each, when the link holds them.」
      if (link && checks.length) lines.push([{ text: '  ' }, ...checks.flatMap(ch => [{ ...(SEGMENT[said(ch.state, scope)] ?? { text: '?' }) }, { text: ` ${String(ch.name)}  `, dim: true }])])
      if (c.says !== undefined) lines.push(...indent(plain(said(c.says, scope).split('\n')), '  '))
      if (stands?.says) lines.push([{ text: `  ${stands.says}${stands.settles === 'when-ready' && isObject(c.merges) ? `, when ${String(c.merges.label)}` : ''}`, dim: true }])
      const asides = Array.isArray(c.asides) ? c.asides.filter(isObject) : []
      for (const a of asides) {
        const k = `${key}:aside:${String(a.label)}`
        const open = ui.open?.[k] === true
        lines.push([{ text: '  ' }, press(k, `[${String(a.label)}]`, () => toggle('open', k), open ? { bold: true } : {})])
        if (open) lines.push(...indent(one(String(a.child), seen, scope), '    '))
      }
      return lines
    }

    return one('root', new Set(), '')
  }

  const pills: Piece[] = []
  const rows: Lines = []
  for (const s of surfaces) {
    const lines = surfaceDrawn(s)
    if (isPill(s)) {
      pills.push(...lines[0], { text: ' ' })
      rows.push(...lines.slice(1))
    } else rows.push(...lines)
  }
  return { pills, rows, does, fields }
}
