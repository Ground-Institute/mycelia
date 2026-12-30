import { atom, read, update } from 'claude-code'
import type { Register, EngineInterface } from 'claude-code'

import type { Decided, Forks, Line, Pull, Said, View } from '../types'
import { hourOf, pills, underWay, FLASH_MS, WAIT_MS } from './pill'
import type { Press } from './pill'
import { from, pass, type SacredError } from './sacred-error'
import { heldOf, toItsEnd } from './end'
import { GROUND, groundPressed } from './ground'
import { rowsOf } from './lines'
import { behindArgv, behindOf, skyPill } from './sky'
import { heightOf } from './band'
import { cancelArgv, keyOf, mergeArgv, moveArgv, onItArgv, pullsArgv, pullsOf, readyArgv, sessionPulls } from './pulls'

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
// 「[Fable 5.2] Why the branches were last not read; null once they are.」
const unread = atom({ plugin: 'ag', key: 'unread' } as const, null)
// 「[Opus 5.5] Why the pull requests were last not listed, and when; null once they are.」
const unlisted = atom({ plugin: 'ag', key: 'unlisted' } as const, null)
// "the point of ag was always that a message like that ends up as an approvable pill for me"
// 「[Fable 5.2] laye's tasks of what this session said through the person's connector. It is said」
// 「[Fable 5.2] under the connector's key, which every session shares, so the session's own DID is」
// 「[Fable 5.2] not on it: the answer to the call, which names the task, says whose it is.」
const sent = atom({ plugin: 'ag', key: 'sent' } as const, null)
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
// 「[Opus 5.5] How often GitHub is asked again: checks move in minutes, not seconds.」
const PULLS_EVERY_MS = 120_000

// Every press and what it came to, written where it can be read from outside.
const PRESSES = '/Users/s.b.vanhouten/.local/state/ug/ag-presses'

const EVERY_MS = 5000

// 「[Fable 5.2] Every program ag starts, started in a folder that is always there. By default it」
// 「[Fable 5.2] is the session's, and a worktree removed under a session kept all of them from」
// 「[Fable 5.2] starting (2026-12-17 12:36Z). None of them reads the folder it is in.」
const ran = ($: EngineInterface, argv: readonly string[], init: { env?: Record<string, string>; timeoutMs?: number }) =>
  $.process.run(argv, { ...init, cwd: '/' })

// 「[Fable 5.2] The tasks an answer names, as QNTX says them (a2a_connector.go): "(laye task <id>:".」
export function tasksIn(answer: string): string[] {
  return answer.split('(laye task ').slice(1).map(rest => rest.split(':')[0] ?? '').filter(id => id.length === 36)
}

// One collection as laye keeps it, and mycelia keeps laye's answer whole.
// A collection is what one agent (from) said to one other (to), with its own id and time.
type Kept = {
  id?: string
  from?: string
  from_did?: string
  to: string
  did: string
  due: string
  waiting: { id: string; from: string; says: string; at: string; from_did: string; task?: string; reach?: object; admit?: object; a2ui?: unknown[] }[]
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
// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
// 「[Fable 5.2] What waits for a session this one came from comes in here too, saying for whom.」
export type Came = { did: string; name: string }
export function cameOf(line: string): Came[] {
  return line.split(' ').filter(w => w.startsWith('did:key:') && w.includes('=')).map(w => ({ did: w.slice(0, w.indexOf('=')), name: w.slice(w.indexOf('=') + 1) }))
}
export function linesOf(did: string, all: Kept[], tasks: readonly string[] = [], came: readonly Came[] = []): Line[] {
  const approval = (w: Kept['waiting'][number]) => !!(w.reach || w.admit)
  const lines: Line[] = []
  for (const one of all)
    if (one.did === did)
      for (const w of one.waiting)
        if (!approval(w)) lines.push({ way: 'in', to: one.did, collection: one.id, due: clockOf(one.due), at: one.due, who: one.from || w.from, says: w.says, id: w.id, a2ui: w.a2ui })
  for (const from of came)
    for (const one of all)
      if (one.did === from.did && one.did !== did)
        for (const w of one.waiting)
          if (!approval(w)) lines.push({ way: 'in', to: one.did, into: did, collection: one.id, due: clockOf(one.due), at: one.due, who: `${one.from || w.from} to ${from.name || one.to}`, says: w.says, id: w.id, a2ui: w.a2ui })
  for (const one of all)
    for (const w of one.waiting)
      if (!came.some(c => c.did === one.did) && (w.from_did === did || (w.task && tasks.includes(w.task))) && one.did !== did && !approval(w))
        lines.push({ way: 'out', to: one.did, collection: one.id, due: clockOf(one.due), at: one.due, who: one.to, says: w.says, id: w.id, a2ui: w.a2ui })
  for (const one of all)
    for (const w of one.waiting)
      if (approval(w)) lines.push({ way: 'approve', to: one.did, collection: one.id, due: clockOf(w.at), at: w.at, who: '', says: w.says, id: w.id })
  return lines
}

// "The ERROR is never collapsed, dropped, swallowed, truncated or suppressed;"
// 「[Opus 5.6] What laye names as not answering, beside what did (Ground-Institute/laye cflaye/src/front.ts,」
// 「[Opus 5.6] notAnswered), each as it came, in the words `ground collected` says it in.」
function missingOf(none: unknown): string[] {
  if (none === undefined) return []
  return (Array.isArray(none) ? none : [none]).map(one => `did not answer, so what waits there is not shown: ${JSON.stringify(one)}`)
}

// mycelia's answer: "200", the session's DID, and the kept file (its stamp,
// then laye's answer), a line each; else why not.
export function saidOf(answer: string, tasks: readonly string[] = []): Said {
  const [status, did, stamp, ...rest] = answer.split('\n')
  if (status !== '200') return { ok: false, text: [did, ...rest].filter(Boolean).join('\n') || answer, lines: [] }
  const body = rest.join('\n').trim()
  if (!body) return { ok: true, text: '', lines: [] }
  // 「[Opus 5.5] What mycelia kept in place of laye's collect is the Error of why it was not」
  // 「[Opus 5.5] collected (mycelia's refused.d), or, being none, ag's finding with it whole.」
  const failed = (hop: string): Said => {
    const received = here.receive('mycelia /collected', body)
    return { ok: false, text: asText(pass(received, hop)), lines: [], ...(sessionOver(received) ? { over: true } : {}) }
  }
  let laye: { collected?: Kept[]; error?: string; not_answered?: unknown }
  try {
    laye = JSON.parse(body) as { collected?: Kept[]; error?: string; not_answered?: unknown }
  } catch (notJson) {
    return failed(`ag read what mycelia kept, which is no JSON: ${String(notJson)}`)
  }
  if (laye.collected !== undefined) return { ok: true, text: '', lines: linesOf(did ?? '', laye.collected, tasks, cameOf(stamp ?? '')), missing: missingOf(laye.not_answered) }
  if (typeof laye.error === 'string') return { ok: false, text: laye.error, lines: [] }
  return failed('ag read what mycelia kept')
}

// What mycelia holds for the session now, kept for the band.
async function ask($: EngineInterface, sessionId: string) {
  const r = await asked($, '/collected', { session: sessionId })
  const now: Said = 'failure' in r ? { ok: false, text: asText(r.failure), lines: [] } : saidOf(r.answered, (await read($, sent)) ?? [])
  await update($, said, () => now)
  let branched: Forks = { name: '', here: true, forks: [] }
  try {
    const r = await ran($, ['ground', 'forks', 'json'], { env: { CLAUDE_CODE_SESSION_ID: sessionId }, timeoutMs: 10000 })
    if (r.exitCode === 0) {
      const f = JSON.parse(r.stdout || '{}') as Partial<Forks>
      branched = { name: f.name ?? '', here: f.here ?? true, forks: f.forks ?? [] }
    }
    await update($, unread, () => null)
  } catch (err) {
    // 「[Fable 5.2] The branches not being read is said under the pills, where ag is where it broke.」
    branched = { name: '', here: true, forks: [] }
    const why = asText(here.make({ severity: 'warn', context: { surface: 'forks' }, title: 'ground was not asked which sessions were forked from this one', why: String(err) }))
    await update($, unread, () => why)
  }
  await update($, forks, () => branched)
}

// "BUT AG WOULD KNOW, RIGHT ?"
// A press on what is collected is the person's click, and only ag sees it:
// 「[Opus 5.6] ag asks mycelia directly over its socket, and mycelia sees that it is Claude Code that」
// 「[Opus 5.6] asks. What it is given when it is let in says only that it was; it opens nothing.」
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

// "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
// 「[Opus 5.5] mycelia's own: the session it holds for the person is over, saying until when」
// 「[Opus 5.5] and what to run (refused.d SESSION_OVER). Drawn loudest of all above the prompt.」
export function sessionOver(failure: SacredError): boolean {
  return failure.source === 'mycelia' && failure.code?.domain === 'mycelia' && failure.code?.reason === 'session-over'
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

// 「[Opus 5.5] Whether a fetch failed because nothing listened at mycelia's socket.」
const nobodyListened = (err: unknown) => ['ECONNREFUSED', 'ENOENT'].some(code => String(err).includes(code))
const WAITS = 4
const WAIT_FOR_MYCELIA_MS = 1000

// "why isnt it one?"
// 「[Opus 5.5] The one way ag asks mycelia: with the secret, paired first when ag holds」
// 「[Opus 5.5] none, and again, once, only on mycelia's own not-paired. mycelia's whole」
// 「[Opus 5.5] answer when it is done, else the Error of why not: mycelia's, laye's passed」
// 「[Opus 5.5] on, or ag's own where ag is where it broke.」
async function asked($: EngineInterface, path: string, body: unknown): Promise<{ answered: string } | { failure: SacredError }> {
  let waits = 0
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
      // 「[Opus 5.5] Nobody listened, so nothing was asked: mycelia puts its own new version in its」
      // 「[Opus 5.5] place, and its socket is gone for a moment (2026-12-19 11:22:46). Asked again.」
      if (nobodyListened(err) && waits < WAITS) {
        waits++
        tries--
        await $.clock.sleep(WAIT_FOR_MYCELIA_MS)
        continue
      }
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
  // 「[Fable 5.2] Released here, what waits for the one this session came from is this session's: an act of its own.」
  if (d.act === 'release' && d.into) return ['/api/collected/into', { ...body, into: d.into }]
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
  const told = await ran($, ['ground', 'errored', 'ag', answered && answered !== why ? `${why}\n${answered}` : why], {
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
  const r = await ran($, argv, { env: { CLAUDE_CODE_SESSION_ID: sessionId }, timeoutMs: 60000 })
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
  const now = await $.clock.now()
  // 「[Opus 5.5] A press not answered yet says how long it has been: drawn again each second.」
  if (((await read($, decided)) ?? []).some(underWay)) await update($, view, was => ({ ...was, drawn: now }))
  if (Object.keys(moving).length === 0) return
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
// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] The lines, asked of Provenance through mycelia: this session's turns' symbols, oldest」
// 「[Opus 5.5] first, kept for the pane; what went wrong kept in their place, said in the pane.」
async function askLines($: EngineInterface, sessionId: string) {
  const asking = await asked($, '/lines', { session: sessionId })
  // 「[Opus 5.5] The pane went blank while one refresh came back late ("no complete answer within」
  // 「[Opus 5.5] 3000 ms"): what it drew stays, and why the refresh failed is said above it.」
  if ('failure' in asking) {
    await update($, lined, was => ({ rows: was?.rows ?? [], why: asText(asking.failure) }))
    return
  }
  const [, ...said] = asking.answered.split('\n')
  try {
    const rows = rowsOf(said.join('\n'))
    await update($, lined, () => ({ rows }))
  } catch (unread) {
    await update($, lined, was => ({ rows: was?.rows ?? [], why: `what Provenance said of the lines did not read: ${String(unread)}` }))
  }
}

// "it is a state change"
// "it is not an error like other sessions tried to make it"
// "where we exhaust the entire sentry budget in a second"
// 「[Opus 5.5] How far behind sky is, asked of mycelia, which keeps what ground said, and drawn. What it last said stands while it」
// 「[Opus 5.5] does not say, with why beside it; none of it is told to Sentry.」
async function askBehind($: EngineInterface) {
  try {
    const r = await ran($, behindArgv(), { timeoutMs: 10000 })
    if (r.exitCode !== 0) throw new Error((r.stderr || r.stdout).trim() || `it exited ${r.exitCode}`)
    const now = behindOf(r.stdout)
    await update($, behind, () => now)
  } catch (unsaid) {
    const why = `mycelia did not say how far behind sky is: ${unsaid instanceof Error ? unsaid.message : String(unsaid)}`
    await update($, behind, was => ({ days: was?.days ?? 0, why }))
  }
}

// 「[Opus 5.5] A list not asked stood as a press refused: red over the approval it had nothing to do」
// 「[Opus 5.5] with, until the next press (2026-12-19).」
async function notListed($: EngineInterface, why: string) {
  const at = await $.clock.now()
  await update($, unlisted, () => ({ why, at }))
}

async function askPulls($: EngineInterface, sessionId: string) {
  const r = await ran($, pullsArgv(), { timeoutMs: 30000 })
  if (r.exitCode !== 0) {
    const shown = await errored($, `gh did not say the open pull requests: ${(r.stderr || r.stdout).trim()}`, sessionId)
    await notListed($, shown)
    return
  }
  let pulls: Pull[]
  try {
    pulls = pullsOf(r.stdout)
  } catch (unread) {
    const shown = await errored($, `what gh said of the open pull requests did not read: ${String(unread)}`, sessionId)
    await notListed($, shown)
    return
  }
  // 「[Opus 5.5] Which are this session's, as Provenance answers, asked of it through mycelia.」
  const asking = await asked($, '/pulls', { session: sessionId })
  if ('failure' in asking) {
    const shown = await errored($, asText(asking.failure), sessionId, JSON.stringify(asking.failure))
    await notListed($, shown)
    // 「[Opus 5.5] What GitHub says now is drawn still, of what Provenance last said: a pull」
    // 「[Opus 5.5] request merged stood on as open while Provenance answered 401 (laye#51).」
    const last = new Set((await read($, mine)) ?? [])
    const still = await withLanded($, pulls.filter(p => last.has(keyOf(p))))
    await update($, pulled, () => still)
    return
  }
  const [, ...said] = asking.answered.split('\n')
  let keys: string[]
  try {
    keys = sessionPulls(said.join('\n'))
  } catch (unread) {
    const shown = await errored($, `what Provenance said of this session's pull requests did not read: ${String(unread)}`, sessionId)
    await notListed($, shown)
    return
  }
  await update($, unlisted, () => null)
  await update($, mine, () => keys)
  const named = new Set(keys)
  const drawn = await withLanded($, pulls.filter(p => named.has(keyOf(p))))
  await update($, pulled, () => drawn)
}

// "but its merged"
// "recently merged may linger for a day though"
// 「[Fable 5.2] The pull requests a press here merged or closed, and when. Each stands on for」
// 「[Fable 5.2] a day as what it became: mycelia#28 stood as [MERGE] [cancel] after it was」
// 「[Fable 5.2] merged, as GitHub's search still listed it open (2026-11-29 22:51).」
const landed = atom({ plugin: 'ag', key: 'landed' } as const, null)
// 「[Opus 5.5] The approvals a press here answered, and when: drawn on for half an hour.」
const decided = atom({ plugin: 'ag', key: 'decided' } as const, null)
// 「[Opus 5.5] This session's line, kept for the pane ⏚ opens.」
const lined = atom({ plugin: 'ag', key: 'lined' } as const, null)
// "think of one ] as a day"
// 「[Opus 5.5] How far behind sky is, as mycelia last kept ground saying it.」
const behind = atom({ plugin: 'ag', key: 'behind' } as const, null)
const BEHIND_EVERY_MS = 60 * 1000
// 「[Opus 5.5] Provenance draws the lines again at most once a minute (scening.go sceneFresh).」
const LINES_EVERY_MS = 60 * 1000
const HALF_AN_HOUR_MS = 30 * 60 * 1000
const A_DAY_MS = 24 * 60 * 60 * 1000
// 「[Fable 5.2] What GitHub says is open, less what a press here landed, and those after it.」
async function withLanded($: EngineInterface, open: Pull[]): Promise<Pull[]> {
  const now = await $.clock.now()
  const kept = ((await read($, landed)) ?? []).filter(l => now - l.at < A_DAY_MS)
  const keys = new Set(kept.map(l => keyOf(l.pull)))
  return [...open.filter(p => !keys.has(keyOf(p))), ...kept.map(l => l.pull)]
}

// "When i press Merge Twice i expect it to force through"
// 「[Opus 5.5] [merge] or [cancel], done by gh as the person, and GitHub asked again.」
async function onPull($: EngineInterface, what: 'ready' | 'merge' | 'force' | 'cancel', p: Pull, sessionId: string) {
  if ((what === 'merge' || what === 'force') && !(await restacked($, p, sessionId))) return askPulls($, sessionId)
  const argv = what === 'cancel' ? cancelArgv(p) : what === 'ready' ? readyArgv(p) : mergeArgv(p, what === 'force')
  const r = await ran($, argv, { timeoutMs: 60000 })
  const shown = r.exitCode === 0 ? null : await errored($, `${argv.join(' ')}: ${(r.stderr || r.stdout).trim()}`, sessionId)
  await update($, refused, () => shown)
  if (r.exitCode === 0 && (what === 'force' || what === 'cancel')) {
    const at = await $.clock.now()
    const became: Pull = { ...p, waiting: false, landed: what === 'force' ? 'merged' : 'closed' }
    await update($, landed, was => [...(was ?? []).filter(l => keyOf(l.pull) !== keyOf(p) && at - l.at < A_DAY_MS), { pull: became, at }])
  }
  await askPulls($, sessionId)
}

// 「[Opus 5.5] The pull requests on p's branch moved onto its base first; false, and said,」
// 「[Opus 5.5] when one was not, and then nothing is merged.」
async function restacked($: EngineInterface, p: Pull, sessionId: string): Promise<boolean> {
  const on = await ran($, onItArgv(p), { timeoutMs: 30000 })
  if (on.exitCode !== 0) {
    const shown = await errored($, `${onItArgv(p).join(' ')}: ${(on.stderr || on.stdout).trim()}`, sessionId)
    await update($, refused, () => shown)
    return false
  }
  for (const n of on.stdout.split('\n').map(l => l.trim()).filter(Boolean)) {
    const r = await ran($, moveArgv(p, n), { timeoutMs: 30000 })
    if (r.exitCode !== 0) {
      const shown = await errored($, `#${n} stands on ${p.head} and was not moved onto ${p.base}, so #${p.number} is not merged: ${(r.stderr || r.stdout).trim()}`, sessionId)
      await update($, refused, () => shown)
      return false
    }
  }
  return true
}

// 「[Opus 5.5] Open: the pull request on GitHub, to inspect it, choosing nothing.」
async function openPull($: EngineInterface, p: Pull, sessionId: string) {
  const r = await ran($, ['open', p.url], { timeoutMs: 10000 })
  if (r.exitCode === 0) return
  const shown = await errored($, `open ${p.url}: ${(r.stderr || r.stdout).trim()}`, sessionId)
  await update($, refused, () => shown)
}

// 「[Fable 5.2] The band's width as the engine last said it.」
let bandWidth = 0
async function drawn($: EngineInterface, sessionId: string) {
  const now = await read($, said)
  const branched = (await read($, forks)) ?? { name: '', here: true, forks: [] }
  const pressed: View = (await read($, view)) ?? {}
  const lines = now?.ok ? now.lines : []
  const at = await $.clock.now()
  const ask$ = async (d: Press) => {
    const line = lines.find(l => l.way === 'approve' && l.id === d.id && l.collection === d.collection)
    const yes = d.act === 'release'
    // 「[Opus 5.5] What became of the press on an approval: null, not done, and its presses stand again.」
    const became = async (said: Decided['said'] | null) => {
      if (!line || (!yes && d.act !== 'cancel')) return
      const when = await $.clock.now()
      await update($, decided, was => [
        ...(was ?? []).filter(k => k.line.id !== line.id && when - k.at < HALF_AN_HOUR_MS),
        ...(said === null ? [] : [{ line, said, at: when }]),
      ])
    }
    await became(yes ? 'approving' : 'denying')
    const done = await press($, d, sessionId)
    // 「[Opus 5.5] An approval the node did as pressed is kept, with what it was answered.」
    await became(done ? (yes ? 'approved' : 'denied') : null)
    await ask($, sessionId)
  }
  return pills({
    lines,
    forks: branched.forks,
    name: branched.name,
    here: branched.here,
    view: pressed,
    width: bandWidth,
    now: at,
    clock: () => $.clock.now(),
    // 「[Opus 5.5] A press on the pills keeps whether the pane ⏚ opens is open.」
    set: pressedNow => update($, view, was => ({ ...pressedNow, ground: was?.ground })),
    // What was armed or edited is done with once it is asked; a time
    // still moving on this collection is the press's own no longer.
    act: async press => {
      const moving = { ...pressed.moving }
      delete moving[press.collection ?? '']
      await update($, view, () => ({ open: pressed.open, moving, ground: pressed.ground }))
      await ask$(press)
    },
    // "another click resets timer, timer finishes means, you commit to this new time"
    move: async (collection, to, until, up, pair) => {
      const at = await $.clock.now()
      await update($, view, () => ({ ...pressed, armed: undefined, moving: { ...pressed.moving, [collection]: { to, until, at, up, pair } } }))
    },
    named: (act, to) => named($, act, to, sessionId),
    pulls: (await read($, pulled)) ?? [],
    decided: ((await read($, decided)) ?? []).filter(k => at - k.at < HALF_AN_HOUR_MS),
    pull: (what, p) => onPull($, what, p, sessionId),
    open: p => openPull($, p, sessionId),
    sky: skyPill(await read($, behind)),
  })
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
    await update($, unlisted, () => null)
    // 「[Opus 5.5] A press under way was the ag before this one's: its answer reached nobody here.」
    await update($, decided, was => (was ?? []).filter(k => !underWay(k)))
    // 「[Opus 5.5] Which pull requests are this session's is Provenance's to say, and nothing kept」
    // 「[Opus 5.5] from before says it: a list a removed transcript reading kept stood as [mycelia].」
    await update($, mine, () => null)
    await ask($, sessionId)
    $.clock.every(EVERY_MS, () => ask($, sessionId))
    await askPulls($, sessionId)
    $.clock.every(PULLS_EVERY_MS, () => askPulls($, sessionId))
    $.clock.every(1000, () => moved($, sessionId))
    await askBehind($)
    $.clock.every(BEHIND_EVERY_MS, () => askBehind($))
    // 「[Opus 5.5] While the pane ⏚ opens is open, the lines are asked again as Provenance redraws them.」
    $.clock.every(LINES_EVERY_MS, async () => ((await read($, view))?.ground ? askLines($, sessionId) : undefined))
    return started
  })

  // 「[Fable 5.2] What a tool of the person's connectors answered: what waits by it is this session's.」
  on('tool.call', async ($, e, next) => {
    const answered = await next(e)
    const tasks = e.tool.startsWith('mcp__') ? tasksIn(answered.text ?? '') : []
    if (tasks.length > 0) {
      await update($, sent, was => [...new Set([...(was ?? []), ...tasks])].slice(-500))
      await ask($, sessionId)
    }
    return answered
  })

  // A press in the band: the mouse went down on a piece that is one.
  on('ui.message', async ($, e, next) => {
    const key = (e.data as { press?: string }).press
    if (key === undefined) return next(e)
    await (await drawn($, sessionId)).does[key]?.()
    return next(e)
  })

  // "i want it to always be present rightmost side dim"
  // 「[Opus 5.5] The pane ⏚ opens, closed any way, the person's Escape among them: ⏚ is dim again.」
  on('ui.close', async ($, e, next) => {
    if (e.id === GROUND) await update($, view, was => ({ ...was, ground: undefined }))
    return next(e)
  })

  // 「[Opus 5.5] The pane ⏚ opens: empty until it draws this session's line (Provenance's lines).」
  on('ui.render', { component: 'Pane', requestId: GROUND }, async ($, e) => {
    const { Box, Text } = $.ui.resolve(e)
    // "it needs to show the provenance lines of said session."
    // 「[Opus 5.5] P and M, a turn a row, the newest last: as many of the last turns as the pane shows.」
    const shown = await read($, lined)
    if (shown === null) return <Box />
    const room = (e.props as { scroll?: { bodyRows?: number } }).scroll?.bodyRows
    const why = shown.why === undefined ? 0 : 1
    const rows = room ? shown.rows.slice(-Math.max(1, room - why)) : shown.rows
    return (
      <Box flexDirection="column">
        {shown.why === undefined ? null : <Text color="red" wrap="truncate">{shown.why}</Text>}
        {rows.map((row, i) => (
          <Box key={`turn${i}`} flexDirection="row">
            <Box flexShrink={0}><Text>{` ${row.symbol} `}</Text></Box>
            <Text dimColor={row.faint || undefined} wrap="truncate">{row.m}</Text>
          </Box>
        ))}
      </Box>
    )
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e) => {
    const now = await read($, said)
    const why = [await read($, refused), await read($, unread)].filter(Boolean).join('\n') || null
    const late = await read($, unlisted)
    // 「[Opus 5.5] ⏚ is always drawn, so the band is, whatever else waits or went wrong.」
    const { Box, Text, Client, Input, Button } = $.ui.resolve(e)
    bandWidth = (e.props as { bodyColumns?: number }).bodyColumns ?? 0
    const days = await read($, behind)
    const band = await drawn($, sessionId)
    // 「[Opus 5.5] Taller than its room, and holding something new: its window goes to its end, where the row of pills is (end.ts).」
    const seen = (await read($, view)) ?? {}
    const high = heightOf(band.rows) + heightOf(band.left) + (now !== null && !now.ok ? 1 : 0) + (now?.missing?.length ?? 0) + (why === null ? 0 : 1) + (late === null ? 0 : 1) + (days?.why === undefined ? 0 : 1)
    toItsEnd($, e.requestId, heldOf(seen.open, seen.editing, high), high, (e.props as { maxRows?: number }).maxRows ?? high, failure => errored($, failure, sessionId))
    // "i tried, not seeing it"
    // 「[Opus 5.5] ⏚ is the engine's own plain Button, beside the band's last line: a Client's click is」
    // 「[Opus 5.5] not the person's to the engine, and the pane it opened waited unplaced below 144」
    // 「[Opus 5.5] columns (2026-12-04 13:52). A Button's press is the person's, placed at any width.」
    const ground = async () => {
      await groundPressed($, seen.ground === true, async open => {
        await update($, view, was => ({ ...was, ground: open ? true : undefined }))
        if (open) await askLines($, sessionId)
      }, async failure => {
        const shown = await errored($, failure, sessionId)
        await update($, refused, () => shown)
      })
    }
    return (
      <Box flexDirection="row" alignItems="flex-end">
      <Box flexDirection="column" flexGrow={1} flexShrink={1}>
        {/* 「[Fable 5.2] What went wrong stands over the band: its last row, the pills, stays next to the prompt.」 */}
        {now !== null && !now.ok && !now.over ? <Text color="red">{now.text}</Text> : null}
        {/* "just to have this be more easier to follow, not require an agentic session, and for it to be obvious" */}
        {now !== null && !now.ok && now.over ? <Text backgroundColor="red" color="white" bold>{` ${now.text.split('\n')[0]} `}</Text> : null}
        {now !== null && !now.ok && now.over && now.text.includes('\n') ? <Text color="red">{now.text.split('\n').slice(1).join('\n')}</Text> : null}
        {(now?.missing ?? []).map((text, i) => <Text key={`missing${i}`} color="red">{text}</Text>)}
        {late === null ? null : <Text color="red">{`${hourOf(late.at)} the pull requests were not listed, and are asked for again: ${late.why}`}</Text>}
        {days?.why === undefined ? null : <Text color="red">{days.why}</Text>}
        {why === null ? null : <Text color="red">{why}</Text>}
        {/* 「[Fable 5.2] Edited, a collection is two columns: who, the time and its +- on the left, the words in their fields on the right, over the row of pills.」 */}
        {band.over > 0 ? <Client key="over" module="./band.tsx" props={{ rows: band.rows.slice(0, band.over) }} /> : null}
        {/* 「[Fable 5.2] The field stands directly in its row, beside the left column: inside a box of its own the engine draws its words as one cut line once the cursor is in it (seen in a terminal, 2026-11-29).」 */}
        {band.fields.map((field, i) => {
          const last = i === band.fields.length - 1
          const paired = band.left.length === band.fields.length
          return (
            <Box key={`edited${i}`} flexDirection="row">
              <Box flexShrink={0}>
                <Client key={last ? 'pills' : `left${i}`} module="./band.tsx" props={{ rows: paired ? [band.left[i]] : last ? band.left : [] }} />
              </Box>
              <Input key={field.key} label={field.label || undefined} value={field.value} rows={field.rows} submitLabel="save" onSubmit={(says: string) => field.save(says)} />
            </Box>
          )
        })}
        <Client key={band.fields.length > 0 ? 'row' : 'pills'} module="./band.tsx" props={{ rows: band.rows.slice(band.over) }} />
      </Box>
        {/* "i want it to always be present rightmost side dim" */}
        <Button key={GROUND} plain dimColor={seen.ground !== true} onPress={ground}>⏚</Button>
      </Box>
    )
  })
}
