// "repo pills with pr per repo in it, with buttons the way Rubidium has thought it out"
// "i want to know when i open the repo pill. its checks, a way to open it anyways to inspect, and Merge, or Cancel"
// "When i press Merge Twice i expect it to force through"
//
// 「[Opus 5.5] The person's open pull requests, a pill per repository and each pull its」
// 「[Opus 5.5] own row, asked of GitHub with gh in one query, checks and all. Merge and」
// 「[Opus 5.5] Cancel are QNTX ADR-052's: Merge merges when the head's checks are green,」
// 「[Opus 5.5] now if they are, and pressed again while it waits, forces it through;」
// 「[Opus 5.5] Cancel takes back a merge that waits, and with none waiting, pressed」
// 「[Opus 5.5] twice, closes the pull request.」

import type { Check, CheckState, Pull } from '../types'

// 「[Opus 5.5] Every open pull request the person opened, with the checks on its head.」
export const PULLS_QUERY = `query {
  search(query: "is:pr is:open author:@me archived:false", type: ISSUE, first: 100) {
    nodes {
      ... on PullRequest {
        number title url isDraft createdAt baseRefName headRefName
        autoMergeRequest { enabledAt }
        repository { nameWithOwner }
        commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 50) { nodes {
          ... on CheckRun { name status conclusion }
          ... on StatusContext { context state }
        } } } } } }
      }
    }
  }
}`

// 「[Opus 5.5] The argv that asks it.」
export const pullsArgv = (): string[] => ['gh', 'api', 'graphql', '-f', `query=${PULLS_QUERY}`]

type Context = { name?: string; status?: string; conclusion?: string | null; context?: string; state?: string }

// 「[Opus 5.5] A check's segment. A check run that completed well, or was skipped or」
// 「[Opus 5.5] neutral, is done; one that completed otherwise failed; one not completed」
// 「[Opus 5.5] runs or waits. A commit status is its state.」
export function checkOf(c: Context): Check {
  if (c.context !== undefined) {
    const s = (c.state ?? '').toUpperCase()
    return { name: c.context, state: s === 'SUCCESS' ? 'done' : s === 'PENDING' || s === 'EXPECTED' ? 'running' : 'failed' }
  }
  const status = (c.status ?? '').toUpperCase()
  if (status !== 'COMPLETED') return { name: c.name ?? '', state: status === 'IN_PROGRESS' ? 'running' : 'waiting' }
  const conclusion = (c.conclusion ?? '').toUpperCase()
  return { name: c.name ?? '', state: ['SUCCESS', 'SKIPPED', 'NEUTRAL'].includes(conclusion) ? 'done' : 'failed' }
}

type Answered = {
  data?: { search?: { nodes?: Array<{
    number?: number; title?: string; url?: string; isDraft?: boolean; createdAt?: string; baseRefName?: string; headRefName?: string
    autoMergeRequest?: { enabledAt?: string } | null
    repository?: { nameWithOwner?: string }
    commits?: { nodes?: Array<{ commit?: { statusCheckRollup?: { contexts?: { nodes?: Context[] } } | null } }> }
  }> } }
}

// 「[Opus 5.5] What gh answered, as pull requests.」
export function pullsOf(answer: string): Pull[] {
  const answered = JSON.parse(answer) as Answered
  const pulls: Pull[] = []
  for (const n of answered.data?.search?.nodes ?? []) {
    if (!n.repository?.nameWithOwner || n.number === undefined) continue
    const contexts = n.commits?.nodes?.[0]?.commit?.statusCheckRollup?.contexts?.nodes ?? []
    pulls.push({
      repo: n.repository.nameWithOwner,
      number: n.number,
      title: n.title ?? '',
      url: n.url ?? '',
      draft: n.isDraft ?? false,
      createdAt: n.createdAt ?? '',
      waiting: Boolean(n.autoMergeRequest),
      checks: contexts.map(checkOf),
      base: n.baseRefName ?? '',
      head: n.headRefName ?? '',
    })
  }
  return pulls
}

// "yes, its more clear and doesnt require the reader to remember what is targetting what"
// 「[Opus 5.5] A pill a repository, by name. In each, the pull requests as they stack: one」
// 「[Opus 5.5] whose base is another's head stands under it, a step in; the newest first.」
export function byRepository(pulls: Pull[]): Array<{ repo: string; pulls: Array<{ pull: Pull; depth: number }> }> {
  const held = new Map<string, Pull[]>()
  for (const p of pulls) held.set(p.repo, [...(held.get(p.repo) ?? []), p])
  return [...held.entries()]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([repo, ps]) => ({ repo, pulls: stacked(ps) }))
}

function stacked(pulls: Pull[]): Array<{ pull: Pull; depth: number }> {
  const newest = (a: Pull, b: Pull) => b.number - a.number
  const byHead = new Map(pulls.filter(p => p.head).map(p => [p.head, p]))
  const on = (p: Pull) => {
    const under = byHead.get(p.base)
    return under !== undefined && under !== p ? under : undefined
  }
  const rows: Array<{ pull: Pull; depth: number }> = []
  const placed = new Set<Pull>()
  const place = (p: Pull, depth: number) => {
    if (placed.has(p)) return
    placed.add(p)
    rows.push({ pull: p, depth })
    for (const c of pulls.filter(c => on(c) === p).sort(newest)) place(c, depth + 1)
  }
  for (const p of pulls.filter(p => on(p) === undefined).sort(newest)) place(p, 0)
  // 「[Opus 5.5] A stack that loops on itself has no first: its pull requests stand at the left.」
  for (const p of pulls.filter(p => !placed.has(p)).sort(newest)) place(p, 0)
  return rows
}

// 「[Opus 5.5] Before a merge deletes its branch, the pull requests on that branch move onto」
// 「[Opus 5.5] its base: a pull request whose base is deleted is closed by GitHub (laye#52,」
// 「[Opus 5.5] 2026-11-29 17:14:11, a second after #51's branch went).」
export const onItArgv = (p: Pull): string[] => ['gh', 'pr', 'list', '-R', p.repo, '--base', p.head, '--state', 'open', '--json', 'number', '-q', '.[].number']
export const moveArgv = (p: Pull, number: string): string[] => ['gh', 'pr', 'edit', number, '-R', p.repo, '--base', p.base]

// "When i press Merge Twice i expect it to force through"
// 「[Opus 5.5] [merge] pressed: merges when the checks pass; pressed again while that」
// 「[Opus 5.5] waits, forced through.」
export function mergeArgv(p: Pull, force: boolean): string[] {
  return force ? pr(p, 'merge', '--merge', '--admin', '--delete-branch') : pr(p, 'merge', '--merge', '--auto', '--delete-branch')
}

// "yes, cancel you need to press on twice"
// 「[Opus 5.5] [cancel] pressed twice: the pull request is closed, and a merge that waited with it.」
export const cancelArgv = (p: Pull): string[] => pr(p, 'close')

// "if a PR is a Draft, the button that needs to be pressed first should be called [ready] and it should undraft it."
// 「[Opus 5.5] [ready] pressed: the draft is marked ready for review.」
export const readyArgv = (p: Pull): string[] => pr(p, 'ready')

// "that is our contract, nothing should be outside of contract"
// 「[Opus 5.5] The pull requests as A2UI, said by ag's own agent for them (PULLS): a surface a」
// 「[Opus 5.5] repository, its root elements' Pill saying the repository's name, holding a Roll」
// 「[Opus 5.5] of Approvals, a pull request each, stacked as they stand on one another. merge」
// 「[Opus 5.5] merges when the checks pass, and pressed again forces it through; cancel pressed」
// 「[Opus 5.5] again closes it; a draft's first is ready. Its checks a segment each; its number」
// 「[Opus 5.5] opens it.」
export const PULLS = 'ag:pulls'
const ELEMENTS = 'https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json'

// 「[Opus 5.5] What each press of an option says, and so what is done.」
export const SAYS = { ready: 'ready for review', merge: 'merge when the checks pass', force: 'force merge', arm: 'press cancel again to close it', cancel: 'close the pull request' } as const
const CANCEL = { label: 'cancel', means: 'no', steps: [{ says: SAYS.arm }, { says: SAYS.cancel, settles: 'now' }] }

export function pullsSaid(pulls: Pull[]): unknown[] {
  return byRepository(pulls).map(r => ({
    version: '1.0',
    createSurface: {
      surfaceId: `pulls:${r.repo}`,
      catalogId: ELEMENTS,
      components: [
        { id: 'root', component: 'Pill', title: r.repo.slice(r.repo.indexOf('/') + 1), child: 'roll' },
        { id: 'roll', component: 'Roll', children: r.pulls.map(({ pull }) => `pr-${pull.number}`) },
        ...r.pulls.map(({ pull: p, depth }) => ({
          id: `pr-${p.number}`,
          component: 'Approval',
          title: `${depth > 0 ? `${'  '.repeat(depth - 1)}↳ ` : ''}${p.title}`,
          link: { label: `#${p.number}`, href: p.url },
          checks: p.checks.map(c => ({ name: c.name, state: c.state })),
          options: p.draft
            ? [{ label: 'ready', means: 'yes', steps: [{ says: SAYS.ready, settles: 'now' }] }, CANCEL]
            : [{ label: 'merge', means: 'yes', steps: p.waiting ? [{ says: SAYS.force, settles: 'now' }] : [{ says: SAYS.merge, settles: 'when-ready' }, { says: SAYS.force, settles: 'now' }] }, CANCEL],
          merges: { label: 'its checks pass' },
          value: { '@path': `/decided/${p.number}` },
          action: { event: { name: 'pull', context: { repo: p.repo, number: p.number, decided: { '@path': `/decided/${p.number}` } } } },
        })),
      ],
    },
  }))
}

// 「[Opus 5.5] What a press on a pull request's Approval asks done, from what its step says.」
export function pullAsked(says: unknown): 'ready' | 'merge' | 'force' | 'cancel' | undefined {
  return says === SAYS.ready ? 'ready' : says === SAYS.merge ? 'merge' : says === SAYS.force ? 'force' : says === SAYS.cancel ? 'cancel' : undefined
}

// 「[Opus 5.5] A pull request by its key, owner/repo#n.」
export const keyOf = (p: { repo: string; number: number }): string => `${p.repo}#${p.number}`

// "repo pills with pr per repo in it"
// 「[Opus 5.5] What Provenance answers (QNTX-Provenance#76, proto/quote.proto Pulls): the」
// 「[Opus 5.5] repositories a session is part of a pull request in, and each pull request.」
// 「[Opus 5.5] A number comes as a string, as protojson writes an int64.」
type Answered76 = { repositories?: Array<{ repo?: string; pulls?: Array<{ number?: number | string }> }>; unread?: string[] }

// 「[Opus 5.5] The session's pull requests, owner/repo#n, as Provenance answered them.」
export function sessionPulls(answer: string): string[] {
  const answered = JSON.parse(answer) as Answered76
  const keys: string[] = []
  for (const r of answered.repositories ?? []) for (const p of r.pulls ?? []) if (r.repo && p.number !== undefined) keys.push(`${r.repo}#${p.number}`)
  return keys
}

// 「[Opus 5.5] A check as its segment: not started, running, done, failed (elements segments.ts).」
export const SEGMENT: Record<CheckState, string> = { waiting: '░', running: '▒', done: '█', failed: '█' }

const pr = (p: Pull, ...rest: string[]): string[] => ['gh', 'pr', ...rest.slice(0, 1), String(p.number), '-R', p.repo, ...rest.slice(1)]
