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

// 「[Fable 5.2] The release a project's builds of main are on, a file for each commit」
// 「[Fable 5.2] (.github/workflows/release.yml, stack).」
enum BUILT = "built-main";

// 「[Fable 5.2] Where commits and builds are asked: GitHub. A test names a folder laid out as it.」
struct Where {
    string api = "https://api.github.com";
    string web = "https://github.com";
    string protocols = "https,http";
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
    return (where.api ~ "/repos/" ~ origin ~ "/git/ref/heads/main").idup;
}

string buildUrl(const Where where, const(char)[] origin, const(char)[] commit) {
    return (where.web ~ "/" ~ origin ~ "/releases/download/" ~ BUILT ~ "/" ~ buildOf(origin, commit)).idup;
}

// 「[Fable 5.2] The commit in GitHub's answer for a ref: its object's sha. Empty where the」
// 「[Fable 5.2] answer holds none.」
string commitSaid(const(char)[] answer) {
    import std.json : parseJSON, JSONType;
    try {
        auto j = parseJSON(answer);
        if (j.type != JSONType.object) return null;
        auto o = "object" in j;
        if (o is null || o.type != JSONType.object) return null;
        auto sha = "sha" in *o;
        if (sha is null || sha.type != JSONType.string || !isCommit(sha.str)) return null;
        return sha.str;
    } catch (Exception) {
        return null;
    }
}

// 「[Fable 5.2] Whether what a build said of its version is this commit of this project:」
// 「[Fable 5.2] "mycelia <commit> (x86_64-linux, static)".」
bool saysCommit(const(char)[] said, const(char)[] origin, const(char)[] commit) {
    auto want = nameOf(origin) ~ " " ~ commit ~ " ";
    return isCommit(commit) && said.length >= want.length && said[0 .. want.length] == want;
}

// 「[Fable 5.2] What one asking came to.」
enum Came {
    // 「[Fable 5.2] GitHub did not say main's head.」
    unasked,
    // 「[Fable 5.2] What runs is main's head.」
    same,
    // 「[Fable 5.2] GitHub holds no build of main's head for this machine, or not yet.」
    unbuilt,
    // 「[Fable 5.2] The build could not be written beside what runs.」
    unwritten,
    // 「[Fable 5.2] What was fetched does not say the commit it was fetched for.」
    refused,
    // 「[Fable 5.2] The build of main's head stands where what ran stood.」
    put,
}

struct Outcome {
    Came came;
    // 「[Fable 5.2] main's head, where GitHub said it.」
    string head;
    // 「[Fable 5.2] The far end's or the system's own words, where there are any.」
    string why;
}

// 「[Fable 5.2] One asking for `origin`, of which `runs` is the commit that runs now (empty or」
// 「[Fable 5.2] anything else where none is known), at the file `place`. The build is written」
// 「[Fable 5.2] beside `place` and renamed onto it, never written over it: what runs from it」
// 「[Fable 5.2] keeps running until it is started again.」
Outcome putHead(const Where where, const(char)[] origin, const(char)[] runs, string place) {
    import http : httpFetch, httpGetToFile;
    import std.file : exists, remove, rename, setAttributes;
    import std.conv : octal, to;
    import std.string : toStringz, strip;

    Outcome o;
    static char[16 * 1024] answer;
    auto asked = httpFetch(headUrl(where, origin), null, answer[], 20, where.protocols);
    if (asked.code != 0 || asked.overran || (asked.status != 200 && asked.status != 0)) {
        o.came = Came.unasked;
        o.why = asked.code != 0 ? asked.why().idup : "status " ~ asked.status.to!string;
        return o;
    }
    o.head = commitSaid(answer[0 .. asked.len]);
    if (o.head is null) {
        o.came = Came.unasked;
        o.why = "its answer names no commit";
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
            return (origin ~ ": GitHub did not say main's head (" ~ o.why ~ "); what runs stays").idup;
        case Came.same:
            return (origin ~ ": what runs is main's head, " ~ o.head).idup;
        case Came.unbuilt:
            return (origin ~ ": GitHub holds no " ~ buildOf(origin, o.head) ~ " on " ~ BUILT ~ " (" ~ o.why
                ~ "); what runs stays").idup;
        case Came.unwritten:
            return (origin ~ ": the build of " ~ o.head ~ " could not be written beside what runs (" ~ o.why
                ~ "); what runs stays").idup;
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
