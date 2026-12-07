// "it needs to show the provenance lines of said session."
// "P: middle and takes the width of provenance lines in parallel, it’s centre aligned"
// "M: right-side from P"
// 「[Opus 5.5] A session as Provenance's lines say it (QNTX-Provenance scening.go), as fia draws it」
// 「[Opus 5.5] (pdk fia.rs): P a turn a row, its symbol (line.go: - talked, g a go, = changed, : no」
// 「[Opus 5.5] person opened it, S stopped, ? asked, ‽ decided alone); M beside it what governed the」
// 「[Opus 5.5] turn, control, rewrite, then context, the first with +n for the rest, context faint.」
import type { LineRow } from '../types'

type Turn = { symbol?: string; at_ms?: number; controls?: string[]; rewrites?: string[]; contexts?: string[] }
type Session = { turns?: Turn[] }

// 「[Opus 5.5] The kinds fia's M shows, in the order it takes them (fia.rs GOVERNING).」
const GOVERNING: Array<['control' | 'rewrite' | 'context', keyof Turn]> = [['control', 'controls'], ['rewrite', 'rewrites'], ['context', 'contexts']]

// 「[Opus 5.5] The session's rows, oldest first: each turn's symbol and what governed it. Throws」
// 「[Opus 5.5] when what mycelia handed does not read.」
export function rowsOf(answer: string): LineRow[] {
  const turns = (JSON.parse(answer) as Session).turns ?? []
  return [...turns].sort((a, b) => (a.at_ms ?? 0) - (b.at_ms ?? 0)).map(turn => {
    const all = GOVERNING.flatMap(([kind, key]) => ((turn[key] as string[] | undefined) ?? []).map(text => ({ kind, text })))
    const first = all[0]
    const more = all.length > 1 ? ` +${all.length - 1}` : ''
    return { symbol: turn.symbol ?? '', m: first ? ` ${first.kind}${more} ${first.text}` : '', faint: first?.kind === 'context' }
  })
}
