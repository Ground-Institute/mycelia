import type { Decided, Fork, Line, Pull, View } from '../types'
import { byRepository, keyOf, SEGMENT } from './pulls'
import { surfaceLines } from './surface'

// "IN ELEMENTS THERE IS THE CHAT"
// "IT HAS PILLS"
// "WHY CANT IT BE LIKE THAT"
//
// What waits is a pill above the prompt, as elements has it above a chat's
// field (teranos/elements content/say.ts `waiting`, forms/pill.ts): at rest it
// says when, which way and who; pressed, what it holds stands under the line
// of pills, as the person knows it:
//   +- +- [now]         [edit]              [delete] [esc]
//     16:25 <-- Shiitake: Some text of Shiitake to us.
// What is drawn and what a press does are said here once, as rows of pieces:
// ./band.tsx draws the pieces and finds the one pressed in the same rows, so
// where a press lands is never written apart from what is drawn there.

// What a press asks of the node: the act, on whom, and what it carries.
// `collection` is the one acted on: without it the node acts on every one it holds for `to`.
export type Press = { act: string; to: string; collection?: string; id?: string; until?: string; says?: string; into?: string }

// What the pills are given: what to draw, and what a press does.
export type Given = {
  lines: Line[]
  forks: Fork[]
  name: string
  here: boolean
  view: View
  // 「[Fable 5.2] The band's width in cells, where the engine has said it.」
  width?: number
  now: number // this clock when drawn, in milliseconds
  clock: () => Promise<number> // this clock when pressed
  set: (view: View) => unknown
  act: (press: Press) => unknown
  // A +- press: the collection, on whom, the time it is moved to, up or down, and which +-.
  move: (collection: string, to: string, until: string, up: boolean, pair: number) => unknown
  named: (act: 'take' | 'give' | 'open', session: string) => unknown
  // 「[Opus 5.5] The person's open pull requests, and a press on one (pulls.tsx).」
  pulls: Pull[]
  // 「[Opus 5.5] Approvals pressed here in the last half hour: they stand on, saying which.」
  decided: Decided[]
  // 「[Opus 5.5] [merge], [cancel], or open: the pull request on GitHub.」
  pull: (what: 'ready' | 'merge' | 'force' | 'cancel', p: Pull) => unknown
  open: (p: Pull) => unknown
  // 「[Opus 5.5] What sky is behind with, as its pill says it; empty for nothing (sky.ts).」
  sky: string
}

// 「[Opus 5.5] Whether a press on an approval is not answered yet.」
export const underWay = (d: { said: Decided['said'] }) => d.said === 'approving' || d.said === 'denying'
// 「[Opus 5.5] A moment as this clock reads it: HH:MM.」
export function hourOf(at: number): string {
  const d = new Date(at)
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

// How long an armed press waits for its second (elements ARMED_FOR_MS).
export const ARMED_FOR_MS = 5000
// What an armed press wears: green sends, red cannot be undone.
const YES = 'green'
const NO = 'red'

// "bg red when minus, bg green when plus, for like a sec"
// "decrease the wait to 20s"
// A +- press flashes for FLASH_MS, then waits WAIT_MS more; the time moved to
// is held once both have passed since the last press (register.tsx).
export const FLASH_MS = 1000
export const WAIT_MS = 20000

// "17:35<-[Rowan] 18:32->[Keeper] 11-29.12:24->[Window] 11-29.13:45<-Noah[vfxstreet]"
// "click on a pill to expand, it and then interact with it."
//
// "the fact that we dont do full collections per session anyore"
//
// One pill is one collection: what one agent said to one other, with its own
// time (laye collected.rs, "A collection is its own"). In is what was said to
// this session, out what this session said.
type Pill = { key: string; way: 'in' | 'out'; to: string; who: string; at: string; lines: Line[] }

// The pills, the soonest first.
function pillsOf(lines: Line[]): Pill[] {
  const pills: Pill[] = []
  for (const line of lines) {
    if (line.way === 'approve') continue
    const held = pills.find(p => p.key === line.collection)
    if (held) held.lines.push(line)
    else pills.push({ key: line.collection ?? '', way: line.way, to: line.to, who: line.who, at: line.at ?? '', lines: [line] })
  }
  const time = (at: string) => Date.parse(at) || Number.MAX_SAFE_INTEGER
  return pills.sort((a, b) => time(a.at) - time(b.at))
}

const two = (n: number) => String(n).padStart(2, '0')

// A time as this clock reads it: HH:MM, with its MM-DD before it when that is
// not today, as one word: 11-29.12:24.
export function whenOf(at: string, now: number): string {
  const t = new Date(at)
  if (Number.isNaN(t.getTime()) || t.getTime() <= 0) return ''
  const today = new Date(now)
  const clock = `${two(t.getHours())}:${two(t.getMinutes())}`
  const sameDay = t.getFullYear() === today.getFullYear() && t.getMonth() === today.getMonth() && t.getDate() === today.getDate()
  return sameDay ? clock : `${two(t.getMonth() + 1)}-${two(t.getDate())}.${clock}`
}

// A time moved by minutes, RFC3339 in and out: days on, never around the clock.
export function moved(at: string, minutes: number): string {
  return new Date(Date.parse(at) + minutes * 60000).toISOString().replace('.000Z', 'Z')
}

// What a pill says at rest: when, which way, and who.
function titleOf(pill: Pill, now: number): string {
  return `${whenOf(pill.at, now)}${pill.way === 'in' ? '<-' : '->'}[${pill.who}]`
}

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
  // 「[Fable 5.2] What is drawn directly under this piece, from its own column on: one thing with it.」
  under?: Piece[]
  // 「[Fable 5.2] What follows on that same line, after what it holds under it.」
  beside?: Piece[]
}

// A message being edited, in the engine's own field.
// 「[Fable 5.2] `lead` is what stands before it on its line: a message edited keeps its time,」
// 「[Fable 5.2] arrow and who, and its words become the field in the place they were read in.」
export type Field = { key: string; label: string; value: string; rows: number; save: (says: string) => unknown }

declare const made: unique symbol
type Made<T, K extends string> = T & { readonly [made]: K }
// "the time and its controsl, you never saw them as one thing"
// "the plus and minus"
// "be part of the thing they communicate to control"
// 「[Fable 5.2] A time and its +- are one piece. The time is the piece; its +- are what it holds」
// 「[Fable 5.2] under it, drawn by band.tsx on the next line from the time's own column, so」
// 「[Fable 5.2] nothing is ever between them. A + says exactly '+', a - exactly '-', and there is」
// 「[Fable 5.2] a pair for each part the time shows: two, or four when its day is shown. A time」
// 「[Fable 5.2] without them, or with anything else in their place, does not compile.」
type Plus = Piece & { text: '+' }
type Minus = Piece & { text: '-' }
type Nudge = [Plus, Minus, { text: ' ' }]
type Nudges = [...Nudge, ...Nudge] | [...Nudge, ...Nudge, ...Nudge, ...Nudge]
// "time  -->"
// " +-  [now]"
// "are always one unit in my view"
// "invariant, this will never change"
// 「[Fable 5.2] Under the time its +-, and after them [now], which so stands under the arrow」
// 「[Fable 5.2] that follows the time: the four are one piece.」
type Now = Piece & { text: '[now]' | '[NOW]' }
type Time = Piece & { under: [...Nudges, Now] }
// 「[Fable 5.2] A message of a collection: two in, then its time. The last one's time is the」
// 「[Fable 5.2] Time, with the +- under it; one before it says the time, as it did.」
type Message = [{ text: '  ' }, Time | { text: string }, ...Piece[]]
// 「[Fable 5.2] The one row of pills, made by pillRow().」
type PillRow = Made<Piece[], 'the one row of pills'>
// 「[Fable 5.2] What an open collection holds: its messages, the last with the Time; and, for」
// 「[Fable 5.2] each, what stands under it.」
type Held = { before: Array<{ row: Message; under: Piece[][] }>; last: { row: [{ text: '  ' }, Time, ...Piece[]]; under: Piece[][] } }
// "the pills bar should just stay at one row position"
// "it has to be in one position, closest tot he normal prompt input area"
// 「[Fable 5.2] The band: the one row of pills is its last row, next to the prompt, where it」
// 「[Fable 5.2] stays. What the open pill holds stands over it, and over that what waits to」
// 「[Fable 5.2] be approved and the forks: whatever comes and goes does so above the row.」
type Band = { above: Piece[][]; row: PillRow | null; held: Piece[][] }

// What is drawn: the rows, what each press does, and the fields under them.
// "so why isnt it a col left and a col right, so the elements are separable,"
// 「[Fable 5.2] Being edited, a collection is two columns: `left`, its messages without their」
// 「[Fable 5.2] words (who, the time and its +-), and beside them the fields with the words.」
// 「[Fable 5.2] `over` is how many of `rows` stand over them; the rest stand under.」
export type Drawn = { rows: Piece[][]; does: Record<string, () => unknown>; fields: Field[]; over: number; left: Piece[][] }

export function pills(given: Given): Drawn {
  const { view, now, set, act } = given
  const armed = view.armed !== undefined && now - view.armed.at <= ARMED_FOR_MS ? view.armed.id : undefined
  const above: Piece[][] = []
  const rows = above
  const does: Record<string, () => unknown> = {}
  const fields: Field[] = []

  // One press does it.
  const once = (key: string, text: string, did: () => unknown, worn: Partial<Piece> = {}): Piece => {
    does[key] = did
    return { text, key, ...worn }
  }

  // "[now], this means to me kind fo same thing as [delete] two stage, press once, you get [NOW] green, and press another time, it actually get's released"
  // The first press arms it; the second does it. Armed is asked of the clock
  // at the press, not at the drawing.
  const twice = <R extends string, A extends string>(key: string, rested: R, armedText: A, means: string, did: () => unknown, bold = true): Piece & { text: R | A } => {
    does[key] = async () => {
      const at = await given.clock()
      const live = view.armed?.id === key && at - view.armed.at <= ARMED_FOR_MS
      return live ? did() : set({ ...view, armed: { id: key, at } })
    }
    return armed === key ? { text: armedText, key, color: means, bold } : { text: rested, key }
  }

  const gap = (n = 1): Piece => ({ text: ' '.repeat(n) })
  const all = pillsOf(given.lines)

  // "⑂ Mycelia stays with  ● this session   ○ mycelia on k"
  // The name is on the filled one; a press on a hollow one moves it there.
  if (given.forks.length > 0) {
    const holder = given.forks.find(f => f.holds)
    const row: Piece[] = [{ text: `⑂ ${given.name || 'the name'} stays with  ` }]
    const here = `${given.here ? '●' : '○'} this session`
    row.push(given.here || !holder ? { text: here, bold: given.here, dim: !given.here } : once('fork:here', here, () => given.named('take', holder.session), { dim: true }))
    for (const f of given.forks) {
      const label = `${f.holds ? '●' : '○'} ${f.title || f.name || f.session.slice(0, 8)}`
      row.push(gap(3))
      row.push(f.holds || !given.here ? { text: label, bold: f.holds, dim: !f.holds } : once(`fork:${f.session}`, label, () => given.named(f.running ? 'open' : 'give', f.session), { dim: true }))
    }
    rows.push(row)
  }

  // "SESSION CANT REACH, IT NEEDS REACH LINE(S), IT GETS IN FRONT OF MY VIA AG OR LIVE ACTIVITY AS SOMETHING TO APPROVE,"
  // An approval is the thing itself, with its two presses beside it:
  //   [approve] [deny]  REACH is 'lines:scene' of TOKEN on kapteyn, for ramen
  // 「[Fable 5.2] The newest on top: one that arrives stands over those already there, and」
  // 「[Fable 5.2] theirs stay on the lines they were on.」
  const arrived = (l: Line) => Date.parse(l.at ?? '') || 0
  // "you would think it would be more usefull if that approval also lingered, for like 30min"
  // 「[Opus 5.5] One pressed here stands on its own line for half an hour: approved or denied」
  // 「[Opus 5.5] where its presses stood, as wide as they were, dim, with nothing to press.」
  // 「[Opus 5.5] Answered here, it says so even while the node still lists it, as GitHub's」
  // 「[Opus 5.5] search still listed a pull request merged from here.」
  const answered = given.decided
  const waiting = given.lines.filter(l => l.way === 'approve' && !answered.some(d => d.line.id === l.id))
  const approvals = [...waiting.map(line => ({ line, said: undefined as Decided['said'] | undefined, at: 0 })), ...answered.map(d => ({ line: d.line, said: d.said, at: d.at }))]
  for (const { line, said, at } of approvals.sort((a, b) => arrived(b.line) - arrived(a.line))) {
    if (said) {
      // 「[Opus 5.5] Under way, how long it has been; answered, when. laye answers a reach approved」
      // 「[Opus 5.5] only once the node has it written, so approved says that it is.」
      const going = underWay({ said })
      const text = `${said} ${going ? `${Math.max(0, Math.round((now - at) / 1000))}s` : hourOf(at)}`
      const worn: Partial<Piece> = going ? { bold: true } : { dim: true }
      rows.push([{ text: text.padEnd(16), ...worn }, gap(2), { text: line.says, ...worn, rest: true }])
      continue
    }
    rows.push([
      twice(`approve:${line.id}`, '[approve]', '[APPROVE]', YES, () => act({ act: 'release', to: line.to, collection: line.collection, id: line.id })),
      gap(),
      twice(`deny:${line.id}`, '[deny]', '[DENY]', NO, () => act({ act: 'cancel', to: line.to, collection: line.collection, id: line.id })),
      gap(2),
      { text: line.says, bold: true, rest: true },
    ])
  }

  const repos = byRepository(given.pulls)
  // 「[Fable 5.2] The presses of the collection being edited, as a row of their own.」
  let pressesUnder: Piece[] | null = null

  // 「[Opus 5.5, Fable 5.2] What the open pill holds, under the line of pills, as the person knows it.」
  const collectionHeld = (p: Pill): Held => {
    const moving = view.moving?.[p.key]
    const flashing = moving !== undefined && now - moving.at < FLASH_MS
    // "its the +- its bg that was supposed to change color"
    const lit = (pair: number): Partial<Piece> => {
      if (!moving || moving.pair !== pair) return {}
      return flashing ? { backgroundColor: moving.up ? YES : NO, color: 'white' } : { backgroundColor: 'white', color: 'black' }
    }
    const at = moving?.until ?? p.at
    const nudge = <S extends '+' | '-'>(pair: number, sign: S, minutes: number): Piece & { text: S } => {
      const up = sign === '+'
      does[`${'hmdM'[pair]}${sign}:${p.key}`] = () => at && given.move(p.key, p.to, pair === 3 ? monthed(at, up ? 1 : -1) : moved(at, minutes), up, pair)
      return { ...lit(pair), text: sign, key: `${'hmdM'[pair]}${sign}:${p.key}` }
    }
    // 「[Fable 5.2] The +- over one part of the time: up, down, and the space after.」
    const over = (pair: number, minutes: number): Nudge => [nudge(pair, '+', minutes), nudge(pair, '-', -minutes), { text: ' ' }]
    // "so, being 'clicked-in', only then you see the full:"
    // "❯ +- +- [now]         [edit]              [cancel]"
    // "  16:25 <-- Shiitake: Some text of Shiitake to us."
    // "not with  ❯"
    // "AND I WANT PLUS AND MINUS FOR THE DAY AS WELL"
    // "AND FOR THE MONTH AS WELL"
    // 「[Fable 5.2] A time with its day before it (MM-DD.HH:MM) has a +- over each of the four,」
    // 「[Fable 5.2] month, day, hours, minutes, standing to the line under them as the two of a」
    // 「[Fable 5.2] time of today always did.」
    // 「[Fable 5.2] The time and the +- over it, made here together and nowhere else.」
    const when = whenOf(at, now)
    const nudges: Nudges = when.length > 5
      ? [...over(3, 0), ...over(2, 1440), ...over(0, 60), ...over(1, 5)]
      : [...over(0, 60), ...over(1, 5)]
    const editing = view.editing === p.key
    const nowPress: Now = twice(`now:${p.key}`, '[now]', '[NOW]', YES, () => act({ act: 'release', to: p.to, collection: p.key, into: p.lines[0]?.into }))
    const presses: Piece[] = [
      gap(9),
      // "why do the highting ui hint for the pil but not for the edit"
      // "arent they like the same thing"
      // 「[Fable 5.2] Open, [edit] wears what an open pill wears.」
      once(`edit:${p.key}`, '[edit]', () => set({ ...view, armed: undefined, editing: editing ? undefined : p.key }), editing ? { bold: true, inverse: true } : {}),
      gap(14),
      twice(`delete:${p.key}`, '[delete]', '[DELETE]', NO, () => act({ act: 'cancel', to: p.to, collection: p.key })),
      gap(),
      // "cancel should get us out of the clicked-in," A time moved and not yet held stays where it was.
      once(`esc:${p.key}`, '[esc]', () => set({ moving: without(view.moving, p.key) })),
    ]
    // "why is it a 50% col, why cant you retain the space we have before"
    // 「[Fable 5.2] At rest [edit], [delete] and [esc] follow on the line of the +- and [now].」
    // 「[Fable 5.2] Edited, the left column is no wider than who and the time, so the words start」
    // 「[Fable 5.2] where they did: those three are then a row of their own under the columns,」
    // 「[Fable 5.2] in the columns they had.」
    if (editing) pressesUnder = [{ text: ' '.repeat(2 + nudges.reduce((n, piece) => n + piece.text.length, 0) + nowPress.text.length) }, ...presses]
    const time: Time = {
      text: when,
      ...(moving ? { backgroundColor: 'white', color: 'black' } : {}),
      under: [...nudges, nowPress],
      ...(editing ? {} : { beside: presses }),
    }
    const message = (line: Line, cell: Time | { text: string }): { row: Message; under: Piece[][] } => {
      // "i cant edit a message, i have to backspace a bunch of times and rewrite the message itself."
      // "i dont want one line edit, i want to see the whole thing when editing"
      // 「[Fable 5.2] Edited, its words are the field beside it, as many lines as they take.」
      if (editing) {
        // "i try to edit, the text is gone"
        // 「[Fable 5.2] The engine's field shows a line as a line and wraps nothing: one long line」
        // 「[Fable 5.2] stood cut at its end, over empty rows. The words are handed to it broken」
        // 「[Fable 5.2] into lines of the column's width, and joined again as they are saved.」
        // 「[Fable 5.2] Less the engine's own words beside a focused field (⏎ save · \\⏎ newline), 22 cells.」
        const shown = wrapped(line.says, (given.width ?? 0) - (2 + when.length + 2 + 4 + line.who.length + 2) - 22)
        fields.push({
          key: `says:${line.id}`,
          label: '',
          value: shown,
          rows: Math.min(12, Math.max(2, shown.split('\n').length)),
          save: (says: string) => act({ act: 'edit', to: p.to, collection: p.key, id: line.id, says: unwrapped(says) }),
        })
      }
      return {
        row: [
          { text: '  ' },
          cell,
          // "the --> misses a space leftside"
          // "the - should not overlap with the [, it should be over the n of [now] now the ["
          // 「[Fable 5.2] Two before the arrow: its --> then stands over the now of [now], inside the brackets.」
          gap(2),
          // "the arrow you can also click on, one to see thebutton change into XXXX and again to cancel"
          twice(`arrow:${line.id}`, p.way === 'in' ? '<-- ' : '--> ', 'XXXX', NO, () => act({ act: 'cancel', to: p.to, collection: p.key, id: line.id }), false),
          // "so i can release each one, one by one, depending on how i feel about it"
          // 「[Fable 5.2] What comes in is released by itself on who said it: pressed once it is green,」
          // 「[Fable 5.2] pressed again it goes. Nothing moves for it.」
          p.way === 'in' && !editing
            ? { bold: true, ...twice(`one:${line.id}`, line.who, line.who, YES, () => act({ act: 'release', to: p.to, collection: p.key, id: line.id, into: line.into })) }
            : { text: line.who, bold: true },
          { text: ': ' },
          // 「[Fable 5.2] On one line, cut at the band's edge; edited, they are in the field.」
          // "i cant click it"
          // 「[Opus 5.5] Its own line breaks too: the lines it says follow one another on the one line, so」
          // 「[Opus 5.5] nothing stands between the time and its +-, where they are pressed.」
          ...(editing ? [] : [{ text: line.says.split('\n').filter(said => said.length > 0).join(' '), dim: true, rest: true }]),
        ],
        // "Getting A2UI pieces to show up in another session from this one"
        // 「[Opus 5.5] The surface said beside it stands under it, a row of the screen a line.」
        under: line.a2ui?.length ? surfaceLines(line.a2ui).map(text => [{ text: `    ${text}` }]) : [],
      }
    }
    const lastLine = p.lines[p.lines.length - 1]
    const { row, under } = message(lastLine, time)
    return {
      before: p.lines.slice(0, -1).map(line => message(line, { text: when, ...(moving ? { backgroundColor: 'white', color: 'black' } : {}) })),
      last: { row: [{ text: '  ' }, time, ...row.slice(2)], under },
    }
  }

  // 「[Fable 5.2] An open collection laid out as the person drew it (2026-11-14T09:11:49Z,」
  // 「[Fable 5.2] session 52cb0f50): the +- and the time both two in, so each +- stands」
  // 「[Fable 5.2] directly over its part of the time. Their "not with  ❯" took the glyph away;」
  // 「[Fable 5.2] the build took its two columns with it, and the +- stood two left of the」
  // 「[Fable 5.2] time until now. It takes a Held, and so its Nudges and Times.」
  // "i want controls to just not jump aways from me, i want them to stay where i remember them per mode."
  // 「[Fable 5.2] The row of the +- and the presses is the last of what a collection holds,」
  // 「[Fable 5.2] directly over the row of pills: however many messages stand over it, it is」
  // 「[Fable 5.2] on the same line of the screen, under the time they belong to.」
  const heldRows = (h: Held): Piece[][] => [...h.before, h.last].flatMap(m => [m.row, ...m.under])

  // "I want the button that makes me be ablet ot merge on pressign twice and the cancel"
  // 「[Opus 5.5] Open, a row a pull request: [merge] [cancel], its checks a segment each, its」
  // 「[Opus 5.5] number and title. The checks pressed list them; pressed again, it opens.」
  const repoHeld = (r: (typeof repos)[number]): Piece[][] => {
    const rows: Piece[][] = []
    for (const { pull: p, depth } of r.pulls) {
      const key = keyOf(p)
      const listed = view.checks === key
      // "and visually: that checks look green, and a failed check red"
      const segment = (c: Pull['checks'][number]): Partial<Piece> => ({ color: c.state === 'failed' ? NO : c.state === 'done' ? YES : 'gray' })
      rows.push([
        // 「[Fable 5.2] The presses of every pull request in the same columns: one that stands on」
        // 「[Fable 5.2] another is set in after them, at its number, and its presses stay put.」
        gap(2),
        // "but it needs to be clear its merged vs not"
        // 「[Fable 5.2] Merged or closed from here: that word stands where its presses stood, as」
        // 「[Fable 5.2] wide as they were, and nothing is pressed on it.」
        ...(p.landed ? [{ text: p.landed.padEnd(16), dim: true }] : [
        // "because you cant merghe a draft"
        p.draft
          ? once(`ready:${key}`, '[ready]', () => given.pull('ready', p))
        // "and merge should be green after press 1"
        : p.waiting || view.merging?.[key]
          // "and merge can be orange when not all checks are done, another press will still merge it through"
          ? once(`merge:${key}`, '[MERGE]', () => given.pull('force', p), { color: p.checks.every(c => c.state === 'done') ? YES : 'orange', bold: true })
          : once(`merge:${key}`, '[merge]', () => {
              set({ ...view, merging: { ...view.merging, [key]: true } })
              return given.pull('merge', p)
            }),
        gap(),
        twice(`cancel:${key}`, '[cancel]', '[CANCEL]', NO, () => given.pull('cancel', p)),
        ]),
        gap(2),
        // 「[Opus 5.5] The strip a piece a segment, each in its colour, the whole of it one press.」
        // "checks arent relevant anymore, and itshould have no bright colors in my opinion"
        // 「[Opus 5.5] Landed, its checks are blanks as wide as they were, so its number keeps its column.」
        ...(p.landed ? [gap(2 + p.checks.length)] : [{ text: '[' }, ...p.checks.map(c => ({ text: SEGMENT[c.state], ...segment(c) })), { text: ']' }].map(piece => once(`checks:${key}`, piece.text, () => (listed ? given.open(p) : set({ ...view, checks: key })), piece))),
        gap(1 + 2 * depth),
        // "clicking on the #48 here should open the pr itself in the browser in case i do want to see it as a diff"
        once(`number:${key}`, `#${p.number}`, () => given.open(p), p.landed ? { dim: true } : {}),
        gap(),
        { text: p.title, rest: true, ...(p.landed ? { dim: true } : {}) },
      ])
      if (listed) rows.push([gap(4), ...p.checks.flatMap(c => [{ text: SEGMENT[c.state], ...segment(c) }, { text: ` ${c.name}   ` }])])
    }
    return rows
  }

  // "why is the pr pills and the collection not seen as equal things why they get their own rows"
  // "that a pill isnt a real thing in ag"
  // "that there is no row"
  // 「[Fable 5.2] The pill and its row, drawn here and nowhere else. A pill says its title at」
  // 「[Fable 5.2] rest; pressed, it is the one open, and what it holds stands directly under」
  // 「[Fable 5.2] the row; pressed again, it rests. Every pill stands in the one row, in the」
  // 「[Fable 5.2] order given, a space after each. A new kind of pill is a title and what it」
  // 「[Fable 5.2] holds, and draws neither row nor pill itself.」
  const pillRow = (list: PillOf[]): Pick<Band, 'row' | 'held'> => {
    if (list.length === 0) return { row: null, held: [] }
    const row = list.flatMap(pill => {
      if (!pill.holds) return [{ text: pill.title, ...pill.worn }, gap()]
      const open = view.open === pill.key
      // "and [mycelia] if everything is merged, should not look bright"
      // 「[Opus 5.5] A quiet pill is dim, and open, dim and inverse rather than bold.」
      return [once(`pill:${pill.key}`, pill.title, () => set(open ? {} : { open: pill.key }), pill.quiet ? { dim: true, inverse: open } : { bold: open, inverse: open }), gap()]
    })
    return { row: row as PillRow, held: list.find(pill => pill.key === view.open)?.holds?.() ?? [] }
  }
  const band: Band = {
    above,
    ...pillRow([
      ...all.map(c => ({ key: c.key, title: titleOf(c, now), holds: () => heldRows(collectionHeld(c)) })),
      ...repos.map(r => ({ key: `repo:${r.repo}`, title: `[${r.repo.slice(r.repo.indexOf('/') + 1)}]`, holds: () => repoHeld(r), quiet: r.pulls.every(({ pull }) => pull.landed) })),
      // "12-08.01:08<-[Window to Vision] [SBVH] [SKY]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]"
      // "on the right side, so rightmost"
      // "in RED"
      // 「[Opus 5.5] The engine's own 'red' is drawn pinkish (seen in a terminal, 2026-12-20).」
      ...(given.sky ? [{ key: 'sky', title: given.sky, worn: { color: '#ff0000', bold: true } }] : []),
    ]),
  }

  // 「[Fable 5.2] Edited, what the open collection holds is the left column, and not a row of the band.」
  const edited = fields.length > 0
  return { rows: [...band.above, ...(edited ? (pressesUnder ? [pressesUnder] : []) : band.held), ...(band.row ? [band.row] : [])], does, fields, over: edited ? band.above.length : 0, left: edited ? band.held : [] }
}

// 「[Fable 5.2] A pill: its key, what it says at rest, and the drawing of what it holds.」
// 「[Opus 5.5] One that holds nothing is worn as it says, and is no press.」
type PillOf = { key: string; title: string; holds?: () => Piece[][]; quiet?: boolean; worn?: Partial<Piece> }

// 「[Fable 5.2] A time moved by months, RFC3339 in and out, the day of the month kept.」
function monthed(at: string, months: number): string {
  const t = new Date(at)
  t.setMonth(t.getMonth() + months)
  return t.toISOString().replace('.000Z', 'Z')
}

// 「[Fable 5.2] Words broken into lines of a room's width at spaces, for the engine's field. A」
// 「[Fable 5.2] line break the words had themselves is shown as an empty line. With no room」
// 「[Fable 5.2] known, as they are.」
export function wrapped(text: string, room: number): string {
  if (room < 20) return text
  return text.split('\n').map(para => {
    const lines: string[] = []
    let line = ''
    for (let word of para.split(' ')) {
      if (line && line.length + 1 + word.length > room) { lines.push(line); line = '' }
      while (word.length > room) { lines.push(word.slice(0, room)); word = word.slice(room) }
      line = line ? `${line} ${word}` : word
    }
    return [...lines, line].join('\n')
  }).join('\n\n')
}

// 「[Fable 5.2] The words as they are kept: the lines of a paragraph joined by a space, an」
// 「[Fable 5.2] empty line a line break. What wrapped() broke is whole again.」
export function unwrapped(text: string): string {
  return text.split('\n\n').map(para => para.split('\n').join(' ')).join('\n')
}

// What moves, less the one of this collection.
function without(moving: View['moving'], collection: string): View['moving'] {
  const rest = { ...moving }
  delete rest[collection]
  return rest
}
