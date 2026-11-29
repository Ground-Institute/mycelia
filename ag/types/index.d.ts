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
  // 「[Opus 5.5] What the A2UI renderer keeps of the person on its surfaces (hooks/surface.tsx).」
  a2ui?: SurfaceUi
  // 「[Opus 5.5] The pull request whose checks are listed, by its key.」
  checks?: string }

// 「[Opus 5.5] By a component's key: what is open, the step an option stands at, the tab chosen,」
// 「[Opus 5.5] what was written at a path of each surface, the field typed in, the press armed.」
export type SurfaceUi = {
  open?: Record<string, boolean>
  steps?: Record<string, number>
  tabs?: Record<string, number>
  written?: Record<string, Record<string, unknown>>
  editing?: string
  armed?: { key: string; at: number }
  filters?: Record<string, string>
}

// What `ground collected json` last said for this session: the lines it
// holds, or, when it is no answer of the node's, what went wrong (ok false).
export type Said = { ok: boolean; text: string; lines: Line[] }

// A session that branched from this one, as `ground forks json` says it: its
// id, and the name it holds, empty for none.
export type Fork = { session: string; name: string; title: string; holds: boolean; running?: boolean }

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
}

declare module 'claude-code' {
  interface PluginState {
    ag: { said: Said | null; refused: string | null; forks: Forks | null; view: View | null; pulls: Pull[] | null; mine: string[] | null; answered: string[] | null }
  }
}
