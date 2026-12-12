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

string headUrl(const Where where, const(char)[] origin) {
    return (where.builds ~ "/" ~ origin ~ "/releases/download/" ~ BUILT ~ "/" ~ HEAD).idup;
}

string buildUrl(const Where where, const(char)[] origin, const(char)[] commit) {
    return (where.builds ~ "/" ~ origin ~ "/releases/download/" ~ BUILT ~ "/" ~ buildOf(origin, commit)).idup;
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
}

struct Outcome {
    Came came;
    // 「[Fable 5.2] The newest commit of main GitHub built, where it said one.」
    string head;
    // 「[Fable 5.2] The far end's or the system's own words, where there are any.」
    string why;
}

// 「[Fable 5.2] One asking for `origin`, of which `runs` is the commit that runs now (empty or」
// 「[Fable 5.2] anything else where none is known), at the file `place`. The build is written」
// 「[Fable 5.2] beside `place` and renamed onto it, never written over it: what runs from it」
// 「[Fable 5.2] keeps running until it is started again.」
Outcome putHead(const Where where, const(char)[] origin, const(char)[] runs, string place) {
    import http : httpGetToFile;
    import std.file : exists, remove, rename, setAttributes;
    import std.conv : octal, to;
    import std.string : toStringz, strip;

    Outcome o;
    char[256] answer = 0;
    auto headFile = place ~ ".head";
    auto asked = httpGetToFile(headUrl(where, origin), null, headFile.toStringz, 20, where.protocols, true);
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

    auto next = place ~ ".next";
    void drop() {
        try {
            if (exists(next)) remove(next);
        } catch (Exception) {
        }
    }
    auto got = httpGetToFile(buildUrl(where, origin, o.head), null, next.toStringz, 120, where.protocols, true);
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
string lineOf(const(char)[] origin, const(char)[] runs, const Outcome o) {
    auto was = runs.length ? runs : "what no commit is known of";
    final switch (o.came) {
        case Came.unasked:
            return (origin ~ ": GitHub did not say the newest commit of main it built (" ~ o.why ~ "); what runs stays").idup;
        case Came.same:
            return (origin ~ ": what runs is the newest commit of main GitHub built, " ~ o.head).idup;
        case Came.unbuilt:
            return (origin ~ ": GitHub holds no " ~ buildOf(origin, o.head) ~ " on " ~ BUILT ~ " (" ~ o.why
                ~ "); what runs stays").idup;
        case Came.unwritten:
            return (origin ~ ": " ~ (o.head.length ? "the build of " ~ o.head : "what GitHub says") ~
                " could not be written beside what runs (" ~ o.why ~ "); what runs stays").idup;
        case Came.refused:
            return (origin ~ ": what was fetched for " ~ o.head ~ " says it is: " ~ (o.why.length ? o.why : "nothing")
                ~ "; it is not put, and what runs stays").idup;
        case Came.put:
            return (origin ~ ": " ~ o.head ~ " put in place of " ~ was ~ ", from " ~ BUILT ~ ": " ~ o.why).idup;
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

// "like, mycelia woul define itself in pbt right?"
// "but i dont want pinning, i just want it to always have the latest Mycelia, and this should be true for everything, including R, Q, T"
// 「[Fable 5.2] The running mycelia does this for itself: where the machine's pbt says the」
// 「[Fable 5.2] machine serves it, it asks every EVERY, in a thread of its own, so the loop that」
// 「[Fable 5.2] answers ag waits for nothing. What it puts stands where it was started from, and」
// 「[Fable 5.2] it starts again as that. Where the pbt does not say so it asks GitHub nothing.」
enum EVERY = 10 * 60;

// 「[Fable 5.2] What `runs` answers on mycelia's socket: "200", then what runs here as mycelia」
// 「[Fable 5.2] put it or was started: the project, its commit, since when, as which process and」
// 「[Fable 5.2] from which file; then what the last asking came to and when; then every other」
// 「[Fable 5.2] project the machine serves, which mycelia does not put.」
string runsOf(const(char)[] origin, const(char)[] commit, long since, long pid, const(char)[] place,
              long askedAt, const(char)[] line, const(string)[] others) {
    import std.conv : to;
    auto s = "200\nruns " ~ origin ~ " " ~ commit ~ " since " ~ since.to!string ~ " pid " ~ pid.to!string
        ~ " from " ~ place ~ "\n";
    s ~= askedAt == 0 ? "asked 0 nothing was asked yet\n" : "asked " ~ askedAt.to!string ~ " " ~ line ~ "\n";
    foreach (other; others) s ~= "serves " ~ other ~ " and mycelia does not put it\n";
    return s.idup;
}

private __gshared {
    string place_;
    char** argv_;
    long startedAt_;
    string line_;
    long askedAt_;
    string[] others_;
    Object held_;
}
private shared bool again_;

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
        Thread.sleep(EVERY.seconds);
    }
}

private void round() {
    import core.atomic : atomicStore;
    import core.stdc.time : time;
    import released : RELEASED;
    import sacred_error : SacredError;
    import serves : Followed, ORIGIN, pbtFolder, Served, servedIn;
    import std.string : fromStringz;
    import said : said;

    string line;
    string[] others;
    auto dir = pbtFolder();
    Followed f;
    Served all;
    SacredError why;
    scope (exit) why.release();
    if (dir is null) {
        line = "the machine's pbt is not found: there is no HOME, and MYCELIA_PBT names none; mycelia puts nothing";
    } else if (!servedIn(dir, f, all, why)) {
        line = (why.title ~ ": " ~ why.why ~ (why.raw.length ? ": " ~ why.raw : "") ~ "; mycelia puts nothing").idup;
    } else {
        foreach (i; 0 .. all.count)
            if (all.origin(i) != ORIGIN) others ~= all.origin(i).idup;
        if (!f.serves) {
            line = (ORIGIN ~ ": the machine's pbt (" ~ dir.fromStringz
                ~ ") does not say this machine serves it; mycelia asks GitHub nothing and stays as it was started").idup;
        } else {
            import std.process : environment;
            auto o = putHead(whereNamed(environment.get("MYCELIA_BUILDS", "")), ORIGIN, RELEASED, place_);
            line = lineOf(ORIGIN, RELEASED, o);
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
    }
    if (changed) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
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
    synchronized (held_) {
        return runsOf(ORIGIN, RELEASED, startedAt_, getpid(), place_, askedAt_, line_, others_);
    }
}
