module hands;

// "yes, i want to reach any agent from anywhere"
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
//
// 「[Opus 5.6] An agent that runs where mycelia finds no session of it, as one behind a wall does.」
// 「[Opus 5.6] MYCELIA_AGENTS names each by its key and, after `=`, the program that hands it what is said to」
// 「[Opus 5.6] it; a space stands between two of them. mycelia listens for it as for a session that runs here」
// 「[Opus 5.6] (carried.d), and holds no key of it.」
//
// 「[Opus 5.6] MYCELIA_AGENTS=did:key:z6Mk…=/the/program did:key:z6Mk…=/another」
//
// 「[Opus 5.6] The program reads one line of JSON: `id`, `detail`, and `until` where the message has a time. It」
// 「[Opus 5.6] ends with 0 when the agent has that id where it reads it, also when it had it already; one it has」
// 「[Opus 5.6] not, and whose time is over, it does not take. What it printed otherwise is why, and laye is」
// 「[Opus 5.6] answered with it. The loop waits for no program: one runs at a time, and a pass reads how it ended.」

import core.time : Duration, MonoTime, seconds;
import std.process : Pid;
import std.stdio : File;

struct Agent {
    string did, program;
}

private enum KEY = "did:key:";

Agent[] agentsOf(string named, out string[] refused) {
    import std.algorithm : startsWith;
    import std.array : split;
    import std.string : indexOf;
    Agent[] all;
    foreach (one; named.split) {
        auto at = one.indexOf('=');
        if (!one.startsWith(KEY) || at <= cast(ptrdiff_t) KEY.length || !one[at + 1 .. $].startsWith("/")) { refused ~= one; continue; }
        all ~= Agent(one[0 .. at], one[at + 1 .. $]);
    }
    return all;
}

private __gshared {
    Agent[] agents_;
    bool read_;
}

// 「[Opus 5.6] The agents named to this mycelia, read from its environment once.」
Agent[] agents() {
    import said : said;
    import std.process : environment;
    if (read_) return agents_;
    read_ = true;
    string[] refused;
    agents_ = agentsOf(environment.get("MYCELIA_AGENTS", ""), refused);
    foreach (one; refused)
        said("mycelia: nothing is handed on for %.*s: MYCELIA_AGENTS names an agent by its did:key, and after = its program by its whole path\n",
            cast(int) one.length, one.ptr);
    foreach (one; agents_)
        said("mycelia: what is said to %.*s is handed on by %.*s\n", cast(int) one.did.length, one.did.ptr,
            cast(int) one.program.length, one.program.ptr);
    return agents_;
}

// 「[Opus 5.6] The program of the agent `did`; null for one that is not named.」
string programOf(string did) {
    foreach (one; agents()) if (one.did == did) return one.program;
    return null;
}

// 「[Opus 5.6] Why the system would not run the file at path; null where it would. std.process leaves the」
// 「[Opus 5.6] child of a start that fails to nobody, and its process number is never handed back: q, which」
// 「[Opus 5.6] keeps no ground, held 454 dead children on 2026-12-25, one more each minute, of the 2293 it may have.」
string unrunnable(string path) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.unistd : access, X_OK;
    import std.string : fromStringz, indexOf, toStringz;
    if (path.indexOf('/') < 0 || access(path.toStringz, X_OK) == 0) return null;
    return "Failed to execute '" ~ path ~ "' (" ~ strerror(errno).fromStringz.idup ~ ")";
}

// 「[Opus 5.6] How long a program is given. laye says after 15 seconds that there is no word (laye-front,」
// 「[Opus 5.6] handed.rs, NO_WORD).」
__gshared Duration lasts = 10.seconds;
// 「[Opus 5.6] laye asks every five seconds for what did not land. Within this time it is answered as it was」
// 「[Opus 5.6] before, and the program is not run.」
__gshared Duration again = 60.seconds;

// 「[Opus 5.6] What became of one message: with its agent, or why not. `asks` is each time it was asked for.」
struct Handed {
    string id, did, why;
    void*[] asks;
}

private struct Waits {
    string program, id, did, line;
    void*[] asks;
}

private struct Not {
    string why;
    MonoTime at;
}

private __gshared {
    // 「[Opus 5.6] The first of these is the one whose program runs, while one does.」
    Waits[] waits_;
    bool runs_;
    Pid pid_;
    File says_;
    MonoTime since_;
    Not[string] not_;
}

// 「[Opus 5.6] Hands `line` to the agent `did` when its turn comes. Asked for again meanwhile, it waits once.」
void take(string program, string id, string did, string line, void* ask) {
    foreach (ref one; waits_) if (one.id == id && one.did == did) { one.asks ~= ask; return; }
    waits_ ~= Waits(program, id.idup, did.idup, line, [ask]);
}

// 「[Opus 5.6] Once a pass: what was handed on since the last, and what was not.」
Handed[] step() {
    Handed[] done;
    while (waits_.length) {
        auto one = waits_[0];
        string why;
        if (runs_) {
            if (!ended(one, why)) return done;
            runs_ = false;
        } else {
            auto not = one.id in not_;
            if (not !is null && MonoTime.currTime - not.at < again) why = not.why;
            else {
                not_.remove(one.id);
                why = begins(one);
                if (why.length == 0) return done;
            }
        }
        if (why.length && one.id !in not_) {
            if (not_.length >= 1024) not_.clear();
            not_[one.id] = Not(why, MonoTime.currTime);
        }
        done ~= Handed(one.id, one.did, why, one.asks);
        waits_ = waits_[1 .. $];
    }
    return done;
}

// 「[Opus 5.6] What the program prints goes to a file and not to a pipe: a child it leaves behind would hold」
// 「[Opus 5.6] a pipe open, and the loop with it.」
private string begins(ref const Waits one) {
    import std.process : Config, spawnProcess;
    if (auto why = unrunnable(one.program)) return why;
    try {
        auto told = File.tmpfile();
        told.writeln(one.line);
        told.flush();
        told.rewind();
        says_ = File.tmpfile();
        pid_ = spawnProcess([one.program], told, says_, says_, null, Config.retainStdout | Config.retainStderr);
    } catch (Exception e) {
        return one.program ~ " was not run: " ~ e.msg;
    }
    since_ = MonoTime.currTime;
    runs_ = true;
    return null;
}

private bool ended(ref const Waits one, out string why) {
    import std.conv : to;
    import std.process : kill, tryWait, wait;
    import std.string : strip;
    try {
        auto how = tryWait(pid_);
        if (!how.terminated) {
            if (MonoTime.currTime - since_ < lasts) return false;
            import core.sys.posix.signal : SIGKILL;
            kill(pid_, SIGKILL);
            wait(pid_);
            why = one.program ~ " did not hand it on within " ~ lasts.total!"seconds".to!string ~ " seconds";
            return true;
        }
        if (how.status == 0) return true;
        says_.rewind();
        char[] text;
        foreach (chunk; says_.byChunk(4096)) text ~= cast(char[]) chunk;
        why = text.strip.idup;
        if (why.length == 0) why = one.program ~ " ended with " ~ how.status.to!string ~ " and did not say why";
    } catch (Exception e) {
        why = "how " ~ one.program ~ " ended was not read: " ~ e.msg;
    }
    return true;
}
