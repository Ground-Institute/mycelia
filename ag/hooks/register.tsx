import { atom, read, update } from 'claude-code'
import type { Register, EngineInterface } from 'claude-code'

import type { Forks, Line, Pull, Said, View } from '../types'
import { pills, FLASH_MS, WAIT_MS } from './pill'
import type { Press } from './pill'
import { from, pass, type SacredError } from './sacred-error'
import { surfacesOf, type Sent } from './surface'
import { APPROVALS, approvalsSaid, COLLECTED, collectionsSaid, FORKS, forksSaid, WRONG, wrongSaid } from './own'
import { cancelArgv, keyOf, mergeArgv, moveArgv, onItArgv, pullAsked, pullsArgv, pullsOf, pullsSaid, PULLS, readyArgv, sessionPulls } from './pulls'

// "so its like a mushroom that pop's up, and that is ag in a sense."
// "like, ag is just spores"
//
// ag: above ground, mycelia's. What comes in for this session, what it said
// that goes out, and what waits on the person to approve, as mycelia holds
// them: ag asks mycelia over its socket, paired with the person's finger, and
// sorts them by the DID of the session's own key, which mycelia reads from the
// key ground keeps for it. They stand as pills above the prompt, drawn in
// ./pill.tsx. Nothing waiting draws nothing; what went wrong is drawn as
// it was said. The forks are ground's, for they are a session's identity.
const said = atom({ plugin: 'ag', key: 'said' } as const, null)
// What the last press came to when the node did not do it: drawn red under
// the lines until the next press.
const refused = atom({ plugin: 'ag', key: 'refused' } as const, null)
// "maybe i want that session to inherit the name and not you"
// The sessions that branched from this one, as ground recorded them at the
// fork: each stands as a row, and a click on it gives it this session's name.
const forks = atom({ plugin: 'ag', key: 'forks' } as const, null)
// What of the pills is pressed: kept here, so a redraw forgets none of it.
const view = atom({ plugin: 'ag', key: 'view' } as const, null)
// "repo pills with pr per repo in it"
// 「[Opus 5.5] The person's open pull requests, as GitHub last said them (pulls.tsx).」
const pulled = atom({ plugin: 'ag', key: 'pulls' } as const, null)
// "relevant to this session"
// 「[Opus 5.5] The pull requests this session is part of, owner/repo#n, as Provenance」
// 「[Opus 5.5] answers them (QNTX-Provenance#76, /api/provenance/pulls). Nothing else」
// 「[Opus 5.5] says which they are: until it answers, there are none.」
const mine = atom({ plugin: 'ag', key: 'mine' } as const, null)
// 「[Opus 5.5] What ag answered an agent's surfaces already, so a redraw or a reload does not」
// 「[Opus 5.5] answer it again.」
const answered = atom({ plugin: 'ag', key: 'answered' } as const, null)
// 「[Opus 5.5] How often GitHub is asked again: checks move in minutes, not seconds.」
const PULLS_EVERY_MS = 120_000

// Every press and what it came to, written where it can be read from outside.
const PRESSES = '/Users/s.b.vanhouten/.local/state/ug/ag-presses'

const EVERY_MS = 5000

// One collection as laye keeps it, and mycelia keeps laye's answer whole.
// A collection is what one agent (from) said to one other (to), with its own id and time.
type Kept = {
  id?: string
  from?: string
  from_did?: string
  to: string
  did: string
  due: string
  waiting: { id: string; from: string; says: string; at: string; from_did: string; reach?: object; admit?: object; a2ui?: unknown[] }[]
}

// A time laye keeps, in RFC3339, as this clock reads it: HH:MM.
function clockOf(at: string): string {
  const t = new Date(at)
  if (Number.isNaN(t.getTime()) || t.getTime() <= 0) return ''
  return `${String(t.getHours()).padStart(2, '0')}:${String(t.getMinutes()).padStart(2, '0')}`
}

// What is drawn for the session whose DID did is: what comes in for it, what
// it said that waits elsewhere, and every approval, whoever's it is.
// "SESSION CANT REACH, IT NEEDS REACH LINE(S), IT GETS IN FRONT OF MY VIA AG OR LIVE ACTIVITY AS SOMETHING TO APPROVE,"
// "CAN WE PLEASE STOP EXPECTING AN AGENT TO REQUEST IT OWN PERMISSIONS AND ALSO BE PERFECT?"
// A key a node holds nothing for, to admit, is an approval as a reach line is.
// "a way to schedule something into the future for itself."
// What a session says to itself comes in, and is drawn once, as that.
export function linesOf(did: string, all: Kept[]): Line[] {
  const approval = (w: Kept['waiting'][number]) => !!(w.reach || w.admit)
  const lines: Line[] = []
  for (const one of all)
    if (one.did === did)
      for (const w of one.waiting)
        if (!approval(w)) lines.push({ way: 'in', to: one.did, collection: one.id, due: clockOf(one.due), at: one.due, who: one.from || w.from, says: w.says, id: w.id, a2ui: w.a2ui })
  for (const one of all)
    for (const w of one.waiting)
      if (w.from_did === did && one.did !== did && !approval(w))
        lines.push({ way: 'out', to: one.did, collection: one.id, due: clockOf(one.due), at: one.due, who: one.to, says: w.says, id: w.id, a2ui: w.a2ui })
  for (const one of all)
    for (const w of one.waiting)
      if (approval(w)) lines.push({ way: 'approve', to: one.did, collection: one.id, due: clockOf(w.at), at: w.at, who: '', says: w.says, id: w.id })
  return lines
}

// mycelia's answer: "200", the session's DID, and the kept file (its stamp,
// then laye's answer), a line each; else why not.
export function saidOf(answer: string): Said {
  const [status, did, , ...rest] = answer.split('\n')
  if (status !== '200') return { ok: false, text: [did, ...rest].filter(Boolean).join('\n') || answer, lines: [] }
  const body = rest.join('\n').trim()
  if (!body) return { ok: true, text: '', lines: [] }
  // 「[Opus 5.5] What mycelia kept in place of laye's collect is the Error of why it was not」
  // 「[Opus 5.5] collected (mycelia's refused.d), or, being none, ag's finding with it whole.」
  const failed = (hop: string): Said => ({ ok: false, text: asText(pass(here.receive('mycelia /collected', body), hop)), lines: [] })
  let laye: { collected?: Kept[]; error?: string }
  try {
    laye = JSON.parse(body) as { collected?: Kept[]; error?: string }
  } catch (notJson) {
    return failed(`ag read what mycelia kept, which is no JSON: ${String(notJson)}`)
  }
  if (laye.collected !== undefined) return { ok: true, text: '', lines: linesOf(did ?? '', laye.collected) }
  if (typeof laye.error === 'string') return { ok: false, text: laye.error, lines: [] }
  return failed('ag read what mycelia kept')
}

// What mycelia holds for the session now, kept for the band.
async function ask($: EngineInterface, sessionId: string) {
  const r = await asked($, '/collected', { session: sessionId })
  const now: Said = 'failure' in r ? { ok: false, text: asText(r.failure), lines: [] } : saidOf(r.answered)
  await update($, said, () => now)
  // "that is our contract, nothing should be outside of contract"
  // 「[Opus 5.5] What an agent's surfaces ask of ag, answered once: a function done, or A2UI's」
  // 「[Opus 5.5] error for what could not be applied.」
  const before = new Set((await read($, answered)) ?? [])
  for (const line of now.lines.filter(l => l.way === 'in' && l.a2ui?.length))
    for (const a of surfacesOf([{ from: line.who, a2ui: line.a2ui ?? [] }]).answers) {
      const key = `${line.id}:${JSON.stringify(a.message)}`
      if (before.has(key)) continue
      before.add(key)
      await update($, answered, () => [...before].slice(-500))
      await onA2ui($, { from: a.from, message: a.message, says: 'ag answers your surface' }, sessionId)
    }
  let branched: Forks = { name: '', here: true, forks: [] }
  try {
    const r = await $.process.run(['ground', 'forks', 'json'], { env: { CLAUDE_CODE_SESSION_ID: sessionId }, timeoutMs: 10000 })
    if (r.exitCode === 0) {
      const f = JSON.parse(r.stdout || '{}') as Partial<Forks>
      branched = { name: f.name ?? '', here: f.here ?? true, forks: f.forks ?? [] }
    }
  } catch (err) {
    // 「[Fable 5.2] The branches not being read is said under the pills, where ag is where it broke.」
    branched = { name: '', here: true, forks: [] }
    const unread = asText(here.make({ severity: 'warn', context: { surface: 'forks' }, title: 'the branches of this session were not read', why: String(err) }))
    await update($, refused, () => unread)
  }
  await update($, forks, () => branched)
}

// "BUT AG WOULD KNOW, RIGHT ?"
// A press on what is collected is the person's click, and only ag sees it:
// ag asks mycelia directly over its socket, carrying the secret it was given
// when the person paired it with a finger. That secret lives here, in memory,
// and nowhere an agent reads.
const SOCKET = '/Users/s.b.vanhouten/.local/state/ug/mycelia.sock'
let secret = ''

// "maybe make mycelia use like sacred error"
// 「[Opus 5.5] mycelia not holding the secret ag presented, by mycelia's own code」
// 「[Opus 5.5] (refused.d NOT_PAIRED). A 401 of laye's that mycelia passed on is not it:」
// 「[Opus 5.5] taken for it, ag paired again with a finger 47 times in a row (2026-11-28,」
// 「[Opus 5.5] 21:56).」
export function notPaired(failure: SacredError): boolean {
  return failure.source === 'mycelia' && failure.code?.domain === 'mycelia' && failure.code?.reason === 'not-paired'
}

// The person's finger, once: mycelia asks for it and gives ag its secret.
// 「[Opus 5.5] Null when paired, else the Error of why not.」
async function pair($: EngineInterface): Promise<SacredError | null> {
  const r = await $.http.fetch('http://mycelia/pair', { method: 'POST', socketPath: SOCKET, body: '' })
  const [status, ...rest] = r.text.split('\n')
  if (status === '200') {
    secret = rest.join('\n').trim()
    return null
  }
  return failureOf('/pair', status, rest.join('\n'))
}

// "why isnt it one?"
// 「[Opus 5.5] The one way ag asks mycelia: with the secret, paired first when ag holds」
// 「[Opus 5.5] none, and again, once, only on mycelia's own not-paired. mycelia's whole」
// 「[Opus 5.5] answer when it is done, else the Error of why not: mycelia's, laye's passed」
// 「[Opus 5.5] on, or ag's own where ag is where it broke.」
async function asked($: EngineInterface, path: string, body: unknown): Promise<{ answered: string } | { failure: SacredError }> {
  for (let tries = 0; tries < 2; tries++) {
    if (!secret) {
      const unpaired = await pair($)
      if (unpaired) return { failure: unpaired }
    }
    let r
    try {
      r = await $.http.fetch(`http://mycelia${path}`, {
        method: 'POST',
        socketPath: SOCKET,
        headers: { 'X-Ag-Secret': secret, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
    } catch (err) {
      return { failure: here.make({ severity: 'error', context: { surface: path }, title: `mycelia was not reached at ${SOCKET}`, why: String(err) }) }
    }
    const [status, ...rest] = r.text.split('\n')
    if (status === '200') return { answered: r.text }
    const failure = failureOf(path, status, rest.join('\n'))
    if (notPaired(failure)) { secret = ''; continue }
    return { failure }
  }
  return { failure: here.make({ severity: 'error', context: { surface: path }, title: `${path} was not asked`, why: 'mycelia held no pairing ag was given, twice' }) }
}

// The next time this clock reads HH:MM, as the node takes it: RFC3339 in UTC.
function untilOf(hhmm: string): string {
  const [h, m] = hhmm.split(':').map(Number)
  const at = new Date()
  at.setHours(h ?? 0, m ?? 0, 0, 0)
  if (at.getTime() <= Date.now()) at.setDate(at.getDate() + 1)
  return at.toISOString().replace(/\.\d{3}Z$/, 'Z')
}

// The node's path and body for a press, as ground collected asked them.
function askOf(d: Press): [string, Record<string, string | string[]>] {
  const body: Record<string, string | string[]> = { to: d.to }
  // The one collection the press is on.
  if (d.collection) body.collection = d.collection
  // One thing approved or denied by its own id.
  if ((d.act === 'cancel' || d.act === 'release' || d.act === 'edit') && d.id) body.id = d.id
  // A time a pill moved is the whole time; HH:MM is the next time this clock reads it.
  if (d.act === 'hold' && d.until) body.until = d.until.includes('T') ? d.until : untilOf(d.until)
  if ((d.act === 'release' || d.act === 'edit') && d.says !== undefined) body.says = d.says
  return [`/api/collected/${d.act}`, body]
}

// "pressing approve, the error message i get back makes sense"
// "it means threaded through"
// "each step in the thread should only say their thing, nothing more"
// 「[Fable 5.2] ag, as the layer that makes and receives Errors.」
const here = from('ag')

// 「[Fable 5.2] What a refused press says is the Error mycelia answered with, received as」
// 「[Fable 5.2] it was made and passed on with ag's one line: what it pressed, and the」
// 「[Fable 5.2] status that came back. An answer that is not an Error is ag's finding, with」
// 「[Fable 5.2] the answer whole as its raw. This is every hop: receive, pass, draw.」
export function failureOf(path: string, status: string, body: string): SacredError {
  return pass(here.receive(`mycelia ${path}`, body), `ag pressed ${path} and was answered ${status}`)
}

// 「[Fable 5.2] The Error as text above the prompt: what went wrong and why, and the way」
// 「[Fable 5.2] it went hop by hop. Its raw is not drawn there, as a page answered in place」
// 「[Fable 5.2] of the node once stood above every prompt: ground and the press log get the」
// 「[Fable 5.2] Error whole, raw and all.」
export function asText(failure: SacredError): string {
  const said = failure.why ? `${failure.title}: ${failure.why}` : failure.title
  return [said, ...(failure.trace ?? []).map(hop => `  ← ${hop}`)].join('\n')
}

// "only the thing that is also shown to a user"
// 「[Opus 5.5] The one way something the person did is shown as having errored: shown」
// 「[Opus 5.5] whole, and handed to ground whole (`ground errored`).」
async function errored($: EngineInterface, why: string, sessionId: string, answered = ''): Promise<string> {
  const told = await $.process.run(['ground', 'errored', 'ag', answered && answered !== why ? `${why}\n${answered}` : why], {
    env: { CLAUDE_CODE_SESSION_ID: sessionId },
    timeoutMs: 10000,
  })
  // 「[Opus 5.5] The person is shown what went wrong and why, never what became of the」
  // 「[Opus 5.5] report: that is ground's to keep, and said in the press log.」
  await kept($, JSON.stringify({ at: await $.clock.now(), reported: told.exitCode === 0 && told.stdout.trim() === 'left for Sentry' }))
  return why
}

// 「[Opus 5.5] Every press, written down after the ones before it, the last 500 kept.」
async function kept($: EngineInterface, line: string) {
  const before = (await $.fs.exists(PRESSES)) ? await $.fs.read(PRESSES) : ''
  const lines = (before + line + '\n').split('\n').filter(l => l !== '')
  await $.fs.write(PRESSES, lines.slice(-500).join('\n') + '\n')
}

// 「[Fable 5.2] A refused press as it is kept: drawn for the band, and whole for ground and the press log.」
function refusedWith(failure: SacredError): { why: string, answered: string } {
  return { why: asText(failure), answered: JSON.stringify(failure) }
}

// A press at mycelia: null when the node did it, else why not. A secret
// mycelia no longer holds (it restarted) is paired again, once.
async function atMycelia($: EngineInterface, d: Press): Promise<{ why: string, answered: string } | null> {
  const [path, body] = askOf(d)
  const r = await asked($, path, body)
  return 'failure' in r ? refusedWith(r.failure) : null
}

// The ground command a press is: what is pressed, on whom, and what it carries.
function argvOf(d: Press): string[] {
  return ['ground', 'forks', 'give', d.to]
}

// A press, asked of the node by ground as the person: what the node refused
// is kept for the band, and every press is written down.
async function press($: EngineInterface, d: Press, sessionId: string) {
  if (d.act !== 'give') {
    const refusal = await atMycelia($, d)
    await kept($, JSON.stringify({ at: await $.clock.now(), press: d, refused: refusal?.why ?? null, answered: refusal?.answered ?? null }))
    const shown = refusal === null ? null : await errored($, refusal.why, sessionId, refusal.answered)
    const why = refusal?.why ?? null
    await update($, refused, () => shown)
    return why === null
  }
  const argv = argvOf(d)
  const r = await $.process.run(argv, { env: { CLAUDE_CODE_SESSION_ID: sessionId }, timeoutMs: 60000 })
  const why = r.exitCode === 0 ? null : (r.stderr || r.stdout).trim() || `${argv.join(' ')} exited ${r.exitCode}`
  await kept($, JSON.stringify({ at: await $.clock.now(), argv, exitCode: r.exitCode, stderr: r.stderr }))
  const shown = why === null ? null : await errored($, why, sessionId)
  await update($, refused, () => shown)
  return r.exitCode === 0
}

// "and it gets the name and is the active session at the same time"
// A press on the row of sessions that branched from this one. The switch goes
// first, and the name follows only a session the person can be in: one running
// in the background is opened elsewhere, and what Claude Code said of it stands
// under the pills. Taking the name back to this session switches nothing.
async function named($: EngineInterface, act: 'take' | 'give' | 'open', to: string, sessionId: string) {
  if (act === 'open') {
    // "I PRESSED IT, I AM HUMAN, THE INTENT IT FOR IT TO HAVE IT"
    // The click is the decision: the name goes. Only the switch waits, on
    // a session open in another window, and how to get there is said.
    const gave = await press($, { act: 'give', to }, sessionId)
    if (gave) await update($, refused, () => `the name is that session's now; it is open in another window: \`claude attach ${to.slice(0, 8)}\``)
  } else if (act === 'give') {
    let said = ''
    try {
      said = (await $.command.run({ command: 'resume', args: to })).text ?? ''
    } catch (err) {
      said = `/resume ${to} was not run: ${String(err)}`
    }
    if (said.includes('running in the background') || said.includes('was not run')) {
      await update($, refused, () => `the name stays here: ${said}`)
    } else {
      await press($, { act: 'give', to }, sessionId)
    }
  } else {
    await press($, { act: 'give', to }, sessionId)
  }
  await ask($, sessionId)
}

// "i think it's okay for it to wait until i am finished clicking, and for me to see if its waiting for another click for me"
// Every second while a time is moving: one whose wait ran out is held, each
// once, and the pills are drawn again, so the flash ends and the wait shows.
async function moved($: EngineInterface, sessionId: string) {
  const pressed: View = (await read($, view)) ?? {}
  const moving = { ...pressed.moving }
  if (Object.keys(moving).length === 0) return
  const now = await $.clock.now()
  const due = Object.entries(moving).filter(([, m]) => now - m.at >= FLASH_MS + WAIT_MS)
  for (const [collection] of due) delete moving[collection]
  // Drawn again by a value that changed: the clock it was drawn at.
  await update($, view, () => ({ ...pressed, moving, drawn: now }))
  for (const [collection, m] of due) await press($, { act: 'hold', to: m.to, collection, until: m.until }, sessionId)
  if (due.length > 0) await ask($, sessionId)
}

// What is drawn now, and what each press of it does.
// 「[Opus 5.5] The person's open pull requests, asked of GitHub, kept for the band. A」
// 「[Opus 5.5] failure to ask is said under the pills, and told to Sentry, as any is.」
async function askPulls($: EngineInterface, sessionId: string) {
  const r = await $.process.run(pullsArgv(), { timeoutMs: 30000 })
  if (r.exitCode !== 0) {
    const shown = await errored($, `gh did not say the open pull requests: ${(r.stderr || r.stdout).trim()}`, sessionId)
    await update($, refused, () => shown)
    return
  }
  let pulls: Pull[]
  try {
    pulls = pullsOf(r.stdout)
  } catch (unread) {
    const shown = await errored($, `what gh said of the open pull requests did not read: ${String(unread)}`, sessionId)
    await update($, refused, () => shown)
    return
  }
  // 「[Opus 5.5] Which are this session's, as Provenance answers, asked of it through mycelia.」
  const asking = await asked($, '/pulls', { session: sessionId })
  if ('failure' in asking) {
    const shown = await errored($, asText(asking.failure), sessionId, JSON.stringify(asking.failure))
    await update($, refused, () => shown)
    // 「[Opus 5.5] What GitHub says now is drawn still, of what Provenance last said: a pull」
    // 「[Opus 5.5] request merged stood on as open while Provenance answered 401 (laye#51).」
    const last = new Set((await read($, mine)) ?? [])
    await update($, pulled, () => pulls.filter(p => last.has(keyOf(p))))
    return
  }
  const [, ...said] = asking.answered.split('\n')
  let keys: string[]
  try {
    keys = sessionPulls(said.join('\n'))
  } catch (unread) {
    const shown = await errored($, `what Provenance said of this session's pull requests did not read: ${String(unread)}`, sessionId)
    await update($, refused, () => shown)
    return
  }
  await update($, mine, () => keys)
  const named = new Set(keys)
  await update($, pulled, () => pulls.filter(p => named.has(keyOf(p))))
}

// "When i press Merge Twice i expect it to force through"
// 「[Opus 5.5] [merge] or [cancel], done by gh as the person, and GitHub asked again.」
async function onPull($: EngineInterface, what: 'ready' | 'merge' | 'force' | 'cancel', p: Pull, sessionId: string) {
  if ((what === 'merge' || what === 'force') && !(await restacked($, p, sessionId))) return askPulls($, sessionId)
  const argv = what === 'cancel' ? cancelArgv(p) : what === 'ready' ? readyArgv(p) : mergeArgv(p, what === 'force')
  const r = await $.process.run(argv, { timeoutMs: 60000 })
  const shown = r.exitCode === 0 ? null : await errored($, `${argv.join(' ')}: ${(r.stderr || r.stdout).trim()}`, sessionId)
  await update($, refused, () => shown)
  await askPulls($, sessionId)
}

// "i want A2UI"
// 「[Opus 5.5] A Button pressed on a surface that came in: its url opened, or its event sent」
// 「[Opus 5.5] back to whoever said the surface as A2UI's action, beside its userMessage」
// 「[Opus 5.5] (or its name), by ground say as this session.」
const ACTION = '/Users/s.b.vanhouten/.local/state/ug/ag-action.json'
async function onA2ui($: EngineInterface, sent: Sent, sessionId: string) {
  // 「[Opus 5.5] A press on what one of ag's own agents said is its to do.」
  if ((sent.from === APPROVALS || sent.from === COLLECTED || sent.from === FORKS) && 'message' in sent) {
    await ownAction($, sent.from, (sent.message as { action?: { name?: string; context?: Record<string, unknown> } }).action ?? {}, sessionId)
    return
  }
  if (sent.from === WRONG) return
  if (sent.from === PULLS && 'message' in sent) {
    const action = (sent.message as { action?: { context?: { repo?: string; number?: number; decided?: { says?: string } } } }).action
    const what = pullAsked(action?.context?.decided?.says)
    const p = ((await read($, pulled)) ?? []).find(x => x.repo === action?.context?.repo && x.number === action?.context?.number)
    if (what && p) await onPull($, what, p, sessionId)
    return
  }
  let argv: string[]
  if ('openUrl' in sent) argv = ['open', sent.openUrl]
  else {
    await $.fs.write(ACTION, JSON.stringify(sent.message))
    argv = ['ground', 'say', sent.from, '--a2ui', ACTION, sent.says]
  }
  const r = await $.process.run(argv, { env: { CLAUDE_CODE_SESSION_ID: sessionId }, timeoutMs: 30000 })
  await kept($, JSON.stringify({ at: await $.clock.now(), a2ui: sent, argv, exitCode: r.exitCode, stderr: r.stderr }))
  const shown = r.exitCode === 0 ? null : await errored($, `${argv.join(' ')}: ${(r.stderr || r.stdout).trim()}`, sessionId)
  await update($, refused, () => shown)
}

// 「[Opus 5.5] The pull requests on p's branch moved onto its base first; false, and said,」
// 「[Opus 5.5] when one was not, and then nothing is merged.」
async function restacked($: EngineInterface, p: Pull, sessionId: string): Promise<boolean> {
  const on = await $.process.run(onItArgv(p), { timeoutMs: 30000 })
  if (on.exitCode !== 0) {
    const shown = await errored($, `${onItArgv(p).join(' ')}: ${(on.stderr || on.stdout).trim()}`, sessionId)
    await update($, refused, () => shown)
    return false
  }
  for (const n of on.stdout.split('\n').map(l => l.trim()).filter(Boolean)) {
    const r = await $.process.run(moveArgv(p, n), { timeoutMs: 30000 })
    if (r.exitCode !== 0) {
      const shown = await errored($, `#${n} stands on ${p.head} and was not moved onto ${p.base}, so #${p.number} is not merged: ${(r.stderr || r.stdout).trim()}`, sessionId)
      await update($, refused, () => shown)
      return false
    }
  }
  return true
}

// 「[Opus 5.5] Every surface ag holds, in the order its pills stand: what went wrong, the forks,」
// 「[Opus 5.5] what waits to be approved, the collections, the pull requests, and what other」
// 「[Opus 5.5] sessions said to this one as A2UI.」
async function drawn($: EngineInterface, sessionId: string) {
  const now = await read($, said)
  const why = await read($, refused)
  const branched = (await read($, forks)) ?? { name: '', here: true, forks: [] }
  const pressed: View = (await read($, view)) ?? {}
  const lines = now?.ok ? now.lines : []
  const at = await $.clock.now()
  return pills({
    view: pressed,
    now: at,
    setUi: ui => update($, view, was => ({ ...(was ?? {}), a2ui: ui })),
    said: [
      { from: WRONG, a2ui: wrongSaid([now !== null && !now.ok ? now.text : null, why]) },
      { from: FORKS, a2ui: forksSaid(branched.forks, branched.name, branched.here) },
      { from: APPROVALS, a2ui: approvalsSaid(lines) },
      { from: COLLECTED, a2ui: collectionsSaid(lines, pressed.moving, at) },
      { from: PULLS, a2ui: pullsSaid((await read($, pulled)) ?? []) },
      ...lines.filter(l => l.way === 'in' && l.a2ui?.length).map(l => ({ from: l.who, a2ui: l.a2ui ?? [] })),
    ],
    a2ui: sent => onA2ui($, sent, sessionId),
  })
}

// 「[Opus 5.5] A press on what ag's own agents said, done: an approval approved or denied, a」
// 「[Opus 5.5] collection's time moved, said now, deleted, a message cancelled or edited, the」
// 「[Opus 5.5] name given to a fork.」
async function ownAction($: EngineInterface, from: string, action: { name?: string; context?: Record<string, unknown> }, sessionId: string) {
  const c = action.context ?? {}
  const to = String(c.to ?? '')
  const collection = c.collection === undefined ? undefined : String(c.collection)
  const id = c.id === undefined ? undefined : String(c.id)
  // 「[Opus 5.5] Only the moving of this collection is written, on the view as it is then.」
  const unmoved = () => update($, view, was => {
    const moving = { ...was?.moving }
    delete moving[collection ?? '']
    return { ...(was ?? {}), moving }
  })
  if (from === APPROVALS && action.name === 'approval') {
    const says = (c.decided as { says?: string } | undefined)?.says
    if (says === 'approve' || says === 'deny') await press($, { act: says === 'approve' ? 'release' : 'cancel', to, collection, id }, sessionId)
  } else if (from === COLLECTED && action.name === 'move') {
    // "another click resets timer, timer finishes means, you commit to this new time"
    const pressedAt = await $.clock.now()
    await update($, view, was => ({ ...(was ?? {}), moving: { ...was?.moving, [collection ?? '']: { to, until: String(c.until), at: pressedAt, up: true, pair: 0 } } }))
    return
  } else if (from === COLLECTED && action.name === 'esc') {
    await unmoved()
    return
  } else if (from === COLLECTED && (action.name === 'release' || action.name === 'cancel' || action.name === 'edit')) {
    await unmoved()
    await press($, { act: action.name, to, collection, id, ...(action.name === 'edit' ? { says: String(c.says ?? '') } : {}) }, sessionId)
  } else if (from === FORKS && action.name === 'fork') {
    const act = String(c.act)
    if (act === 'take' || act === 'give' || act === 'open') await named($, act, String(c.session), sessionId)
    return
  } else return
  await ask($, sessionId)
}

export const register: Register = on => {
  let sessionId = ''

  on('session.start', async ($, e, next) => {
    const started = await next(e)
    sessionId = await $.session.id()
    // 「[Opus 5.5] A refusal is the press of the ag that drew it. A reload is another ag,」
    // 「[Opus 5.5] and what an older one kept was not made through sacred-error: a page」
    // 「[Opus 5.5] kept at 10:42 stood whole above Cumulus's prompt after two reloads.」
    await update($, refused, () => null)
    // 「[Opus 5.5] Which pull requests are this session's is Provenance's to say, and nothing kept」
    // 「[Opus 5.5] from before says it: a list a removed transcript reading kept stood as [mycelia].」
    await update($, mine, () => null)
    // 「[Opus 5.5] Nor what GitHub said before: laye#52 stood as a draft to press [ready] on after a」
    // 「[Opus 5.5] reload, merged an hour and a half before, while the first ask was still out.」
    await update($, pulled, () => null)
    await ask($, sessionId)
    $.clock.every(EVERY_MS, () => ask($, sessionId))
    await askPulls($, sessionId)
    $.clock.every(PULLS_EVERY_MS, () => askPulls($, sessionId))
    $.clock.every(1000, () => moved($, sessionId))
    return started
  })

  // A press in the band: the mouse went down on a piece that is one.
  on('ui.message', async ($, e, next) => {
    const key = (e.data as { press?: string }).press
    if (key === undefined) return next(e)
    await (await drawn($, sessionId)).does[key]?.()
    return next(e)
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    // 「[Opus 5.5] Nothing but surfaces: none standing, nothing is drawn.」
    const band = await drawn($, sessionId)
    if (band.rows.length === 0) return next(e)
    const { Box, Client, Input } = $.ui.resolve(e)
    return (
      <Box flexDirection="column">
        <Client key="pills" module="./band.tsx" props={{ rows: band.rows }} />
        {band.fields.map(field => (
          <Input key={field.key} label={field.label} value={field.value} rows={field.rows} submitLabel="save" onSubmit={(says: string) => field.save(says)} />
        ))}
      </Box>
    )
  })
}
