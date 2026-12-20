import type { Register } from 'claude-code'

import type { View } from '../types'
import { pills } from './pill'
import { heldOf, toItsEnd } from './end'
import { heightOf } from './band'
import { GROUND, groundPressed } from './ground'
import { SITUATION } from './situation'

// "i am not following, is the test realistic or not?"
// "can you TDD what i run into or not ?"
// 「[Opus 5.5] ag's own pill.tsx and band.tsx, copied in by ag/terminal/check, drawn in a real」
// 「[Opus 5.5] Claude Code as ag draws them, over the prompt. What a press would do is only said:」
// 「[Opus 5.5] the status line says each press, numbered, so the check reads what was pressed.」
let view: View = SITUATION.view
let n = 0

const drawn = () => pills({
  lines: SITUATION.lines,
  forks: [],
  name: 'ag',
  here: true,
  view,
  now: Date.now(),
  clock: async () => Date.now(),
  set: () => undefined,
  act: () => undefined,
  move: () => undefined,
  named: () => undefined,
  pulls: [],
  decided: [],
  pull: () => undefined,
  open: () => undefined,
  sky: '',
})

export const register: Register = on => {
  on('ui.message', async ($, e, next) => {
    const key = (e.data as { press?: string }).press
    if (key === undefined) return next(e)
    // 「[Opus 5.5] As ag's pill press does: open it, or put it to rest.」
    if (key.startsWith('pill:')) view = view.open === key.slice(5) ? {} : { open: key.slice(5) }
    $.ui.status(`press ${++n}: ${key}`)
    return next(e)
  })
  on('ui.close', async ($, e, next) => {
    if (e.id === GROUND) view = { ...view, ground: undefined }
    return next(e)
  })
  on('ui.render', { component: 'Pane', requestId: GROUND }, async ($, e) => {
    const { Text } = $.ui.resolve(e)
    return <Text>the ground pane</Text>
  })
  on('ui.render', { component: 'AbovePrompt' }, async ($, e) => {
    const { Box, Client, Button } = $.ui.resolve(e)
    const { rows } = drawn()
    // 「[Opus 5.5] As ag's own register.tsx does: the band's window to its end when what it holds changed.」
    const high = heightOf(rows)
    toItsEnd($, e.requestId, heldOf(view.open, view.editing, high), high, (e.props as { maxRows?: number }).maxRows ?? high, why => $.ui.status(why))
    // 「[Opus 5.5] As ag's own register.tsx draws ⏚: the engine's plain Button beside the band's last line,」
    // 「[Opus 5.5] the pane opened or closed (ground.ts), and the press said on the status line.」
    const ground = async () => {
      $.ui.status(`press ${++n}: ground`)
      await groundPressed($, view.ground === true, open => { view = { ...view, ground: open ? true : undefined } }, why => $.ui.status(why))
    }
    return (
      <Box flexDirection="row" alignItems="flex-end">
        <Box flexDirection="column" flexGrow={1} flexShrink={1}>
          <Client key="pills" module="./band.tsx" props={{ rows }} />
        </Box>
        <Button key={GROUND} plain dimColor={view.ground !== true} onPress={ground}>⏚</Button>
      </Box>
    )
  })
}
