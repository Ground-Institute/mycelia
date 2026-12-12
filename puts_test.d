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
    == "https://api.github.com/repos/Ground-Institute/mycelia/git/ref/heads/main");
static assert(buildUrl(GITHUB, "Ground-Institute/mycelia", HEAD)
    == "https://github.com/Ground-Institute/mycelia/releases/download/built-main/mycelia-" ~ ARCH ~ "-" ~ OS ~ "-" ~ HEAD);

// 「[Fable 5.2] GitHub's answer for a ref, as it gave it for mycelia's main.」
static assert(commitSaid(`{"ref":"refs/heads/main","node_id":"x","url":"u","object":{"sha":"` ~ HEAD
    ~ `","type":"commit","url":"u"}}`) == HEAD);
static assert(commitSaid(`{"message":"Not Found","status":"404"}`) is null);
static assert(commitSaid(`{"object":{"sha":"main"}}`) is null, "what is no commit is not taken for one");
static assert(commitSaid(`rate limit exceeded`) is null);
static assert(commitSaid(``) is null);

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
