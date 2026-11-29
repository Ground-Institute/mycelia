// "it means you need to identify what part of A2UI we are leveraging"
// "it means you need to do a similar thing for ag like we do for our other software through Parity, like ground does and QNTX"
//
// 「[Opus 5.5] What ag's renderer (hooks/surface.tsx) reads and writes of the A2UI v1.0 it」
// 「[Opus 5.5] pins (a2ui_v1.0_36725ee) and of elements' catalog (elements_v1_77c96b9), measured」
// 「[Opus 5.5] by running it. Each item of the pinned specs is said whole, every property filled」
// 「[Opus 5.5] from its own schema, to the renderer, and every property it reads is recorded; a」
// 「[Opus 5.5] component is drawn when what it is drawn as does not say it is not drawn. What a」
// 「[Opus 5.5] press sends back is held to renderer_to_agent.json. Nothing here is written by hand:」
// 「[Opus 5.5] a property the renderer does not read stands as false, the work not yet done.」
//
// `bun ag/parity/measure.ts` writes a2ui.json and prints it as a table; the test holds a2ui.json
// to what is measured, so the picture cannot drift from the code.

import { drawn, surfacesOf, type Sent, type Ui } from '../hooks/surface'

import common from './a2ui_v1.0_36725ee/specification/v1_0/json/common_types.json'
import agentToRenderer from './a2ui_v1.0_36725ee/specification/v1_0/json/agent_to_renderer.json'
import rendererToAgent from './a2ui_v1.0_36725ee/specification/v1_0/json/renderer_to_agent.json'
import basic from './a2ui_v1.0_36725ee/catalogs/basic/v1/catalog.json'
import elements from './elements_v1_77c96b9/catalog/v1/catalog.json'

type Schema = Record<string, unknown>
const isObject = (v: unknown): v is Schema => typeof v === 'object' && v !== null && !Array.isArray(v)

// 「[Opus 5.5] Each pinned file by the names a $ref may give it.」
const FILES: Record<string, Schema> = {
  'common_types.json': common as Schema,
  'https://a2ui.org/specification/v1_0/common_types.json': common as Schema,
  'agent_to_renderer.json': agentToRenderer as Schema,
  'renderer_to_agent.json': rendererToAgent as Schema,
  'catalog.json': basic as Schema,
  'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json': basic as Schema,
  'https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json': elements as Schema,
}

function resolve(ref: string, within: Schema): [Schema, Schema] {
  const [file, pointer = ''] = ref.split('#')
  const doc = file ? FILES[file] : within
  if (!doc) throw new Error(`the pinned specs hold no ${file}`)
  let here: unknown = doc
  for (const key of pointer.split('/').filter(Boolean)) here = isObject(here) ? here[key] : undefined
  if (!isObject(here)) throw new Error(`${ref} names nothing in the pinned specs`)
  return [here, doc]
}

// 「[Opus 5.5] A value its schema allows, every property it names filled; a component it」
// 「[Opus 5.5] names is the one with id 'x', a Text, so every reference stands.」
function filled(schema: Schema, within: Schema, depth = 0, last = false): unknown {
  if (depth > 12) return 'x'
  if (typeof schema.$ref === 'string') {
    const [s, doc] = resolve(schema.$ref, within)
    return filled(s, doc, depth + 1, last)
  }
  if ('const' in schema) return schema.const
  // 「[Opus 5.5] A choice as its first, or its last: each is tried.」
  if (Array.isArray(schema.enum)) return schema.enum[last ? schema.enum.length - 1 : 0]
  // 「[Opus 5.5] What it names itself first; a oneOf beside named properties only narrows them.」
  if (schema.type !== 'object' && !isObject(schema.properties)) {
    if (Array.isArray(schema.oneOf)) return filled(schema.oneOf[0] as Schema, within, depth + 1, last)
    if (Array.isArray(schema.anyOf)) return filled(schema.anyOf[0] as Schema, within, depth + 1, last)
  }
  if (Array.isArray(schema.allOf)) {
    let all: unknown = {}
    for (const part of schema.allOf) {
      const one = filled(part as Schema, within, depth + 1, last)
      if (one === undefined) continue
      all = isObject(all) && isObject(one) ? { ...all, ...one } : one
    }
    return all
  }
  if (schema.type === 'array') {
    const n = Math.max(1, Number(schema.minItems ?? 1))
    return Array.from({ length: n }, () => (isObject(schema.items) ? filled(schema.items, within, depth + 1, last) : 'x'))
  }
  if (schema.type === 'object' || isObject(schema.properties)) {
    const out: Schema = {}
    if (isObject(schema.properties))
      for (const [k, v] of Object.entries(schema.properties)) {
        const one = isObject(v) ? filled(v, within, depth + 1, last) : undefined
        if (one !== undefined) out[k] = one
      }
    return out
  }
  if (schema.type === 'number' || schema.type === 'integer') return 1
  if (schema.type === 'boolean') return true
  if (schema.format === 'uri') return 'https://example.org/'
  // 「[Opus 5.5] A schema that only narrows another (a required list alone) says no value.」
  if (schema.type === undefined && 'required' in schema && Object.keys(schema).every(k => k === 'required' || k === 'not')) return undefined
  return 'x'
}

// 「[Opus 5.5] The properties a component's schema names, its allOf parts with it.」
function propertiesOf(schema: Schema, within: Schema): string[] {
  const names = new Set<string>()
  const walk = (s: Schema, doc: Schema) => {
    if (typeof s.$ref === 'string') { const [r, d] = resolve(s.$ref, doc); return walk(r, d) }
    if (isObject(s.properties)) for (const k of Object.keys(s.properties)) names.add(k)
    if (Array.isArray(s.allOf)) for (const p of s.allOf) if (isObject(p)) walk(p, doc)
  }
  walk(schema, within)
  names.delete('component')
  return [...names]
}

// 「[Opus 5.5] The properties a component's schema requires, its allOf parts with it.」
function requiredOf(schema: Schema, within: Schema): string[] {
  const names = new Set<string>()
  const walk = (s: Schema, doc: Schema) => {
    if (typeof s.$ref === 'string') { const [r, d] = resolve(s.$ref, doc); return walk(r, d) }
    if (Array.isArray(s.required)) for (const k of s.required) names.add(String(k))
    if (Array.isArray(s.allOf)) for (const p of s.allOf) if (isObject(p)) walk(p, doc)
  }
  walk(schema, within)
  return [...names]
}

// 「[Opus 5.5] The object, and every property read of it.」
function watched<T extends Schema>(value: T): [T, Set<string>] {
  const read = new Set<string>()
  const proxy = new Proxy(value, { get: (t, k, r) => (typeof k === 'string' && read.add(k), Reflect.get(t, k, r)) })
  return [proxy as T, read]
}

const LEAF = { id: 'x', component: 'Text', text: 'x' }

// 「[Opus 5.5] Every pill, modal and aside open, as a person would open them.」
const OPEN = new Proxy({}, { get: () => true }) as Record<string, boolean>

// 「[Opus 5.5] The messages drawn as a person would use them: every press pressed, then drawn」
// 「[Opus 5.5] again with what the presses wrote. What it says, and what it sent.」
function used(messages: unknown[]): { text: string; sent: Sent[]; answered: unknown[] } {
  const sent: Sent[] = []
  let ui: Ui = { open: OPEN }
  const set = (u: Ui) => { ui = { ...u, open: OPEN } }
  const draw = () => drawn(surfacesOf([{ from: 'agent', a2ui: messages }]).surfaces, ui, 0, set, x => void sent.push(x))
  // 「[Opus 5.5] Pressed until pressing draws nothing new: a press of two stages, twice.」
  for (let round = 0; round < 3; round++) for (const press of Object.values(draw().does)) void press()
  const d = draw()
  const answered = surfacesOf([{ from: 'agent', a2ui: messages }]).answers.map(a => a.message)
  return { text: [d.pills, ...d.rows].map(l => l.map(p => p.text).join('')).join('\n'), sent, answered }
}

export type Picture = Record<string, Record<string, Record<string, boolean>>>

export function measure(): Picture {
  const answeredKinds = new Set<string>()
  const picture: Picture = { agent_to_renderer: {}, renderer_to_agent: {}, basic: {}, elements: {}, functions: {} }

  // 「[Opus 5.5] Every message an agent says: which of its properties the renderer reads.」
  for (const ref of (agentToRenderer as Schema).oneOf as Schema[]) {
    const [def] = resolve(String(ref.$ref), agentToRenderer as Schema)
    const kind = Object.keys(def.properties as Schema).find(k => k !== 'version') as string
    const body = filled((def.properties as Schema)[kind] as Schema, agentToRenderer as Schema) as Schema
    body.surfaceId = 's'
    // 「[Opus 5.5] A catalog ag draws: one it does not is refused, and nothing more read.」
    if (kind === 'createSurface') body.catalogId = 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json'
    const [proxy, read] = watched(body)
    const messages: unknown[] = kind === 'createSurface' ? [] : [{ version: '1.0', createSurface: { surfaceId: 's', components: [{ ...LEAF, id: 'root' }] } }]
    messages.push({ version: '1.0', [kind]: proxy })
    const { answered } = used(messages)
    for (const a of answered) if (isObject(a)) for (const k of Object.keys(a)) if (k !== 'version') answeredKinds.add(k)
    picture.agent_to_renderer[kind] = Object.fromEntries(Object.keys(body).map(k => [k, read.has(k)]))
  }

  // 「[Opus 5.5] Every component of both catalogs: drawn or not, and which properties are read.」
  for (const [catalog, at] of [[basic, picture.basic], [elements, picture.elements]] as const) {
    const components = (catalog as Schema).components as Record<string, Schema>
    for (const [component, schema] of Object.entries(components)) {
      // 「[Opus 5.5] Used whole, and with each property left out, each choice its first and its」
      // 「[Opus 5.5] last: what one property gates (settled, a failing check) does not hide the rest.」
      const read = new Set<string>()
      let shown = true
      for (const last of [false, true]) {
        const whole = { ...(filled(schema, catalog as Schema, 0, last) as Schema), id: 'root', component }
        const required = new Set([...requiredOf(schema, catalog as Schema), 'id', 'component'])
        const least = Object.fromEntries(Object.entries(whole).filter(([k]) => required.has(k)))
        const ways: Schema[] = [whole]
        for (const k of Object.keys(whole)) {
          if (required.has(k)) continue
          const without = { ...whole }
          delete without[k]
          ways.push(without, { ...least, [k]: whole[k] })
        }
        ways.push(least)
        for (const c of ways) {
          const [proxy, reads] = watched({ ...c })
          const { text } = used([{ version: '1.0', createSurface: { surfaceId: 's', components: [proxy, LEAF] } }])
          for (const k of reads) read.add(k)
          if (text.includes(`[${component} is not drawn yet]`)) shown = false
        }
      }
      at[component] = { drawn: shown, ...Object.fromEntries(propertiesOf(schema, catalog as Schema).map(k => [k, read.has(k)])) }
    }
  }

  // 「[Opus 5.5] Every function of the basic catalog: whether what it is called with is read.」
  for (const [fn, schema] of Object.entries((basic as Schema).functions as Record<string, Schema>)) {
    const call = filled(schema, basic as Schema) as Schema
    const [proxy, read] = watched(call)
    const text = { id: 'root', component: 'Text', text: proxy }
    const button = { id: 'b', component: 'Button', child: 'x', action: { functionCall: proxy } }
    used([{ version: '1.0', createSurface: { surfaceId: 's', components: [{ id: 'root', component: 'Column', children: ['t', 'b'] }, { ...text, id: 't' }, button, LEAF] } }])
    picture.functions[fn] = { args: read.has('args') }
  }

  // 「[Opus 5.5] What a press sends back, held to renderer_to_agent.json.」
  const { sent: all } = used([{ version: '1.0', createSurface: { surfaceId: 's', components: [
    { id: 'root', component: 'Button', child: 'x', action: { event: { name: 'n', userMessage: 'u', context: { k: 'v' } } } }, LEAF,
  ] } }])
  const sent = all.flatMap(x => ('message' in x && isObject(x.message) ? [x.message] : [])).reduce<Schema>((a, m) => ({ ...a, ...m }), {})
  for (const k of answeredKinds) sent[k] = sent[k] ?? { answered: true }
  for (const [kind, schema] of Object.entries((rendererToAgent as Schema).properties as Record<string, Schema>)) {
    if (kind === 'version') continue
    const named = isObject(schema.properties) ? Object.keys(schema.properties) : []
    const body = isObject(sent[kind]) ? (sent[kind] as Schema) : undefined
    picture.renderer_to_agent[kind] = named.length ? Object.fromEntries(named.map(k => [k, body !== undefined && k in body])) : { sent: body !== undefined }
  }
  return picture
}

// 「[Opus 5.5] The picture as a table: an item, then each of its properties, yes or no.」
export function table(picture: Picture): string {
  const lines: string[] = []
  for (const [part, items] of Object.entries(picture)) {
    lines.push(`## ${part}`)
    for (const [item, props] of Object.entries(items)) {
      const yes = Object.entries(props).filter(([, v]) => v).map(([k]) => k)
      const no = Object.entries(props).filter(([, v]) => !v).map(([k]) => k)
      lines.push(`${item.padEnd(22)} ${yes.length}/${yes.length + no.length}  reads: ${yes.join(', ') || '-'}  not: ${no.join(', ') || '-'}`)
    }
  }
  return lines.join('\n')
}

declare const Bun: { write(to: URL, text: string): Promise<number> }
if ((import.meta as { main?: boolean }).main) {
  const picture = measure()
  await Bun.write(new URL('./a2ui.json', import.meta.url), JSON.stringify(picture, null, 2) + '\n')
  console.log(table(picture))
}
