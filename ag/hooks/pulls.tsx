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

// Every open pull request the person opened, with the checks on its head.
export const PULLS_QUERY = `query {
  search(query: "is:pr is:open author:@me archived:false", type: ISSUE, first: 100) {
    nodes {
      ... on PullRequest {
        number title url isDraft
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

// The argv that asks it.
export const pullsArgv = (): string[] => ['gh', 'api', 'graphql', '-f', `query=${PULLS_QUERY}`]

type Context = { name?: string; status?: string; conclusion?: string | null; context?: string; state?: string }

// A check's segment. A check run that completed well, or was skipped or
// neutral, is done; one that completed otherwise failed; one not completed
// runs or waits. A commit status is its state.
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
    number?: number; title?: string; url?: string; isDraft?: boolean
    autoMergeRequest?: { enabledAt?: string } | null
    repository?: { nameWithOwner?: string }
    commits?: { nodes?: Array<{ commit?: { statusCheckRollup?: { contexts?: { nodes?: Context[] } } | null } }> }
  }> } }
}

// What gh answered, as pull requests.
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
      waiting: Boolean(n.autoMergeRequest),
      checks: contexts.map(checkOf),
    })
  }
  return pulls
}

// A pill a repository: its pull requests, newest number first; the pills by
// repository name.
export function byRepository(pulls: Pull[]): Array<{ repo: string; pulls: Pull[] }> {
  const held = new Map<string, Pull[]>()
  for (const p of pulls) held.set(p.repo, [...(held.get(p.repo) ?? []), p])
  return [...held.entries()]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([repo, ps]) => ({ repo, pulls: ps.sort((a, b) => b.number - a.number) }))
}

// Whether every check on the head is done well: merge now, not when they are.
export const green = (p: Pull): boolean => p.checks.every(c => c.state === 'done')

const pr = (p: Pull, ...rest: string[]): string[] => ['gh', 'pr', ...rest.slice(0, 1), String(p.number), '-R', p.repo, ...rest.slice(1)]

// Merge, pressed: now when the checks are green, else when they are; pressed
// again while it waits, forced through.
export function mergeArgv(p: Pull): string[] {
  if (p.waiting) return pr(p, 'merge', '--merge', '--admin', '--delete-branch')
  return green(p) ? pr(p, 'merge', '--merge', '--delete-branch') : pr(p, 'merge', '--merge', '--auto', '--delete-branch')
}

// Cancel, pressed: a merge that waits is taken back; with none waiting, the
// pull request is closed (pressed twice, as the pill arms it).
export function cancelArgv(p: Pull): string[] {
  return p.waiting ? pr(p, 'merge', '--disable-auto') : pr(p, 'close')
}

// A check as one mark: done, failed, running, waiting.
export const MARK: Record<CheckState, string> = { done: '✓', failed: '✗', running: '●', waiting: '○' }
