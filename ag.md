# ag
"
it's how you interface with laye, your A2A, and QNTX across any Agentic Harness

Permission requests reach the user through ag, 
Agent's can work on and request more reach grants for themselves or other's, and it goes through ag for human click approval
"
## Views

### Pills

"
In **ag** there are pills the way we understand them in conventional UI/UX,
the way you may see them in claude.ai or chatGPT or Manus, 
or the existing Chat Component in [[Elements]] 
they (the pills) are sorted by when they would 
consequence (affect) the active session, 
most urgent pills placed left-side of the row

The **pill** can be: 
- A permission request, 
- A2A from/to this session,
- repo relevant to the session, 
- room membership and activity, 
- related host's and active ssh,
- longer running tasks like an ongoing backfill or model being trained, 
- a piece of A2UI coming from some Agent rendered and interact-able directly, 
- any kind of relevant time-sensitive (active) items from Sentry, Linear, etc.

"
### Repository
Single repository view, from the active session's perspective.
Can be entered into from it's pill form.
Displays PR's, one PR per row
See immediately checks status for the main/master of the repo.
### PR
See what branch or PR is being targeted. 
Change it's target.

- R: You see the PR description, 
- L: And you can `[edit]` it, or `[merge]`, or `[cancel]` the entire PR
- L: You may click `[comment]` and R: opens up to let you type the comment. 
	- `[comment]` becomes `[send]`, and `[cancel]` aborts the commenting action. 

### Agent
An individual Agent view in relationship to the active session.

Two col:
- Primarily: 
	- L: Waking collection items pending reception to this session coming from that agent.
	- R: And pending waking collections sent to that session Agent by anything.
- in addition if space permits it, what is also shown are the:
	- L: Collections received by this session from that agent.
	- R: And any collections which have been sent to that session Agent by anything.


see: [[RELEASED]]

