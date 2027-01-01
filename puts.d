module puts;

// "what does it mean for anything to run on this machine"
// "while i say Mycelia owns it"
// "the weak part is trying to keep all of those situational scripts alive"
// "while Mycelia could own all of it, while being agnostic."
// "and Mycelia simply wont run unobservable things"
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
// "and then, when Mycelia truly owns it, the stacks can die"
//
// 「[Fable 5.2] What runs on a machine is what mycelia put there: a project the machine's pbt」
// 「[Fable 5.2] says it serves (serves.d), at a commit GitHub holds, as the build GitHub made of」
// 「[Fable 5.2] that commit, which says that commit when asked its version. What does not say」
// 「[Fable 5.2] the commit it was fetched for is not put, and what runs stays.」
// 「[Fable 5.2] Each machine did this in a script of its own, written again for the next, for mycelia alone.」

// 「[Fable 5.2] The machine a build is for, as a build's name says it.」
version (X86_64) enum ARCH = "x86_64";
else version (AArch64) enum ARCH = "aarch64";
else enum ARCH = "unknown";
version (linux) enum OS = "linux";
else version (OSX) enum OS = "macos";
else enum OS = "unknown";

// "if they dont offer it, make them offer it, it's that simple."
// 「[Fable 5.2] What a project offers to be put: a release built-main that holds a file for」
// 「[Fable 5.2] each commit of main it built, and a file `head` that names the newest of them」
// 「[Fable 5.2] (.github/workflows/release.yml, stack). The head asked is so the newest commit of」
// 「[Fable 5.2] main there is a build of, and it is asked where the build is: nothing is asked of」
// 「[Fable 5.2] GitHub's API, which answers a machine sixty times an hour.」
enum BUILT = "built-main";
enum HEAD = "head";

// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
// "and then, when Mycelia truly owns it, the stacks can die"
// 「[Fable 5.2] What is not on main yet runs on a machine as a pull request does: asked of」
// 「[Fable 5.2] mycelia by its number. A pull request's builds are on a release of its own,」
// 「[Fable 5.2] built-pull-<number>, laid out as built-main is, whose `head` names the pull」
// 「[Fable 5.2] request's head; the release is there while the pull request is open, and goes」
// 「[Fable 5.2] when it closes (release.yml, pull). So what runs is a commit a person reads in」
// 「[Fable 5.2] a pull request, and nothing was merged into a branch of the machine's to get it there.」
enum BUILT_PULL = "built-pull-";

// 「[Fable 5.2] A pull request's number as it is asked: digits, no more than nine, and not 0.」
// 「[Fable 5.2] 0 for anything else.」
long pullSaid(const(char)[] asked) {
    size_t from = 0, to = asked.length;
    bool space(char c) { return c == ' ' || c == '\n' || c == '\r' || c == '\t'; }
    while (from < to && space(asked[from])) from++;
    while (to > from && space(asked[to - 1])) to--;
    if (to == from || to - from > 9) return 0;
    long n = 0;
    foreach (c; asked[from .. to]) {
        if (c < '0' || c > '9') return 0;
        n = n * 10 + (c - '0');
    }
    return n;
}

// "and for Mycelia to be able to target a secondary branch for following besides main"
// 「[Fable 5.2] The release that is asked: main's, or a pull request's.」
// 「[Opus 5.5] A branch other than main is asked on its own release, built-<branch>, laid out as」
// 「[Opus 5.5] built-main is.」
string releaseOf(long pull, const(char)[] branch = "main") {
    import std.conv : to;
    return pull > 0 ? BUILT_PULL ~ pull.to!string : branch == "main" ? BUILT : ("built-" ~ branch).idup;
}

// 「[Fable 5.2] What a release's head is, in words: for the log and for `runs`.」
string headOf(long pull, string by = "GitHub", const(char)[] branch = "main") {
    import std.conv : to;
    return pull > 0 ? "the head of pull request " ~ pull.to!string ~ " " ~ by ~ " built"
        : ("the newest commit of " ~ branch ~ " " ~ by ~ " built").idup;
}

// 「[Fable 5.2] Where builds are asked: GitHub. MYCELIA_BUILDS names another place laid out as」
// 「[Fable 5.2] it, and only there may it be a folder (file://): the proof of a release」
// 「[Fable 5.2] (release/proven) and the tests name one.」
struct Where {
    string builds = "https://github.com";
    string protocols = "https,http";
}

Where whereNamed(const(char)[] named) {
    Where w;
    if (named.length == 0) return w;
    w.builds = named.idup;
    enum file = "file://";
    if (named.length > file.length && named[0 .. file.length] == file) w.protocols = "file";
    return w;
}

// 「[Fable 5.2] What a project's build is called: its repository's name.」
const(char)[] nameOf(const(char)[] origin) {
    size_t at = origin.length;
    while (at > 0 && origin[at - 1] != '/') at--;
    return origin[at .. $];
}

// 「[Fable 5.2] A commit as GitHub says one: 40 of 0-9 and a-f.」
bool isCommit(const(char)[] s) {
    if (s.length != 40) return false;
    foreach (c; s)
        if (!(c >= '0' && c <= '9') && !(c >= 'a' && c <= 'f')) return false;
    return true;
}

// 「[Fable 5.2] The file a commit's build is, for this machine: mycelia-x86_64-linux-<commit>.」
string buildOf(const(char)[] origin, const(char)[] commit) {
    return (nameOf(origin) ~ "-" ~ ARCH ~ "-" ~ OS ~ "-" ~ commit).idup;
}

string headUrl(const Where where, const(char)[] origin, long pull = 0, const(char)[] branch = "main") {
    return (where.builds ~ "/" ~ origin ~ "/releases/download/" ~ releaseOf(pull, branch) ~ "/" ~ HEAD).idup;
}

string buildUrl(const Where where, const(char)[] origin, const(char)[] commit, long pull = 0, const(char)[] branch = "main") {
    return (where.builds ~ "/" ~ origin ~ "/releases/download/" ~ releaseOf(pull, branch) ~ "/" ~ buildOf(origin, commit)).idup;
}

// 「[Fable 5.2] The commit the file `head` says: the commit, and nothing but space around it.」
// 「[Fable 5.2] Empty where it says anything else.」
string commitSaid(const(char)[] answer) {
    size_t from = 0, to = answer.length;
    bool space(char c) { return c == ' ' || c == '\n' || c == '\r' || c == '\t'; }
    while (from < to && space(answer[from])) from++;
    while (to > from && space(answer[to - 1])) to--;
    return isCommit(answer[from .. to]) ? answer[from .. to].idup : null;
}

// 「[Fable 5.2] Whether what a build said of its version is this commit of this project:」
// 「[Fable 5.2] "mycelia <commit> (x86_64-linux, static)".」
bool saysCommit(const(char)[] said, const(char)[] origin, const(char)[] commit) {
    auto want = nameOf(origin) ~ " " ~ commit ~ " ";
    return isCommit(commit) && said.length >= want.length && said[0 .. want.length] == want;
}

// 「[Fable 5.2] What one asking came to.」
enum Came {
    // 「[Fable 5.2] GitHub did not say the newest commit of main it built.」
    unasked,
    // 「[Fable 5.2] What runs is that commit.」
    same,
    // 「[Fable 5.2] GitHub holds no build of it for this machine.」
    unbuilt,
    // 「[Fable 5.2] The build could not be written beside what runs.」
    unwritten,
    // 「[Fable 5.2] What was fetched does not say the commit it was fetched for.」
    refused,
    // 「[Fable 5.2] The build of it stands where what ran stood.」
    put,
    // 「[Fable 5.2] What runs from the tree that stands has run too short a while to be ended.」
    // 「[Opus 5.5] Or the machine's time is stolen, over max_steal.」
    held,
    // 「[Fable 5.2] Its tree was put before, and what was started from it did not stay.」
    unstayed,
    // 「[Opus 5.5] The service it requires has not run it, healthy, yet.」
    waits,
}

struct Outcome {
    Came came;
    // 「[Fable 5.2] The newest commit of main GitHub built, where it said one.」
    string head;
    // 「[Fable 5.2] The far end's or the system's own words, where there are any.」
    string why;
    // 「[Fable 5.2] GitHub answered that the release holds no head: there is no such release.」
    bool gone;
}

// "If steal is occurring, Mycelia prefers not to deploy."
// 「[Opus 5.5] Why nothing is put while `steal` of the machine's time is stolen, 0 to 1, where that is」
// 「[Opus 5.5] over `most` percent. Null where it is not, and where no steal is known.」
string stolenOver(double steal, int most) {
    import std.format : format;
    if (!(steal * 100 > most)) return null;
    return format("steal over the last minute is %.1f%%, over max_steal, %d%%", steal * 100, most);
}

// 「[Fable 5.2] One asking for `origin`, of which `runs` is the commit that runs now (empty or」
// 「[Fable 5.2] anything else where none is known), at the file `place`. The build is written」
// 「[Fable 5.2] beside `place` and renamed onto it, never written over it: what runs from it」
// 「[Fable 5.2] keeps running until it is started again.」
Outcome putHead(const Where where, const(char)[] origin, const(char)[] runs, string place, long pull = 0,
                const(char)[] branch = "main", string stolen = null) {
    import http : httpGetToFile;
    import std.file : exists, remove, rename, setAttributes;
    import std.conv : octal, to;
    import std.string : toStringz, strip;

    Outcome o;
    char[256] answer = 0;
    auto headFile = place ~ ".head";
    auto asked = httpGetToFile(headUrl(where, origin, pull, branch), null, headFile.toStringz, 20, where.protocols, true);
    if (asked.code == -1) {
        o.came = Came.unwritten;
        o.why = asked.why().idup;
        return o;
    }
    size_t answered = 0;
    try {
        import std.file : read;
        auto all = cast(const(char)[]) read(headFile, answer.length);
        answered = all.length;
        answer[0 .. answered] = all[];
        remove(headFile);
    } catch (Exception) {
    }
    if (asked.code != 0 || (asked.status != 200 && asked.status != 0)) {
        // 「[Fable 5.2] A folder says a file is not there as libcurl's 37; GitHub says 404.」
        o.gone = asked.status == 404 || (where.protocols == "file" && asked.code == 37);
        o.came = Came.unasked;
        o.why = asked.code != 0 ? asked.why().idup : "status " ~ asked.status.to!string;
        return o;
    }
    o.head = commitSaid(answer[0 .. answered]);
    if (o.head is null) {
        o.came = Came.unasked;
        o.why = "its " ~ HEAD ~ " names no commit";
        return o;
    }
    if (o.head == runs) {
        o.came = Came.same;
        return o;
    }
    // "If steal is occurring, Mycelia prefers not to deploy."
    if (stolen.length) {
        o.came = Came.held;
        o.why = stolen;
        return o;
    }

    auto next = place ~ ".next";
    void drop() {
        try {
            if (exists(next)) remove(next);
        } catch (Exception) {
        }
    }
    auto got = httpGetToFile(buildUrl(where, origin, o.head, pull, branch), null, next.toStringz, 120, where.protocols, true);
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
    string said;
    try {
        setAttributes(next, octal!755);
        said = versionOf(next);
    } catch (Exception e) {
        said = null;
        o.why = e.msg;
    }
    if (!saysCommit(said, origin, o.head)) {
        drop();
        o.came = Came.refused;
        if (said.length) o.why = said.strip;
        return o;
    }
    // 「[Opus 5.5] A program that is a Mac's app is put as the app is made (app.d).」
    version (OSX) {
        import app : appOf, putApp;
        auto inApp = appOf(place);
        if (inApp.length) {
            auto head = o.head;
            auto why = putApp(inApp, place, next, (string program, out string programSaid) {
                try {
                    programSaid = versionOf(program);
                } catch (Exception e) {
                    programSaid = e.msg;
                }
                return saysCommit(programSaid, origin, head);
            });
            if (why.length) {
                drop();
                o.came = Came.unwritten;
                o.why = why;
                return o;
            }
            o.came = Came.put;
            o.why = said.strip;
            return o;
        }
    }
    try {
        rename(next, place);
    } catch (Exception e) {
        drop();
        o.came = Came.unwritten;
        o.why = e.msg;
        return o;
    }
    o.came = Came.put;
    o.why = said.strip;
    return o;
}

// 「[Fable 5.2] What a build says its version is. A file another process still holds open for」
// 「[Fable 5.2] writing does not start (ETXTBSY): mycelia's other threads start processes, and one」
// 「[Fable 5.2] started while the build was being written holds it until it ends. Asked again, a few times.」
private string versionOf(string build) {
    import core.thread : Thread;
    import core.time : msecs;
    import std.process : execute, ProcessException;
    foreach (attempt; 0 .. 10) {
        try {
            auto r = execute([build, "version"]);
            return r.status == 0 ? r.output : null;
        } catch (ProcessException e) {
            if (attempt == 9) throw e;
            Thread.sleep(200.msecs);
        }
    }
    return null;
}

// 「[Fable 5.2] The line mycelia's log gets for what one asking came to.」
string lineOf(const(char)[] origin, const(char)[] runs, const Outcome o, long pull = 0, const(char)[] branch = "main") {
    auto was = runs.length ? runs : "what no commit is known of";
    final switch (o.came) {
        case Came.unasked:
            return (origin ~ ": GitHub did not say " ~ headOf(pull, "it", branch) ~ " (" ~ o.why ~ "); what runs stays").idup;
        case Came.same:
            return (origin ~ ": what runs is " ~ headOf(pull, "GitHub", branch) ~ ", " ~ o.head).idup;
        case Came.unbuilt:
            return (origin ~ ": GitHub holds no " ~ buildOf(origin, o.head) ~ " on " ~ releaseOf(pull, branch) ~ " (" ~ o.why
                ~ "); what runs stays").idup;
        case Came.unwritten:
            return (origin ~ ": " ~ (o.head.length ? "the build of " ~ o.head : "what GitHub says") ~
                " could not be written beside what runs (" ~ o.why ~ "); what runs stays").idup;
        case Came.refused:
            return (origin ~ ": what was fetched for " ~ o.head ~ " says it is: " ~ (o.why.length ? o.why : "nothing")
                ~ "; it is not put, and what runs stays").idup;
        case Came.put:
            return (origin ~ ": " ~ o.head ~ " put in place of " ~ was ~ ", from " ~ releaseOf(pull, branch) ~ ": " ~ o.why).idup;
        // 「[Opus 5.5] mycelia's own build is held by steal and by memory alone.」
        case Came.held:
            return (origin ~ ": " ~ o.head ~ " is not put yet: " ~ o.why ~ "; what runs stays").idup;
        // 「[Fable 5.2] Said of trees (stands.d); mycelia's own build is not watched.」
        case Came.unstayed:
        case Came.waits:
            return (origin ~ ": " ~ o.head ~ " is not put: " ~ o.why ~ "; what runs stays").idup;
    }
}

// 「[Fable 5.2] This process, started again as the file at `place`, with what it was started」
// 「[Fable 5.2] with. Everything it holds open but its own three is closed as the new one starts:」
// 「[Fable 5.2] a socket left listening is answered by nobody, and the mycelia starting would take」
// 「[Fable 5.2] it for another that runs. Returns only where the system did not start it.」
void startAgain(string place, char** argv) {
    import core.sys.posix.fcntl : fcntl, F_GETFD, F_SETFD, FD_CLOEXEC;
    import core.sys.posix.unistd : execv, sysconf, _SC_OPEN_MAX;
    import std.string : toStringz;
    auto most = sysconf(_SC_OPEN_MAX);
    if (most < 0 || most > 65_536) most = 65_536;
    foreach (fd; 3 .. cast(int) most) {
        auto flags = fcntl(fd, F_GETFD);
        if (flags >= 0) fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
    }
    execv(place.toStringz, argv);
}

// 「[Opus 5.6] The children that died under the mycelia this process was before: started again it keeps」
// 「[Opus 5.6] them, and knows none of them to wait for. Asked before it starts any of its own.」
int buryTheDead() {
    import core.sys.posix.sys.wait : waitpid, WNOHANG;
    int buried;
    while (waitpid(-1, null, WNOHANG) > 0) buried++;
    return buried;
}

// "like, mycelia woul define itself in pbt right?"
// "but i dont want pinning, i just want it to always have the latest Mycelia, and this should be true for everything, including R, Q, T"
// 「[Fable 5.2] The running mycelia does this for itself: where the machine's pbt says the」
// 「[Fable 5.2] machine serves it, it asks every EVERY, in a thread of its own, so the loop that」
// 「[Fable 5.2] answers ag waits for nothing. What it puts stands where it was started from, and」
// 「[Fable 5.2] it starts again as that. Where the pbt does not say so it asks GitHub nothing.」
enum EVERY = 10 * 60;

// 「[Opus 5.6] When the next asking is. A machine that says how far apart its rounds to etcd are」
// 「[Opus 5.6] (deploys.d) has them by its clock, and this then goes by it too, so the two go out as one.」
long nextAsking(long now, long apart) {
    return apart > 0 ? (now / EVERY + 1) * EVERY : now + EVERY;
}

// 「[Fable 5.2] What `runs` answers on mycelia's socket: "200", then what runs here as mycelia」
// 「[Fable 5.2] put it or was started: the project, its commit, since when, as which process and」
// 「[Fable 5.2] from which file; then what the last asking came to and when; then, line by line,」
// 「[Fable 5.2] what is said of every other project the machine serves (standsOf).」
string runsOf(const(char)[] origin, const(char)[] commit, long since, long pid, const(char)[] place,
              long askedAt, const(char)[] line, const(string)[] others, long pull = 0, const(char)[] follows = "main") {
    import std.conv : to;
    auto s = "200\nruns " ~ origin ~ " " ~ commit ~ " since " ~ since.to!string ~ " pid " ~ pid.to!string
        ~ " from " ~ place ~ "\n";
    s ~= pull > 0 ? "follows pull request " ~ pull.to!string ~ "\n" : "follows " ~ follows ~ "\n";
    s ~= askedAt == 0 ? "asked 0 nothing was asked yet\n" : "asked " ~ askedAt.to!string ~ " " ~ line ~ "\n";
    foreach (other; others) s ~= other ~ "\n";
    return s.idup;
}

// 「[Fable 5.2] What is said of another project the machine serves: the commit that stands and」
// 「[Fable 5.2] where; what the last asking for it came to and when; and every process that」
// 「[Fable 5.2] runs from it, with the commit whose tree it runs from. A process that runs from」
// 「[Fable 5.2] the tree before the one that stands is seen here as that.」
struct Runs {
    long pid;
    string commit;
    string exe;
}

string[] standsOf(const(char)[] origin, const(char)[] path, const(char)[] commit, long askedAt, const(char)[] line,
                  const(Runs)[] running, long pull = 0, const(char)[] follows = "main", const(char)[] name = null) {
    import std.conv : to;
    string[] lines;
    if (path.length == 0) {
        lines ~= ("serves " ~ origin ~ ", and the machine's pbt names no path for it to stand at; mycelia does not put it").idup;
        return lines;
    }
    lines ~= ("stands " ~ origin ~ " " ~ (commit.length ? commit : "nothing") ~ " at " ~ path
        ~ (name.length ? " as " ~ name : "")).idup;
    lines ~= pull > 0 ? "follows pull request " ~ pull.to!string : ("follows " ~ follows).idup;
    lines ~= askedAt == 0 ? "asked 0 nothing was asked yet" : ("asked " ~ askedAt.to!string ~ " " ~ line).idup;
    foreach (r; running)
        lines ~= ("runs " ~ origin ~ " " ~ (r.commit.length ? r.commit : "no commit's tree") ~ " pid " ~ r.pid.to!string
            ~ " from " ~ r.exe).idup;
    return lines;
}

private __gshared {
    string place_;
    char** argv_;
    long startedAt_;
    string line_;
    long askedAt_;
    Stood[] others_;
    long pull_;
    string follows_ = "main";
    bool serves_;
    Object held_;
}
private shared bool again_;

// 「[Fable 5.2] What is held of another project the machine serves.」
private struct Stood {
    string origin;
    // 「[Opus 5.5] The service's name, where the pbt names one.」
    string name;
    string path;
    string line;
    long askedAt;
    long pull;
    // 「[Opus 5.5] The branches it follows, as said.」
    string follows = "main";
}

// 「[Fable 5.2] The pull request another project was asked to run on this machine is kept where」
// 「[Fable 5.2] the project stands, as mycelia's own is kept beside what runs.」
private string pullFileAt(string path) {
    return path ~ "/.pull";
}

private long pullKeptAt(string path) {
    import std.file : exists, readText;
    try {
        return exists(pullFileAt(path)) ? pullSaid(readText(pullFileAt(path))) : 0;
    } catch (Exception) {
        return 0;
    }
}
private shared bool now_;
// 「[Opus 5.5] Where the services that say healthy_for stand, as the last round read them.」
private __gshared string[] watched_;
// 「[Fable 5.2] The same services by name, with how long each pbt says, for what is said of the room.」
private struct Watched {
    string name;
    string path;
    int healthyFor;
}
private __gshared Watched[] watchedAs_;

// "Mycelia could just say, I am going to deploy this soon, but not now, because of reason xyz"
// 「[Fable 5.2] What mycelia holds of its machine's room, written where MYCELIA_ROOM names (room.d).」
private void sayRoom(bool asking) {
    import core.atomic : atomicStore;
    import core.stdc.time : time;
    import core.sys.posix.unistd : getpid;
    import room : saidOf, write;
    import std.process : environment;
    atomicStore(puttingNow_, asking);
    string path;
    try {
        path = environment.get("MYCELIA_ROOM", "");
    } catch (Exception) {
    }
    if (path.length == 0) return;
    write(path, saidOf(cast(long) time(null), getpid(), asking, healthOf()));
}

// 「[Opus 5.5] Whether a round is under way, in which mycelia asks what to put, and puts it.」
private shared bool puttingNow_;
bool puttingNow() nothrow @nogc {
    import core.atomic : atomicLoad;
    return atomicLoad(puttingNow_);
}

// 「[Opus 5.5] Why this machine's services hold work back, in mycelia's words; null where none does.」
string servicesHold() {
    import room : heldBy, saidOf;
    return heldBy(saidOf(0, 0, false, healthOf()), false);
}

// 「[Opus 5.5] Each service that says healthy_for, and for how long it has been healthy.」
private auto healthOf() {
    import room : Held;
    import stands : healthyRan, standing;
    // 「[Opus 5.5] A mycelia that puts nothing watches no service, and has nothing to lock.」
    if (held_ is null) return (Held[]).init;
    Watched[] all;
    synchronized (held_) all = watchedAs_.dup;
    Held[] held;
    foreach (w; all) {
        long healthy = -1;
        try {
            auto commit = standing(w.path);
            if (commit.length) healthy = healthyRan(w.path, commit);
        } catch (Exception) {
        }
        held ~= Held(w.name, healthy, w.healthyFor);
    }
    return held;
}
// 「[Fable 5.2] The projects a person asked for since the last asking (`mycelia pull`).」
private __gshared string[] askedFor_;
// 「[Opus 5.5] Whether a person asked it of mycelia itself since then.」
private shared bool askedSelf_;

// 「[Opus 5.5] The part of the machine's time stolen lately, as mycelia's loop read it last」
// 「[Opus 5.5] (machine.d stealLately): no number until it can be said.」
private shared double steal_;

void stealSaid(double part) @nogc nothrow {
    import core.atomic : atomicStore;
    atomicStore(steal_, part);
}

// "right, but. then you would say, why not make Mycelia mem pressure aware"
// 「[Opus 5.5] Whether the machine says work stands still for memory, as it was read last (ready.d).」
private shared bool tight_;
void memorySaid(bool overloaded) @nogc nothrow {
    import core.atomic : atomicStore;
    atomicStore(tight_, overloaded);
}

// 「[Opus 5.5] Why nothing is put now: work standing still for memory, and `stolen`. Null where neither.」
string holdsOf(bool tight, string stolen) {
    if (!tight) return stolen;
    return stolen.length ? "work stands still for memory; " ~ stolen : "work stands still for memory";
}

// 「[Opus 5.5] What holds a put now, by the max_steal `most`.」
private string heldNow(int most) {
    import core.atomic : atomicLoad;
    return holdsOf(atomicLoad(tight_), stolenOver(stealNow(), most));
}

// "It defaults to 5% when not set."
// 「[Opus 5.5] The max_steal the machine's pbt said when it was read last.」
private shared int maxSteal_ = () { import serves : MAX_STEAL; return MAX_STEAL; }();

// "i am overloaded"
// 「[Opus 5.5] Why the machine has no time for more work, by the limit its deploys wait on: who hands」
// 「[Opus 5.5] out work reads it in what the machine says (ready.d), and keeps no limit of its own.」
string timeStolen() {
    import core.atomic : atomicLoad;
    return stolenOver(atomicLoad(steal_), atomicLoad(maxSteal_));
}

// 「[Opus 5.5] How long a mycelia that just started waits, before it puts anything, for the machine」
// 「[Opus 5.5] to have been read twice: on one whose time is stolen it would put before it knew.」
private enum STEAL_READ = 15;

private double stealNow() {
    import core.atomic : atomicLoad;
    import core.thread : Thread;
    import core.time : seconds;
    import std.math : isNaN;
    foreach (second; 0 .. STEAL_READ) {
        if (!isNaN(atomicLoad(steal_))) break;
        Thread.sleep(1.seconds);
    }
    return atomicLoad(steal_);
}

// 「[Fable 5.2] Seconds named in mycelia's environment, for a machine that wants another while.」
private int secondsNamed(string name, int otherwise) {
    import std.conv : to;
    import std.process : environment;
    try {
        auto said = environment.get(name, "");
        if (said.length == 0) return otherwise;
        auto n = said.to!int;
        return n < 0 ? otherwise : n;
    } catch (Exception) {
        return otherwise;
    }
}

// 「[Fable 5.2] The pull request this machine's mycelia was asked to run is kept beside what」
// 「[Fable 5.2] runs, as its number: the mycelia that starts again as a pull request's build」
// 「[Fable 5.2] is still asked for that pull request.」
private string pullFile() {
    return place_ ~ ".pull";
}

private long pullKept() {
    import std.file : exists, readText;
    try {
        return exists(pullFile()) ? pullSaid(readText(pullFile())) : 0;
    } catch (Exception) {
        return 0;
    }
}

// 「[Fable 5.2] What this process was started with, for the one it starts again as.」
void startedWith(char** argv) {
    argv_ = argv;
}

// 「[Fable 5.2] Starts the asking. Said once in the log where it does not start.」
void putsFrom() {
    import core.stdc.time : time;
    import core.thread : Thread;
    import std.file : thisExePath;
    import said : said;
    startedAt_ = cast(long) time(null);
    held_ = new Object;
    try {
        place_ = thisExePath();
    } catch (Exception e) {
        said("mycelia: the file this mycelia was started from is not known (%.*s); it puts nothing\n",
            cast(int) e.msg.length, e.msg.ptr);
        return;
    }
    auto t = new Thread(&asking);
    t.isDaemon = true;
    t.start();
}

private void asking() {
    import core.thread : Thread;
    import core.time : seconds;
    while (true) {
        try {
            round();
        } catch (Exception e) {
            import said : said;
            said("mycelia: asking what to put failed: %.*s\n", cast(int) e.msg.length, e.msg.ptr);
        }
        import core.atomic : atomicLoad, atomicStore;
        // 「[Opus 5.5] A mycelia that put itself asks nothing more: it starts again as what it put.」
        // 「[Opus 5.5] On L, 2026-12-12, a `mycelia pull 84` that came during a round began the next round」
        // 「[Opus 5.5] at once, and that round was fetching and copying the app again when mycelia started」
        // 「[Opus 5.5] again (18:48:14 put, 18:48:15 asked again, 18:48:17 started again): a half-made app was」
        // 「[Opus 5.5] left in .next. Where the system does not start it again, againNow says so and asking goes on.」
        while (atomicLoad(again_)) Thread.sleep(1.seconds);
        // 「[Fable 5.2] Until the next asking is due, or mycelia is asked for a pull request.」
        // "we always want to let a healthy server run for 5m before it next decides to switch again"
        // 「[Opus 5.5] Meanwhile what stands of each service that says healthy_for is watched.」
        import core.stdc.time : time;
        import deploys : EVERY_NAMED;
        import stands : HEALTH_EVERY, noteHealth;
        auto due = nextAsking(cast(long) time(null), secondsNamed(EVERY_NAMED, 0));
        long watchedAt;
        while (cast(long) time(null) < due) {
            if (atomicLoad(now_)) break;
            if (cast(long) time(null) - watchedAt >= HEALTH_EVERY) {
                watchedAt = cast(long) time(null);
                string[] paths;
                synchronized (held_) paths = watched_.dup;
                foreach (path; paths) {
                    try {
                        noteHealth(path);
                    } catch (Exception) {
                    }
                }
                sayRoom(false);
            }
            Thread.sleep(1.seconds);
        }
        atomicStore(now_, false);
    }
}

private void round() {
    import core.atomic : atomicExchange, atomicStore;
    import core.stdc.time : time;
    import released : RELEASED;
    import sacred_error : SacredError;
    import serves : Entry, entriesIn, Followed, ORIGIN, pbtFolder;
    import stands : newestOf;
    import std.array : join;
    import std.string : fromStringz;
    import said : said;

    string line;
    Stood[] others;
    long pull;
    bool serves;
    string follows = "main";
    auto dir = pbtFolder();
    Followed f;
    Entry mine;
    Entry[] all;
    SacredError why;
    scope (exit) why.release();
    if (dir is null) {
        line = "the machine's pbt is not found: there is no HOME, and MYCELIA_PBT names none; mycelia puts nothing";
    } else if ((all = entriesIn(dir, f, mine, why)) is null && why.made) {
        line = (why.title ~ ": " ~ why.why ~ (why.raw.length ? ": " ~ why.raw : "") ~ "; mycelia puts nothing").idup;
    } else {
        // 「[Fable 5.2] The others first, one after another: a mycelia that puts itself starts」
        // 「[Fable 5.2] again, and no tree is half put when it does. One put at a time on a machine.」
        // 「[Opus 5.5] In the order the pbt says them: a service another requires is put, and what it」
        // 「[Opus 5.5] ran written down, before the one that requires it is asked.」
        string[] watching;
        Watched[] watchingAs;
        foreach (e; all)
            if (e.healthyFor > 0 && e.path.length) {
                watching ~= e.path;
                watchingAs ~= Watched(e.name.length ? e.name : e.origin, e.path, e.healthyFor);
            }
        synchronized (held_) {
            watched_ = watching;
            watchedAs_ = watchingAs;
        }
        atomicStore(maxSteal_, mine.maxSteal);
        // 「[Fable 5.2] From here until the round is done a put may be under way: no room.」
        sayRoom(true);
        foreach (e; all) {
            others ~= putOther(e, all, mine.maxSteal);
            noteHealthy(e, all);
        }
        follows = mine.follows.length ? mine.follows.join(", ") : "main";
        if (!f.serves) {
            line = (ORIGIN ~ ": the machine's pbt (" ~ dir.fromStringz
                ~ ") does not say this machine serves it; mycelia asks GitHub nothing and stays as it was started").idup;
        } else {
            import std.process : environment;
            serves = true;
            auto where = whereNamed(environment.get("MYCELIA_BUILDS", ""));
            pull = pullKept();
            string passed;
            auto branch = pull > 0 ? "main" : newestOf(where, ORIGIN, mine.follows, place_, passed);
            // "and Mycelia should take it's ability to self update probably very seriously even with a lot going on."
            // 「[Opus 5.5] Nothing that holds the others holds mycelia itself: a build of it is what mends」
            // 「[Opus 5.5] what holds them.」
            atomicExchange(&askedSelf_, false);
            string stolen = null;
            auto o = putHead(where, ORIGIN, RELEASED, place_, pull, branch, stolen);
            auto waited = pull > 0 && o.came == Came.unasked && o.gone ? waitedUntil(pullFile()) : 0;
            if (pull > 0 && o.came == Came.unasked && o.gone && waited == 0) {
                // 「[Fable 5.2] The pull request closed: its release went with it. main is followed again.」
                import std.conv : to;
                import std.file : remove;
                try {
                    remove(pullFile());
                } catch (Exception) {
                }
                said("mycelia: %.*s: pull request %lld holds no builds any more, so it is over; %.*s is followed again\n",
                    cast(int) ORIGIN.length, ORIGIN.ptr, pull, cast(int) follows.length, follows.ptr);
                pull = 0;
                branch = newestOf(where, ORIGIN, mine.follows, place_, passed);
                o = putHead(where, ORIGIN, RELEASED, place_, 0, branch, stolen);
            }
            if (pull > 0 && (o.came == Came.put || o.came == Came.same)) builtHere(pullFile());
            line = lineOf(ORIGIN, RELEASED, o, pull, branch);
            if (passed.length) line ~= "; followed with no build to stand: " ~ passed;
            if (waited) {
                import std.conv : to;
                line ~= "; pull request " ~ pull.to!string ~ " holds no builds yet, and is waited for until " ~ clockOf(waited);
            }
            if (o.came == Came.put) {
                line ~= "; mycelia starts again as it";
                atomicStore(again_, true);
            }
        }
    }
    bool changed;
    synchronized (held_) {
        changed = line != line_;
        line_ = line;
        askedAt_ = cast(long) time(null);
        others_ = others;
        pull_ = pull;
        follows_ = follows;
        serves_ = serves;
    }
    if (changed) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Opus 5.5] Where a service is one another requires, the commit that stands for it is asked for」
// 「[Opus 5.5] the health the other asks, and written down as ran once it was so for as long.」
private void noteHealthy(E)(const E e, const(E)[] all) {
    import said : said;
    import stands : healthy, noteRan, ran, standing, STAYS, stays, WAITS;
    import std.format : format;
    if (e.path.length == 0 || e.name.length == 0) return;
    foreach (other; all) {
        if (other.origin != e.origin || other.ranBy != e.name) continue;
        auto commit = standing(e.path);
        if (commit.length == 0 || ran(e.path, commit).length) return;
        string why, how;
        if (other.health) {
            auto status = other.healthStatus ? other.healthStatus : 200;
            auto get = other.healthGet.length ? other.healthGet : "/";
            why = healthy(e.path, commit, get, status, other.healthSeconds);
            how = format("%s gave %d for %d s", get, status, other.healthSeconds);
        } else {
            // 「[Opus 5.5] With no health asked, it ran when what was started from its tree stayed.」
            auto st = stays(e.path, commit, secondsNamed("MYCELIA_STAYS", STAYS), secondsNamed("MYCELIA_WAITS", WAITS));
            why = st.stayed ? null : st.why;
            how = format("pid %d stayed", st.pid);
        }
        if (why is null) {
            noteRan(e.path, commit, how);
            auto said_ = format("%s %s ran %s: %s; %s may have it", e.origin, e.name, commit, how, other.name);
            said("mycelia: %.*s\n", cast(int) said_.length, said_.ptr);
        } else {
            auto said_ = format("%s %s has not run %s as %s requires: %s", e.origin, e.name, commit, other.name, why);
            said("mycelia: %.*s\n", cast(int) said_.length, said_.ptr);
        }
        return;
    }
}

// 「[Fable 5.2] One asking for another project the machine serves, and what it came to, said」
// 「[Fable 5.2] in the log where it is not what was said last.」
private Stood putOther(E)(const E e, const(E)[] all, int maxSteal) {
    auto origin = e.origin;
    auto path = e.path;
    import core.stdc.time : time;
    import said : said;
    import stands : endBefore, forgetUnstayed, LET_BE, newestOf, putBack, putTree, ran, STAYS, stays, treeLine, WAITS;
    import std.array : join;
    import std.conv : to;
    import std.process : environment;

    Stood s;
    s.origin = origin;
    s.name = e.name;
    s.path = path;
    s.follows = e.follows.length ? e.follows.join(", ") : "main";
    if (path.length == 0) return s;
    try {
        auto where = whereNamed(environment.get("MYCELIA_BUILDS", ""));
        s.pull = pullKeptAt(path);
        // 「[Fable 5.2] A person who asked for it is not made to wait, and what did not stay before」
        // 「[Fable 5.2] is tried again for them.」
        bool asked;
        synchronized (held_) {
            foreach (i, a; askedFor_)
                if (a == path) {
                    asked = true;
                    askedFor_ = askedFor_[0 .. i] ~ askedFor_[i + 1 .. $];
                    break;
                }
        }
        if (asked) forgetUnstayed(path);
        auto letBe = asked ? 0 : secondsNamed("MYCELIA_LET_BE", LET_BE);
        // 「[Opus 5.5] A service that requires another is put a commit only once that one ran it.」
        string delegate(string) allowed;
        if (e.ranBy.length) {
            string by;
            foreach (other; all)
                if (other.origin == origin && other.name == e.ranBy) by = other.path;
            allowed = (string commit) {
                if (by.length == 0) return e.ranBy ~ " names no path, so what it ran is not known";
                return ran(by, commit).length ? null : e.ranBy ~ " has not run it as " ~ e.name ~ " requires";
            };
        }
        import claude : channelOf, CLAUDE_CODE, claudeLine, putClaude;
        if (origin == CLAUDE_CODE) {
            auto channel = channelOf(e.follows);
            s.follows = channel;
            s.line = (e.name.length ? e.name ~ " of " : "")
                ~ claudeLine(path, putClaude(where, path, channel, asked ? null : heldNow(maxSteal)), channel);
            return saidOnce(s);
        }
        import herdr : HERDR_CORE, herdrLine, putHerdr;
        if (origin == HERDR_CORE) {
            s.follows = "latest";
            s.line = (e.name.length ? e.name ~ " of " : "")
                ~ herdrLine(path, putHerdr(where, path, asked ? null : heldNow(maxSteal)));
            return saidOnce(s);
        }
        string passed;
        auto branch = s.pull > 0 ? "main" : newestOf(where, origin, e.follows, path ~ "/", passed);
        auto healthyFor = asked ? 0 : e.healthyFor;
        auto stolen = asked ? null : heldNow(maxSteal);
        auto o = putTree(where, origin, path, s.pull, letBe, branch, allowed, healthyFor, stolen);
        auto waited = s.pull > 0 && o.came == Came.unasked && o.gone ? waitedUntil(pullFileAt(path)) : 0;
        if (s.pull > 0 && o.came == Came.unasked && o.gone && waited == 0) {
            // 「[Fable 5.2] The pull request closed: its release went with it. main is followed again.」
            import std.file : remove;
            try {
                remove(pullFileAt(path));
            } catch (Exception) {
            }
            said("mycelia: %.*s: pull request %lld holds no builds any more, so it is over; %.*s is followed again\n",
                cast(int) origin.length, origin.ptr, s.pull, cast(int) s.follows.length, s.follows.ptr);
            s.pull = 0;
            branch = newestOf(where, origin, e.follows, path ~ "/", passed);
            o = putTree(where, origin, path, 0, letBe, branch, allowed, healthyFor, stolen);
        }
        if (s.pull > 0 && (o.came == Came.put || o.came == Came.same)) builtHere(pullFileAt(path));
        s.line = (e.name.length ? e.name ~ " of " : "") ~ treeLine(origin, path, o, s.pull, branch);
        // "Mycelia just needs to be honest about why its not doing something (yet) and how long it takes and what is still in progrss"
        // 「[Opus 5.5] A branch followed that has no build is said on the line, where it was silent.」
        if (passed.length) s.line ~= "; followed with no build to stand: " ~ passed;
        if (waited) s.line ~= "; pull request " ~ s.pull.to!string ~ " holds no builds yet, and is waited for until " ~ clockOf(waited);
        if (o.came == Came.put) {
            auto ended = endBefore(path, o.head);
            if (ended.ended) s.line ~= "; " ~ ended.ended.to!string ~ " of what ran from the tree before asked to end";
            if (ended.kept) s.line ~= "; " ~ ended.kept.to!string ~ " of what ran from the tree before runs on, which the system did not let mycelia end (" ~ ended.why ~ ")";
            // "durable Q, it must not go down, stop half-assing, see things through"
            // "MAKE SURE THE CRASH CANT HAPPEN AGAIN"
            // 「[Fable 5.2] Where something ran from the tree before, what is started from the new」
            // 「[Fable 5.2] one has to stay: one process of it, running a minute. A tree nothing」
            // 「[Fable 5.2] stays from is taken down again, the tree before stands and is started」
            // 「[Fable 5.2] from, and that commit is not put again until a person asks for it.」
            if (ended.ended && o.why.length) {
                said("mycelia: %.*s; whether what is started from it stays is watched\n", cast(int) s.line.length, s.line.ptr);
                auto staysFor = secondsNamed("MYCELIA_STAYS", STAYS);
                auto waits = secondsNamed("MYCELIA_WAITS", WAITS);
                auto st = stays(path, o.head, staysFor, waits, ended.asked);
                if (st.forced) s.line ~= "; " ~ st.forced.to!string ~ " of those asked to end ran on, and were ended for sure";
                if (st.stayed)
                    s.line ~= "; what was started from it stays (pid " ~ st.pid.to!string ~ ")";
                else {
                    int[] taken;
                    auto back = putBack(path, o.why, o.head, st.why, taken);
                    s.line ~= "; it did not stay: " ~ st.why ~ "; " ~ (back.length ? "the tree before could not be put back (" ~ back ~ ")"
                        : o.why ~ " stands again, and " ~ o.head ~ " is not put again until it is asked for");
                    // "and nothign owns K"
                    // "and K is down."
                    // 「[Fable 5.2] A tree that stands again is watched as the one put was: what runs from」
                    // 「[Fable 5.2] it stays, or the line says that nothing does.」
                    if (back.length == 0) {
                        auto again = stays(path, o.why, staysFor, waits, taken);
                        if (again.forced) s.line ~= "; " ~ again.forced.to!string ~ " of those asked to end ran on, and were ended for sure";
                        s.line ~= again.stayed ? "; what runs from " ~ o.why ~ " stays (pid " ~ again.pid.to!string ~ ")"
                            : "; nothing stays from " ~ o.why ~ " either: " ~ again.why;
                    }
                }
            }
        }
    } catch (Exception e) {
        s.line = origin ~ ": asking what stands failed: " ~ e.msg;
    }
    return saidOnce(s);
}

// 「[Fable 5.2] The same, asked now, and said in the log where it is not what was said last.」
private Stood saidOnce(Stood s) {
    import core.stdc.time : time;
    import said : said;
    s.askedAt = cast(long) time(null);
    string last;
    synchronized (held_) {
        foreach (ref was; others_)
            if (was.path == s.path) last = was.line;
    }
    if (s.line != last) said("mycelia: %.*s\n", cast(int) s.line.length, s.line.ptr);
    return s;
}

// 「[Fable 5.2] Whether mycelia put a build of itself and is to start again as it.」
bool putAgain() {
    import core.atomic : atomicLoad;
    return atomicLoad(again_);
}

// 「[Fable 5.2] Starts again as what was put. Where the system does not start it, that is said,」
// 「[Fable 5.2] and this mycelia runs on as it is until the next asking.」
void againNow() {
    import core.atomic : atomicStore;
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import said : said;
    atomicStore(again_, false);
    if (argv_ is null || place_.length == 0) return;
    said("mycelia: starting again as %.*s\n", cast(int) place_.length, place_.ptr);
    startAgain(place_, argv_);
    said("mycelia: the system did not start %.*s: %s; this mycelia runs on\n", cast(int) place_.length, place_.ptr,
        strerror(errno));
}

// 「[Fable 5.2] What the socket answers for `runs`, from what is held.」
string runsNow() {
    import core.sys.posix.unistd : getpid;
    import released : RELEASED;
    import serves : ORIGIN;
    if (held_ is null) return "0\nthis mycelia holds nothing of what runs";
    import stands : commitUnder, rootOf, runningUnder, standing;
    Stood[] others;
    string line;
    long askedAt, pull;
    synchronized (held_) {
        others = others_.dup;
        line = line_;
        askedAt = askedAt_;
        pull = pull_;
    }
    // 「[Fable 5.2] What stands and what runs from it are read as `runs` is asked, not as they were held.」
    string[] lines;
    foreach (o; others) {
        Runs[] running;
        string commit;
        if (o.path.length) {
            commit = standing(o.path);
            auto root = rootOf(o.path);
            foreach (r; runningUnder(o.path)) running ~= Runs(r.pid, commitUnder(root, r.exe).idup, r.exe);
        }
        lines ~= standsOf(o.origin, o.path, commit, o.askedAt, o.line, running, o.pull, o.follows, o.name);
    }
    string follows;
    synchronized (held_) follows = follows_;
    return runsOf(ORIGIN, RELEASED, startedAt_, getpid(), place_, askedAt, line, lines, pull, follows);
}
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
// 「[Fable 5.2] What the socket answers for `pull`: a number, and mycelia runs that pull」
// 「[Fable 5.2] request's head from now on; `main`, and it follows main again. It is asked for」
// 「[Fable 5.2] at once. What was asked is said in the log, with what it came to after it.」
// 「[Fable 5.2] A project named after it is the project asked for: one the machine serves, at」
// 「[Fable 5.2] the path it stands at. With none named it is mycelia itself.」
string pullNow(const(char)[] words) {
    import serves : ORIGIN;
    import std.array : split;
    import std.string : strip;
    auto parts = words.strip.split;
    const(char)[] asked = parts.length ? parts[0] : null;
    if (parts.length > 2) return "0\na pull request is asked by its number, and main by its name, with at most a project after it";
    if (parts.length == 2 && parts[1] != ORIGIN) {
        // 「[Opus 5.5] A project, or one service of it by its name: a project of two services is」
        // 「[Opus 5.5] asked by the name of the one meant.」
        auto origin = parts[1];
        Stood[] named;
        if (held_ !is null)
            synchronized (held_) {
                foreach (o; others_)
                    if (o.origin == origin || (o.name.length && o.name == origin)) named ~= o;
            }
        if (named.length > 1) {
            string[] names;
            foreach (o; named) names ~= o.name.length ? o.name : o.origin;
            import std.array : join;
            return ("0\n" ~ origin ~ " is more than one service on this machine: " ~ names.join(", ") ~ "; name the one meant").idup;
        }
        if (named.length == 0) return ("0\nthe machine's pbt does not say this machine serves " ~ origin ~ ", so mycelia runs no pull request of it").idup;
        return pullOther(asked, named[0]);
    }
    return pullSelf(asked);
}

// "really make sure this is good and dependable"
// 「[Opus 5.5] A pull request with no builds is one whose release went when it closed, or one」
// 「[Opus 5.5] whose builds are not made yet: asked just after a push, they are still being built.」
// 「[Opus 5.5] Until a build of it is put here, it is waited for, an hour after it was asked at」
// 「[Opus 5.5] most. Once one was put, a release that is gone is one that closed.」
enum PULL_WAITS = 3600;

// 「[Opus 5.5] Until when the pull request kept in `file` is waited for: the time it was asked,」
// 「[Opus 5.5] an hour on. 0 once that is past, once a build of it was put (builtHere), or where」
// 「[Opus 5.5] its time is not read.」
long waitedUntil(string file) {
    import core.stdc.time : time;
    import std.file : timeLastModified;
    try {
        auto until = timeLastModified(file).toUnixTime + secondsNamed("MYCELIA_PULL_WAITS", PULL_WAITS);
        return until > cast(long) time(null) ? until : 0;
    } catch (Exception) {
        return 0;
    }
}

// 「[Opus 5.5] A build of the pull request kept in `file` was put, or runs: its time is set to」
// 「[Opus 5.5] none, so it is not waited for again.」
void builtHere(string file) {
    import std.datetime.systime : SysTime, unixTimeToStdTime;
    import std.file : exists, setTimes, timeLastModified;
    try {
        auto none = SysTime(unixTimeToStdTime(0));
        if (exists(file) && timeLastModified(file) != none) setTimes(file, none, none);
    } catch (Exception) {
    }
}

// 「[Opus 5.5] A time, as UTC to the minute.」
string clockOf(long at) {
    import core.stdc.time : gmtime, strftime, time_t, tm;
    char[32] b = 0;
    time_t t = cast(time_t) at;
    auto n = strftime(b.ptr, b.length, "%Y-%m-%d %H:%MZ", gmtime(&t));
    return b[0 .. n].idup;
}

// 「[Opus 5.5] What is kept as asked is written beside and renamed into place, so the round that」
// 「[Opus 5.5] reads it never reads half of it. Its time is when it was asked. Asked again for」
// 「[Opus 5.5] what is asked and was put already, it is left as it is (builtHere).」
private void keepAsked(string file, long n) {
    import std.conv : to;
    import std.datetime.systime : SysTime, unixTimeToStdTime;
    import std.file : exists, readText, remove, rename, timeLastModified, write;
    if (n == 0) {
        if (exists(file)) remove(file);
        return;
    }
    try {
        if (exists(file) && readText(file) == n.to!string ~ "\n" && timeLastModified(file) == SysTime(unixTimeToStdTime(0)))
            return;
    } catch (Exception) {
    }
    auto beside = file ~ ".asking";
    write(beside, n.to!string ~ "\n");
    rename(beside, file);
}

// 「[Opus 5.5] A pull request of a project another runs here, or main: kept where it stands.」
private string pullOther(const(char)[] asked, Stood o) {
    import core.atomic : atomicStore;
    import std.file : mkdirRecurse;
    import said : said;
    if (o.path.length == 0) return ("0\nthe machine's pbt names no path for " ~ o.origin ~ " to stand at, so mycelia runs no pull request of it").idup;
    auto n = pullSaid(asked);
    auto toMain = asked == "main";
    if (n == 0 && !toMain) return "0\na pull request is asked by its number, and main by its name";
    import claude : CLAUDE_CODE;
    if (n > 0 && o.origin == CLAUDE_CODE) return "0\nAnthropic offers no builds of a pull request of Claude Code; main asks for what its pbt follows now";
    import herdr : HERDR_CORE;
    if (n > 0 && o.origin == HERDR_CORE) return "0\nherdr-core is put by its releases, and a pull request has none; main asks for its newest now";
    try {
        mkdirRecurse(o.path);
        keepAsked(pullFileAt(o.path), n);
    } catch (Exception e) {
        return ("0\nwhat was asked could not be kept where the project stands: " ~ e.msg).idup;
    }
    import std.conv : to;
    auto which = o.name.length ? o.origin ~ " as " ~ o.name : o.origin;
    // 「[Opus 5.5] main is what its pbt follows, which is not always main.」
    auto what = toMain ? "what its pbt follows again (" ~ o.follows ~ ")" : "pull request " ~ n.to!string;
    said("mycelia: asked to run %.*s of %.*s\n", cast(int) what.length, what.ptr, cast(int) which.length, which.ptr);
    synchronized (held_) {
        askedFor_ ~= o.path;
    }
    atomicStore(now_, true);
    return ("200\n" ~ which ~ " follows " ~ what ~ " on this machine; mycelia runs says what that came to\n").idup;
}

// 「[Opus 5.5] A pull request of mycelia itself, or main: kept beside what runs.」
private string pullSelf(const(char)[] asked) {
    import core.atomic : atomicStore;
    import std.string : strip;
    import serves : ORIGIN;
    import said : said;
    if (held_ is null || place_.length == 0) return "0\nthis mycelia puts nothing, so it runs no pull request";
    // 「[Fable 5.2] Asked on a machine that does not serve mycelia, nothing would come of it: said, not kept.」
    string follows;
    synchronized (held_) {
        if (askedAt_ != 0 && !serves_)
            return ("0\nmycelia puts nothing on this machine, so it runs no pull request: " ~ line_).idup;
        follows = follows_;
    }
    auto pull = pullSaid(asked);
    auto main = asked.strip == "main";
    if (pull == 0 && !main)
        return "0\na pull request is asked by its number, and main by its name";
    try {
        keepAsked(pullFile(), main ? 0 : pull);
    } catch (Exception e) {
        return ("0\nwhat was asked could not be kept beside what runs: " ~ e.msg).idup;
    }
    import std.conv : to;
    auto what = main ? "what its pbt follows again (" ~ follows ~ ")" : "pull request " ~ pull.to!string;
    said("mycelia: asked to run %.*s of %.*s\n", cast(int) what.length, what.ptr, cast(int) ORIGIN.length, ORIGIN.ptr);
    atomicStore(askedSelf_, true);
    atomicStore(now_, true);
    return ("200\n" ~ ORIGIN ~ " follows " ~ what ~ " on this machine; mycelia runs says what that came to\n").idup;
}

// 「[Opus 5.5] For the test of what is asked of puts (puts_deploy_test.d): what a round would hold,」
// 「[Opus 5.5] held without one. Built only into that test.」
version (PutsHeld) {
    void holdAsRound(string place, bool serves, string follows) {
        import core.stdc.time : time;
        if (held_ is null) held_ = new Object;
        synchronized (held_) {
            place_ = place;
            serves_ = serves;
            follows_ = follows;
            askedAt_ = cast(long) time(null);
        }
    }

    void holdOther(string origin, string name, string path, string follows) {
        if (held_ is null) held_ = new Object;
        Stood s;
        s.origin = origin;
        s.name = name;
        s.path = path;
        s.follows = follows;
        synchronized (held_) others_ ~= s;
    }
}

// "and why not have something like dq {node} {project} {PR}"
// 「[Opus 5.5] Whether the first round is over: until it is, what this machine serves is not」
// 「[Opus 5.5] known, and a deploy asked of it would be refused for that alone (deploys.d).」
bool ready() {
    if (held_ is null) return false;
    synchronized (held_) return askedAt_ != 0;
}

// 「[Opus 5.5] The names the pbt gives the services this machine runs of other projects.」
string[] placesNamed() {
    string[] names;
    if (held_ is null) return names;
    synchronized (held_) {
        foreach (o; others_) {
            if (o.name.length == 0) continue;
            bool had;
            foreach (n; names) if (n == o.name) had = true;
            if (!had) names ~= o.name;
        }
    }
    return names;
}

// 「[Opus 5.5] A deploy asked of `place` on this machine, whose own name is `machine`: `place`」
// 「[Opus 5.5] is the name of the project's service here, or the machine's name where the project」
// 「[Opus 5.5] stands here once. A project is named as GitHub names it, whatever its case. What」
// 「[Opus 5.5] the first word of the answer says: 200 and what is done, or 0 and why nothing is.」
string deployNow(const(char)[] asked, const(char)[] origin, const(char)[] place, const(char)[] machine) {
    import serves : ORIGIN;
    import std.uni : sicmp;
    if (held_ is null) return "0\nthis mycelia puts nothing";
    if (sicmp(origin, ORIGIN) == 0) {
        if (place != machine)
            return ("0\nmycelia is asked of this machine by its name, " ~ machine ~ ", not " ~ place).idup;
        return pullSelf(asked);
    }
    Stood[] of;
    synchronized (held_) {
        foreach (o; others_)
            if (sicmp(o.origin, origin) == 0) of ~= o;
    }
    if (of.length == 0)
        return ("0\nthe machine's pbt does not say this machine serves " ~ origin ~ ", so mycelia runs no pull request of it").idup;
    foreach (o; of)
        if (o.name == place) return pullOther(asked, o);
    if (place == machine && of.length == 1) return pullOther(asked, of[0]);
    string[] names;
    foreach (o; of) names ~= o.name.length ? o.name : "a service with no name";
    import std.array : join;
    return ("0\n" ~ origin ~ " runs on this machine as " ~ names.join(", ") ~ ", and none of them is " ~ place).idup;
}
