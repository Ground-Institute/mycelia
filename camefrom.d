module camefrom;

// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
//
// 「[Fable 5.2] The sessions a session came from, the nearest first, each as ground kept it under」
// 「[Fable 5.2] ~/.qntx/sessions: `from` names the one before, `key` is who it is, `name` what it」
// 「[Fable 5.2] holds. ground keeps `from` at a session's first start (Ground-Code lineage.d).」

import sacred_error : SacredError;
import zbuf : ZBuf;

// 「[Fable 5.2] How far up is gone: a `from` that came round to itself ends here.」
enum FAR = 16;

private const(char)[] lineOf(const(char)[] home, const(char)[] session, const(char)[] file, char[] buf) {
    import core.stdc.stdio : fopen, fread, fclose;
    ZBuf at;
    pathInto(at, home, session, file);
    auto f = fopen(at.ptr(), "rb");
    if (f is null) return null;
    scope (exit) fclose(f);
    auto got = fread(buf.ptr, 1, buf.length, f);
    size_t n = 0;
    while (n < got && buf[n] != '\n') n++;
    return buf[0 .. n];
}

private void pathInto(ref ZBuf at, const(char)[] home, const(char)[] session, const(char)[] file) {
    at.reset();
    at.put(home);
    at.put("/.qntx/sessions/");
    at.put(session);
    at.put("/");
    at.put(file);
}

private bool anId(const(char)[] id) {
    if (id.length == 0 || id.length > 64) return false;
    foreach (c; id)
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || c == '-')) return false;
    return true;
}

// 「[Fable 5.2] `did=name ` for each, on one line: a name holds no space, and one without says none.」
void cameFromInto(ref ZBuf out_, const(char)[] home, const(char)[] session) {
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    char[64][FAR + 1] seen = void;
    size_t[FAR + 1] lens;
    if (!anId(session)) return;
    seen[0][0 .. session.length] = session[];
    lens[0] = session.length;
    foreach (n; 1 .. FAR + 1) {
        char[65] buf = void;
        auto from = lineOf(home, seen[n - 1][0 .. lens[n - 1]], "from", buf[]);
        if (!anId(from)) return;
        foreach (i; 0 .. n) if (seen[i][0 .. lens[i]] == from) return;
        seen[n][0 .. from.length] = from[];
        lens[n] = from.length;
        ZBuf at;
        pathInto(at, home, from, "key");
        SacredError why;
        scope (exit) why.release();
        // 「[Fable 5.2] One whose key is gone is nobody a message waits for; what it came from may be.」
        auto key = keptKey(at.ptr(), why);
        if (!key.held) continue;
        ZBuf did;
        putDID(did, key.public_);
        out_.put(did.slice());
        out_.put("=");
        char[256] nameBuf = void;
        foreach (c; lineOf(home, from, "name", nameBuf[])) if (c > ' ') { char[1] one = [c]; out_.put(one[]); }
        out_.put(" ");
    }
}

// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
// 「[Fable 5.2] The session on this machine whose key is `did`, into dest: its length, 0 when none is.」
// 「[Fable 5.2] A fork has a key from its start and a name only when it is given one.」
size_t sessionOf(const(char)[] home, const(char)[] did, char[] dest) {
    string unread;
    return sessionOf(home, did, dest, unread);
}

// 「[Opus 5.6] `unread` is what could not be read on the way to finding none, and is empty when all was.」
size_t sessionOf(const(char)[] home, const(char)[] did, char[] dest, out string unread) {
    import core.stdc.errno : ENOENT, errno;
    import core.stdc.string : strerror;
    import std.string : fromStringz;
    import core.sys.posix.dirent : opendir, readdir, closedir;
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    if (did.length == 0) return 0;
    ZBuf dir;
    dir.put(home);
    dir.put("/.qntx/sessions");
    auto open = opendir(dir.ptr());
    if (open is null) {
        if (errno != ENOENT) unread = dir.slice().idup ~ ": " ~ strerror(errno).fromStringz.idup;
        return 0;
    }
    scope (exit) closedir(open);
    for (auto entry = readdir(open); entry !is null; entry = readdir(open)) {
        size_t n = 0;
        while (n < entry.d_name.length && entry.d_name[n] != 0) n++;
        auto id = entry.d_name[0 .. n];
        if (!anId(id) || id.length > dest.length) continue;
        ZBuf at, its;
        pathInto(at, home, id, "key");
        SacredError why;
        scope (exit) why.release();
        auto key = keptKey(at.ptr(), why);
        if (!key.held) { notRead(unread, at, why); continue; }
        putDID(its, key.public_);
        if (its.slice() != did) continue;
        dest[0 .. n] = id[];
        unread = null;
        return n;
    }
    return 0;
}

// 「[Opus 5.6] A key that is there and does not read, said once with why. A session that has none is nobody」
// 「[Opus 5.6] anything is asked of.」
private void notRead(ref string unread, ref ZBuf at, ref const SacredError why) {
    import signed : putError;
    import std.file : exists;
    if (unread.length || !at.slice().exists) return;
    ZBuf said;
    putError(said, why);
    unread = said.slice().idup;
}

// "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
// 「[Fable 5.2] Whether a session runs on this machine.」
bool runs(const(char)[] home, const(char)[] session) {
    string unread;
    return runs(home, session, unread);
}

// 「[Opus 5.6] `unread` is why that is not known, and is empty when it is.」
bool runs(const(char)[] home, const(char)[] session, out string unread) {
    foreach (id; runningIds(home, unread)) if (id == session) { unread = null; return true; }
    return false;
}

// 「[Opus 5.6] Whether any session runs on this machine: ag and ground read what is collected in one.」
bool anyRuns(const(char)[] home) {
    string unread;
    return runningIds(home, unread).length > 0;
}

// 「[Fable 5.2] The sessions that run on this machine, by the key each has.」
string[] runningHere(const(char)[] home) {
    string unread;
    return runningHere(home, unread);
}

// 「[Opus 5.6] `unread` is what could not be read of them: who that is, is not among them.」
string[] runningHere(const(char)[] home, out string unread) {
    auto ids = runningIds(home, unread);
    return keysOf(home, ids, unread);
}

// 「[Opus 5.6] The key each of these sessions has on this machine. `unread` is kept where it says something.」
string[] keysOf(const(char)[] home, const(string)[] ids, ref string unread) {
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    string[] dids;
    foreach (id; ids) {
        if (!anId(id)) continue;
        ZBuf at, did;
        pathInto(at, home, id, "key");
        SacredError why;
        scope (exit) why.release();
        auto key = keptKey(at.ptr(), why);
        if (!key.held) { notRead(unread, at, why); continue; }
        putDID(did, key.public_);
        dids ~= did.slice().idup;
    }
    return dids;
}

// 「[Fable 5.2] Claude Code keeps a file for each session that runs under ~/.claude/sessions, and its」
// 「[Fable 5.2] pid answers (ground reads the same, lineage.d).」
private string[] runningIds(const(char)[] home, out string unread) {
    import core.stdc.errno : errno, EPERM;
    import core.sys.posix.signal : kill;
    import std.file : dirEntries, exists, readText, SpanMode;
    import std.json : JSONType, parseJSON;
    string[] ids;
    auto under = home.idup ~ "/.claude/sessions";
    try {
        if (!under.exists) return null;
        foreach (string file; dirEntries(under, SpanMode.shallow)) {
            if (file.length < 5 || file[$ - 5 .. $] != ".json") continue;
            try {
                auto said = parseJSON(readText(file));
                auto id = "sessionId" in said;
                auto pid = "pid" in said;
                if (id is null || pid is null || id.type != JSONType.string || pid.type != JSONType.integer) {
                    if (unread.length == 0) unread = file ~ " does not name a session and its process";
                    continue;
                }
                if (kill(cast(int) pid.integer, 0) == 0 || errno == EPERM) ids ~= id.str;
            } catch (Exception e) {
                // 「[Fable 5.2] Ended, or written to, as it was read: the next pass reads it again.」
                // 「[Opus 5.6] One that ended took its file along. Of one that stands it is said.」
                if (unread.length == 0 && file.exists) unread = file ~ " does not read: " ~ e.msg;
                continue;
            }
        }
    } catch (Exception e) {
        if (unread.length == 0) unread = under ~ " does not read: " ~ e.msg;
    }
    return ids;
}

// "i released it, nothing happened"
// 「[Fable 5.2] How much of a transcript's end is read for what it ends with.」
private enum ENDS = 1 << 18;

// 「[Fable 5.2] The session that went on from this one, nearest first to last: Claude Code writes」
// 「[Fable 5.2] `continued-in` in the transcript of the one it left. One spoken in since did not end.」
// 「[Fable 5.2] Null when it went on in none.」
string wentOnIn(const(char)[] home, const(char)[] session) {
    string last;
    auto now = session.idup;
    foreach (n; 0 .. FAR) {
        auto next = nextOf(home, now);
        if (next.length == 0 || next == session) return last;
        last = next;
        now = next;
    }
    return last;
}

private string nextOf(const(char)[] home, string session) {
    import std.algorithm : canFind, min;
    import std.file : dirEntries, exists, SpanMode;
    import std.json : JSONType, parseJSON;
    import std.path : buildPath;
    import std.stdio : File;
    import std.string : splitLines;
    if (!anId(session)) return null;
    auto projects = buildPath(home.idup, ".claude/projects");
    try {
        if (!projects.exists) return null;
        foreach (string project; dirEntries(projects, SpanMode.shallow)) {
            auto at = buildPath(project, session ~ ".jsonl");
            if (!at.exists) continue;
            auto file = File(at, "rb");
            auto whole = file.size;
            auto from = whole - min(whole, cast(ulong) ENDS);
            file.seek(from);
            auto tail = cast(string) file.rawRead(new char[cast(size_t)(whole - from)]).idup;
            auto lines = tail.splitLines;
            if (from > 0 && lines.length > 0) lines = lines[1 .. $];
            foreach_reverse (line; lines) {
                if (!line.canFind(`"continued-in"`) && !line.canFind(`"user"`) && !line.canFind(`"assistant"`)) continue;
                try {
                    auto said = parseJSON(line);
                    auto type = "type" in said;
                    if (type is null || type.type != JSONType.string) continue;
                    if (type.str == "user" || type.str == "assistant") return null;
                    if (type.str != "continued-in") continue;
                    auto next = "continuedInSessionId" in said;
                    if (next is null || next.type != JSONType.string || !anId(next.str)) return null;
                    return next.str;
                } catch (Exception cut) {
                    // 「[Fable 5.2] Written to as it was read, or no entry: the one before it says.」
                    continue;
                }
            }
            return null;
        }
    } catch (Exception unread) return null;
    return null;
}

// "i guess i want an earlier fork, which has now become leading, to also be potential receipient when it gets a name"
// 「[Fable 5.2] A press that releases what waits for a session that went on in another goes into that」
// 「[Fable 5.2] one: the name is still held by the one that was left, and nobody reads there. The path」
// 「[Fable 5.2] and body to press instead; as they were for any other press.」
void whereItGoes(const(char)[] home, ref const(char)[] path, ref const(char)[] body_) {
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    import std.json : JSONType, JSONValue, parseJSON;
    if (path != "/api/collected/release") return;
    try {
        auto asked = parseJSON(body_);
        if (asked.type != JSONType.object) return;
        auto to = "to" in asked;
        if (to is null || to.type != JSONType.string || "into" in asked) return;
        char[128] held = void;
        auto n = sessionOf(home, to.str, held[]);
        if (n == 0) return;
        auto on = wentOnIn(home, held[0 .. n]);
        if (on.length == 0) return;
        ZBuf at, did;
        pathInto(at, home, on, "key");
        SacredError why;
        scope (exit) why.release();
        auto key = keptKey(at.ptr(), why);
        if (!key.held) return;
        putDID(did, key.public_);
        asked["into"] = JSONValue(did.slice().idup);
        body_ = asked.toString();
        path = "/api/collected/into";
    } catch (Exception unread) return;
}
