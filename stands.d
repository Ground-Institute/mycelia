module stands;

// "Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"
// "No more custom scripts"
// "what does it mean for anything to run on this machine"
// 「[Fable 5.2] Every other project the machine's pbt says this machine serves is put by mycelia」
// 「[Fable 5.2] as it puts itself: asked of the project's own release, at the commit its `head`」
// 「[Fable 5.2] names. Such a project is a tree, <name>-<arch>-<os>-<commit>.tar.gz, and it stands」
// 「[Fable 5.2] where the pbt says the project's path is on this machine:」
// 「[Fable 5.2]   <path>/<commit>/   the tree of a commit, whole, as its release holds it」
// 「[Fable 5.2]   <path>/current     a link to the one that stands」
// 「[Fable 5.2] A tree says its own commit in a file `commit` at its root; one that says another」
// 「[Fable 5.2] is not put. The link moves in one rename, so what is started from <path>/current」
// 「[Fable 5.2] is always one whole tree. What still runs from the tree before is ended, and」
// 「[Fable 5.2] whatever keeps it running on the machine starts it again, from the link.」

import puts : ARCH, Came, commitSaid, HEAD, headUrl, isCommit, nameOf, OS, Outcome, releaseOf, Where;

enum CURRENT = "current";
enum COMMIT = "commit";

// "you dont kill a node within letting it be for at least 10 minutes, so a session has at least that 10m window to do what it needs to do with its live version with their code."
// 「[Fable 5.2] What runs from the tree that stands is let be for its first ten minutes: no tree」
// 「[Fable 5.2] is put in its place while its youngest process has run for less.」
enum LET_BE = 600;
// "MAKE SURE THE CRASH CANT HAPPEN AGAIN"
// 「[Fable 5.2] What is started from a tree stays when one process of it has run a minute; three」
// 「[Fable 5.2] minutes are waited for one that does.」
enum STAYS = 60;
enum WAITS = 180;
// 「[Fable 5.2] Beside the trees: each commit whose tree did not stay, when, and why.」
enum UNSTAYED = ".unstayed";

// "but Mycelia could own this"
// 「[Opus 5.6] A file of the tree. Its programs are started by a person, a session or a hook, and nothing on the」
// 「[Opus 5.6] machine starts them again: a put waits for none of them, and ends none.」
enum RUNS_ON = "runs-on";

bool runsOn(const(char)[] path, const(char)[] commit) {
    import std.file : exists;
    return commit.length && exists(path ~ "/" ~ commit ~ "/" ~ RUNS_ON);
}

// 「[Fable 5.2] The file a commit's tree is, for this machine: QNTX-x86_64-linux-<commit>.tar.gz.」
string treeOf(const(char)[] origin, const(char)[] commit) {
    return (nameOf(origin) ~ "-" ~ ARCH ~ "-" ~ OS ~ "-" ~ commit ~ ".tar.gz").idup;
}

string treeUrl(const Where where, const(char)[] origin, const(char)[] commit, long pull = 0, const(char)[] branch = "main") {
    return (where.builds ~ "/" ~ origin ~ "/releases/download/" ~ releaseOf(pull, branch) ~ "/" ~ treeOf(origin, commit)).idup;
}

// 「[Opus 5.5] The public repository a private project's trees stand sealed in.」
string sealedOf(const(char)[] origin) {
    return (origin ~ "-sealed").idup;
}

// 「[Opus 5.5] A commit's sealed tree, for this machine: its tree's name, sealed, on the same」
// 「[Opus 5.5] release of the repository beside the project, built-main or built-pull-<number>.」
string sealedTreeUrl(const Where where, const(char)[] origin, const(char)[] commit, long pull = 0, const(char)[] branch = "main") {
    return (where.builds ~ "/" ~ sealedOf(origin) ~ "/releases/download/" ~ releaseOf(pull, branch) ~ "/" ~ treeOf(origin, commit)
        ~ ".sealed").idup;
}

// 「[Opus 5.6] What a tree stands by: its commit, or its version where its makers name no commit (herdr.d).」
bool isNamed(const(char)[] name) {
    import claude : isVersion;
    if (isCommit(name)) return true;
    bool dotted;
    foreach (c; name) if (c == '.') dotted = true;
    return dotted && isVersion(name);
}

// 「[Fable 5.2] The commit that stands at a path: what its link names, where that is a commit」
// 「[Fable 5.2] whose tree is there. Empty where nothing stands.」
string standing(string path) {
    import std.file : exists, isDir, isSymlink, readLink;
    import std.path : buildPath;
    try {
        auto link = buildPath(path, CURRENT);
        if (!exists(link) || !isSymlink(link)) return null;
        auto named = readLink(link);
        if (!isNamed(named)) return null;
        auto tree = buildPath(path, named);
        return exists(tree) && isDir(tree) ? named : null;
    } catch (Exception) {
        return null;
    }
}

// 「[Opus 5.6] The link at a path names the tree of `commit` from here on, moved in one rename.」
void linkTo(string path, const(char)[] commit) {
    import std.file : exists, isSymlink, remove, rename, symlink;
    import std.path : buildPath;
    auto link = buildPath(path, ".current");
    // 「[Opus 5.6] One left by a put that did not end may name a tree that is gone, which exists() says is not there.」
    bool left = exists(link);
    if (!left) try left = isSymlink(link); catch (Exception) {}
    if (left) remove(link);
    symlink(commit, link);
    rename(link, buildPath(path, CURRENT));
}

// 「[Fable 5.2] The commit a path under `root` runs from: the folder of root it is in, where」
// 「[Fable 5.2] that is a commit. `root` ends in a slash.」
const(char)[] commitUnder(const(char)[] root, const(char)[] exe) {
    if (root.length == 0 || exe.length <= root.length || exe[0 .. root.length] != root) return null;
    auto rest = exe[root.length .. $];
    size_t n = 0;
    while (n < rest.length && rest[n] != '/') n++;
    return n < rest.length && isNamed(rest[0 .. n]) ? rest[0 .. n] : null;
}

// 「[Fable 5.2] One asking for `origin`, which stands at `path`. `o.why` of a put is the commit」
// 「[Fable 5.2] that stood before, where one did.」
// 「[Opus 5.5] A commit is put only where `allowed` says so, when there is one: why it is not is said.」
Outcome putTree(const Where where, const(char)[] origin, string path, long pull = 0, int letBe = 0,
                const(char)[] branch = "main", string delegate(string commit) allowed = null, int healthyFor = 0,
                string stolen = null) {
    import http : httpGetToFile;
    import std.conv : to;
    import std.file : dirEntries, exists, isDir, mkdirRecurse, read, remove, rename, rmdirRecurse, SpanMode;
    import std.path : baseName, buildPath;
    import std.string : strip, toStringz;
    import tree : unpack;

    Outcome o;
    try {
        mkdirRecurse(path);
    } catch (Exception e) {
        o.came = Came.unwritten;
        o.why = e.msg;
        return o;
    }
    auto stood = standing(path);
    auto headFile = buildPath(path, ".head");
    auto asked = httpGetToFile(headUrl(where, origin, pull, branch), null, headFile.toStringz, 20, where.protocols, true);
    // "Sealed in a public release"
    // 「[Opus 5.5] A private project's release answers nobody mycelia does not say it is: 404.」
    // 「[Opus 5.5] Its trees are then asked of the public repository beside it, <origin>-sealed,」
    // 「[Opus 5.5] where they stand sealed for the machines that serve it (seal.d).」
    bool sealed;
    auto from = origin.idup;
    // 「[Opus 5.5] A pull request of a private project stands sealed as main does, on its own」
    // 「[Opus 5.5] built-pull-<number> beside it.」
    if (asked.code == 0 && asked.status == 404) {
        auto beside = sealedOf(origin);
        auto again = httpGetToFile(headUrl(where, beside, pull, branch), null, headFile.toStringz, 20, where.protocols, true);
        if (again.code == 0 && (again.status == 200 || again.status == 0)) {
            asked = again;
            sealed = true;
            from = beside;
        }
    }
    if (asked.code == -1) {
        o.came = Came.unwritten;
        o.why = asked.why().idup;
        return o;
    }
    const(char)[] answer;
    try {
        answer = cast(const(char)[]) read(headFile, 256);
        remove(headFile);
    } catch (Exception) {
    }
    if (asked.code != 0 || (asked.status != 200 && asked.status != 0)) {
        o.gone = asked.status == 404 || (where.protocols == "file" && asked.code == 37);
        o.came = Came.unasked;
        o.why = asked.code != 0 ? asked.why().idup : "status " ~ asked.status.to!string;
        return o;
    }
    o.head = commitSaid(answer);
    if (o.head is null) {
        o.came = Came.unasked;
        o.why = "its " ~ HEAD ~ " names no commit";
        return o;
    }
    if (o.head == stood) {
        o.came = Came.same;
        return o;
    }
    if (allowed !is null) {
        auto not = allowed(o.head);
        if (not.length) {
            o.came = Came.waits;
            o.why = not;
            return o;
        }
    }
    auto before = unstayed(path, o.head);
    if (before.length) {
        o.came = Came.unstayed;
        o.why = before;
        return o;
    }
    if (letBe > 0 && stood.length && !runsOn(path, stood)) {
        auto young = youngest(path, stood);
        if (young >= 0 && young < letBe) {
            o.came = Came.held;
            o.why = "what runs from " ~ stood ~ " has run for " ~ young.to!string ~ " s, and is let be for its first "
                ~ letBe.to!string ~ " s";
            return o;
        }
    }
    // "It means i want both, the 10m from start and the 5m since healthy, so QNTX is given 5m at least to do things before it get's killed again."
    // 「[Opus 5.5] What answers healthy is let be until it has for healthyFor; what does not answer holds nothing.」
    if (healthyFor > 0 && stood.length) {
        auto since = healthyRan(path, stood);
        if (since >= 0 && since < healthyFor) {
            o.came = Came.held;
            o.why = "what runs from " ~ stood ~ " has answered " ~ HEALTH ~ " 200 for " ~ since.to!string
                ~ " s, and is let be until it has for " ~ healthyFor.to!string ~ " s";
            return o;
        }
    }
    // "If steal is occurring, Mycelia prefers not to deploy."
    // 「[Opus 5.5] `stolen` is why, where it is (puts.d stolenOver). Starting a commit costs the time」
    // 「[Opus 5.5] the machine is short of. Where nothing stands it is put: there is nothing to let be.」
    if (stolen.length && stood.length) {
        o.came = Came.held;
        o.why = stolen;
        return o;
    }

    auto archive = buildPath(path, ".next.tar.gz");
    auto next = buildPath(path, ".next");
    void drop() {
        try {
            if (exists(archive)) remove(archive);
            if (exists(next)) rmdirRecurse(next);
        } catch (Exception) {
        }
    }
    drop();
    auto url = sealed ? sealedTreeUrl(where, origin, o.head, pull, branch) : treeUrl(where, origin, o.head, pull, branch);
    auto got = httpGetToFile(url, null, archive.toStringz, 600, where.protocols, true);
    if (got.code == -1) {
        o.came = Came.unwritten;
        o.why = got.why().idup;
        return o;
    }
    if (got.code != 0 || (got.status != 200 && got.status != 0)) {
        drop();
        o.came = Came.unbuilt;
        o.why = got.code != 0 ? got.why().idup : "status " ~ got.status.to!string;
        return o;
    }
    if (sealed) {
        import seal : Keys, machineKeys, openWith;
        Keys keys;
        auto unopened = machineKeys(keys);
        auto opened = archive ~ ".opened";
        if (unopened is null) unopened = openWith(keys, archive, opened);
        if (unopened !is null) {
            drop();
            o.came = Came.refused;
            o.why = "the sealed tree from " ~ from ~ " was not opened: " ~ unopened;
            return o;
        }
        try {
            rename(opened, archive);
        } catch (Exception e) {
            drop();
            o.came = Came.unwritten;
            o.why = e.msg;
            return o;
        }
    }
    auto why = unpack(archive, next);
    if (why !is null) {
        drop();
        o.came = Came.refused;
        o.why = why;
        return o;
    }
    string says;
    try {
        says = (cast(const(char)[]) read(buildPath(next, COMMIT), 256)).idup;
    } catch (Exception) {
        says = null;
    }
    if (commitSaid(says) != o.head) {
        drop();
        o.came = Came.refused;
        o.why = says.length ? "its " ~ COMMIT ~ " says " ~ says.strip.idup : "it holds no file " ~ COMMIT;
        return o;
    }
    version (OSX) {
        import app : signTree;
        import std.file : thisExePath;
        auto unsigned = signTree(next, thisExePath());
        if (unsigned !is null) {
            drop();
            o.came = Came.refused;
            o.why = unsigned;
            return o;
        }
    }
    try {
        auto tree = buildPath(path, o.head);
        // 「[Fable 5.2] A tree of this commit that no link names was left by a put that did not end.」
        if (exists(tree)) rmdirRecurse(tree);
        rename(next, tree);
        linkTo(path, o.head);
        remove(archive);
    } catch (Exception e) {
        drop();
        o.came = Came.unwritten;
        o.why = e.msg;
        return o;
    }
    // 「[Fable 5.2] The tree that stood before is kept beside the one that stands; older ones go.」
    try {
        string[] old;
        foreach (e; dirEntries(path, SpanMode.shallow)) {
            auto name = baseName(e.name);
            if (isCommit(name) && name != o.head && name != stood && e.isDir) old ~= e.name;
        }
        foreach (dir; old) rmdirRecurse(dir);
    } catch (Exception) {
    }
    o.came = Came.put;
    o.why = stood;
    return o;
}

// 「[Fable 5.2] The line mycelia's log gets for what one asking for a tree came to.」
string treeLine(const(char)[] origin, string path, const Outcome o, long pull = 0, const(char)[] branch = "main") {
    import puts : headOf;
    final switch (o.came) {
        case Came.unasked:
            return (origin ~ ": GitHub did not say " ~ headOf(pull, "it", branch) ~ " (" ~ o.why ~ "); what stands stays").idup;
        case Came.same:
            return (origin ~ ": what stands at " ~ path ~ " is " ~ headOf(pull, "GitHub", branch) ~ ", " ~ o.head).idup;
        case Came.unbuilt:
            return (origin ~ ": GitHub holds no " ~ treeOf(origin, o.head) ~ " on " ~ releaseOf(pull, branch) ~ " (" ~ o.why
                ~ "); what stands stays").idup;
        case Came.unwritten:
            return (origin ~ ": " ~ (o.head.length ? "the tree of " ~ o.head : "what GitHub says") ~ " could not be written at "
                ~ path ~ " (" ~ o.why ~ "); what stands stays").idup;
        case Came.refused:
            return (origin ~ ": what was fetched for " ~ o.head ~ " is not put: " ~ (o.why.length ? o.why : "it says nothing")
                ~ "; what stands stays").idup;
        case Came.put:
            return (origin ~ ": " ~ o.head ~ " stands at " ~ path ~ " in place of "
                ~ (o.why.length ? o.why : "nothing") ~ ", from " ~ releaseOf(pull, branch)).idup;
        case Came.held:
            return (origin ~ ": " ~ o.head ~ ", " ~ headOf(pull, "GitHub", branch) ~ ", is not put yet: " ~ o.why ~ "; what stands stays").idup;
        case Came.unstayed:
            return (origin ~ ": " ~ o.head ~ ", " ~ headOf(pull, "GitHub", branch) ~ ", is not put: " ~ o.why
                ~ "; what stands stays until it is asked for or GitHub builds another").idup;
        case Came.waits:
            return (origin ~ ": " ~ o.head ~ ", " ~ headOf(pull, "GitHub", branch) ~ ", is not put at " ~ path ~ " yet: " ~ o.why
                ~ "; what stands stays").idup;
    }
}

// 「[Fable 5.2] What is written of `commit` among the trees that did not stay at `path`: when and」
// 「[Fable 5.2] why, as it was said then. Empty where it is not among them.」
string unstayed(string path, const(char)[] commit) {
    import std.file : exists, readText;
    import std.path : buildPath;
    import std.string : lineSplitter;
    try {
        auto file = buildPath(path, UNSTAYED);
        if (!exists(file)) return null;
        foreach (line; readText(file).lineSplitter)
            if (line.length > commit.length && line[0 .. commit.length] == commit && line[commit.length] == ' ')
                return line[commit.length + 1 .. $].idup;
    } catch (Exception) {
    }
    return null;
}

// 「[Fable 5.2] A person asked for the project: what did not stay before is tried again.」
void forgetUnstayed(string path) {
    import std.file : exists, remove;
    import std.path : buildPath;
    try {
        auto file = buildPath(path, UNSTAYED);
        if (exists(file)) remove(file);
    } catch (Exception) {
    }
}

// 「[Fable 5.2] How long a process has run, in seconds; -1 where the system does not say.」
long ranFor(int pid) {
    version (linux) {
        import core.sys.posix.unistd : _SC_CLK_TCK, sysconf;
        import std.conv : to;
        import std.file : readText;
        import std.string : lastIndexOf, split, strip;
        try {
            auto stat = readText("/proc/" ~ pid.to!string ~ "/stat");
            // 「[Fable 5.2] The name is in brackets and may hold anything; the fields count from after it.」
            auto close = stat.lastIndexOf(')');
            if (close < 0) return -1;
            auto fields = stat[close + 1 .. $].strip.split;
            // 「[Fable 5.2] starttime is the 22nd field of stat, the 20th after the name: ticks since boot.」
            if (fields.length < 20) return -1;
            auto ticks = sysconf(_SC_CLK_TCK);
            if (ticks <= 0) return -1;
            auto started = fields[19].to!long / ticks;
            auto up = readText("/proc/uptime").split;
            if (up.length == 0) return -1;
            auto now = cast(long) up[0].to!double;
            return now >= started ? now - started : 0;
        } catch (Exception) {
            return -1;
        }
    } else version (OSX) {
        import core.stdc.time : time;
        // 「[Fable 5.2] struct proc_bsdinfo (sys/proc_info.h): 136 bytes, pbi_start_tvsec at 120.」
        ubyte[136] info = 0;
        if (proc_pidinfo(pid, 3, 0, info.ptr, cast(int) info.length) != info.length) return -1;
        auto started = *cast(ulong*)(info.ptr + 120);
        auto now = cast(long) time(null);
        return now >= cast(long) started ? now - cast(long) started : 0;
    } else {
        return -1;
    }
}

// 「[Fable 5.2] How long the youngest process that runs from the tree of `commit` has run; -1」
// 「[Fable 5.2] where nothing runs from it.」
// 「[Opus 5.5] Where any of them listens, those are the service and only they count: a command run from」
// 「[Opus 5.5] the tree is not the service started again. On k, 2026-12-19, K had answered since 09:40:46 and」
// 「[Opus 5.5] was said to have for 0 s at 10:39:56.」
long youngest(string path, const(char)[] commit) {
    auto root = rootOf(path);
    long least = -1;
    bool serves;
    foreach (r; runningUnder(path)) {
        if (commitUnder(root, r.exe) != commit) continue;
        auto ran = ranFor(r.pid);
        if (ran < 0) continue;
        auto listens = listening(r.pid).length > 0;
        if (serves && !listens) continue;
        if (least < 0 || ran < least || listens && !serves) least = ran;
        if (listens) serves = true;
    }
    return least;
}

// 「[Fable 5.2] Whether what was started from a tree stayed.」
struct Stayed {
    bool stayed;
    // 「[Fable 5.2] The process that stayed.」
    int pid;
    // 「[Fable 5.2] How many processes were seen running from it while it was watched.」
    int started;
    // 「[Fable 5.2] How many of those asked to end ran on, and were ended for sure.」
    int forced;
    string why;
}

// "why not follow up on it and make Mycelia work for us"
// 「[Fable 5.2] Ends for sure whichever of `asked` still runs from a tree under `path` other than」
// 「[Fable 5.2] the one of `commit`: no longer asked, ended, as a service manager does to what」
// 「[Fable 5.2] outlasts its stop. On k, 2026-12-18, the node asked to end closed for 23 minutes and」
// 「[Fable 5.2] served nothing; what keeps it running starts the next only once it is gone.」
int endForSure(string path, const(char)[] commit, const(int)[] asked) {
    import core.sys.posix.signal : kill, SIGKILL;
    import std.algorithm : canFind;
    int forced;
    auto root = rootOf(path);
    foreach (r; runningUnder(path)) {
        if (!asked.canFind(r.pid) || commitUnder(root, r.exe) == commit) continue;
        if (kill(r.pid, SIGKILL) == 0) forced++;
    }
    return forced;
}

// 「[Fable 5.2] Watches the tree of `commit` at `path` until one process that runs from it has」
// 「[Fable 5.2] run for `staysFor` seconds, or `waits` seconds are over.」
//
// 「[Fable 5.2] `asked` are those asked to end for it. One of them that still runs when the watch」
// 「[Fable 5.2] has only `staysFor` seconds left is ended for sure, and the watch starts over:」
// 「[Fable 5.2] nothing could be started from the tree while it ran.」
Stayed stays(string path, const(char)[] commit, int staysFor = STAYS, int waits = WAITS, const(int)[] asked = null) {
    import core.thread : Thread;
    import core.time : MonoTime, msecs, seconds;
    import std.conv : to;
    Stayed s;
    auto root = rootOf(path);
    bool[int] seen;
    auto since = MonoTime.currTime;
    bool sure = asked.length == 0;
    auto asking = (waits > staysFor ? waits - staysFor : 0).seconds;
    auto askedAt = since;
    while (true) {
        if (!sure && MonoTime.currTime - askedAt >= asking) {
            sure = true;
            s.forced = endForSure(path, commit, asked);
            if (s.forced) since = MonoTime.currTime;
        }
        foreach (r; runningUnder(path)) {
            if (commitUnder(root, r.exe) != commit) continue;
            if (r.pid !in seen) {
                seen[r.pid] = true;
                s.started++;
            }
            if (ranFor(r.pid) >= staysFor) {
                s.stayed = true;
                s.pid = r.pid;
                break;
            }
        }
        if (s.stayed) {
            // 「[Fable 5.2] What stays beside one asked to end does not let it run on: it has the」
            // 「[Fable 5.2] same time to end, and no more.」
            while (!sure) {
                import std.algorithm : any, canFind;
                if (!runningUnder(path).any!(r => asked.canFind(r.pid) && commitUnder(root, r.exe) != commit)) break;
                if (MonoTime.currTime - askedAt >= asking) {
                    s.forced = endForSure(path, commit, asked);
                    break;
                }
                Thread.sleep(500.msecs);
            }
            return s;
        }
        if (MonoTime.currTime - since >= waits.seconds) break;
        Thread.sleep(500.msecs);
    }
    s.why = s.started == 0 ? "nothing was started from it within " ~ waits.to!string ~ " s"
        : s.started.to!string ~ " started from it within " ~ waits.to!string ~ " s, and none ran for " ~ staysFor.to!string ~ " s";
    return s;
}

// 「[Fable 5.2] The tree of `before` stands again in place of `refused`'s, which did not stay: the」
// 「[Fable 5.2] link is moved back, what runs from the tree taken down is ended, so what keeps it」
// 「[Fable 5.2] running starts it from the tree before, and `refused` is written down with why. Null」
// 「[Fable 5.2] when that was done, else the system's words.」
string putBack(string path, const(char)[] before, const(char)[] refused, const(char)[] why) {
    int[] asked;
    return putBack(path, before, refused, why, asked);
}

// 「[Fable 5.2] The same, and those of the tree taken down that were asked to end.」
string putBack(string path, const(char)[] before, const(char)[] refused, const(char)[] why, out int[] asked) {
    import core.stdc.time : time;
    import std.conv : to;
    import std.file : append, exists, isDir;
    import std.path : buildPath;
    try {
        auto tree = buildPath(path, before);
        if (!isCommit(before) || !exists(tree) || !isDir(tree)) return "the tree of " ~ before.idup ~ " is not kept";
        linkTo(path, before);
        append(buildPath(path, UNSTAYED), refused ~ " did not stay when it was put at " ~ (cast(long) time(null)).to!string ~ ": " ~ why ~ "\n");
        asked = endBefore(path, before).asked;
        return null;
    } catch (Exception e) {
        return e.msg;
    }
}

// 「[Fable 5.2] A process that runs from a file under a path.」
struct Running {
    int pid;
    string exe;
}

version (OSX) private extern (C) nothrow @nogc {
    int proc_listallpids(void* buffer, int buffersize);
    int proc_pidpath(int pid, void* buffer, uint buffersize);
    int proc_pidinfo(int pid, int flavor, ulong arg, void* buffer, int buffersize);
    int proc_pidfdinfo(int pid, int fd, int flavor, void* buffer, int buffersize);
}

// 「[Fable 5.2] `path` as the kernel names it, every link in it followed, ending in a slash.」
string rootOf(string path) {
    import core.stdc.stdlib : free;
    import core.sys.posix.stdlib : realpath;
    import std.string : fromStringz, toStringz;
    auto real_ = realpath(path.toStringz, null);
    if (real_ is null) return null;
    scope (exit) free(real_);
    auto s = real_.fromStringz.idup;
    return s.length && s[$ - 1] == '/' ? s : s ~ "/";
}

// 「[Fable 5.2] Every process the kernel lets mycelia read that runs from a file under `path`.」
Running[] runningUnder(string path) {
    Running[] found;
    auto root = rootOf(path);
    if (root is null) return found;
    version (linux) {
        import std.conv : to;
        import std.file : dirEntries, readLink, SpanMode;
        import std.path : baseName;
        try {
            foreach (e; dirEntries("/proc", SpanMode.shallow)) {
                auto name = baseName(e.name);
                bool number = name.length > 0;
                foreach (c; name) if (c < '0' || c > '9') number = false;
                if (!number) continue;
                string exe;
                try {
                    exe = readLink(e.name ~ "/exe");
                } catch (Exception) {
                    continue;
                }
                if (exe.length > root.length && exe[0 .. root.length] == root) found ~= Running(name.to!int, exe);
            }
        } catch (Exception) {
        }
    } else version (OSX) {
        import std.string : fromStringz;
        auto pids = new int[8192];
        auto n = proc_listallpids(pids.ptr, cast(int)(pids.length * int.sizeof));
        if (n <= 0) return found;
        if (n > pids.length) n = cast(int) pids.length;
        char[4096] buf = 0;
        foreach (pid; pids[0 .. n]) {
            if (pid <= 0) continue;
            buf[] = 0;
            if (proc_pidpath(pid, buf.ptr, cast(uint) buf.length) <= 0) continue;
            auto exe = buf.ptr.fromStringz;
            if (exe.length > root.length && exe[0 .. root.length] == root) found ~= Running(pid, exe.idup);
        }
    }
    return found;
}

// 「[Fable 5.2] What ending the processes of the trees before came to.」
struct Ended {
    int ended;
    // 「[Fable 5.2] Those asked to end.」
    int[] asked;
    // 「[Fable 5.2] Those the system did not let mycelia end: another user's.」
    int kept;
    string why;
}

// 「[Fable 5.2] Ends every process that runs from a tree under `path` other than the one of」
// 「[Fable 5.2] `commit`: asked to end, as a service manager asks. What keeps it running on the」
// 「[Fable 5.2] machine starts it again, from the link, which names the tree that stands.」
Ended endBefore(string path, const(char)[] commit) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.signal : kill, SIGTERM;
    import core.sys.posix.unistd : getpid;
    import std.string : fromStringz;
    Ended e;
    if (runsOn(path, commit)) return e;
    auto root = rootOf(path);
    foreach (r; runningUnder(path)) {
        auto from = commitUnder(root, r.exe);
        if (from.length == 0 || from == commit || r.pid == getpid()) continue;
        if (kill(r.pid, SIGTERM) == 0) {
            e.ended++;
            e.asked ~= r.pid;
        } else {
            e.kept++;
            e.why = strerror(errno).fromStringz.idup;
        }
    }
    return e;
}

// "and for Mycelia to be able to target a secondary branch for following besides main"
// 「[Opus 5.5] Of the branches a service follows, the one whose head GitHub wrote last: its release's」
// 「[Opus 5.5] `head` file is written as a branch is built, and the far end says when. With one branch,」
// 「[Opus 5.5] that one, asked nothing. Where no head answers, the first, so what is said of it is said.」
string newestOf(const Where where, const(char)[] origin, const(string)[] follows, string scratch) {
    string passed;
    return newestOf(where, origin, follows, scratch, passed);
}

// "Mycelia just needs to be honest about why its not doing something (yet) and how long it takes and what is still in progrss"
// 「[Opus 5.5] The same, and each branch it passed over, with why: a branch followed whose head」
// 「[Opus 5.5] does not answer is never stood, and that is said rather than kept silent.」
string newestOf(const Where where, const(char)[] origin, const(string)[] follows, string scratch, out string passed) {
    import http : httpGetToFile;
    import std.conv : to;
    import std.file : exists, remove;
    import std.string : toStringz;
    if (follows.length == 0) return "main";
    if (follows.length == 1) return follows[0];
    string newest = follows[0];
    long when = -1;
    auto file = scratch ~ ".heads";
    foreach (branch; follows) {
        auto asked = httpGetToFile(headUrl(where, origin, 0, branch), null, file.toStringz, 20, where.protocols, true);
        if (asked.code == 0 && asked.status == 404)
            asked = httpGetToFile(headUrl(where, sealedOf(origin), 0, branch), null, file.toStringz, 20, where.protocols, true);
        if (asked.code != 0 || (asked.status != 200 && asked.status != 0)) {
            passed ~= (passed.length ? "; " : "") ~ branch ~ " (" ~ (asked.code != 0 ? asked.why() : "status " ~ asked.status.to!string) ~ ")";
            continue;
        }
        if (asked.filetime > when) {
            when = asked.filetime;
            newest = branch;
        }
    }
    try {
        if (exists(file)) remove(file);
    } catch (Exception) {
    }
    return newest;
}

// "this solves K"
// 「[Opus 5.5] Beside a service's trees: each commit it ran, healthy as a service requiring it asks,」
// 「[Opus 5.5] with when and what answered. A service that requires it is put only a commit written here.」
enum RAN = ".ran";

// 「[Opus 5.5] What is written of `commit` among those the service at `path` ran; empty where it is not.」
string ran(string path, const(char)[] commit) {
    import std.file : exists, readText;
    import std.path : buildPath;
    import std.string : lineSplitter;
    try {
        auto file = buildPath(path, RAN);
        if (!exists(file)) return null;
        foreach (line; readText(file).lineSplitter)
            if (line.length > commit.length && line[0 .. commit.length] == commit && line[commit.length] == ' ')
                return line[commit.length + 1 .. $].idup;
    } catch (Exception) {
    }
    return null;
}

void noteRan(string path, const(char)[] commit, const(char)[] how) {
    import core.stdc.time : time;
    import std.conv : to;
    import std.file : append;
    import std.path : buildPath;
    try {
        append(buildPath(path, RAN), commit ~ " at " ~ (cast(long) time(null)).to!string ~ ": " ~ how ~ "\n");
    } catch (Exception) {
    }
}

// 「[Opus 5.5] Whether what runs from the tree of `commit` at `path` answers `get` with `status` every」
// 「[Opus 5.5] second for `seconds` without a break. Null where it did; else what it answered, and when.」
// 「[Opus 5.5] A get that is a path is asked of every port a process of the tree listens on, on this」
// 「[Opus 5.5] machine; the first that answers is the one watched.」
string healthy(string path, const(char)[] commit, const(char)[] get, int status, int seconds) {
    import core.thread : Thread;
    import core.time : MonoTime, msecs, seconds_ = seconds;
    import http : httpGetToFile;
    import std.conv : to;
    import std.file : exists, remove;
    import std.string : toStringz;

    if (status == 0) status = 200;
    string url;
    auto file = path ~ "/.health";
    void drop() {
        try {
            if (exists(file)) remove(file);
        } catch (Exception) {
        }
    }
    scope (exit) drop();
    int asked(const(char)[] u) {
        auto r = httpGetToFile(u, null, file.toStringz, 5, "http,https", false);
        return r.code != 0 ? -r.code : r.status;
    }
    if (get.length > 0 && get[0] != '/') url = get.idup;
    else {
        auto root = rootOf(path);
        int[] ports;
        foreach (r; runningUnder(path))
            if (commitUnder(root, r.exe) == commit) ports ~= listening(r.pid);
        if (ports.length == 0) return "nothing that runs from " ~ commit.idup ~ " listens on a port mycelia can read";
        foreach (port; ports) {
            auto u = "http://127.0.0.1:" ~ port.to!string ~ (get.length ? get : "/");
            if (asked(u) > 0) {
                url = u.idup;
                break;
            }
        }
        if (url.length == 0) return "no port that " ~ commit.idup ~ " listens on answers " ~ (get.length ? get.idup : "/");
    }
    auto since = MonoTime.currTime;
    int checks;
    while (true) {
        auto got = asked(url);
        checks++;
        if (got != status) {
            auto after = (MonoTime.currTime - since).total!"seconds";
            return url ~ " answered " ~ (got < 0 ? "nothing (libcurl " ~ (-got).to!string ~ ")" : got.to!string) ~ " at "
                ~ after.to!string ~ " s";
        }
        if (MonoTime.currTime - since >= seconds.seconds_) return null;
        Thread.sleep(1000.msecs);
    }
}

// "we always want to let a healthy server run for 5m before it next decides to switch again"
// 「[Opus 5.5] Beside a service's trees: the commit that stands and since when it has answered HEALTH」
// 「[Opus 5.5] 200, as it is watched every HEALTH_EVERY seconds between rounds.」
enum HEALTHY = ".healthy";
enum HEALTH = "/health";
enum HEALTH_EVERY = 15;

// 「[Opus 5.5] Asks what stands at `path` for HEALTH once: where it answers 200, since when is written」
// 「[Opus 5.5] unless it is already, for that commit; where it does not, what was written goes.」
void noteHealth(string path) {
    import core.stdc.time : time;
    import std.conv : to;
    import std.file : exists, remove, write;
    import std.path : buildPath;
    import std.string : toStringz;
    import http : httpGetToFile;

    auto file = buildPath(path, HEALTHY);
    void forget() {
        try {
            if (exists(file)) remove(file);
        } catch (Exception) {
        }
    }
    auto stood = standing(path);
    if (stood.length == 0) return forget();
    auto root = rootOf(path);
    auto answer = buildPath(path, ".healthy.answer");
    void dropAnswer() {
        try {
            if (exists(answer)) remove(answer);
        } catch (Exception) {
        }
    }
    scope (exit) dropAnswer();
    bool answered;
    foreach (r; runningUnder(path)) {
        if (answered) break;
        if (commitUnder(root, r.exe) != stood) continue;
        foreach (port; listening(r.pid)) {
            auto got = httpGetToFile("http://127.0.0.1:" ~ port.to!string ~ HEALTH, null, answer.toStringz, 5, "http", false);
            if (got.code == 0 && got.status == 200) {
                answered = true;
                break;
            }
        }
    }
    if (!answered) return forget();
    if (healthySince(path, stood) > 0) return;
    try {
        write(file, stood ~ " " ~ (cast(long) time(null)).to!string ~ "\n");
    } catch (Exception) {
    }
}

// 「[Opus 5.5] When what runs from `commit` at `path` began to answer HEALTH, as written; 0 where it is not.」
long healthySince(string path, const(char)[] commit) {
    import std.conv : to;
    import std.file : exists, readText;
    import std.path : buildPath;
    import std.string : strip;
    try {
        auto file = buildPath(path, HEALTHY);
        if (!exists(file)) return 0;
        auto line = readText(file).strip;
        if (line.length <= commit.length + 1 || line[0 .. commit.length] != commit || line[commit.length] != ' ') return 0;
        return line[commit.length + 1 .. $].to!long;
    } catch (Exception) {
        return 0;
    }
}

// 「[Opus 5.5] For how many seconds what runs from `commit` has answered HEALTH: since it was written,」
// 「[Opus 5.5] and no longer than its youngest process has run, so a start again begins it anew. -1」
// 「[Opus 5.5] where it is not written.」
long healthyRan(string path, const(char)[] commit) {
    import core.stdc.time : time;
    auto since = healthySince(path, commit);
    if (since <= 0) return -1;
    long ran = cast(long) time(null) - since;
    if (ran < 0) ran = 0;
    auto young = youngest(path, commit);
    if (young >= 0 && young < ran) ran = young;
    return ran;
}

// 「[Opus 5.5] The TCP ports pid listens on, as the kernel says: its sockets, found among those listening.」
int[] listening(int pid) {
    int[] ports;
    version (linux) {
        import std.algorithm : canFind;
        import std.conv : to;
        import std.file : dirEntries, readLink, readText, SpanMode;
        import std.string : lineSplitter, split;
        string[] inodes;
        try {
            foreach (e; dirEntries("/proc/" ~ pid.to!string ~ "/fd", SpanMode.shallow)) {
                string to_;
                try {
                    to_ = readLink(e.name);
                } catch (Exception) {
                    continue;
                }
                enum SOCKET = "socket:[";
                if (to_.length > SOCKET.length + 1 && to_[0 .. SOCKET.length] == SOCKET) inodes ~= to_[SOCKET.length .. $ - 1];
            }
        } catch (Exception) {
            return ports;
        }
        foreach (table; ["/proc/net/tcp", "/proc/net/tcp6"]) {
            try {
                bool first = true;
                foreach (line; readText(table).lineSplitter) {
                    if (first) {
                        first = false;
                        continue;
                    }
                    auto f = line.split;
                    // 「[Opus 5.5] local_address is the 2nd field, st the 4th (0A: listening), inode the 10th.」
                    if (f.length < 10 || f[3] != "0A" || !inodes.canFind(f[9])) continue;
                    auto local = f[1];
                    size_t colon = local.length;
                    while (colon > 0 && local[colon - 1] != ':') colon--;
                    auto port = local[colon .. $].to!int(16);
                    if (!ports.canFind(port)) ports ~= port;
                }
            } catch (Exception) {
            }
        }
    } else version (OSX) {
        // "so, think about how it can fail as well"
        // 「[Opus 5.5] The process's sockets, as libproc gives them, and of those the TCP ones that」
        // 「[Opus 5.5] listen. The numbers and offsets are <sys/proc_info.h>'s on macOS: PROC_PIDLISTFDS」
        // 「[Opus 5.5] 1, PROX_FDTYPE_SOCKET 2, PROC_PIDFDSOCKETINFO 3, SOCKINFO_TCP 2, TSI_S_LISTEN 1; in」
        // 「[Opus 5.5] a socket_fdinfo of 792 bytes, soi_kind at 256, insi_lport at 268 (network order),」
        // 「[Opus 5.5] tcpsi_state at 344, as offsetof gave them against the SDK's headers.」
        import std.algorithm : canFind;
        enum LISTFDS = 1, SOCKET = 2, SOCKETINFO = 3, TCP = 2, LISTEN = 1;
        enum SIZE = 792, KIND = 256, LPORT = 268, STATE = 344;
        static struct Fd {
            int fd;
            uint type;
        }
        auto fds = new Fd[4096];
        auto got = proc_pidinfo(pid, LISTFDS, 0, fds.ptr, cast(int)(fds.length * Fd.sizeof));
        if (got <= 0) return ports;
        ubyte[SIZE] info;
        foreach (f; fds[0 .. got / Fd.sizeof]) {
            if (f.type != SOCKET) continue;
            if (proc_pidfdinfo(pid, f.fd, SOCKETINFO, info.ptr, SIZE) != SIZE) continue;
            if (*cast(int*)(info.ptr + KIND) != TCP || *cast(int*)(info.ptr + STATE) != LISTEN) continue;
            auto net = cast(ushort) *cast(int*)(info.ptr + LPORT);
            int port = ((net & 0xff) << 8) | (net >> 8);
            if (!ports.canFind(port)) ports ~= port;
        }
    }
    return ports;
}
