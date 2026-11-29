import { expect, mock, test } from 'claude-code/testing'
import { drawn, surfacesOf, type Sent } from '../hooks/surface'
import { asText, failureOf } from '../hooks/register'
import { from } from '../hooks/sacred-error'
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

// refuses: what mycelia answers a press with, in place of doing it.
// 「[Opus 5.5] What ag wrote, by path, the last of each.」
const written = new Map<string, string>()
function mycelia(on: Parameters<Parameters<typeof test>[1]>[1], asked: Asked[], kept = KEPT, clocked = false, refuses = '') {
  if (!clocked) on('clock.now', () => ({ value: NOW }))
  on('fs.write', (_, e) => { written.set(e.path, e.text); return { value: {} } })
  on('fs.exists', () => ({ value: false }))
  on('fs.read', () => ({ value: '' }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('http://mycelia', '')
    const headers = (e.init?.headers ?? {}) as Record<string, string>
    asked.push([path, headers['X-Ag-Secret'] ?? '', String(e.init?.body ?? '')])
    const text = path === '/pair' ? '200\n' + 'a'.repeat(64)
      : path === '/collected' ? `200\n${ME}\n1000\n${kept}`
      : path === '/pulls' ? '200\n{"repositories":[]}'
      : refuses ? `409\n${refuses}` : '200\n{}'
    return { value: { status: 200, ok: true, headers: {}, text } }
  })
}

// clocked: the test answers $.clock itself, with mock.clock.
function engine(on: Parameters<Parameters<typeof test>[1]>[1], ran: string[][], answer = ANSWER, asked: Asked[] = [], clocked = false, refuses = '') {
  mycelia(on, asked, answer, clocked, refuses)
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'sid' }))
  on('session.info', () => ({ value: { transcriptPath: '' } }))
  if (!clocked) on('clock.every', () => ({ value: {} }))
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const stdout = e.argv[1] === 'forks' && e.argv[2] === 'json' ? '{}' : e.argv[1] === 'api' ? NO_PULLS : e.argv[1] === 'errored' ? 'left for Sentry\n' : ''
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
  // 「[Opus 5.5] ground is asked only for the forks, and gh only for the open pull requests.」
  expect(ran.every(argv => argv[1] === 'forks' || (argv[0] === 'gh' && argv[1] === 'api'))).toBe(true)
  await ui.unmount()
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
  expect(await rowOf(ui, '  ', 'Which do I do first?')).toBe('  17:24 <-- Mycelia: Which do I do first?')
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
  expect(await rowOf(ui, '  ', 'hello')).toBe('  15:40 <-- Shiitake: hello')
  // "cancel should get us out of the clicked-in,"
  await press(ui, `esc:${IN}`)
  expect(await has(ui, '[now]')).toBe(false)
  await press(ui, `pill:${IN}`)
  await press(ui, `pill:${IN}`)
  expect(await has(ui, '[now]')).toBe(false)
  // What this session said goes the other way.
  await press(ui, `pill:${OUT}`)
  expect(await rowOf(ui, '  ', 'Mycelia here')).toBe('  16:00 --> Shiitake: Mycelia here')
  await ui.unmount()
})

// "when i click it seems to select chars and copy them"
// "and not having my mouse click be the expected action as before"
test('a press is the mouse going down, where it always was: + and -, now at 6, edit at 20, delete at 40, esc at 49', async ($, on) => {
  const asked: Asked[] = []
  engine(on, [], ANSWER, asked, true)
  const clock = mock.clock(on, { now: NOW })
  const ui = await mounted($)
  const down = (x: number, y: number) => ui.pointer({ type: 'down', x, y, button: 'left' }, { in: 'pills' })

  // The pill opens as the mouse goes down; moving and letting go do nothing more.
  await down(3, 0)
  await ui.pointer({ type: 'move', x: 5, y: 0, button: 'left' }, { in: 'pills' })
  await ui.pointer({ type: 'up', x: 5, y: 0, button: 'left' }, { in: 'pills' })
  expect(await has(ui, '[now]')).toBe(true)
  // The row under the line of pills, at the columns it always had.
  await down(0, 1)
  expect(await has(ui, '16:40')).toBe(true)
  await down(1, 1)
  expect(await has(ui, '15:40')).toBe(true)
  await down(3, 1)
  expect(await has(ui, '15:45')).toBe(true)
  await down(4, 1)
  expect(await has(ui, '15:40')).toBe(true)
  // Between the two +- nothing is pressed.
  await down(2, 1)
  expect(await has(ui, '15:40')).toBe(true)
  await down(6, 1)
  expect(await has(ui, '[NOW]')).toBe(true)
  await down(20, 1)
  expect(await ui.find({ type: 'Input', key: `says:${HELLO}` })).toBeDefined()
  await down(20, 1)
  expect(await ui.find({ type: 'Input', key: `says:${HELLO}` })).toBeUndefined()
  await down(40, 1)
  expect(await has(ui, '[DELETE]')).toBe(true)
  // The arrow of the message, after its time: once is XXXX.
  await down(8, 2)
  expect(await has(ui, 'XXXX')).toBe(true)
  await down(49, 1)
  expect(await has(ui, '[now]')).toBe(false)
  await clock.advance(60000)
  expect(asked.some(a => a[0].startsWith('/api/collected/'))).toBe(false)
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

  expect(await rowOf(ui, '[approve]', "REACH is 'lines:scene' of TOKEN on kapteyn, for ramen")).toBe("[approve] [deny]  REACH is 'lines:scene' of TOKEN on kapteyn, for ramen")
  await press(ui, 'approve:r1')
  expect((await pieces(ui)).find(t => t.text === '[APPROVE]')?.props.color).toBe('green')
  expect(asked.some(a => a[0] === '/api/collected/release')).toBe(false)
  await press(ui, 'approve:r1')
  expect(asked).toContainEqual(['/api/collected/release', SECRET, '{"to":"did:key:z6MkRamen","collection":"c-ramen","id":"r1"}'])
  await press(ui, 'deny:k1')
  await press(ui, 'deny:k1')
  expect(asked).toContainEqual(['/api/collected/cancel', SECRET, '{"to":"did:key:z6MkRamen","collection":"c-ramen","id":"k1"}'])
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

test('nothing waiting draws nothing', async ($, on) => {
  engine(on, [], '{"collected":[]}')
  on('ui.render', ($, e) => {
    const { Text } = $.ui.resolve(e)
    return <Text>engine</Text>
  })
  const ui = await mounted($)
  expect((await ui.find({ type: 'Text', text: 'engine' }))?.text).toBe('engine')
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
  const under = texts.slice(texts.indexOf('Which do I do first?') + 1).join('')
  expect(under).toContain('    Which do I do first?')
  expect(under).toContain('    the split  or the person')
  await ui.unmount()
})

// "i want A2UI"
// 「[Opus 5.5] A surface drawn alone: its lines as text, what a press sends, and what was not」
// 「[Opus 5.5] applied.」
function alone(messages: unknown[], open: Record<string, boolean> = {}) {
  const sent: Sent[] = []
  const { surfaces, answers } = surfacesOf([{ from: 'Wren', a2ui: messages }])
  const d = drawn(surfaces, { open }, 0, () => {}, x => void sent.push(x))
  const lines = [d.pills, ...d.rows].filter(l => l.length).map(l => l.map(p => p.text).join(''))
  return { lines, does: d.does, sent, answers }
}

// 「[Opus 5.5] A Button is drawn pressable; an event resolves its context from the data」
// 「[Opus 5.5] model and goes back as A2UI's action; openUrl is a url to open.」
test('a Button stands pressable, and what it does is resolved where it stands', async () => {
  const v = '1.0'
  const s = alone([{ version: v, createSurface: { surfaceId: 'ask', dataModel: { code: 'RWFQ-VCVF' }, components: [
    { id: 'root', component: 'Row', children: ['yes', 'see'] },
    { id: 'yes', component: 'Button', child: 'yes-t', action: { event: { name: 'approve', userMessage: 'approved devkq', context: { code: { '@path': '/code' }, node: 'devkq' } } } },
    { id: 'yes-t', component: 'Text', text: 'approve devkq' },
    { id: 'see', component: 'Button', child: 'see-t', action: { functionCall: { '@call': 'openUrl', args: { url: 'https://dev.k.sbvh.nl/auth/device' } } } },
    { id: 'see-t', component: 'Text', text: 'open' },
  ] } }])
  expect(s.lines).toEqual(['[approve devkq]  [open]'])
  await s.does['a2ui:ask:see']()
  await s.does['a2ui:ask:yes']()
  expect(s.sent[0]).toEqual({ from: 'Wren', openUrl: 'https://dev.k.sbvh.nl/auth/device' })
  expect(s.sent[1]).toEqual({ from: 'Wren', says: 'approved devkq', message: { version: '1.0', action: { name: 'approve', userMessage: 'approved devkq', surfaceId: 'ask', sourceComponentId: 'yes', timestamp: '1970-01-01T00:00:00.000Z', context: { code: 'RWFQ-VCVF', node: 'devkq' } } } })
})

// "that is our contract, nothing should be outside of contract"
// 「[Opus 5.5] elements' catalog: a Pill stands in the row of pills and opens; an Approval's」
// 「[Opus 5.5] option pressed again says its next step; its checks are worn green and red.」
test('a Pill holding an Approval stands as a pill, and its option steps as pressed', async () => {
  const v = '1.0'
  const said = [{ version: v, createSurface: { surfaceId: 'pr', catalogId: 'https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json', dataModel: { title: 'laye#51' }, components: [
    { id: 'root', component: 'Pill', title: { '@path': '/title' }, child: 'a' },
    { id: 'a', component: 'Approval', title: 'Merge laye#51', link: { label: '#51', href: 'https://github.com/Ground-Institute/laye/pull/51' },
      checks: [{ name: 'checks', state: 'done' }, { name: 'ios', state: 'failed' }],
      options: [{ label: 'merge', means: 'yes', steps: [{ says: 'merge when main CI passes', settles: 'when-ready' }, { says: 'force merge', settles: 'now' }] }, { label: 'cancel', means: 'no' }],
      value: { '@path': '/decided' }, action: { event: { name: 'decided', context: { decided: { '@path': '/decided' } } } } },
  ] } }]
  expect(alone(said).lines).toEqual(['[laye#51] '])
  const open = alone(said, { 'a2ui:pr:root': true })
  expect(open.lines[1]).toBe('  [merge] [cancel] [██] #51 Merge laye#51')
  await open.does['a2ui:pr:a:merge']()
  expect(open.sent[0]).toMatchObject({ from: 'Wren', says: 'decided', message: { action: { name: 'decided', context: { decided: { option: 'merge', says: 'merge when main CI passes', settles: 'when-ready' } } } } })
})

// "the session's asks to you came as prose with links, not as something to press in ag"
// 「[Opus 5.5] A Button on what came in, pressed, goes back to who said it by ground say.」
test('a Button pressed in the open pill sends its action back to who said the surface', async ($, on) => {
  const ran: string[][] = []
  const surface = [{ version: '1.0', createSurface: { surfaceId: 'ask', components: [
    { id: 'root', component: 'Button', child: 't', action: { event: { name: 'approve', userMessage: 'approved devkq', context: { node: 'devkq' } } } },
    { id: 't', component: 'Text', text: 'approve devkq' },
  ] } }]
  const kept = JSON.stringify({ collected: [
    { id: 'c-ask', from: 'Wren', from_did: 'did:key:z6MkWren', to: 'Weft', did: ME, due: at(15, 40), waiting: [
      { id: 'u1', from: 'Wren', says: 'Two approvals, please', at: at(9, 0), from_did: 'did:key:z6MkWren', a2ui: surface },
    ] },
  ] })
  engine(on, ran, kept)
  const ui = await mounted($)
  await press(ui, 'pill:c-ask')
  expect(await has(ui, '[approve devkq]')).toBe(true)
  await press(ui, 'a2ui:ask:root')
  const said = ran.find(a => a[0] === 'ground' && a[1] === 'say')
  expect(said).toEqual(['ground', 'say', 'Wren', '--a2ui', '/Users/s.b.vanhouten/.local/state/ug/ag-action.json', 'approved devkq'])
  const action = JSON.parse(written.get('/Users/s.b.vanhouten/.local/state/ug/ag-action.json') ?? '{}')
  expect(action.action).toMatchObject({ name: 'approve', surfaceId: 'ask', sourceComponentId: 'root', context: { node: 'devkq' } })
  await ui.unmount()
})

// 「[Opus 5.5] A function an agent calls is done and answered, once, to whoever called it.」
test('a function an agent calls is answered to it once', async ($, on) => {
  const ran: string[][] = []
  const said = [
    { version: '1.0', createSurface: { surfaceId: 'f', dataModel: { who: 'Weft' }, components: [{ id: 'root', component: 'Text', text: 'x' }] } },
    { version: '1.0', callRendererFunction: { surfaceId: 'f', functionCallId: 'c1', callFunction: { '@call': 'formatString', catalogId: 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json', args: { value: 'hello ${/who}' } } } },
  ]
  const kept = JSON.stringify({ collected: [
    { id: 'c-f', from: 'Wren', from_did: 'did:key:z6MkWren', to: 'Weft', did: ME, due: at(15, 40), waiting: [
      { id: 'u1', from: 'Wren', says: 'format this', at: at(9, 0), from_did: 'did:key:z6MkWren', a2ui: said },
    ] },
  ] })
  engine(on, ran, kept)
  const ui = await mounted($)
  const says = () => ran.filter(a => a[0] === 'ground' && a[1] === 'say')
  expect(says()).toEqual([['ground', 'say', 'Wren', '--a2ui', '/Users/s.b.vanhouten/.local/state/ug/ag-action.json', 'ag answers your surface']])
  expect(JSON.parse(written.get('/Users/s.b.vanhouten/.local/state/ug/ag-action.json') ?? '{}')).toEqual({ version: '1.0', rendererFunctionResponse: { functionCallId: 'c1', value: 'hello Weft' } })
  await ui.unmount()
})

// 「[Opus 5.5] The messages are applied in the order said; what cannot be applied is A2UI's」
// 「[Opus 5.5] error for whoever said it, and the rest still is.」
test('a surface is what its messages leave standing, in the order said', async () => {
  const v = '1.0'
  const s = alone([
    { version: v, createSurface: { surfaceId: 's', components: [{ id: 'root', component: 'Text', text: { '@path': '/a/b' } }] } },
    { version: v, updateDataModel: { surfaceId: 's', path: '/a/b', value: 'moved on' } },
    { version: v, updateComponents: { surfaceId: 's', components: [{ id: 'root', component: 'List', direction: 'horizontal', children: ['x', 'y'] }, { id: 'x', component: 'Text', text: { '@path': '/a/b' } }, { id: 'y', component: 'Text', text: 'two\nlines' }] } },
    { version: v, createSurface: { surfaceId: 'gone', components: [{ id: 'root', component: 'Text', text: 'not here' }] } },
    { version: v, deleteSurface: { surfaceId: 'gone' } },
    { version: v, updateDataModel: { surfaceId: 'never', value: {} } },
  ])
  expect(s.lines).toEqual(['moved on  two', '          lines'])
  expect(s.answers).toEqual([{ from: 'Wren', message: { version: '1.0', error: { code: 'VALIDATION_FAILED', surfaceId: 'never', path: '/5/updateDataModel/surfaceId', message: 'updateDataModel for never, which was never created' } } }])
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

  // "that is our contract, nothing should be outside of contract"
  // 「[Opus 5.5] The pull requests stand as ag's own agent says them, as A2UI: a Pill a」
  // 「[Opus 5.5] repository, an Approval a pull request.」
  expect(await has(ui, '[laye]')).toBe(true)
  expect(await has(ui, '[QNTX]')).toBe(false)
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:root')
  expect(await has(ui, '[merge]')).toBe(true)
  expect(await has(ui, '[cancel]')).toBe(true)
  expect(await has(ui, '[██]')).toBe(true)

  // "if a PR is a Draft, the button that needs to be pressed first should be called [ready] and it should undraft it."
  expect(await has(ui, '[ready]')).toBe(true)
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-46:ready')
  expect(ran).toContainEqual(['gh', 'pr', 'ready', '46', '-R', 'Ground-Institute/laye'])

  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-48:merge')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--auto', '--delete-branch'])
  // "and merge should be green after press 1"
  expect(await worn(ui, '[MERGE]', 0)).toEqual([undefined, 'green'])
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-48:merge')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '48', '-R', 'Ground-Institute/laye', '--merge', '--admin', '--delete-branch'])
  // 「[Opus 5.5] #47's merge already waits: its first press forces it through.」
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-47:merge')
  expect(ran).toContainEqual(['gh', 'pr', 'merge', '47', '-R', 'Ground-Institute/laye', '--merge', '--admin', '--delete-branch'])
  // 「[Opus 5.5] #46 stands on #47's branch: moved onto main before #47 is merged and its branch goes.」
  const moved = ran.findIndex(a => a.join(' ') === 'gh pr edit 46 -R Ground-Institute/laye --base main')
  const merged = ran.findIndex(a => a.join(' ') === 'gh pr merge 47 -R Ground-Institute/laye --merge --admin --delete-branch')
  expect(moved).toBeGreaterThan(-1)
  expect(moved).toBeLessThan(merged)
  // "yes, cancel you need to press on twice"
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-47:cancel')
  expect(ran.some(argv => argv[2] === 'close')).toBe(false)
  expect(await worn(ui, '[CANCEL]')).toEqual([undefined, 'red'])
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-47:cancel')
  expect(ran).toContainEqual(['gh', 'pr', 'close', '47', '-R', 'Ground-Institute/laye'])
  // 「[Opus 5.5] Its checks stand under it by name; the strip of them opens it.」
  expect(await has(ui, ' checks  ')).toBe(true)
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-48:link')
  expect(ran).toContainEqual(['open', 'https://github.com/Ground-Institute/laye/pull/48'])
  // "clicking on the #48 here should open the pr itself in the browser"
  await press(ui, 'a2ui:pulls:Ground-Institute/laye:pr-47:label')
  expect(ran).toContainEqual(['open', 'https://github.com/Ground-Institute/laye/pull/47'])
  await ui.unmount()
})
