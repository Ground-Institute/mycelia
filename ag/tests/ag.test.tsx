import { expect, mock, test } from 'claude-code/testing'
import { surfaceLines } from '../hooks/surface'
import { asText, failureOf } from '../hooks/register'
import { unwrapped, wrapped } from '../hooks/pill'
import { from } from '../hooks/sacred-error'
import { heldOf, toEnd } from '../hooks/end'
import { pullsOf, mergeArgv, cancelArgv, byRepository } from '../hooks/pulls'

// A time on this clock, as laye keeps it: RFC3339.
const at = (h: number, m: number) => new Date(2026, 10, 14, h, m).toISOString()

// What mycelia keeps of laye's collections for a session with one message in
// and one out, and the session's own DID mycelia read from its key.
const ME = 'did:key:z6MkMe'
const KEPT = JSON.stringify({ collected: [
  { id: 'c-in', from: 'Shiitake', from_did: 'did:key:z6MkOther', to: 'Mycelia', did: ME, due: at(15, 40), waiting: [
    { id: '871588189c2ca9c4', from: 'Shiitake', says: 'hello', at: at(9, 40), from_did: 'did:key:z6MkOther' },
  ] },
  { id: 'c-out', from: 'Mycelia', from_did: ME, to: 'Shiitake', did: 'did:key:z6MkOther', due: at(16, 0), waiting: [
    { id: 'a2adff460cd772b0', from: 'Mycelia', says: 'Mycelia here', at: at(10, 0), from_did: ME },
  ] },
] })
const ANSWER = KEPT
// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] Provenance's scene as mycelia hands it on (QNTX-Provenance scening.go): every」
// 「[Opus 5.5] session a line, each turn its symbol (line.go), and the page, which ag does not draw.」
// 「[Opus 5.5] mycelia hands ag its own session alone: the scene of every session was 5670510」
// 「[Opus 5.5] bytes, over the 4194304 a plugin may be handed (ag's pane, 2026-12-05).」
// 「[Opus 5.5] Each turn with what governed it, as the scene says it: controls, rewrites, contexts.」
const LINES = JSON.stringify({ id: 'sid', from: -1, fork_at: -1, turns: [
  { depth: 3, at_ms: 1, symbol: '-' },
  { depth: 2, at_ms: 2, symbol: 'g', controls: ['gates on', 'quotes held'] },
  { depth: 1, at_ms: 3, symbol: '=', rewrites: ['a push waited for its pull'] },
  { depth: 0, at_ms: 4, symbol: ':', contexts: ['k-stack'] },
] })

const BAND = {
  plugin: 'ag',
  component: 'AbovePrompt',
  requestId: 'above-prompt',
  props: { hasSurvey: false, isCollapsed: false, isWorking: false, maxRows: 20, bodyColumns: 80, scroll: { offset: 0, bodyRows: 20 }, view: {} },
} as const

// What mycelia was asked over its socket, as [path, secret, body]; a fake
// mycelia that pairs once and does every press.
type Asked = [string, string, string]
// This clock while the tests run: the day of what is kept, at 15:00.
const NOW = new Date(2026, 10, 14, 15, 0).getTime()

// 「[Opus 5.5] What a press meets in place of mycelia: why the fetch failed, or undefined where mycelia has it.」
let meets: () => string | undefined = () => undefined

// refuses: what mycelia answers a press with, in place of doing it.
function mycelia(on: Parameters<Parameters<typeof test>[1]>[1], asked: Asked[], kept = KEPT, clocked = false, refuses = '') {
  if (!clocked) on('clock.now', () => ({ value: NOW }))
  on('fs.write', () => ({ value: {} }))
  on('fs.exists', () => ({ value: false }))
  on('fs.read', () => ({ value: '' }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('http://mycelia', '')
    const failed = path === '/api/collected/release' ? meets() : undefined
    if (failed !== undefined) return { deny: failed }
    const headers = (e.init?.headers ?? {}) as Record<string, string>
    asked.push([path, headers['X-Ag-Secret'] ?? '', String(e.init?.body ?? '')])
    const text = path === '/pair' ? '200\n' + 'a'.repeat(64)
      : path === '/collected' ? `200\n${ME}\n${kept.startsWith('did:key:') ? '' : '1000\n'}${kept}`
      : path === '/pulls' ? '200\n{"repositories":[]}'
      : path === '/lines' ? `200\n${LINES}`
      : refuses ? `409\n${refuses}` : '200\n{}'
    return { value: { status: 200, ok: true, headers: {}, text } }
  })
}

// clocked: the test answers $.clock itself, with mock.clock.
function engine(on: Parameters<Parameters<typeof test>[1]>[1], ran: string[][], answer = ANSWER, asked: Asked[] = [], clocked = false, refuses = '', starts: (argv: readonly string[], cwd?: string) => void = () => {}, behind: () => string = () => '{"days":0,"files":0,"bytes":0,"oldest":0}\n') {
  mycelia(on, asked, answer, clocked, refuses)
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  if (!clocked) on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    starts(e.argv, e.init?.cwd)
    const stdout = e.argv[1] === 'behind' ? behind() : e.argv[1] === 'forks' && e.argv[2] === 'json' ? '{}' : e.argv[1] === 'api' ? NO_PULLS : e.argv[1] === 'errored' ? 'left for Sentry\n' : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
}

// 「[Opus 5.5] GitHub, asked for the person's open pull requests, with none.」
const NO_PULLS = '{"data":{"search":{"nodes":[]}}}'
const IN = 'c-in'
const OUT = 'c-out'
const HELLO = '871588189c2ca9c4'
const SECRET = 'a'.repeat(64)

type Ui = Awaited<ReturnType<typeof mounted>>

async function mounted($: Parameters<Parameters<typeof test>[1]>[0]) {
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  return $.ui.mount({ ...BAND, surface: 'terminal' })
}

// The mouse going down on the piece whose press this is.
const press = (ui: Ui, key: string) => ui.post({ press: key }, { in: 'pills' })
// Every piece drawn, in order.
const pieces = async (ui: Ui) => ui.findAll({ in: 'pills', type: 'Text' })
// The pieces from the first saying `from` up to the last saying `upTo`, joined.
async function rowOf(ui: Ui, from: string, upTo: string) {
  const all = (await pieces(ui)).map(t => t.text)
  return all.slice(all.indexOf(from), all.lastIndexOf(upTo) + 1).join('')
}
// Whether a piece saying exactly this is drawn.
const has = async (ui: Ui, text: string) => (await pieces(ui)).some(t => t.text === text)
// What the nth piece saying exactly this wears.
const worn = async (ui: Ui, text: string, nth = 0) => {
  const t = (await pieces(ui)).filter(x => x.text === text)[nth]
  return [t?.props.backgroundColor, t?.props.color]
}

// "IN ELEMENTS THERE IS THE CHAT"
// "IT HAS PILLS"
// "WHY CANT IT BE LIKE THAT"
// "17:35<-[Rowan] 18:32->[Keeper] 11-29.12:24->[Window] 11-29.13:45<-Noah[vfxstreet]"
test('what waits stands as a line of pills above the prompt: when, which way, who', async ($, on) => {
  const ran: string[][] = []
  const asked: Asked[] = []
  engine(on, ran, ANSWER, asked)
  const ui = await mounted($)

  expect((await pieces(ui)).map(t => t.text).join('')).toBe('15:40<-[Shiitake] 16:00->[Shiitake] ')
  // Asked of mycelia, by the session's own id; ground is asked only for the forks.
  expect(asked).toContainEqual(['/collected', SECRET, '{"session":"sid"}'])
  // 「[Opus 5.5] ground is asked only for the forks, mycelia only for how far behind sky is, and gh only for the open pull requests.」
  expect(ran.every(argv => (argv[0] === 'ground' && argv[1] === 'forks') || (argv[0] === 'mycelia' && argv[1] === 'behind') || (argv[0] === 'gh' && argv[1] === 'api'))).toBe(true)
  await ui.unmount()
})

// "i think ag isn t aware of scrolling, maybe that is why i cant seem to be able to release things"
// 「[Opus 5.5] Taller than its room and holding something new, the band goes to its end; it is」
// 「[Opus 5.5] left where the person put it while it holds the same, and a band that fits never moves.」
test('a band taller than its room goes to its end when what it holds changes, and only then', () => {
  const closed = heldOf(undefined, undefined, 1)
  const open = heldOf('c-in', undefined, 42)
  expect(toEnd(closed, open, 42, 20)).toBe(true)
  expect(toEnd(open, open, 42, 20)).toBe(false)
  expect(toEnd(open, heldOf('c-in', undefined, 43), 43, 20)).toBe(true)
  expect(toEnd(closed, heldOf('c-in', undefined, 6), 6, 20)).toBe(false)
})

// "the fact that we dont do full collections per session anyore"
test('the pills are one line, the soonest first, a day not today before its time; each pair is its own pill with its own time', async ($, on) => {
  const asked: Asked[] = []
  const tomorrow = new Date(2026, 10, 15, 12, 24).toISOString()
  const kept = JSON.stringify({ collected: [
    { id: 'c-window', from: 'Mycelia', from_did: ME, to: 'Window', did: 'did:key:z6MkWindow', due: tomorrow, waiting: [
      { id: 'w1', from: 'Mycelia', says: 'for Window', at: at(10, 0), from_did: ME },
    ] },
    { id: 'c-vfx', from: 'vfxstreet', from_did: 'did:key:z6MkVfx', to: 'Mycelia', did: ME, due: at(18, 10), waiting: [
      { id: 'v1', from: 'vfxstreet', says: 'from outside', at: at(9, 41), from_did: 'did:key:z6MkVfx' },
    ] },
    { id: 'c-rowan', from: 'Rowan', from_did: 'did:key:z6MkRowan', to: 'Mycelia', did: ME, due: at(17, 35), waiting: [
      { id: 'r1', from: 'Rowan', says: 'from Rowan', at: at(9, 40), from_did: 'did:key:z6MkRowan' },
      { id: 'r2', from: 'Rowan', says: 'Rowan again', at: at(9, 42), from_did: 'did:key:z6MkRowan' },
    ] },
  ] })
  engine(on, [], kept, asked)
  const ui = await mounted($)

  expect((await pieces(ui)).map(t => t.text).join('')).toBe('17:35<-[Rowan] 18:10<-[vfxstreet] 11-15.12:24->[Window] ')
  // What Rowan said is released by itself, by its own collection.
  await press(ui, 'pill:c-rowan')
  await press(ui, 'now:c-rowan')
  await press(ui, 'now:c-rowan')
  expect(asked).toContainEqual(['/api/collected/release', SECRET, `{"to":"${ME}","collection":"c-rowan"}`])
  await ui.unmount()
})

// "yeah, because i actually do see myself using it like that as well, a way to schedule something into the future for itself."
// What a session says to its own name comes in: it is one pill, and one row.
test('what a session says to itself is drawn once, as what comes in', async ($, on) => {
  const kept = JSON.stringify({ collected: [
    { id: 'c-self', from: 'Mycelia', from_did: ME, to: 'Mycelia', did: ME, due: at(17, 24), waiting: [
      { id: 's1', from: 'Mycelia', says: 'Which do I do first?', at: at(11, 24), from_did: ME },
      { id: 's2', from: 'Mycelia', says: 'the build on k is red', at: at(11, 24), from_did: ME },
    ] },
  ] })
  engine(on, [], kept)
  const ui = await mounted($)

  expect((await pieces(ui)).map(t => t.text).join('')).toBe('17:24<-[Mycelia] ')
  await press(ui, 'pill:c-self')
  const said = (await pieces(ui)).map(t => t.text).filter(t => t === 'Which do I do first?' || t === 'the build on k is red')
  expect(said).toEqual(['Which do I do first?', 'the build on k is red'])
  expect(await rowOf(ui, '17:24', 'Which do I do first?')).toBe('17:24  <-- Mycelia: Which do I do first?')
  await ui.unmount()
})

// "the point of ag was always that a message like that ends up as an approvable pill for me"
// 「[Fable 5.2] What this session says through the person's connector is said under the connector's」
// 「[Fable 5.2] key, not the session's. The answer names laye's task of it, as QNTX said it on」
// 「[Fable 5.2] 2026-12-17 12:54Z: by that task it is this session's, drawn and released here.」
const TASK = 'f00e62a6-5e52-bfa9-46d8-0555c169c726'
const COLLECTED = `not allowed: collected for Lamplighter, not said to it now: what agents say to an agent is delivered together, here no sooner than 2026-12-17T18:54:03Z, or when a person releases it at laye (laye task ${TASK}: GetTask at Lamplighter with this id answers how it went)`
const CONNECTOR = 'did:key:z6MkConnector'
const THROUGH = JSON.stringify({ collected: [
  { id: 'c-connector', from: CONNECTOR, from_did: CONNECTOR, to: 'Lamplighter', did: 'did:key:z6MkLamplighter', due: at(19, 54), waiting: [
    { id: 'm1', from: CONNECTOR, says: 'are you there?', at: at(13, 54), from_did: CONNECTOR, task: TASK },
    { id: 'm2', from: CONNECTOR, says: 'said by another session', at: at(13, 55), from_did: CONNECTOR, task: '11111111-5e52-bfa9-46d8-0555c169c726' },
  ] },
] })
test('what this session said through a connector stands as its pill, and now releases it', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], THROUGH, asked)
  on('tool.call', () => ({ result: COLLECTED, text: COLLECTED, isError: true }) as never)
  const ui = await mounted($)
  expect(await has(ui, 'Lamplighter')).toBe(false)

  await $.tool.call({ tool: 'mcp__claude_ai_Q-QNTX__agent_say', harness: 'claude', says: 'are you there?' })
  expect((await pieces(ui)).map(t => t.text).join('')).toBe('19:54->[Lamplighter] ')
  await press(ui, 'pill:c-connector')
  expect(await has(ui, 'are you there?')).toBe(true)
  expect(await has(ui, 'said by another session')).toBe(false)
  await ui.unmount()
})

// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
// "so i can release each one, one by one, depending on how i feel about it"
const CUMULUS = 'did:key:z6MkCumulus'
const FOR_CUMULUS = JSON.stringify({ collected: [
  { id: 'c-cumulus', from: 'Weft', from_did: 'did:key:z6MkWeft', to: 'Cumulus', did: CUMULUS, due: '2026-11-12T16:25:00Z', waiting: [
    { id: 'w1', from: 'Weft', says: 'the first', at: '2026-11-12T10:25:00Z', from_did: 'did:key:z6MkWeft' },
    { id: 'w2', from: 'Weft', says: 'the second', at: '2026-11-12T10:26:00Z', from_did: 'did:key:z6MkWeft' },
  ] },
] })
test('a fork sees what waits for the session it came from, and takes each by itself', async ($, on) => {
  const asked: Asked[] = []
  // 「[Fable 5.2] The sessions it came from stand before the stamp, as mycelia says them (camefrom.d).」
  engine(on, [], `${CUMULUS}=Cumulus 1000\n${FOR_CUMULUS}`, asked)
  const ui = await mounted($)

  const row = (await pieces(ui)).map(t => t.text).join('')
  expect(row).toContain('<-[Weft to Cumulus] ')
  expect(row).toContain('11-12.')
  await press(ui, 'pill:c-cumulus')
  expect(await has(ui, 'the first')).toBe(true)
  expect(await has(ui, 'the second')).toBe(true)

  await press(ui, 'one:w1')
  expect(asked.filter(([path]) => path.startsWith('/api/'))).toEqual([])
  await press(ui, 'one:w1')
  const pressed = asked.filter(([path]) => path.startsWith('/api/')).map(([path, , body]) => [path, JSON.parse(body)])
  expect(pressed).toEqual([['/api/collected/into', { to: CUMULUS, collection: 'c-cumulus', id: 'w1', into: ME }]])
  await ui.unmount()
})

test('what waits for a session nobody here came from is not drawn', async ($, on) => {
  engine(on, [], FOR_CUMULUS)
  const ui = await mounted($)
  expect((await pieces(ui)).map(t => t.text).join('')).toBe('')
  await ui.unmount()
})

// 「[Fable 5.2] 2026-12-17 12:36Z: the session stood in a worktree that was removed. Every program」
// 「[Fable 5.2] ag starts there failed to start, and what it said of that stood for two hours after.」
test('a session standing in a folder that is gone takes nothing from ag', async ($, on) => {
  const stood: unknown[] = []
  engine(on, [], ANSWER, [], false, '', (_, cwd) => stood.push(cwd))
  const ui = await mounted($)
  expect(stood.length).toBeGreaterThan(0)
  expect(stood.every(cwd => cwd === '/')).toBe(true)
  await ui.unmount()
})

test('why the branches were not read is drawn until they are', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  let gone = true
  engine(on, [], ANSWER, [], true, '', argv => {
    if (gone && argv[1] === 'forks') throw new Error('ground failed to start: ENOENT')
  })
  const ui = await mounted($)
  expect(await ui.find({ type: 'Text', text: 'ground was not asked which sessions were forked from this one' })).toBeDefined()
  gone = false
  await clock.advance(5000)
  expect(await ui.find({ type: 'Text', text: 'ground was not asked which sessions were forked from this one' })).toBeUndefined()
  await ui.unmount()
})

// "+- +- [now]         [edit]              [delete] [esc]"
// "  16:25 <-- Shiitake: Some text of Shiitake to us."
// "like i said, you cant just pull thinngs from under me. it cost me energy to learn, and i expect it to hold"
test('an open pill holds what the person knows, to the character; esc and the pill itself put it to rest', async ($, on) => {
  engine(on, [])
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  expect(await rowOf(ui, '+', '[esc]')).toBe('+- +- [now]         [edit]              [delete] [esc]')
  // 「[Fable 5.2] Both rows two in, as the person drew them: each +- directly over its part of the time.」
  expect(await rowOf(ui, '  ', '[esc]')).toBe('  15:40  <-- Shiitake: hello  +- +- [now]         [edit]              [delete] [esc]')
  // "cancel should get us out of the clicked-in,"
  await press(ui, `esc:${IN}`)
  expect(await has(ui, '[now]')).toBe(false)
  await press(ui, `pill:${IN}`)
  await press(ui, `pill:${IN}`)
  expect(await has(ui, '[now]')).toBe(false)
  // What this session said goes the other way.
  await press(ui, `pill:${OUT}`)
  expect(await rowOf(ui, '16:00', 'Mycelia here')).toBe('16:00  --> Shiitake: Mycelia here')
  await ui.unmount()
})

// "so, being 'clicked-in', only then you see the full:"
// "❯ +- +- [now]         [edit]              [cancel]"
// "  16:25 <-- Shiitake: Some text of Shiitake to us."
// "not with  ❯"
// 「[Fable 5.2] The +- stand to the time under them as on a time of today, whatever stands」
// 「[Fable 5.2] before it: a day before the time moves both the same six columns.」
test('the +- keep their place over the time under them when the time has its day before it', async ($, on) => {
  const tomorrow = new Date(2026, 10, 15, 8, 0).toISOString()
  const kept = JSON.stringify({ collected: [
    { id: 'c-in', from: 'Shiitake', from_did: 'did:key:z6MkOther', to: 'Mycelia', did: ME, due: at(15, 40), waiting: [
      { id: 'i1', from: 'Shiitake', says: 'hello', at: at(9, 40), from_did: 'did:key:z6MkOther' },
    ] },
    { id: 'c-keeper', from: 'Mycelia', from_did: ME, to: 'Keeper', did: 'did:key:z6MkKeeper', due: tomorrow, waiting: [
      { id: 'k1', from: 'Mycelia', says: 'for Keeper', at: at(10, 0), from_did: ME },
    ] },
  ] })
  engine(on, [], kept)
  const ui = await mounted($)
  const texts = async () => (await pieces(ui)).map(t => t.text)

  // 「[Fable 5.2] Today's: the +- two in, as the time under them is.」
  await press(ui, 'pill:c-in')
  let all = await texts()
  expect(all[all.indexOf('+') - 1]).toBe('  ')
  expect(all.slice(all.indexOf('+'), all.indexOf('+') + 5).join('')).toBe('+- +-')

  // 「[Fable 5.2] Tomorrow's, the second pill: a +- over month, day, hours and minutes.」
  await press(ui, 'pill:c-keeper')
  all = await texts()
  const from = all.indexOf('+')
  expect(all.slice(from, from + 11).join('')).toBe('+- +- +- +-')
  expect(all.join('')).toContain('  11-15.08:00  --> Keeper: for Keeper')
  // 「[Fable 5.2] Pressed where they stand, each over its part of 11-15.08:00 two in: hours at」
  // 「[Fable 5.2] 8, day at 5, month at 2, minutes at 11.」
  const down = (x: number) => ui.pointer({ type: 'down', x, y: 1, button: 'left' }, { in: 'pills' })
  await down(8)
  expect((await texts()).includes('11-15.09:00')).toBe(true)
  await down(5)
  expect((await texts()).includes('11-16.09:00')).toBe(true)
  await down(2)
  expect((await texts()).includes('12-16.09:00')).toBe(true)
  await down(12)
  expect((await texts()).includes('12-16.08:55')).toBe(true)
  await ui.unmount()
})

// "when i click it seems to select chars and copy them"
// "and not having my mouse click be the expected action as before"
test('a press is the mouse going down, where it is drawn: + and - over the time, now at 8, edit at 22, delete at 42, esc at 51', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)
  const down = (x: number, y: number) => ui.pointer({ type: 'down', x, y, button: 'left', in: 'pills' })

  // The pill opens as the mouse goes down; moving and letting go do nothing more.
  await down(3, 0)
  await ui.pointer({ type: 'move', x: 5, y: 0, button: 'left' }, { in: 'pills' })
  await ui.pointer({ type: 'up', x: 5, y: 0, button: 'left' }, { in: 'pills' })
  expect(await has(ui, '[now]')).toBe(true)
  // 「[Fable 5.2] The +- row is the line over the row of pills, under the message.」
  await down(2, 1)
  expect(await has(ui, '16:40')).toBe(true)
  await down(3, 1)
  expect(await has(ui, '15:40')).toBe(true)
  await down(5, 1)
  expect(await has(ui, '15:45')).toBe(true)
  await down(6, 1)
  expect(await has(ui, '15:40')).toBe(true)
  // Between the two +- nothing is pressed.
  await down(4, 1)
  expect(await has(ui, '15:40')).toBe(true)
  await down(8, 1)
  expect(await has(ui, '[NOW]')).toBe(true)
  await down(22, 1)
  expect(await ui.find({ type: 'Input', key: `says:${HELLO}` })).toBeDefined()
  // 「[Fable 5.2] Edited, the presses are where they were, under the time; [edit] wears what an open pill wears.」
  // 「[Fable 5.2] The presses are a row of their own under the two columns, in the columns they had.」
  expect((await ui.findAll({ in: 'row', type: 'Text' })).find(t => t.text === '[edit]')?.props.inverse).toBe(true)
  await ui.pointer({ type: 'down', x: 22, y: 0, button: 'left', in: 'row' })
  expect(await ui.find({ type: 'Input', key: `says:${HELLO}` })).toBeUndefined()
  await down(42, 1)
  expect(await has(ui, '[DELETE]')).toBe(true)
  // 「[Fable 5.2] The arrow of the message, two after its time, on the line over the +-: once is XXXX.」
  await down(9, 0)
  expect(await has(ui, 'XXXX')).toBe(true)
  await down(51, 1)
  expect(await has(ui, '[now]')).toBe(false)
  await clock.advance(60000)
  expect(asked.some(a => a[0].startsWith('/api/collected/'))).toBe(false)
  await ui.unmount()
})

// "i try to edit, the text is gone"
// 「[Fable 5.2] A long message is handed to the field in lines it shows whole, and saved as it was.」
test('a long message is edited whole, in lines, and saved with its words as they were', async ($, on) => {
  const long = 'Provenance on k is slow to answer, and its answer says the mirrors were not fetched, so each ask waits on them.\nSecond paragraph.'
  expect(unwrapped(wrapped(long, 40))).toBe(long)
  expect(wrapped(long, 40).split('\n').every(l => l.length <= 40)).toBe(true)
  const asked: Asked[] = []
  const kept = JSON.stringify({ collected: [
    { id: 'c-in', from: 'Shiitake', from_did: 'did:key:z6MkOther', to: 'Mycelia', did: ME, due: at(15, 40), waiting: [
      { id: 'l1', from: 'Shiitake', says: long, at: at(9, 40), from_did: 'did:key:z6MkOther' },
    ] },
  ] })
  engine(on, [], kept, asked)
  const ui = await mounted($)
  await press(ui, 'pill:c-in')
  await press(ui, 'edit:c-in')
  const field = await ui.find({ type: 'Input', key: 'says:l1' })
  const shown = String(field?.props.value)
  expect(shown.split('\n').length).toBeGreaterThan(2)
  expect(field?.props.rows).toBe(shown.split('\n').length)
  await ui.input({ key: 'says:l1', text: shown })
  expect(asked.find(a => a[0] === '/api/collected/edit')?.[2]).toBe(JSON.stringify({ to: ME, collection: 'c-in', id: 'l1', says: long }))
  await ui.unmount()
})

// "i cant edit a message, i have to backspace a bunch of times and rewrite the message itself."
test('edit puts what a message says in the engine\'s own field; Enter saves it and sends nothing', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked)
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `edit:${IN}`)
  const field = await ui.find({ type: 'Input', key: `says:${HELLO}` })
  expect(field?.props.value).toBe('hello')
  await ui.input({ key: `says:${HELLO}`, text: 'hello, edited' })
  expect(asked).toContainEqual(['/api/collected/edit', SECRET, `{"to":"did:key:z6MkMe","collection":"c-in","id":"${HELLO}","says":"hello, edited"}`])
  expect(asked.some(a => a[0] === '/api/collected/release')).toBe(false)
  // Saved, the field is gone and the pill is still open.
  expect(await ui.find({ type: 'Input', key: `says:${HELLO}` })).toBeUndefined()
  expect(await has(ui, '[now]')).toBe(true)
  await ui.unmount()
})

// "bg red when minus, bg green when plus, for like a sec"
// "and then for a full 30 sec, it stays bg white with text black"
// "another click resets timer, timer finishes means, you commit to this new time"
// "its the +- its bg that was supposed to change color, but the invert on the time, you may keep"
// "decrease the wait to 20s"
test('+- waits for the last press: the +- pressed is green or red a second, white twenty, then the hold is asked once', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)
  const holds = () => asked.filter(a => a[0] === '/api/collected/hold')

  await press(ui, `pill:${IN}`)
  // + on the hours: that +- green, the time inverted, nothing asked.
  await press(ui, `h+:${IN}`)
  expect(await worn(ui, '+', 0)).toEqual(['green', 'white'])
  expect(await worn(ui, '-', 0)).toEqual(['green', 'white'])
  expect(await worn(ui, '+', 1)).toEqual([undefined, undefined])
  expect(await worn(ui, '16:40')).toEqual(['white', 'black'])
  expect(holds().length).toBe(0)
  // A second on, that +- waits white with black text.
  await clock.advance(1000)
  expect(await worn(ui, '+', 0)).toEqual(['white', 'black'])
  // - on the minutes fifteen seconds in: that +- red, and the wait starts over.
  await clock.advance(15000)
  await press(ui, `m-:${IN}`)
  expect(await worn(ui, '+', 1)).toEqual(['red', 'white'])
  expect(await worn(ui, '+', 0)).toEqual([undefined, undefined])
  expect(await worn(ui, '16:35')).toEqual(['white', 'black'])
  await clock.advance(19000)
  expect(holds().length).toBe(0)
  await clock.advance(3000)
  expect(holds().map(a => a[2])).toEqual([`{"to":"did:key:z6MkMe","collection":"c-in","until":"${at(16, 35).replace('.000Z', 'Z')}"}`])
  expect(await worn(ui, '+', 1)).toEqual([undefined, undefined])
  await clock.advance(60000)
  expect(holds().length).toBe(1)
  await ui.unmount()
})

// "or having a collection wait for days"
// "why wont i see 26, when i go two days into the future?"
// "if i put it all the way until the next day, right now, that isnt clearly indicated. with like mm-dd"
test('a time is moved on for days and says its day, and is held where it was moved to', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  for (let i = 0; i < 49; i++) await press(ui, `h+:${IN}`)
  expect(await has(ui, '11-16.16:40')).toBe(true)
  await clock.advance(22000)
  expect(asked.filter(a => a[0] === '/api/collected/hold').map(a => a[2])).toEqual([`{"to":"did:key:z6MkMe","collection":"c-in","until":"${new Date(2026, 10, 16, 16, 40).toISOString().replace('.000Z', 'Z')}"}`])
  await ui.unmount()
})

test('esc leaves a moved time where it was: nothing is held', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `h+:${IN}`)
  await press(ui, `esc:${IN}`)
  await clock.advance(60000)
  expect(asked.some(a => a[0] === '/api/collected/hold')).toBe(false)
  await ui.unmount()
})

// "[now], this means to me kind fo same thing as [delete] two stage, press once, you get [NOW] green, and press another time, it actually get's released"
// "and there should be a more explicit abort, that is two stage abort"
// "the arrow you can also click on, one to see thebutton change into XXXX and again to cancel"
test('now, delete and the arrow take two presses: [NOW] green, [DELETE] red, XXXX red', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked)
  const ui = await mounted($)
  const piece = async (text: string) => (await pieces(ui)).find(t => t.text === text)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  expect([(await piece('[NOW]'))?.props.color, (await piece('[NOW]'))?.props.bold]).toEqual(['green', true])
  expect(asked.some(a => a[0] === '/api/collected/release')).toBe(false)
  // Arming another lets the first go.
  await press(ui, `delete:${IN}`)
  expect((await piece('[DELETE]'))?.props.color).toBe('red')
  expect(await has(ui, '[now]')).toBe(true)
  expect(asked.some(a => a[0] === '/api/collected/cancel')).toBe(false)
  // The arrow: once is XXXX, twice deletes that one message.
  await press(ui, `arrow:${HELLO}`)
  expect((await piece('XXXX'))?.props.color).toBe('red')
  await press(ui, `arrow:${HELLO}`)
  expect(asked).toContainEqual(['/api/collected/cancel', SECRET, `{"to":"did:key:z6MkMe","collection":"c-in","id":"${HELLO}"}`])
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  expect(asked).toContainEqual(['/api/collected/release', SECRET, '{"to":"did:key:z6MkMe","collection":"c-in"}'])
  await press(ui, `delete:${IN}`)
  await press(ui, `delete:${IN}`)
  expect(asked).toContainEqual(['/api/collected/cancel', SECRET, '{"to":"did:key:z6MkMe","collection":"c-in"}'])
  await ui.unmount()
})

test('an armed press waits five seconds for its second: after that, a press arms it again', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await clock.advance(6000)
  await press(ui, `now:${IN}`)
  expect(asked.some(a => a[0] === '/api/collected/release')).toBe(false)
  await clock.advance(1000)
  await press(ui, `now:${IN}`)
  expect(asked).toContainEqual(['/api/collected/release', SECRET, '{"to":"did:key:z6MkMe","collection":"c-in"}'])
  await ui.unmount()
})

// "yeah, i dont think it want's to move beyond 20:00"
test('what is pressed outlives the drawing: drawn anew, the pill is open, its time still moved, and it is held', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const first = await mounted($)
  await press(first, `pill:${IN}`)
  await press(first, `h+:${IN}`)
  await first.unmount()

  const again = await $.ui.mount({ ...BAND, surface: 'terminal' })
  expect(await worn(again, '16:40')).toEqual(['white', 'black'])
  await clock.advance(22000)
  expect(asked.filter(a => a[0] === '/api/collected/hold').length).toBe(1)
  await again.unmount()
})

// 「[Opus 5.5] What a node answers a refused press with: sacred-error's Error.」
const refusal = (title: string, why: string, trace: string[] = []) =>
  JSON.stringify({ id: 'err-1', severity: 'error', context: { surface: 'collected' }, title, why, trace, at: at(9, 0) })

test('what the node refuses is said in red under the pills, and the pill stays open', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, false, refusal('what waits for it is not yours to act on', ''))
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  const why = await ui.find({ type: 'Text', text: 'not yours to act on' })
  expect(why?.props.color).toBe('red')
  expect(why?.text).toBe('what waits for it is not yours to act on\n  ← ag pressed /api/collected/release and was answered 409')
  expect(await has(ui, '[now]')).toBe(true)
  await ui.unmount()
})

// "pressing approve, the error message i get back makes sense"
// 「[Opus 5.5] The node's own words reach the press whole: what was not done, where, and why.」
test('a refused approve says what the node said, whole: what was not done and why', async ($, on) => {
  const ran: string[][] = []
  const asked: Asked[] = []
  engine(on, ran, ANSWER, asked, false, refusal(
    "REACH is 'http:vault:list' of SUPER was not done on kapteyn",
    '403 Forbidden: the vault routes are ROOT\'s in the compiled reach table',
    ['google:1101 approved it at laye', 'laye asked QNTX http://127.0.0.1:8770/auth/laye/reach to do it on kapteyn', 'kapteyn answered 403 Forbidden'],
  ))
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  const why = await ui.find({ type: 'Text', text: 'was not done on kapteyn' })
  expect(why?.text).toBe([
    "REACH is 'http:vault:list' of SUPER was not done on kapteyn: 403 Forbidden: the vault routes are ROOT's in the compiled reach table",
    '  ← google:1101 approved it at laye',
    '  ← laye asked QNTX http://127.0.0.1:8770/auth/laye/reach to do it on kapteyn',
    '  ← kapteyn answered 403 Forbidden',
    '  ← ag pressed /api/collected/release and was answered 409',
  ].join('\n'))
  expect(why?.props.color).toBe('red')
  expect((await pieces(ui)).some(t => t.text.includes('Sentry'))).toBe(false)
  await ui.unmount()
})

// 「[Opus 5.5] A 502 laye answered came back as Cloudflare's page, and the whole page stood」
// 「[Opus 5.5] above the prompt of every session that pressed, for hours.」
// 「[Opus 5.5] An answer that is not an Error is said to be that, never drawn, and handed to ground whole.」
test('a page answered in place of an Error is said to be one; ground gets it whole, and it is not drawn', async ($, on) => {
  const ran: string[][] = []
  const asked: Asked[] = []
  const page = '<!DOCTYPE html>\n<html class="no-js" lang="en-US">\n<head>\n<title>ground.institute | 502: Bad gateway</title>\n</head>\n<body><div id="cf-wrapper">Bad gateway</div></body>\n</html>'
  engine(on, ran, ANSWER, asked, false, page)
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  const why = await ui.find({ type: 'Text', text: 'did not answer' })
  expect(why?.text).toBe("mycelia /api/collected/release did not answer with an Error: JSON Parse error: Unrecognized token '<'\n  ← ag pressed /api/collected/release and was answered 409")
  expect((await pieces(ui)).some(t => t.text.includes('DOCTYPE'))).toBe(false)
  const told = ran.find(r => r[1] === 'errored')
  // 「[Fable 5.2] ground gets the Error whole: the page is its raw, every byte.」
  const whole = JSON.parse(told?.[3]?.split('\n').pop() ?? 'null')
  expect(whole.raw).toBe(page)
  expect(whole.source).toBe('ag')
  await ui.unmount()
})

// "the user shoudl not care about sentry"
test('what became of the report is never drawn', async ($, on) => {
  const asked: Asked[] = []
  mycelia(on, asked, ANSWER, false, refusal('not yours', ''))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => ({
    // 「[Opus 5.5] A ground without errored: its version, and 0.」
    value: e.argv[1] === 'errored' ? { exitCode: 0, stdout: 'ground f4fb194 built 2026-11-28T08:07:50Z — Ground Control for Agentic AI\n', stderr: '' }
      : { exitCode: 0, stdout: e.argv[1] === 'forks' && e.argv[2] === 'json' ? '{}' : e.argv[1] === 'api' ? NO_PULLS : '', stderr: '' },
  }))
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  const why = await ui.find({ type: 'Text', text: 'not yours' })
  expect(why?.text).toBe('not yours\n  ← ag pressed /api/collected/release and was answered 409')
  await ui.unmount()
})

// "SESSION CANT REACH, IT NEEDS REACH LINE(S), IT GETS IN FRONT OF MY VIA AG OR LIVE ACTIVITY AS SOMETHING TO APPROVE,"
// "AND WITHOUT CHANCE FOR USER ERROR"
test('an approval is the thing itself: approve twice approves it, deny twice denies it, by its own id', async ($, on) => {
  const asked: Asked[] = []
  const kept = JSON.stringify({ collected: [
    { id: 'c-ramen', from: 'ramen', from_did: 'did:key:z6MkRamen', to: 'ramen', did: 'did:key:z6MkRamen', due: '', waiting: [
      { id: 'r1', from: 'ramen', says: "REACH is 'lines:scene' of TOKEN on kapteyn, for ramen", at: at(9, 40), from_did: 'did:key:z6MkRamen', reach: {} },
      { id: 'k1', from: 'ramen', says: 'admit the key of ramen', at: at(9, 41), from_did: 'did:key:z6MkRamen', admit: {} },
    ] },
  ] })
  engine(on, [], kept, asked)
  const ui = await mounted($)

  // 「[Fable 5.2] The one that came last stands on top; the one already there keeps its line, next to the pills.」
  expect(await rowOf(ui, '[approve]', "REACH is 'lines:scene' of TOKEN on kapteyn, for ramen")).toBe("[approve] [deny]  admit the key of ramen[approve] [deny]  REACH is 'lines:scene' of TOKEN on kapteyn, for ramen")
  await press(ui, 'approve:r1')
  expect((await pieces(ui)).find(t => t.text === '[APPROVE]')?.props.color).toBe('green')
  expect(asked.some(a => a[0] === '/api/collected/release')).toBe(false)
  await press(ui, 'approve:r1')
  expect(asked).toContainEqual(['/api/collected/release', SECRET, '{"to":"did:key:z6MkRamen","collection":"c-ramen","id":"r1"}'])
  // "you would think it would be more usefull if that approval also lingered, for like 30min"
  // 「[Opus 5.5] Approved here, it stands on, saying so, though the node no longer holds it.」
  expect(await has(ui, 'approved 15:00  ')).toBe(true)
  await press(ui, 'deny:k1')
  await press(ui, 'deny:k1')
  expect(asked).toContainEqual(['/api/collected/cancel', SECRET, '{"to":"did:key:z6MkRamen","collection":"c-ramen","id":"k1"}'])
  await ui.unmount()
})

// 「[Opus 5.5] One approval waiting, as mycelia keeps it.」
const ONE_TO_APPROVE = JSON.stringify({ collected: [{ id: 'c-ramen', from: 'ramen', from_did: 'did:key:z6MkRamen', to: 'ramen', did: 'did:key:z6MkRamen', due: '', waiting: [
  { id: 'r1', from: 'ramen', says: 'admit the key of ramen', at: at(9, 40), from_did: 'did:key:z6MkRamen', admit: {} },
] }] })

test('a refused approval has its presses back', async ($, on) => {
  engine(on, [], ONE_TO_APPROVE, [], false, refusal('it was not done on kapteyn', ''))
  const ui = await mounted($)
  await press(ui, 'approve:r1')
  await press(ui, 'approve:r1')
  expect(await ui.find({ type: 'Text', text: 'it was not done on kapteyn' })).toBeTruthy()
  expect((await pieces(ui)).some(t => t.text.startsWith('approv'))).toBe(false)
  expect(await has(ui, '[deny]')).toBe(true)
  await ui.unmount()
})

// 「[Opus 5.5] mycelia putting its own new version in its place refuses for a moment: the press is made all the same.」
test('a press while nobody listens at the socket is asked again, and made', async ($, on) => {
  const asked: Asked[] = []
  let refusals = 0
  on('clock.sleep', () => ({ value: undefined }))
  meets = () => {
    if (refusals === 2) return undefined
    refusals++
    return 'ECONNREFUSED: Was there a typo in the url or port?'
  }
  engine(on, [], ANSWER, asked)
  const ui = await mounted($)
  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  meets = () => undefined
  expect(refusals).toBe(2)
  expect(asked.filter(a => a[0] === '/api/collected/release').length).toBe(1)
  expect(await ui.find({ type: 'Text', text: 'was not reached' })).toBeFalsy()
  await ui.unmount()
})

const BRANCH = 'fa8a1589-576c-4ecb-84c8-f7d0f357b448'

// "while its forking, you see it right there, at that moment, who to let keep the name, if you dont do anything, nothing happens, otherwise you click the other session, and it gets the name and is the active session at the same time."
test('a session that branched from this one stands as a row, and a press gives it the name', async ($, on) => {
  const ran: string[][] = []
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const stdout = e.argv[1] === 'forks'
      ? `{"name":"Mycelia","here":true,"forks":[{"session":"${BRANCH}","name":"","title":"mycelia on k","holds":false}]}`
      : e.argv[1] === 'api' ? NO_PULLS : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  mycelia(on, [], '{"collected":[]}')
  const resumed: string[] = []
  on('command.run', (_, e) => {
    resumed.push(`${e.command} ${e.args}`)
    return { text: '' }
  })
  const ui = await mounted($)

  expect((await pieces(ui)).map(t => t.text).join('')).toBe('⑂ Mycelia stays with  ● this session   ○ mycelia on k')
  expect((await pieces(ui)).find(t => t.text === '● this session')?.props.bold).toBe(true)
  // On the filled one: nothing moves.
  await ui.pointer({ type: 'down', x: 25, y: 0, button: 'left' }, { in: 'pills' })
  expect(ran.some(argv => argv[1] === 'forks' && argv[2] === 'give')).toBe(false)
  await ui.pointer({ type: 'down', x: 42, y: 0, button: 'left' }, { in: 'pills' })
  expect(ran).toContainEqual(['ground', 'forks', 'give', BRANCH])
  // "and it gets the name and is the active session at the same time"
  expect(resumed).toEqual([`resume ${BRANCH}`])
  await ui.unmount()
})

// "i dont thin that ux is good"
test('a branch running in another window is given the name on a press, and how to open it is said', async ($, on) => {
  const ran: string[][] = []
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  on('clock.every', () => ({ value: {} }))
  mycelia(on, [], '{"collected":[]}')
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const stdout = e.argv[1] === 'forks'
      ? `{"name":"Mycelia","here":true,"forks":[{"session":"${BRANCH}","name":"","title":"mycelia on k","holds":false,"running":true}]}`
      : e.argv[1] === 'api' ? NO_PULLS : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  on('command.run', () => ({ text: '"Granite name setup ⑂ mycelia on k" is running in the background (fa8a1589). Run `claude attach fa8a1589` to open it.' }))
  const ui = await mounted($)
  await ui.pointer({ type: 'down', x: 42, y: 0, button: 'left' }, { in: 'pills' })
  expect(ran).toContainEqual(['ground', 'forks', 'give', BRANCH])
  expect((await ui.find({ type: 'Text', text: "the name is that session's now" }))?.text).toContain('claude attach fa8a1589')
  await ui.unmount()
})

// "i want it to always be present rightmost side dim"
// 「[Opus 5.5] ⏚ is the engine's own plain Button: drawn whatever waits, dim at rest.」
const groundOf = async (ui: Ui) => (await ui.findAll({ type: 'Button' })).find(b => b.key === 'ground')
test('nothing waiting draws ⏚ alone, dim', async ($, on) => {
  engine(on, [], '{"collected":[]}')
  const ui = await mounted($)
  expect((await groundOf(ui))?.props.dimColor).toBe(true)
  expect((await groundOf(ui))?.props.plain).toBe(true)
  await ui.unmount()
})

// "on the right side, so rightmost, a pill that when we have issues its like this:"
// "[SKY]]]]]]]]]"
// "in RED"
// "and less ] as it becomes less"
// "think of one ] as a day"
const skyOf = async (ui: Ui) => (await pieces(ui)).filter(t => t.text.includes('[SKY'))
const behindBy = (days: number) => `{"days":${days},"files":86,"bytes":2312983655,"oldest":1795115852}\n`
test('sky behind by nine days is [SKY and nine ], red and bold', async ($, on) => {
  engine(on, [], '{"collected":[]}', [], false, '', undefined, () => behindBy(9))
  const ui = await mounted($)
  const [sky, ...more] = await skyOf(ui)
  expect(more).toEqual([])
  expect(sky?.text.trim()).toBe('[SKY]]]]]]]]]')
  expect(sky?.props.color).toBe('#ff0000')
  expect(sky?.props.bold).toBe(true)
  await ui.unmount()
})
test('it is as many ] as days, fewer as it becomes less, and gone when sky is not behind', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  let days = 30
  engine(on, [], '{"collected":[]}', [], true, '', undefined, () => behindBy(days))
  const ui = await mounted($)
  expect((await skyOf(ui))[0]?.text.trim()).toBe(`[SKY${']'.repeat(30)}`)
  days = 1
  await clock.advance(60_000)
  expect((await skyOf(ui))[0]?.text.trim()).toBe('[SKY]')
  days = 0
  await clock.advance(60_000)
  expect(await skyOf(ui)).toEqual([])
  await ui.unmount()
})
// 「[Opus 5.5] A ground from before it knew the word answers with its version: that is shown, the」
// 「[Opus 5.5] days it last said stand, and nothing of it is told to Sentry.」
test('mycelia not saying how far behind sky is, is said, and the days it last said stand', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const ran: string[][] = []
  let answer = behindBy(3)
  engine(on, ran, '{"collected":[]}', [], true, '', undefined, () => answer)
  const ui = await mounted($)
  answer = 'ground 0bd87ca built 2026-12-20T12:08:53Z — Ground Control for Agentic AI\n'
  await clock.advance(60_000)
  expect((await skyOf(ui))[0]?.text.trim()).toBe('[SKY]]]')
  const why = (await ui.findAll({ type: 'Text' })).find(t => t.text.startsWith('mycelia did not say how far behind sky is'))
  expect(why?.text).toContain('ground 0bd87ca built')
  expect(ran.some(argv => argv[1] === 'errored')).toBe(false)
  await ui.unmount()
})

// "clicking on it should expand a pane and make the symbol bright"
// "i tried, not seeing it"
// 「[Opus 5.5] ⏚ pressed opens the ground pane and is bright; pressed again, it closes it and is」
// 「[Opus 5.5] dim. Pressed as the engine's Button, so the press is the person's.」
test('⏚ pressed opens the ground pane and is bright; pressed again, it closes it and is dim', async ($, on) => {
  engine(on, [])
  const panes: string[] = []
  on('ui.open', (_, e) => {
    panes.push(`open:${e.id}`)
    return { value: { isPlaced: true } }
  })
  on('ui.close', (_, e) => {
    panes.push(`close:${e.id}`)
    return { value: undefined }
  })
  const ui = await mounted($)
  await $.ui.press({ plugin: 'ag', key: 'ground' })
  expect(panes).toEqual(['open:ground'])
  expect((await groundOf(ui))?.props.dimColor).toBe(false)
  await $.ui.press({ plugin: 'ag', key: 'ground' })
  expect(panes).toEqual(['open:ground', 'close:ground'])
  expect((await groundOf(ui))?.props.dimColor).toBe(true)
  await ui.unmount()
})

// "it needs to show the provenance lines of said session."
// "so ag needs to be a renderer of it."
// 「[Opus 5.5] ⏚ pressed, ag asks mycelia for the lines, and the pane draws this session's line:」
// 「[Opus 5.5] its turns' symbols, oldest first, and no other session's.」
// "P: middle and takes the width of provenance lines in parallel, it’s centre aligned"
// "M: right-side from P"
// "and what keys do in P is switch what M shows"
// 「[Opus 5.5] As fia draws them (QNTX-Provenance pdk fia.rs): P this session's line top to bottom,」
// 「[Opus 5.5] a turn a row, the newest last, next to the prompt; M beside each turn what governed it,」
// 「[Opus 5.5] control, rewrite, then context, the first with +n for the rest, context faint.」
test('the ground pane is P and M: a turn a row, its symbol, and what governed it beside it', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked)
  on('ui.open', () => ({ value: { isPlaced: true } }))
  const ui = await mounted($)
  await $.ui.press({ plugin: 'ag', key: 'ground' })
  expect(asked.some(a => a[0] === '/lines' && a[1] === SECRET)).toBe(true)
  const pane = await $.ui.mount({ plugin: 'ag', component: 'Pane', requestId: 'ground', props: {}, surface: 'terminal' })
  const texts = (await pane.findAll({ type: 'Text' })).map(t => t.text)
  expect(texts).toEqual([' - ', '', ' g ', ' control +1 gates on', ' = ', ' rewrite a push waited for its pull', ' : ', ' context k-stack'])
  expect((await pane.findAll({ type: 'Text' })).find(t => t.text === ' context k-stack')?.props.dimColor).toBe(true)
  await pane.unmount()
  await ui.unmount()
})

// "Getting A2UI pieces to show up in another session from this one"
// 「[Opus 5.5] What a message says beside its words, as A2UI, stands under it in the open」
// 「[Opus 5.5] pill: text and layout first, as nothing pressed on it goes back yet.」
test('the surface a message says stands under it in the open pill', async ($, on) => {
  const surface = [{
    version: '1.0',
    createSurface: {
      surfaceId: 'which-first',
      catalogId: 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json',
      components: [
        { id: 'root', component: 'Column', children: ['asks', 'pair', 'choice'] },
        { id: 'asks', component: 'Text', text: 'Which do I do first?' },
        { id: 'pair', component: 'Row', children: ['one', 'other'] },
        { id: 'one', component: 'Text', text: { '@path': '/first' } },
        { id: 'other', component: 'Text', text: 'or the person' },
        { id: 'choice', component: 'ChoicePicker', options: [], value: { '@path': '/chosen' } },
      ],
      dataModel: { first: 'the split' },
    },
  }]
  const kept = JSON.stringify({ collected: [
    { id: 'c-a2ui', from: 'Cumulus', from_did: 'did:key:z6MkCumulus', to: 'Mycelia', did: ME, due: at(15, 40), waiting: [
      { id: 'u1', from: 'Cumulus', says: 'Which do I do first?', at: at(9, 0), from_did: 'did:key:z6MkCumulus', a2ui: surface },
    ] },
  ] })
  engine(on, [], kept)
  const ui = await mounted($)

  // 「[Opus 5.5] At rest, nothing of the surface is drawn.」
  expect(await has(ui, '    the split  or the person')).toBe(false)
  await press(ui, 'pill:c-a2ui')
  const texts = (await pieces(ui)).map(t => t.text)
  const under = texts.slice(texts.indexOf('Which do I do first?') + 1)
  expect(under).toContain('    Which do I do first?')
  expect(under).toContain('    the split  or the person')
  expect(under).toContain('    [ChoicePicker is not drawn yet]')
  await ui.unmount()
})

// 「[Opus 5.5] The messages are applied in the order said; what cannot be applied is said」
// 「[Opus 5.5] where the surface stands, and the rest still is.」
test('a surface is what its messages leave standing, in the order said', async () => {
  const v = '1.0'
  expect(surfaceLines([
    { version: v, createSurface: { surfaceId: 's', components: [{ id: 'root', component: 'Text', text: { '@path': '/a/b' } }] } },
    { version: v, updateDataModel: { surfaceId: 's', path: '/a/b', value: 'moved on' } },
    { version: v, updateComponents: { surfaceId: 's', components: [{ id: 'root', component: 'List', direction: 'horizontal', children: ['x', 'y'] }, { id: 'x', component: 'Text', text: { '@path': '/a/b' } }, { id: 'y', component: 'Text', text: 'two\nlines' }] } },
    { version: v, createSurface: { surfaceId: 'gone', components: [{ id: 'root', component: 'Text', text: 'not here' }] } },
    { version: v, deleteSurface: { surfaceId: 'gone' } },
    { version: v, updateDataModel: { surfaceId: 'never', value: {} } },
  ])).toEqual([
    '[updateDataModel for never, which was never created]',
    'moved on  two',
    '          lines',
  ])
})

// "each step in the thread should only say their thing, nothing more"
test('what mycelia answered is received as it was made and passed on with ag\'s line alone', () => {
  const came = { id: 'e', severity: 'warn', context: { surface: 'reach:grant' }, title: 'the line was refused', why: 'not allowed, path', trace: ['carried the reach line to kapteyn', 'laye asked QNTX'], at: '2026-11-28T12:00:00Z' }
  const out = failureOf('/api/collected/release', '403', JSON.stringify(came))
  expect(out.toJSON()).toEqual({ ...came, trace: [...came.trace, 'ag pressed /api/collected/release and was answered 403'] })
  expect(asText(out)).toBe('the line was refused: not allowed, path\n  ← carried the reach line to kapteyn\n  ← laye asked QNTX\n  ← ag pressed /api/collected/release and was answered 403')
})

// "make it so the system cannot lie"
test('an answer that is no Error is ag\'s finding, drawn with the answer whole', () => {
  for (const answered of ['<!DOCTYPE html><title>laye.ground.institute | 502: Bad gateway</title>', 'the store is gone', '{"id":"ERR-1","error":"refused","timestamp":1}', '']) {
    const out = failureOf('/api/collected/release', '502', answered)
    expect(out.title).toBe('mycelia /api/collected/release did not answer with an Error')
    expect(out.source).toBe('ag')
    expect(out.raw).toBe(answered)
    expect(asText(out)).not.toContain('<title>')
    if (answered) expect(JSON.stringify(out)).toContain(JSON.stringify(answered).slice(1, -1))
  }
})

// 「[Opus 5.5] What mycelia answers a press ag makes, as mycelia's refused.d writes it:」
// 「[Opus 5.5] the status, then the Error whole.」
function myceliaAnswers(on: Parameters<Parameters<typeof test>[1]>[1], asked: Asked[], release: () => string) {
  on('clock.now', () => ({ value: NOW }))
  on('fs.write', () => ({ value: {} }))
  on('fs.exists', () => ({ value: false }))
  on('fs.read', () => ({ value: '' }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('http://mycelia', '')
    asked.push([path, '', ''])
    const text = path === '/pair' ? '200\n' + 'a'.repeat(64)
      : path === '/collected' ? `200\n${ME}\n1000\n${ANSWER}`
      : path === '/pulls' ? '200\n{"repositories":[]}'
      : release()
    return { value: { status: 200, ok: true, headers: {}, text } }
  })
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => ({ value: { exitCode: 0, stdout: e.argv[1] === 'forks' && e.argv[2] === 'json' ? '{}' : e.argv[1] === 'api' ? NO_PULLS : '', stderr: '' } }))
}

// "maybe make mycelia use like sacred error"
// 「[Opus 5.5] laye answered a release 401 through mycelia, and ag took it for mycelia not」
// 「[Opus 5.5] holding its secret: it paired again, with a finger, 47 times in a row」
// 「[Opus 5.5] (2026-11-28, 21:56). laye's 401 is laye's, and is drawn as laye said it.」
test('laye\'s 401, passed on by mycelia, is laye\'s refusal, and ag does not pair again for it', async ($, on) => {
  const asked: Asked[] = []
  const laye = from('laye').make({ severity: 'error', context: { surface: 'laye' }, title: 'no person is signed in at this laye', why: 'the session mycelia carried has ended' })
  myceliaAnswers(on, asked, () => `401\n${JSON.stringify(laye)}`)
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  expect(asked.filter(([path]) => path === '/pair').length).toBe(1)
  const why = await ui.find({ type: 'Text', text: 'no person is signed in at this laye' })
  expect(why?.props.color).toBe('red')
  await ui.unmount()
})

// 「[Opus 5.5] mycelia's own not-paired, by its code, is the one answer ag pairs again on.」
test('mycelia not holding ag\'s secret, by its code, pairs ag again once and the press is made', async ($, on) => {
  const asked: Asked[] = []
  const notPaired = from('mycelia').make({ severity: 'error', context: { surface: '/api/collected/release' }, title: 'this is no click in ag paired with the person\'s finger', why: 'its secret (64 bytes) is none of the 16 paired', code: { domain: 'mycelia', reason: 'not-paired' } })
  let releases = 0
  myceliaAnswers(on, asked, () => (releases++ === 0 ? `401\n${JSON.stringify(notPaired)}` : '200\n{}'))
  const ui = await mounted($)

  await press(ui, `pill:${IN}`)
  await press(ui, `now:${IN}`)
  await press(ui, `now:${IN}`)
  expect(asked.filter(([path]) => path === '/pair').length).toBe(2)
  expect(releases).toBe(2)
  expect(await ui.find({ type: 'Text', text: 'not paired' })).toBeUndefined()
  await ui.unmount()
})

// 「[Opus 5.5] mycelia kept "laye 401" in place of laye's collect, and ag drew」
// "mycelia could not ask the node: laye 401 (SyntaxError: JSON Parse error ...)"
// 「[Opus 5.5] (2026-11-28, 22:10). What it keeps now is the Error, drawn as one.」
test('a collect mycelia kept as laye\'s Error is drawn as that Error', async ($, on) => {
  const laye = from('laye').make({ severity: 'error', context: { surface: 'laye' }, title: 'no person is signed in at this laye', why: 'the session mycelia carried has ended' })
  engine(on, [], JSON.stringify(laye))
  const ui = await mounted($)

  const why = await ui.find({ type: 'Text', text: 'no person is signed in at this laye' })
  expect(why?.props.color).toBe('red')
  expect(await ui.find({ type: 'Text', text: 'JSON Parse error' })).toBeUndefined()
  await ui.unmount()
})

// "The ERROR is never collapsed, dropped, swallowed, truncated or suppressed;"
// "it lands in front of the user, contextually at the exact point of interaction as it happens."
// 「[Opus 5.6] In the words `ground collected` says it in (Ground-Institute/Ground-Code#421).」
test('what did not answer is said in red over the pills, as it came, and the pills stand', async ($, on) => {
  const half = JSON.stringify({ ...JSON.parse(KEPT), not_answered: [{ at: 'the laye behind it', status: 502 }] })
  engine(on, [], half)
  const ui = await mounted($)
  const said = await ui.find({ type: 'Text', text: 'did not answer' })
  expect(said?.text).toBe('did not answer, so what waits there is not shown: {"at":"the laye behind it","status":502}')
  expect(said?.props.color).toBe('red')
  expect((await pieces(ui)).map(t => t.text).join('')).toBe('15:40<-[Shiitake] 16:00->[Shiitake] ')
  await ui.unmount()
})

test('where all of it answered, nothing is said of it', async ($, on) => {
  engine(on, [], JSON.stringify({ ...JSON.parse(KEPT), not_answered: [] }))
  const ui = await mounted($)
  expect(await ui.find({ type: 'Text', text: 'did not answer' })).toBeFalsy()
  await ui.unmount()
})

// "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
// 「[Opus 5.5] laye's 401 for a session past its end was drawn as laye not answering with an」
// 「[Opus 5.5] Error, and its words never were (2026-12-12). mycelia now says it is over itself,」
// 「[Opus 5.5] as refused_test.d asserts it, and ag draws it white on red, the run in it.」
test('the person\'s session being over is drawn white on red, bold, with what to run', async ($, on) => {
  const over = from('mycelia').make({ severity: 'error', context: { surface: 'https://laye.ground.institute/laye/collected' }, title: 'the session mycelia holds for you is over', why: 'it lasted until 2026-11-28T19:07:11Z; run mycelia connect to sign in again', code: { domain: 'mycelia', reason: 'session-over' } })
  engine(on, [], JSON.stringify(over))
  const ui = await mounted($)

  const loud = await ui.find({ type: 'Text', text: 'the session mycelia holds for you is over' })
  expect(loud?.text).toBe(' the session mycelia holds for you is over: it lasted until 2026-11-28T19:07:11Z; run mycelia connect to sign in again ')
  expect([loud?.props.backgroundColor, loud?.props.color, loud?.props.bold]).toEqual(['red', 'white', true])
  const hop = await ui.find({ type: 'Text', text: 'ag read what mycelia kept' })
  expect(hop?.props.color).toBe('red')
  expect(hop?.props.backgroundColor).toBeUndefined()
  await ui.unmount()
})

// 「[Opus 5.5] Only mycelia's own says the session is over: the same code from laye is drawn as any Error is.」
test('a collect not done for any other reason is not drawn white on red', async ($, on) => {
  const laye = from('laye').make({ severity: 'error', context: { surface: 'laye' }, title: 'no person is signed in at this laye', why: 'the session mycelia carried has ended', code: { domain: 'mycelia', reason: 'session-over' } })
  engine(on, [], JSON.stringify(laye))
  const ui = await mounted($)

  const why = await ui.find({ type: 'Text', text: 'no person is signed in at this laye' })
  expect([why?.props.backgroundColor, why?.props.color]).toEqual([undefined, 'red'])
  await ui.unmount()
})

// 「[Opus 5.5] A refusal an older ag kept, a page answered for laye, stood whole above the」
// 「[Opus 5.5] prompt after every reload: Cumulus's, from 10:42:32 UTC, at 19:06.」
test('a refusal kept by the ag before this one is not drawn after a reload', async ($, on) => {
  const page = '/api/collected/release answered 502: <!DOCTYPE html>\n<title>ground.institute | 502: Bad gateway</title>'
  // 「[Opus 5.5] Kept, as stored state is: the older ag's page until this ag writes over it.」
  let kept = true
  on('state.set', ($, e, next) => {
    if ((e as { key?: string }).key === 'refused') kept = false
    return next(e)
  })
  on('state.get', ($, e, next) => (e as { key?: string }).key === 'refused' && kept ? { value: { value: page, version: 1 } } : next(e))
  engine(on, [], ANSWER)
  const ui = await mounted($)

  expect(await ui.find({ type: 'Text', text: 'DOCTYPE' })).toBeUndefined()
  await ui.unmount()
})

// "repo pills with pr per repo in it, with buttons the way Rubidium has thought it out"
// 「[Opus 5.5] GitHub's answer for two of the person's pull requests in one repository:」
// 「[Opus 5.5] #48 green, #47 with a check still running and a merge waiting on it.」
const TWO_PULLS = JSON.stringify({ data: { search: { nodes: [
  { number: 48, title: 'A wake in the person\'s night rolls over to their 08:00', url: 'https://github.com/Ground-Institute/laye/pull/48', isDraft: false, autoMergeRequest: null, repository: { nameWithOwner: 'Ground-Institute/laye' },
    commits: { nodes: [{ commit: { statusCheckRollup: { contexts: { nodes: [{ name: 'checks', status: 'COMPLETED', conclusion: 'SUCCESS' }, { name: 'ios', status: 'COMPLETED', conclusion: 'SKIPPED' }] } } } }] } },
  { number: 47, title: 'What is done to a Live Activity is told to Provenance', url: 'https://github.com/Ground-Institute/laye/pull/47', isDraft: false, autoMergeRequest: { enabledAt: '2026-11-29T08:00:00Z' }, baseRefName: 'main', headRefName: 'b47', repository: { nameWithOwner: 'Ground-Institute/laye' },
    commits: { nodes: [{ commit: { statusCheckRollup: { contexts: { nodes: [{ name: 'checks', status: 'IN_PROGRESS', conclusion: null }, { context: 'ci/x', state: 'FAILURE' }] } } } }] } },
] } } })

test('GitHub\'s answer is read as pull requests, checks and a waiting merge with them', () => {
  const [green, running] = pullsOf(TWO_PULLS)
  expect(green.repo).toBe('Ground-Institute/laye')
  expect(green.checks.map(c => c.state)).toEqual(['done', 'done'])
  expect(green.waiting).toBe(false)
  expect(running.checks.map(c => c.state)).toEqual(['running', 'failed'])
  expect(running.waiting).toBe(true)
})

// "yes, its more clear and doesnt require the reader to remember what is targetting what"
test('a pull request on another\'s branch stands under it, a step in', () => {
  const pulls = pullsOf(TWO_PULLS)
  const draft = { ...pulls[1], number: 46, base: 'b47', head: 'b46' }
  const [laye] = byRepository([...pulls, draft])
  expect(laye.pulls.map(r => [r.pull.number, r.depth])).toEqual([[48, 0], [47, 0], [46, 1]])
})

test('[merge] merges when the checks pass; pressed again, it forces through', () => {
  const [green] = pullsOf(TWO_PULLS)
  expect(mergeArgv(green, false)).toEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--auto', '--delete-branch'])
  expect(mergeArgv(green, true)).toEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--admin', '--delete-branch'])
})

test('[cancel] closes the pull request', () => {
  const [, waiting] = pullsOf(TWO_PULLS)
  expect(cancelArgv(waiting)).toEqual(['gh', 'pr', 'close', '47', '-R', 'Ground-Institute/laye'])
})

test('a repository this session has a pull request in is a pill; open, a row each: [merge] [cancel], its checks, its number and title', async ($, on) => {
  const ran: string[][] = []
  on('clock.now', () => ({ value: NOW }))
  on('fs.write', () => ({ value: {} }))
  on('fs.exists', () => ({ value: false }))
  on('fs.read', () => ({ value: '' }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('http://mycelia', '')
    // 「[Opus 5.5] Provenance, through mycelia: this session is part of #48 and #47, and no other.」
    const text = path === '/pair' ? '200\n' + 'a'.repeat(64) : path === '/collected' ? `200\n${ME}\n1000\n{"collected":[]}`
      : path === '/pulls' ? '200\n{"session":"sid","repositories":[{"repo":"Ground-Institute/laye","pulls":[{"number":"48"},{"number":"47"},{"number":"46"}]}],"unread":[]}' : '200\n{}'
    return { value: { status: 200, ok: true, headers: {}, text } }
  })
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const other = '{"number":9,"title":"not this session","url":"https://github.com/teranos/QNTX/pull/9","isDraft":false,"autoMergeRequest":null,"repository":{"nameWithOwner":"teranos/QNTX"},"commits":{"nodes":[]}}'
    // 「[Opus 5.5] #46 is a draft.」
    const drafted = '{"number":46,"title":"a draft","url":"https://github.com/Ground-Institute/laye/pull/46","isDraft":true,"autoMergeRequest":null,"baseRefName":"b47","headRefName":"b46","repository":{"nameWithOwner":"Ground-Institute/laye"},"commits":{"nodes":[]}}'
    const stdout = e.argv[1] === 'forks' && e.argv[2] === 'json' ? '{}' : e.argv[0] === 'gh' && e.argv[1] === 'api' ? (() => { const all = JSON.parse(TWO_PULLS); all.data.search.nodes.push(JSON.parse(other), JSON.parse(drafted)); return JSON.stringify(all) })() : e.argv[1] === 'errored' ? 'left for Sentry\n' : e.argv[2] === 'list' && e.argv.includes('b47') ? '46\n' : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  const ui = await mounted($)

  expect(await has(ui, '[laye]')).toBe(true)
  expect(await has(ui, '[QNTX]')).toBe(false)
  await press(ui, 'pill:repo:Ground-Institute/laye')
  expect(await has(ui, '[merge]')).toBe(true)
  expect(await has(ui, '[cancel]')).toBe(true)
  // "and visually: that checks look green, and a failed check red"
  expect(await rowOf(ui, '[', ']')).toContain('[██]')
  expect((await pieces(ui)).filter(t => t.text === '█').map(t => t.props.color)).toContain('green')
  expect((await pieces(ui)).filter(t => t.text === '█').map(t => t.props.color)).toContain('red')
  // 「[Opus 5.5] A click on a segment of the strip, where it is drawn, is the strip's press:」
  // 「[Opus 5.5] row 1 is #48's, and its strip starts at column 20.」
  expect(await rowOf(ui, '  ', '#48')).toBe('  [merge] [cancel]  [██] #48')
  await ui.pointer({ type: 'down', x: 22, y: 0, button: 'left' }, { in: 'pills' })
  expect(await has(ui, ' checks   ')).toBe(true)
  await press(ui, 'checks:Ground-Institute/laye#48')

  // "if a PR is a Draft, the button that needs to be pressed first should be called [ready] and it should undraft it."
  expect(await has(ui, '[ready]')).toBe(true)
  await press(ui, 'ready:Ground-Institute/laye#46')
  expect(ran).toContainEqual(['gh', 'pr', 'ready', '46', '-R', 'Ground-Institute/laye'])

  await press(ui, 'checks:Ground-Institute/laye#48')
  await press(ui, 'checks:Ground-Institute/laye#48')
  expect(ran).toContainEqual(['open', 'https://github.com/Ground-Institute/laye/pull/48'])
  // "clicking on the #48 here should open the pr itself in the browser"
  await press(ui, 'number:Ground-Institute/laye#47')
  expect(ran).toContainEqual(['open', 'https://github.com/Ground-Institute/laye/pull/47'])

  await press(ui, 'merge:Ground-Institute/laye#48')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--auto', '--delete-branch'])
  // "and merge should be green after press 1"
  expect(await worn(ui, '[MERGE]', 0)).toEqual([undefined, 'green'])
  await press(ui, 'merge:Ground-Institute/laye#48')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--admin', '--delete-branch'])
  // "but its merged"
  // "recently merged may linger for a day though"
  // "but it needs to be clear its merged vs not"
  // 「[Fable 5.2] Merged by this press, #48 stands on and says merged; its presses are gone,」
  // 「[Fable 5.2] though GitHub's search still lists it as open.」
  expect(await has(ui, '#48')).toBe(true)
  expect(await has(ui, 'merged          ')).toBe(true)
  expect((await pieces(ui)).filter(t => t.text === '[MERGE]').length).toBe(1)
  // 「[Opus 5.5] #47's merge already waits, with a check running and one failed: orange.」
  expect(await worn(ui, '[MERGE]', 0)).toEqual([undefined, 'orange'])
  await press(ui, 'merge:Ground-Institute/laye#47')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '47', '-R', 'Ground-Institute/laye', '--merge', '--admin', '--delete-branch'])
  // 「[Opus 5.5] #46 stands on #47's branch: moved onto main before #47 is merged and its branch goes.」
  const moved = ran.findIndex(a => a.join(' ') === 'gh pr edit 46 -R Ground-Institute/laye --base main')
  const merged = ran.findIndex(a => a.join(' ') === 'gh pr merge 47 -R Ground-Institute/laye --merge --admin --delete-branch')
  expect(moved).toBeGreaterThan(-1)
  expect(moved).toBeLessThan(merged)
  // "yes, cancel you need to press on twice"
  await press(ui, 'cancel:Ground-Institute/laye#46')
  expect(ran.some(argv => argv[2] === 'close')).toBe(false)
  expect(await worn(ui, '[CANCEL]')).toEqual([undefined, 'red'])
  await press(ui, 'cancel:Ground-Institute/laye#46')
  expect(ran).toContainEqual(['gh', 'pr', 'close', '46', '-R', 'Ground-Institute/laye'])
  // 「[Fable 5.2] Closed by this press, #46 stands on and says closed.」
  expect(await has(ui, 'closed          ')).toBe(true)
  await ui.unmount()
})
