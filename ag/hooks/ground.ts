import type { EngineInterface } from 'claude-code'

// "i want it to always be present rightmost side dim"
// "and clicking on it should expand a pane and make the symbol bright"
// 「[Opus 5.5] ⏚ opens the pane ground, and pressed again closes it. Whether it is open is」
// 「[Opus 5.5] handed to `set`, which keeps it in the view: ⏚ is bright while it is.」
export const GROUND = 'ground'

// 「[Opus 5.5] ⏚ pressed: the pane closed when open, else opened. Why it was not placed, when」
// 「[Opus 5.5] the engine did not place it, is handed to said, and ⏚ stays dim.」
export async function groundPressed($: EngineInterface, open: boolean, set: (open: boolean) => unknown, said: (why: string) => unknown): Promise<void> {
  if (open) {
    await $.ui.close({ id: GROUND })
    await set(false)
    return
  }
  const placed = await $.ui.open({ id: GROUND, title: '⏚' })
  if (!placed.isPlaced) {
    await said(`the pane ⏚ was not opened: ${placed.reason}`)
    return
  }
  await set(true)
}
