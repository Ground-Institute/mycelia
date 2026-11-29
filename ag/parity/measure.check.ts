import { expect, test } from 'bun:test'

import { measure } from './measure'
import kept from './a2ui.json'

// "it means you need to identify what part of A2UI we are leveraging"
// 「[Opus 5.5] What a2ui.json says ag reads and writes of the pinned A2UI is what running」
// 「[Opus 5.5] ag's renderer measures: `bun ag/parity/measure.ts` writes it again.」
test('the parity kept is the parity measured', () => {
  expect(measure()).toEqual(kept)
})
