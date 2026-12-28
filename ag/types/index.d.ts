// One message, as ag draws it on a line: which way it goes, the DID of the
// agent it waits for, when it is due on this clock, who said it or is to hear
// it, what it says, and the id the node names it by.
export type Line = {
  // An approval is the thing itself, the person's to approve or deny.
  way: 'in' | 'out' | 'approve'
  to: string
  due: string
  // When it is due, RFC3339: what a pill says, and what -1h and +1h move.
  at?: string
  // The collection it is in, by the id laye names it by: what a press is on.
  collection?: string
  who: string
  says: string
  id: string
  // "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
  // 「[Fable 5.2] This session's DID, where it waits for one this session came from: released, it is this one's.」
  into?: string
  // 「[Opus 5.5] The A2UI messages said beside it, as laye keeps them: drawn under it open.」
  a2ui?: unknown[]
}

// A time moved by +- and not yet held: on whom, the time, when it was last
// pressed, up or down, and which +- (0 the hours, 1 the minutes).
export type Moving = { to: string; until: string; at: number; up: boolean; pair: number }

// What of the pills is pressed: the one open, the press armed and when, the
// time each collection is moved to and not yet held at, the pill edited.
export type View = { open?: string; armed?: { id: string; at: number }; moving?: Record<string, Moving>; editing?: string; drawn?: number
  // 「[Opus 5.5] The pull requests [merge] was pressed on once, by key: drawn green.」
  merging?: Record<string, true>
  // 「[Opus 5.5] The pull request whose checks are listed, by its key.」
  checks?: string
  // 「[Opus 5.5] Whether the pane ⏚ opens is open: ⏚ is bright while it is.」
  ground?: true }

// What `ground collected json` last said for this session: the lines it
// holds, or, when it is no answer of the node's, what went wrong (ok false).
// 「[Opus 5.5] over: the person's session is over, as mycelia said it (refused.d SESSION_OVER).」
// 「[Opus 5.6] missing: what did not answer of what laye asked, a line each, where what did is in lines.」
export type Said = { ok: boolean; text: string; lines: Line[]; over?: boolean; missing?: string[] }

// A session that branched from this one, as `ground forks json` says it: its
// id, and the name it holds, empty for none.
export type Fork = { session: string; name: string; title: string; holds: boolean; running?: boolean }

// 「[Opus 5.5] How many days of transcripts the node was not sent, as `ground behind` says it, or why ground did not say (hooks/sky.ts).」
export type Behind = { days: number; why?: string }

// This session's own name, and the sessions that branched from it.
export type Forks = { name: string; here: boolean; forks: Fork[] }

// "repo pills with pr per repo in it"
// 「[Opus 5.5] The segment a check is drawn as, and a pull request as ag draws it (hooks/pulls.tsx).」
export type CheckState = 'waiting' | 'running' | 'done' | 'failed'
export type Check = { name: string; state: CheckState }
export type Pull = {
  repo: string
  number: number
  title: string
  url: string
  draft: boolean
  // 「[Opus 5.5] When it was opened, RFC3339: the most recent first.」
  createdAt: string
  // 「[Opus 5.5] A merge asked for, waiting on the checks (GitHub's auto-merge).」
  waiting: boolean
  checks: Check[]
  // "why wont ag show the true hierrchy"
  // 「[Opus 5.5] The branch it is merged into, and its own: a pull request whose base is」
  // 「[Opus 5.5] another's head stands on that one.」
  base: string
  head: string
  // "recently merged may linger for a day though"
  // "but it needs to be clear its merged vs not"
  // 「[Fable 5.2] Merged or closed by a press here: it stands on for a day, saying which.」
  landed?: 'merged' | 'closed'
}

// "you would think it would be more usefull if that approval also lingered, for like 30min"
// 「[Opus 5.5] An approval pressed here, what it was answered with, and when.」
// 「[Opus 5.5] approving and denying while the node has not answered the press, at being when it was made.」
export type Decided = { line: Line; said: 'approving' | 'denying' | 'approved' | 'denied'; at: number }

// 「[Opus 5.5] Why the pull requests were last not listed, and when; null once they are.」
export type Unlisted = { why: string; at: number }

// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] This session's line as Provenance's scene says it, a turn a symbol, or why it is not.」
export type LineRow = { symbol: string; m: string; faint: boolean }
// 「[Opus 5.5] A refresh that failed keeps the rows the last one gave, and says why beside them.」
export type Lined = { rows: LineRow[]; why?: string }

declare module 'claude-code' {
  interface PluginState {
    ag: { said: Said | null; refused: string | null; unread: string | null; unlisted: Unlisted | null; sent: string[] | null; forks: Forks | null; view: View | null; pulls: Pull[] | null; mine: string[] | null; landed: Array<{ pull: Pull; at: number }> | null; decided: Decided[] | null; lined: Lined | null; behind: Behind | null }
  }
}
