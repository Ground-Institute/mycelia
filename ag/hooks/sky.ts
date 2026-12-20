import type { Behind } from '../types'

// "i want to see it in ag, like red and bold that sky sends arent going anywhere and there is a backlog, and how big that backlog is."
// "on the right side, so rightmost, a pill that when we have issues its like this:"
// "[SKY]]]]]]]]]"
// "in RED"
// "and less ] as it becomes less"
// "think of one ] as a day"
//
// "why isnt sky the thing managing this"
// 「[Opus 5.5] How far behind is ground's to say (ground behind); ag draws what it said.」
export const behindArgv = (): string[] => ['ground', 'behind']

// 「[Opus 5.5] What ground said. A ground from before it knew the word says its version in place」
// 「[Opus 5.5] of an answer, so what is no answer is thrown and shown, never taken for no days.」
export function behindOf(stdout: string): Behind {
  let said: Partial<Behind>
  try {
    said = JSON.parse(stdout) as Partial<Behind>
  } catch (unread) {
    throw new Error(`it answered "${stdout.trim()}": ${unread instanceof Error ? unread.message : String(unread)}`, { cause: unread })
  }
  if (typeof said.days !== 'number') throw new Error(`it named no days: ${stdout.trim()}`)
  return { days: said.days }
}

// 「[Opus 5.5] A ] a day; behind by no day, nothing.」
export const skyPill = (behind: Behind | null): string => (behind !== null && behind.days > 0 ? `[SKY${']'.repeat(behind.days)}` : '')
