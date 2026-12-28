//
// 「[Opus 5.5, Fable 5.2] The person's own drawing of an open collection, 2026-11-14T09:11:49Z, session」
// 「[Opus 5.5, Fable 5.2] 52cb0f50-ddab-40a8-85a2-e89eafed0ee8, and what they said of it at 09:12:03:」
//
// "so, being 'clicked-in', only then you see the full:"
// "❯ +- +- [now]         [edit]              [cancel]"
// "  16:25 <-- Shiitake: Some text of Shiitake to us."
// "not with  ❯"
//
// 「[Fable 5.2] What the person does with ag, and what ag then shows: each drawing is what ag」
// 「[Fable 5.2] draws for the situation its name says, to the character, and drawn.test.tsx」
// 「[Fable 5.2] holds ag to it. These are true always. When the person changes one, it is」
// 「[Fable 5.2] changed here, and that is what is true from then on.」
export const DRAWINGS = {
  'two collections at rest': `
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'a collection of today, open': `
  15:40  <-- Shiitake: hello
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'a collection of another day, open: a +- over month, day, hours and minutes': `
  11-15.08:00  --> Keeper: for Keeper
  +- +- +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 11-15.08:00->[Keeper]
`,
  'now pressed once': `
  15:40  <-- Shiitake: hello
  +- +- [NOW]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'delete pressed once': `
  15:40  <-- Shiitake: hello
  +- +- [now]         [edit]              [DELETE] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'the arrow of a message pressed once': `
  15:40  XXXXShiitake: hello
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'two things to approve': `
[approve] [deny]  REACH is 'lines:scene' of TOKEN on kapteyn, for ramen
[approve] [deny]  admit the key of ramen
`,
  'a session that branched from this one': `
⑂ Mycelia stays with  ● this session   ○ mycelia on k
`,
  'a repository beside a collection, in the one row': `
15:40<-[Shiitake] [laye]
`,
  'sky behind by nine days: the last pill of the one row': `
15:40<-[Shiitake] [laye] [SKY]]]]]]]]]
`,
  'sky behind by two days, and nothing else': `
[SKY]]
`,
  'a repository open, under the one row': `
  [merge] [cancel]  [██] #48 A wake in the person's night rolls over to their 08:00
  [MERGE] [cancel]  [▒█] #47 What is done to a Live Activity is told to Provenance
  [ready] [cancel]  []   #46 a draft
15:40<-[Shiitake] [laye]
`,
  'something to approve, and pills: the row stays last, next to the prompt': `
[approve] [deny]  admit the key of ramen
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'three messages in a collection: its +- and presses stay on the line over the pills': `
  15:40  <-- Shiitake: hello
  15:40  <-- Shiitake: and again
  15:40  <-- Shiitake: and once more
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'the hours + just pressed': `
  16:40  <-- Shiitake: hello
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'the minutes - pressed two seconds ago': `
  15:35  <-- Shiitake: hello
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'a collection being edited: [edit] wears what an open pill wears': `
  15:40  <-- Shiitake: ⟦hello⟧
  +- +- [now]
                      [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'a long message: on one line, its time directly over its +-': `
  15:40  <-- Shiitake: Provenance on k is slow to answer, and its answer says the mirrors were not fetched, so it waits.
  +- +- [now]         [edit]              [delete] [esc]
15:40<-[Shiitake] 16:00->[Shiitake]
`,
  'a pull request merged from here says merged, and one closed says closed': `
  merged                 #48 A wake in the person's night rolls over to their 08:00
  [MERGE] [cancel]  [▒█] #47 What is done to a Live Activity is told to Provenance
  closed                 #46 a draft
15:40<-[Shiitake] [laye]
`,
  // "and [mycelia] if everything is merged, should not look bright"
  'a repository whose pull requests all landed, at rest': `
15:40<-[Shiitake] [laye]
`,
  'a repository whose pull requests all landed, open': `
  merged                 #48 A wake in the person's night rolls over to their 08:00
  closed               #46 a draft
15:40<-[Shiitake] [laye]
`,
  'an approval approved here stands on, saying so, on the line it had': `
[approve] [deny]  admit the key of ramen
approved 15:00    REACH is 'lines:scene' of TOKEN on kapteyn, for ramen
`,
  'an approval pressed here, not answered yet, says for how long': `
approving 12s     admit the key of ramen
`,
} as const

// "the color needs to not be something else suddently"
// "so the greens and the reds i was used to they need to stay"
// 「[Fable 5.2] What each piece wears in each drawing, a line a piece that wears anything: its」
// 「[Fable 5.2] words, its colour, its background, then bold, dim or inverse. Held as the」
// 「[Fable 5.2] drawings are: a colour that changes fails.」
export const WORN = {
  'two collections at rest': `

`,
  'a collection of today, open': `
"Shiitake" - - bold
"hello" - - dim
"15:40<-[Shiitake]" - - bold inverse
`,
  'a collection of another day, open: a +- over month, day, hours and minutes': `
"Keeper" - - bold
"for Keeper" - - dim
"11-15.08:00->[Keeper]" - - bold inverse
`,
  'now pressed once': `
"Shiitake" - - bold
"hello" - - dim
"[NOW]" green - bold
"15:40<-[Shiitake]" - - bold inverse
`,
  'delete pressed once': `
"Shiitake" - - bold
"hello" - - dim
"[DELETE]" red - bold
"15:40<-[Shiitake]" - - bold inverse
`,
  'the arrow of a message pressed once': `
"XXXX" red -
"Shiitake" - - bold
"hello" - - dim
"15:40<-[Shiitake]" - - bold inverse
`,
  'two things to approve': `
"REACH is 'lines:scene' of TOKEN on kapteyn, for ramen" - - bold
"admit the key of ramen" - - bold
`,
  'a session that branched from this one': `
"● this session" - - bold
"○ mycelia on k" - - dim
`,
  'a repository beside a collection, in the one row': `

`,
  'sky behind by nine days: the last pill of the one row': `
"[SKY]]]]]]]]]" #ff0000 - bold
`,
  'sky behind by two days, and nothing else': `
"[SKY]]" #ff0000 - bold
`,
  'a repository open, under the one row': `
"█" green -
"█" green -
"[MERGE]" orange - bold
"▒" gray -
"█" red -
"[laye]" - - bold inverse
`,
  'three messages in a collection: its +- and presses stay on the line over the pills': `
"Shiitake" - - bold
"hello" - - dim
"Shiitake" - - bold
"and again" - - dim
"Shiitake" - - bold
"and once more" - - dim
"15:40<-[Shiitake]" - - bold inverse
`,
  'something to approve, and pills: the row stays last, next to the prompt': `
"admit the key of ramen" - - bold
`,
  'the hours + just pressed': `
"16:40" black white
"Shiitake" - - bold
"hello" - - dim
"+" white green
"-" white green
"15:40<-[Shiitake]" - - bold inverse
`,
  'the minutes - pressed two seconds ago': `
"15:35" black white
"Shiitake" - - bold
"hello" - - dim
"+" black white
"-" black white
"15:40<-[Shiitake]" - - bold inverse
`,
  'a collection being edited: [edit] wears what an open pill wears': `
"Shiitake" - - bold
"[edit]" - - bold inverse
"15:40<-[Shiitake]" - - bold inverse
`,
  'a pull request merged from here says merged, and one closed says closed': `
"merged          " - - dim
"#48" - - dim
"A wake in the person's night rolls over to their 08:00" - - dim
"[MERGE]" orange - bold
"▒" gray -
"█" red -
"closed          " - - dim
"#46" - - dim
"a draft" - - dim
"[laye]" - - bold inverse
`,
  'a repository whose pull requests all landed, at rest': `
"[laye]" - - dim
`,
  'a repository whose pull requests all landed, open': `
"merged          " - - dim
"#48" - - dim
"A wake in the person's night rolls over to their 08:00" - - dim
"closed          " - - dim
"#46" - - dim
"a draft" - - dim
"[laye]" - - dim inverse
`,
  'an approval approved here stands on, saying so, on the line it had': `
"admit the key of ramen" - - bold
"approved 15:00  " - - dim
"REACH is 'lines:scene' of TOKEN on kapteyn, for ramen" - - dim
`,
  'an approval pressed here, not answered yet, says for how long': `
"approving 12s   " - - bold
"admit the key of ramen" - - bold
`,
} as const
