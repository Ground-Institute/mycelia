### mycelia

"so, why would the part that asks the node, not be able to be its own tiny binary"

mycelia is the one process on a machine that asks the node. What it learns it
keeps under `~/.local/state/ug/`, or writes into ground's store, and every
surface reads it there:

```
ag           above the prompt, per session
             the prompt
ug           the statusline, per session
ground_tmux  the tmux row
mycelia      asks the node, writes the store
```

It asks the node for:

- the node's row, with each plugin's deploy, kept in `mycelia`
- what the node left on its status row as news, written into ground's store,
  which sky hands to the session
- what is collected for an agent (QNTX `server/collected.go`), kept whole in
  `collected`: what waits for each session, and what each session said that
  waits for another

Where `QNTX_ETCD_ENDPOINT` names the etcd the node keeps what is collected in
(QNTX `[etcd] endpoint`, a key for each agent under `/collected/`), mycelia
does not ask the node for it: it reads the keys once, watches them from the
revision it read, and keeps them again in `collected`, in the shape the
node's answer has, each time one changes. A watch that ends, or that waited
five minutes, is read again whole. What etcd did not answer is kept in
`collected` in its place, as a refusal of the node's is.
「[Opus 5.6] This begins once a session runs on the machine, and not where none does.」

"Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation and can deprioritise or prioritise processes running on the machine it runs on."

「[Fable 5.2] Where `RAMEN_BACKLOG` names ramen's backlog and `QNTX_ETCD_ENDPOINT` the etcd, mycelia」
「[Fable 5.2] takes each key under `/backlog/` out of etcd and places it there, while the machine」
「[Fable 5.2] it runs on carries work: `backlog.d` says when that is, and how an item is taken」
「[Fable 5.2] and placed. Where etcd authenticates it asks as `QNTX_ETCD_USER`, with the password」
「[Fable 5.2] in `QNTX_ETCD_PASSWORD_FILE`.」

"what does it mean for anything to run on this machine"
"and Mycelia simply wont run unobservable things"

「[Fable 5.2] Where the machine's pbt says the machine serves mycelia (`project { origin:」
「[Fable 5.2] "Ground-Institute/mycelia" serve { } }`), mycelia puts itself: every ten minutes it」
「[Fable 5.2] asks the release `built-main` for the newest commit of main there is a build of,」
「[Fable 5.2] fetches that build, and puts it where it was started from only when the build says」
「[Fable 5.2] that commit as its version; then it starts again as it, in the same process.」
「[Fable 5.2] `mycelia runs` says what runs: the project, its commit, since when, as which」
「[Fable 5.2] process, from which file, and what the last asking came to (`puts.d`).」

「[Opus 5.5] On a Mac mycelia is an app signed for the Keychain group the person's session lives」
「[Opus 5.5] in, and the build main offers for an arm64 Mac is signed by nobody. mycelia puts it」
「[Opus 5.5] as the app is made: a copy of the app that runs with the build in it, signed by the」
「[Opus 5.5] same authority with the same entitlements, asked its version from there; then the two」
「[Opus 5.5] apps trade places in one rename, and the app before is kept in `.was` beside it」
「[Opus 5.5] (`app.d`).」

"Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"

「[Fable 5.2] Every other project the pbt says the machine serves, mycelia puts as well, one」
「[Fable 5.2] after another (`project { origin: "o/other" path: "/srv/other" serve { } }`). Such a」
「[Fable 5.2] project offers a tree for each commit, `other-x86_64-linux-<commit>.tar.gz`, on its」
「[Fable 5.2] release `built-main` beside the `head` that names the newest. mycelia opens the tree」
「[Fable 5.2] itself, as `<path>/<commit>/`, puts it only when its file `commit` says that commit,」
「[Fable 5.2] and moves the link `<path>/current` onto it in one rename. What still runs from the」
「[Fable 5.2] tree before is asked to end, and whatever keeps it running on the machine starts it」
「[Fable 5.2] again from the link. `mycelia runs` says for each: the commit that stands and where,」
「[Fable 5.2] what the last asking came to, and every process that runs from it with the commit」
「[Fable 5.2] whose tree it runs from (`stands.d`, `tree.d`).」

"if anything Claude needs to be managed by Mycelia"

「[Opus 5.6] Claude Code is put the same way, from Anthropic's own releases: the project `anthropics/claude-code`」
「[Opus 5.6] follows `latest` or `stable`, and its binary stands at `<path>/current/bin/claude` once its sha256 is the」
「[Opus 5.6] one Anthropic's manifest says. No session is ended for a newer version (`claude.d`).」

"herdr-core is something that has been getting worked on and is something i want Mycelia to deploy on every machine as well"

"fork it, we will be maintaining our own"

「[Opus 5.6] herdr-core as well, from the releases of our own: the project `teranos/herdr-core` stands at」
「[Opus 5.6] `<path>/current/herdr-core` by its version. No core is ended for a newer one (`herdr.d`).」

"so it should own it"

「[Opus 5.6] What `MYCELIA_LEAVES` names, units of the user's systemd, leaves now and then while the person is away」
「[Opus 5.6] from the machine `MYCELIA_LEAVES_WHILE_AWAY` names, whose mycelia says so by `MYCELIA_SAYS_AWAY`」
「[Opus 5.6] (`leaves.d`).」

"but Mycelia could own this"

「[Opus 5.6] A tree that holds a file `runs-on` is of programs a person, a session or a hook starts, as ground's:」
「[Opus 5.6] it is put whatever runs from the one before, and what runs is not ended.」

"you dont kill a node within letting it be for at least 10 minutes, so a session has at least that 10m window to do what it needs to do with its live version with their code."
"MAKE SURE THE CRASH CANT HAPPEN AGAIN"

「[Fable 5.2] What runs from the tree that stands is let be for its first ten minutes: no tree is」
「[Fable 5.2] put in its place while its youngest process has run for less. Where something ran」
「[Fable 5.2] from the tree before, what is started from the new one has to stay: one process of」
「[Fable 5.2] it, running a minute, within three. A tree nothing stays from is taken down again:」
「[Fable 5.2] the tree before stands and is started from, and the commit is written in」
「[Fable 5.2] `<path>/.unstayed` and not put again. `mycelia pull <n|main> <owner/project>` is a」
「[Fable 5.2] person asking: it is not held, and what did not stay is tried again. Whether a」
「[Fable 5.2] program answers is not asked; it stays by running.」

"and Agents cannot go around Mycelia's production workload, unless they do it via it."

「[Fable 5.2] What is not on main runs on a machine as a pull request: `mycelia pull 81` asks the」
「[Fable 5.2] mycelia running there to run pull request 81, and it puts the build of that pull」
「[Fable 5.2] request's head, from the release `built-pull-81` the pull request has while it is」
「[Fable 5.2] open, and each head pushed after it. Closed, the release goes, and mycelia runs」
「[Fable 5.2] main's again; `mycelia pull main` says so sooner. Nothing is merged into a branch of」
「[Fable 5.2] the machine's for it.」

"and for Mycelia to be able to target a secondary branch for following besides main"
"so the stacks wont actually die in a sense"

「[Opus 5.5] A project names its services, each where it stands and the branches it follows:」

```
project {
  origin: "o/other"

  service devkq {
    path: "/var/lib/devkq-tree"
    follows: ["dev-qpsk-stack"]
  }

  service K {
    path: "/var/lib/qntx-tree"
    follows: ["k-stack"]
    requires {
      service_ran_hash devkq {
        health {
          get: "/health"
          status: 200
          for: "30s"
        }
      }
    }
  }
}
```

「[Opus 5.5] A branch's trees stand on its own release, `built-<branch>`, laid out as」
「[Opus 5.5] `built-main` is. Of several branches, the one whose `head` was written last is」
「[Opus 5.5] followed. A service that requires another is put a commit only once that one ran」
「[Opus 5.5] it: its tree stood there, and what runs from it answered the health asked, without a」
「[Opus 5.5] break, for as long as asked. mycelia writes that in `<path>/.ran`, and says what it」
「[Opus 5.5] waits on until then (`stands.d`). mycelia's own service is the one of its project that」
「[Opus 5.5] names no path; a project that says `serve { }` is one service that follows main.」

"If steal is occurring, Mycelia prefers not to deploy."

"It defaults to 5% when not set."

```
「[Opus 5.5] project {」
  「[Opus 5.5] origin: "Ground-Institute/mycelia"」

  「[Opus 5.5] service mycelia {」
    follows: ["main"]
    max_steal: "5%"
  「[Opus 5.5] }」
「[Opus 5.5] }」
```

「[Opus 5.5] While the hypervisor kept more than `max_steal` of the machine's time from it over the」
「[Opus 5.5] last minute, as on q when it is out of its CPU credits, mycelia puts no commit in place of」
「[Opus 5.5] one that stands, its own included, and says so in `mycelia runs`. It asks again every ten」
「[Opus 5.5] minutes. A person who asks (`mycelia pull`, or a deploy asked in etcd) is not held, and」
「[Opus 5.5] neither is a service of which nothing stands yet. mycelia's own service says it for the」
「[Opus 5.5] whole machine. A Mac's kernel keeps no steal, so there it holds nothing.」

"nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"

「[Opus 5.6] What the machine says of itself, whether it is ready for work and why not, and what it has,」
「[Opus 5.6] mycelia says to whoever calls at a door of its own: `/run/mycelia/says.sock` where it is the」
「[Opus 5.6] system's, `~/.local/state/ug/says.sock` where it is a person's. The caller says nothing and」
「[Opus 5.6] reads to the end: `200` and the reading as JSON on the next line, or `0` and why there is」
「[Opus 5.6] none. Every user of the machine may call (`says.d`).」

"regardless of policy, we are being terribly inefficient"

「[Opus 5.6] A machine that pays for what it sends names in `MYCELIA_ETCD_EVERY` how many seconds apart」
「[Opus 5.6] mycelia reads the deploys asked of it, and mycelia then keeps no connection to etcd between」
「[Opus 5.6] two rounds, and asks for builds along with a round. A deploy asked of such a machine waits as」
「[Opus 5.6] long as that. Unsaid, they are read every five seconds.」

"set our own limiter, and see where things would fail first."

「[Opus 5.6] Where `MYCELIA_NFT` names nft, mycelia counts what the machine sent this UTC month, says it in」
「[Opus 5.6] etcd under `/sent/<machine>`, and holds the machine to the bytes `/limit/<machine>` says, else to」
「[Opus 5.6] the limit its image came with. The kernel holds it, so it is held with no mycelia too. The image」
「[Opus 5.6] makes the table `inet egress`, with a counter `card` on each packet the card lets out and a quota」
「[Opus 5.6] `spent` that drops what is over (`sent.d`).」

"so we kind of have an idea where 100mb are going for example."

「[Opus 5.6] Where it went is said with it, by name: the tailnet's machines, `github`, `relay` for Tailscale's」
「[Opus 5.6] own servers, and the `rest`. The image makes the sets `sent` or `sent6`, and `tailnet`, in the same」
「[Opus 5.6] table; tailscaled says who is where (`went.d`).」

"on piece 2, sky or ground knows this about itself right?"
"Mycelia should just say this about itself, like"
""Sky down for N minutes""
"where N is more than 40"
"so Mycelia is the trigger"

「[Fable 5.2] How far behind sky is, is ground's to say (`ground behind`). mycelia asks the ground」
「[Fable 5.2] `MYCELIA_GROUND` names, else `~/.local/bin/ground`, once a minute, and keeps its answer」
「[Fable 5.2] whole in `behind`; `mycelia behind` says what is kept, which ag draws as its sky pill.」
「[Fable 5.2] On the turn to a row of ground's stream having waited more than 40 minutes, mycelia」
「[Fable 5.2] says "Sky down for N minutes" and runs what `MYCELIA_SKY_DOWN` names, waiting for none」
「[Fable 5.2] of it (`sky.d`).」

"and ag asks it itself, in every session, every minute"
"yeah, wrongly owned"

"a live activity starts"
"and the first ask is "T Sky down, start RCA ritual?""
"like, maybe Mycelia owns the Starting and Stopping of it"
"Right, and the way ramen communicates is using sound, its local, so, i say you do hear the Bad Bell when the 40min mark starts,"
"and another slightly less Bad Bell sound on Approval and a worse Bad Bell on reject"

「[Fable 5.2] Where `MYCELIA_RNS` names a remote-notification-service and `MYCELIA_PHONE` a phone, the」
「[Fable 5.2] same turn starts a Live Activity named as the machine (`MYCELIA_NODE`) and asks it there,」
「[Fable 5.2] signed by the key mycelia asks its node with: the service lists that did:key among its」
「[Fable 5.2] callers. What was pressed is kept in `asked`; a yes runs what `MYCELIA_SKY_APPROVED` names,」
「[Fable 5.2] a no what `MYCELIA_SKY_REJECTED` names, once. Sky up while the ask waits ends it. A mycelia」
「[Fable 5.2] started again while sky is down takes it for no turn, and reads a waiting ask on」
「[Fable 5.2] (`activity.d`, `asked.d`).」

"Mycelia would be able to say multiple things about this, including that the ritual is approved"
"so, will it also 'feed' ?"

「[Opus 5.6] After a yes, what `MYCELIA_SKY_WORKS` names is asked how the work goes, with the moment of the」
「[Opus 5.6] press, and each new line it says is fed until the service ends the activity.」

"Create Obsidian vault note using teranos/chronograph"
"for this i would allow the RCA agent to write into an Incidents folder in the Obsidian"

「[Fable 5.2] Where `MYCELIA_INCIDENT` names what hands an incident's note out and `MYCELIA_INCIDENT_TO`」
「[Fable 5.2] the node that keeps the vault, each asking brings that note there, signed by the key mycelia」
「[Fable 5.2] asks its node with, and gives the node's answer back to what handed it out: the note's」
「[Fable 5.2] place in the vault and the link that opens it in Obsidian. `mycelia incident <node> <command>`」
「[Fable 5.2] is the same by hand (`incident.d`).」

"yes, i want to reach any agent from anywhere"

「[Opus 5.6] `MYCELIA_AGENTS` names agents that run where mycelia finds no session of them, each by its」
「[Opus 5.6] did:key, an `=`, and the program that hands it what is said to it. mycelia listens for them on」
「[Opus 5.6] NATS as for the sessions that run here, and laye is answered with what the program came to」
「[Opus 5.6] (`hands.d`).」

"i see, so the tmux row, would just be named like, ground_tmux"
ground_tmux draws the row from the store and asks the node nothing.

"i want both incomign and outgoing"

`ground collected` reads what mycelia kept for the session it runs in, by the
DID of the session's own key: one line a message, due on this machine's clock,
`<--` for what comes in and `-->` for what goes out. `ground collected json`
is the same for ag, which draws it above the prompt.

"kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"

"next reboot i expect to have to put my finger again."

What a person does with what waits (release, hold, later, cancel, edit) is the
person's to say. The node takes it from a session made with the passkey, and
refuses it from any key, ground's own or one the person said yes to: a key is
an agent's (QNTX `itsOwnDID`, ADR-060). So mycelia is a door onto the node, as
the app is, and holds the person's session:

- `mycelia://door` is named in the node's `auth.rp_origins`.
- `mycelia connect` opens the browser at the node's `/auth/door/home`, where
  the passkey is done. The node sends the browser back to `mycelia://door`
  with a ticket; the system starts `Mycelia.app` for it, which hands the url
  to the mycelia that is running. That one spends the ticket at
  `/auth/door/home/result` for the session, keeps it in the Keychain,
  readable once the Mac is unlocked after it starts (the finger at the login),
  and says what happened in `~/.local/state/ug/session`, which
  `mycelia connect` reads back. The session lasts as long as the node's
  `session_expiry_hours`.
- A press is handed to mycelia over `~/.local/state/ug/mycelia.sock`, which
  only the person's user opens. On the first press since it started, mycelia
  takes the session out and holds it until it stops; no touch is asked, so a
  restart costs none. It makes
  only what a person does with what is collected in it, as a bearer.

"i want to get past it"

Only a binary signed with the team's profile and its Keychain group sees the
session, so mycelia is built as `Mycelia.app` and signed: `make Mycelia.app`,
with how this machine signs in `~/.config/mycelia/signing.mk`, outside the
repository. `~/.local/bin/mycelia` points into it, and `make install`
「[Opus 5.5] registers the app for `mycelia://`.」

"if they dont offer it, make them offer it, it's that simple."

「[Opus 5.5] Off a Mac, mycelia is one static binary in each」
「[Opus 5.5] [release](https://github.com/Ground-Institute/mycelia/releases), built for」
「[Opus 5.6] x86_64 and arm64 Linux, NixOS among them, with nothing to install beside it.」
「[Opus 5.6] On arm64 it is `mycelia-aarch64-linux`:」

```
「[Opus 5.5] curl -fsSL -o ~/.local/bin/mycelia https://github.com/Ground-Institute/mycelia/releases/latest/download/mycelia-x86_64-linux」
「[Opus 5.5] chmod +x ~/.local/bin/mycelia」
「[Opus 5.5] mycelia version」
```

「[Opus 5.5] mycelia knows no node of its own and asks nobody until you name yours, in」
「[Opus 5.5] its environment: `QNTX_HOST` your node, `LAYE_HOST` your laye where one」
「[Opus 5.5] collects for it, and `PROVENANCE_HOST` your Provenance, with」
「[Opus 5.5] `PROVENANCE_AUDIENCE` the origin it signs for where that is another.」

"but only one user is allowed to be truly active at a time"

「[Opus 5.5] when [one user] logs in while [another user]'s session is running, what should happen?」

"mycelia should know about this, if a user is actually active, it should not let another user start services. so mycelia get's a marker meaning, 'in use' and another marker 'use requested'"

"the computer is in use because i am using it now."
"a simple signal could be that the screen is unlocked"

「[Opus 5.5] Each pass mycelia reads whether the screen of the user it runs as is unlocked,」
「[Opus 5.5] as it reads the rest of the machine (machine.d). Where it is, the machine is in」
「[Opus 5.5] use by that user, and mycelia marks it so in `/tmp/mycelia/in-use`. A mycelia」
「[Opus 5.5] that finds the machine in use by another user starts no services of its user's,」
「[Opus 5.5] and marks `/tmp/mycelia/use-requested` with its user instead.」

「[Opus 5.5] laye and ground keep running under your account while [another user] uses l.」

"no but, this is what i wanted to prevent"

「[Opus 5.5] So its user's services that run are stopped while another user holds the」
「[Opus 5.5] machine, and started again once it is free. `MYCELIA_SERVICES` names them;」
「[Opus 5.5] mycelia itself runs on, to see the machine come free.」

`make test` runs the tests. mycelia was `ug/mycelia.d` in
[Ground-Code](https://github.com/Ground-Institute/Ground-Code), and this
history is its own and that of the modules it is built with: `tmux.d`,
`qntx.d`, `statusline.d`, `sql.d`, `named.d`, `probe.d`, `json.d`, `http.d`,
`zbuf.d`, `token.d` and `signed.d` are copies of Ground-Code's, which ug,
ground_tmux, [[ag]] and `ground collected` there still read what mycelia keeps
with.
