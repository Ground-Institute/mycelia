// "and Mycelia simply wont run unobservable things"
// 「[Fable 5.2] What puts.d says without asking anybody: a build's name, where it is asked, the」
// 「[Fable 5.2] commit in GitHub's answer, and whether a build says the commit it was fetched for.」

import puts;

enum HEAD = "e6813660138992e3c532da4c8fe7ed0a53ff2a4d";

static assert(nameOf("Ground-Institute/mycelia") == "mycelia");
static assert(nameOf("mycelia") == "mycelia");

static assert(isCommit(HEAD));
static assert(!isCommit("e681366"), "a commit said short is not one");
static assert(!isCommit("E6813660138992E3C532DA4C8FE7ED0A53FF2A4D"), "GitHub says it lowered");
static assert(!isCommit("main"));

static assert(buildOf("Ground-Institute/mycelia", HEAD) == "mycelia-" ~ ARCH ~ "-" ~ OS ~ "-" ~ HEAD);

enum Where GITHUB = Where.init;
static assert(headUrl(GITHUB, "Ground-Institute/mycelia")
    == "https://github.com/Ground-Institute/mycelia/releases/download/built-main/head");
static assert(buildUrl(GITHUB, "Ground-Institute/mycelia", HEAD)
    == "https://github.com/Ground-Institute/mycelia/releases/download/built-main/mycelia-" ~ ARCH ~ "-" ~ OS ~ "-" ~ HEAD);

// 「[Fable 5.2] Unnamed, builds are asked of GitHub, over the web alone; a folder is asked only where it is named.」
static assert(whereNamed("") == GITHUB && GITHUB.protocols == "https,http");
static assert(whereNamed("file:///tmp/gh") == Where("file:///tmp/gh", "file"));
static assert(whereNamed("https://mirror.example") == Where("https://mirror.example", "https,http"));

// 「[Fable 5.2] The file head says a commit, as the release's job writes it.」
static assert(commitSaid(HEAD) == HEAD);
static assert(commitSaid(HEAD ~ "\n") == HEAD);
static assert(commitSaid("Not Found") is null);
static assert(commitSaid(HEAD ~ " " ~ HEAD) is null, "what is no commit is not taken for one");
static assert(commitSaid("main\n") is null);
static assert(commitSaid("") is null);

// 「[Fable 5.2] A build says its project and its commit, as mycelia version does.」
static assert(saysCommit("mycelia " ~ HEAD ~ " (x86_64-linux, static)\n", "Ground-Institute/mycelia", HEAD));
static assert(!saysCommit("mycelia v0.21.0 (x86_64-linux, static)\n", "Ground-Institute/mycelia", HEAD),
    "a build of another commit is not this one");
static assert(!saysCommit("mycelia unreleased (built from a tree)\n", "Ground-Institute/mycelia", HEAD),
    "a build from a tree names no commit");
static assert(!saysCommit("ground " ~ HEAD ~ " (x86_64-linux, static)\n", "Ground-Institute/mycelia", HEAD),
    "another project's build is not this one");
static assert(!saysCommit("mycelia " ~ HEAD, "Ground-Institute/mycelia", HEAD[0 .. 7]),
    "a commit said short is fetched for nothing");
static assert(!saysCommit("", "Ground-Institute/mycelia", HEAD));

// 「[Fable 5.2] What the log gets says the commit, and that what runs stays where nothing was put.」
static assert(lineOf("o/thing", "", Outcome(Came.refused, HEAD, "thing v1 (x)"))
    == "o/thing: what was fetched for " ~ HEAD ~ " says it is: thing v1 (x); it is not put, and what runs stays");
static assert(lineOf("o/thing", "aaa", Outcome(Came.put, HEAD, "thing " ~ HEAD ~ " (x)"))
    == "o/thing: " ~ HEAD ~ " put in place of aaa, from built-main: thing " ~ HEAD ~ " (x)");

// 「[Fable 5.2] What `runs` answers: what runs, what the last asking came to, what else is served.」
static assert(runsOf("o/thing", HEAD, 1_765_540_000, 4242, "/var/lib/thing/thing", 1_765_540_600,
        "o/thing: what runs is the newest commit of main GitHub built, " ~ HEAD, standsOf("o/other", null, null, 0, null, null))
    == "200\nruns o/thing " ~ HEAD ~ " since 1765540000 pid 4242 from /var/lib/thing/thing\n"
    ~ "follows main\n"
    ~ "asked 1765540600 o/thing: what runs is the newest commit of main GitHub built, " ~ HEAD ~ "\n"
    ~ "serves o/other, and the machine's pbt names no path for it to stand at; mycelia does not put it\n");
static assert(standsOf("o/other", "/srv/other", HEAD, 7, "o/other: said", [Runs(12, HEAD, "/srv/other/" ~ HEAD ~ "/other")])
    == ["stands o/other " ~ HEAD ~ " at /srv/other", "follows main", "asked 7 o/other: said",
        "runs o/other " ~ HEAD ~ " pid 12 from /srv/other/" ~ HEAD ~ "/other"]);
static assert(standsOf("o/other", "/srv/other", null, 0, null, null)
    == ["stands o/other nothing at /srv/other", "follows main", "asked 0 nothing was asked yet"]);
static assert(standsOf("o/other", "/srv/other", null, 0, null, null, 7)
    == ["stands o/other nothing at /srv/other", "follows pull request 7", "asked 0 nothing was asked yet"]);
static assert(runsOf("o/thing", "unreleased", 5, 6, "/p", 0, null, null)
    == "200\nruns o/thing unreleased since 5 pid 6 from /p\nfollows main\nasked 0 nothing was asked yet\n");
static assert(runsOf("o/thing", HEAD, 5, 6, "/p", 0, null, null, 81)
    == "200\nruns o/thing " ~ HEAD ~ " since 5 pid 6 from /p\nfollows pull request 81\nasked 0 nothing was asked yet\n");

// "and then, when Mycelia truly owns it, the stacks can die"
// 「[Fable 5.2] A pull request is asked by its number, and its builds are on a release of its own.」
static assert(pullSaid("81") == 81 && pullSaid("81\n") == 81 && pullSaid(" 7 ") == 7);
static assert(pullSaid("main") == 0 && pullSaid("") == 0 && pullSaid("0") == 0 && pullSaid("-3") == 0);
static assert(pullSaid("81 82") == 0 && pullSaid("8a") == 0 && pullSaid("1234567890") == 0);
static assert(releaseOf(0) == "built-main" && releaseOf(81) == "built-pull-81");
static assert(headUrl(GITHUB, "Ground-Institute/mycelia", 81)
    == "https://github.com/Ground-Institute/mycelia/releases/download/built-pull-81/head");
static assert(buildUrl(GITHUB, "Ground-Institute/mycelia", HEAD, 81)
    == "https://github.com/Ground-Institute/mycelia/releases/download/built-pull-81/mycelia-" ~ ARCH ~ "-" ~ OS ~ "-" ~ HEAD);
static assert(lineOf("o/thing", "aaa", Outcome(Came.same, HEAD), 81)
    == "o/thing: what runs is the head of pull request 81 GitHub built, " ~ HEAD);
static assert(lineOf("o/thing", "aaa", Outcome(Came.put, HEAD, "thing " ~ HEAD ~ " (x)"), 81)
    == "o/thing: " ~ HEAD ~ " put in place of aaa, from built-pull-81: thing " ~ HEAD ~ " (x)");

// "right, but. then you would say, why not make Mycelia mem pressure aware"
static assert(holdsOf(false, null) is null);
static assert(holdsOf(false, "steal over the last minute is 9.0%, over max_steal, 5%") == "steal over the last minute is 9.0%, over max_steal, 5%");
static assert(holdsOf(true, null) == "work stands still for memory");
static assert(holdsOf(true, "steal over the last minute is 9.0%, over max_steal, 5%")
    == "work stands still for memory; steal over the last minute is 9.0%, over max_steal, 5%");

// 「[Opus 5.6] Rounds to etcd that are far apart, and the asking for builds, go out as one.」
static assert(nextAsking(1000, 0) == 1000 + EVERY);
static assert(nextAsking(1000, 300) == 1200 && nextAsking(1200, 300) == 1800);
