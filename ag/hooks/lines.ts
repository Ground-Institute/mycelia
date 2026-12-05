// "it needs to show the provenance lines of said session."
// "so ag needs to be a renderer of it."
// 「[Opus 5.5] A session as Provenance's lines say it (QNTX-Provenance scening.go): each turn one」
// 「[Opus 5.5] symbol (line.go): - talked, g a go, = changed, : no person opened it, S stopped,」
// 「[Opus 5.5] ? asked, ‽ decided alone. mycelia hands ag its own session's object alone, {} where」
// 「[Opus 5.5] the lines hold none (mycelia.d sessionOf). ag draws what it says.」
type Session = { turns?: Array<{ symbol?: string; at_ms?: number }> }

// 「[Opus 5.5] The session's line: its turns' symbols, oldest first; empty for none. Throws when」
// 「[Opus 5.5] what mycelia handed does not read.」
export function lineOf(answer: string): string {
  const turns = (JSON.parse(answer) as Session).turns ?? []
  return [...turns].sort((a, b) => (a.at_ms ?? 0) - (b.at_ms ?? 0)).map(t => t.symbol ?? '').join('')
}
