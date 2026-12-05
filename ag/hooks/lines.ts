// "it needs to show the provenance lines of said session."
// "so ag needs to be a renderer of it."
// 「[Opus 5.5] Provenance's scene (QNTX-Provenance scening.go): every session of the namespace a」
// 「[Opus 5.5] line, each turn one symbol (line.go): - talked, g a go, = changed, : no person」
// 「[Opus 5.5] opened it, S stopped, ? asked, ‽ decided alone. ag draws what it says.」
type Scene = { scene?: { sessions?: Array<{ id?: string; turns?: Array<{ symbol?: string; at_ms?: number }> }> } }

// 「[Opus 5.5] This session's line in what mycelia handed on: its turns' symbols, oldest first;」
// 「[Opus 5.5] empty where the scene holds no such session. A scene that does not read throws.」
export function lineOf(answer: string, session: string): string {
  const scene = JSON.parse(answer) as Scene
  const turns = scene.scene?.sessions?.find(s => s.id === session)?.turns ?? []
  return [...turns].sort((a, b) => (a.at_ms ?? 0) - (b.at_ms ?? 0)).map(t => t.symbol ?? '').join('')
}
