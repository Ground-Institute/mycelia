// "Getting A2UI pieces to show up in another session from this one"
// "i expect my own workflow to not change"
//
// 「[Opus 5.5] What an agent said beside its words as A2UI v1.0 (laye keeps it as the」
// 「[Opus 5.5] message's a2ui), drawn as lines of text under the message in the open pill.」
// 「[Opus 5.5] The messages are applied in the order said, as A2UI over A2A has a renderer」
// 「[Opus 5.5] do (Ground-Institute/laye parity/a2ui_v1.0_36725ee): createSurface,」
// 「[Opus 5.5] updateComponents, updateDataModel, deleteSurface. Each surface is drawn from」
// 「[Opus 5.5] its root. Text and layout are drawn: Text, Row, Column, List, and Button,」
// 「[Opus 5.5] pressable. Anything else is said not to be drawn yet.」
//
// "i want A2UI"
// 「[Opus 5.5] A Button's action is resolved where it stands: an event, with its context」
// 「[Opus 5.5] and userMessage read from the data model, goes back to whoever said the」
// 「[Opus 5.5] surface as A2UI's action (renderer_to_agent.json); openUrl is ag's to do.」

type Component = { id: string; component: string; [key: string]: unknown }
type Surface = { id: string; components: Map<string, Component>; data: unknown }

// 「[Opus 5.5] What a pressed Button does: an event for whoever said the surface, or a url opened.」
export type Pressed =
  | { surfaceId: string; id: string; event: { name: string; userMessage?: string; context: Record<string, unknown> } }
  | { surfaceId: string; id: string; openUrl: string }
  | { surfaceId: string; id: string; unknown: string }
// 「[Opus 5.5] A piece of a line: what it says, and what it does pressed, if anything.」
export type Bit = { text: string; pressed?: Pressed }
type Drawn = Bit[][]

const textOf = (line: Bit[]): string => line.map(b => b.text).join('')
const plain = (lines: string[]): Drawn => lines.map(text => [{ text }])

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)

// 「[Opus 5.5] A JSON Pointer's keys, each unescaped: ~1 is /, then ~0 is ~.」
const keysOf = (pointer: string): string[] =>
  pointer.split('/').filter(Boolean).map(k => k.split('~1').join('/').split('~0').join('~'))

// 「[Opus 5.5] A value in the data model, by its JSON Pointer.」
function at(data: unknown, pointer: string): unknown {
  let here = data
  for (const key of keysOf(pointer)) {
    if (Array.isArray(here)) here = here[Number(key)]
    else if (isObject(here)) here = here[key]
    else return undefined
  }
  return here
}

// 「[Opus 5.5] The data model with value put at the pointer; the whole of it at none.」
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

// 「[Opus 5.5] What a string a component holds says: itself, or what the data model holds」
// 「[Opus 5.5] where it points.」
function said(v: unknown, data: unknown): string {
  if (typeof v === 'string') return v
  if (isObject(v) && typeof v['@path'] === 'string') {
    const found = at(data, v['@path'])
    return found === undefined || found === null ? '' : typeof found === 'string' ? found : JSON.stringify(found)
  }
  if (isObject(v) && '@call' in v) return '[a function call is not drawn yet]'
  return ''
}

// 「[Opus 5.5] A value as it stands: what the data model holds where it points, else itself.」
function valueOf(v: unknown, data: unknown): unknown {
  return isObject(v) && typeof v['@path'] === 'string' ? at(data, v['@path']) : v
}

// 「[Opus 5.5] What a Button's action does, resolved against the surface's data model now.」
function pressedOf(surface: Surface, c: Component): Pressed {
  const base = { surfaceId: surface.id, id: c.id }
  const action = c.action
  if (isObject(action) && isObject(action.event) && typeof action.event.name === 'string') {
    const context: Record<string, unknown> = {}
    if (isObject(action.event.context)) for (const [k, v] of Object.entries(action.event.context)) context[k] = valueOf(v, surface.data)
    const userMessage = action.event.userMessage === undefined ? undefined : said(action.event.userMessage, surface.data)
    return { ...base, event: { name: action.event.name, ...(userMessage ? { userMessage } : {}), context } }
  }
  if (isObject(action) && isObject(action.functionCall) && action.functionCall['@call'] === 'openUrl') {
    const args = isObject(action.functionCall.args) ? action.functionCall.args : {}
    return { ...base, openUrl: said(args.url, surface.data) }
  }
  return { ...base, unknown: `${c.id}'s action is neither an event nor openUrl` }
}

// 「[Opus 5.5] Lines side by side, each column as wide as its widest line.」
function beside(columns: Drawn[]): Drawn {
  const height = Math.max(0, ...columns.map(c => c.length))
  const widths = columns.map(c => Math.max(0, ...c.map(l => textOf(l).length)))
  const lines: Drawn = []
  for (let i = 0; i < height; i++) {
    const line: Bit[] = []
    columns.forEach((c, j) => {
      const here = c[i] ?? []
      line.push(...here)
      const pad = widths[j] - textOf(here).length
      if (j < columns.length - 1) line.push({ text: ' '.repeat(pad + 2) })
    })
    while (line.length && line[line.length - 1].pressed === undefined && line[line.length - 1].text.trim() === '') line.pop()
    const last = line[line.length - 1]
    if (last && last.pressed === undefined) line[line.length - 1] = { text: last.text.trimEnd() }
    lines.push(line)
  }
  return lines
}

// 「[Opus 5.5] One component and what it holds, as lines.」
function drawn(surface: Surface, id: string, seen: Set<string>): Drawn {
  const c = surface.components.get(id)
  if (!c) return plain([`[no component ${id} on ${surface.id}]`])
  if (seen.has(id)) return plain([`[${id} holds itself]`])
  const inner = new Set(seen).add(id)
  const children = (): Drawn[] | string => {
    const list = c.children
    if (Array.isArray(list)) return list.map(child => drawn(surface, String(child), inner))
    return `[${c.component} children from the data model are not drawn yet]`
  }
  switch (c.component) {
    case 'Text':
      return plain(said(c.text, surface.data).split('\n'))
    case 'Column': {
      const all = children()
      return typeof all === 'string' ? plain([all]) : all.flat()
    }
    case 'Row': {
      const all = children()
      return typeof all === 'string' ? plain([all]) : beside(all)
    }
    case 'List': {
      const all = children()
      if (typeof all === 'string') return plain([all])
      return c.direction === 'horizontal' ? beside(all) : all.flat()
    }
    case 'Button': {
      // 「[Opus 5.5] Its child's words in brackets, one line, pressable.」
      const label = drawn(surface, String(c.child), inner).map(textOf).join(' ')
      return [[{ text: `[${label}]`, pressed: pressedOf(surface, c) }]]
    }
    default:
      return plain([`[${c.component} is not drawn yet]`])
  }
}

// 「[Opus 5.5] Every surface the messages leave standing, drawn from its root, as lines of」
// 「[Opus 5.5] pieces; and what of the messages could not be applied, said where it stands.」
export function surfaceRows(messages: unknown[]): Drawn {
  const surfaces = new Map<string, Surface>()
  const lines: Drawn = []
  const say = (text: string) => void lines.push([{ text }])
  const components = (surface: Surface, list: unknown) => {
    if (!Array.isArray(list)) return
    for (const c of list) if (isObject(c) && typeof c.id === 'string' && typeof c.component === 'string') surface.components.set(c.id, c as Component)
  }
  messages.forEach((m, i) => {
    if (!isObject(m)) return say(`[A2UI message ${i} is no object]`)
    if (isObject(m.createSurface) && typeof m.createSurface.surfaceId === 'string') {
      const s: Surface = { id: m.createSurface.surfaceId, components: new Map(), data: m.createSurface.dataModel ?? {} }
      components(s, m.createSurface.components)
      surfaces.set(s.id, s)
      return
    }
    for (const kind of ['updateComponents', 'updateDataModel', 'deleteSurface']) {
      const body = m[kind]
      if (!isObject(body) || typeof body.surfaceId !== 'string') continue
      const s = surfaces.get(body.surfaceId)
      if (!s) return say(`[${kind} for ${body.surfaceId}, which was never created]`)
      if (kind === 'updateComponents') components(s, body.components)
      else if (kind === 'updateDataModel') s.data = put(s.data, typeof body.path === 'string' ? body.path : undefined, body.value)
      else surfaces.delete(s.id)
      return
    }
    say(`[A2UI message ${i} is ${Object.keys(m).filter(k => k !== 'version').join(', ') || 'empty'}, which ag does not draw]`)
  })
  for (const s of surfaces.values()) lines.push(...drawn(s, 'root', new Set()))
  return lines
}

// 「[Opus 5.5] The same, as text alone.」
export const surfaceLines = (messages: unknown[]): string[] => surfaceRows(messages).map(textOf)

// 「[Opus 5.5] What a press on an event sends back: A2UI's action, renderer to agent.」
export function actionOf(p: Extract<Pressed, { event: unknown }>, at: string): unknown {
  return { version: '1.0', action: { name: p.event.name, ...(p.event.userMessage ? { userMessage: p.event.userMessage } : {}), surfaceId: p.surfaceId, sourceComponentId: p.id, timestamp: at, context: p.event.context } }
}
