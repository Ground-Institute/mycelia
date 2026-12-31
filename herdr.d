module herdr;

// "herdr-core is something that has been getting worked on and is something i want Mycelia to deploy on every machine as well"
// "fork it, we will be maintaining our own"
// 「[Opus 5.6] herdr-core, put on this machine as Claude Code is (claude.d), from the releases of our own: GitHub says」
// 「[Opus 5.6] which release is the newest, and its SHA256SUMS names an archive for each platform. The tree stands by」
// 「[Opus 5.6] its version, at <path>/<version>/, with the link <path>/current on it:」
// 「[Opus 5.6]   project { origin: "teranos/herdr-core"」
// 「[Opus 5.6]     service L { path: "/srv/herdr-core" follows: ["latest"] } }」
//
// 「[Opus 5.6] Terminals live in a core that serves, people's and agents': none is asked to end for a newer version,」
// 「[Opus 5.6] and a version one still runs from is kept.」

import claude : isVersion, sha256Of;
import puts : ARCH, Came, OS, Outcome, Where;

enum HERDR_CORE = "teranos/herdr-core";

// 「[Opus 5.6] The archive for this machine: herdr-core-linux-x86_64.tar.gz, herdr-core-macos-aarch64.tar.gz.」
enum ARCHIVE = "herdr-core-" ~ OS ~ "-" ~ ARCH ~ ".tar.gz";

string coresAt(const Where where) {
    return where.builds ~ "/" ~ HERDR_CORE ~ "/releases";
}

// 「[Opus 5.6] One asking for herdr-core, which stands at `path`. The head is its version, and `why` of a put the」
// 「[Opus 5.6] version that stood before.」
Outcome putHerdr(const Where where, string path, string stolen = null) {
    import http : httpGetToFile, httpLandsAt;
    import stands : commitUnder, linkTo, rootOf, runningUnder, standing;
    import std.algorithm : canFind, startsWith;
    import std.conv : to;
    import std.file : dirEntries, exists, isDir, mkdirRecurse, readText, remove, rename, rmdirRecurse, SpanMode, write;
    import std.path : baseName, buildPath;
    import std.string : lineSplitter, split, toStringz;
    import tree : unpack;

    Outcome o;
    Outcome came(Came what, string why) {
        o.came = what;
        o.why = why;
        return o;
    }
    try {
        mkdirRecurse(path);
    } catch (Exception e) {
        return came(Came.unwritten, e.msg);
    }
    auto releases = coresAt(where);
    auto scratch = buildPath(path, ".asked"), next = buildPath(path, ".next");
    void drop() {
        try {
            if (exists(scratch)) remove(scratch);
            if (exists(next)) rmdirRecurse(next);
        } catch (Exception) {
        }
    }
    drop();
    scope (exit) drop();
    // 「[Opus 5.6] Null where the answer is in the scratch file, else why it is not.」
    string got(string url, int seconds, out bool unwritten) {
        auto r = httpGetToFile(url, null, scratch.toStringz, seconds, where.protocols, true);
        unwritten = r.code == -1;
        if (r.code != 0) return url ~ ": " ~ r.why().idup;
        return r.status == 200 || r.status == 0 ? null : url ~ ": status " ~ r.status.to!string;
    }
    bool unwritten;
    string url, sha;
    try {
        string at;
        auto r = httpLandsAt(releases ~ "/latest", 20, where.protocols, at);
        if (r.code != 0) return came(Came.unasked, releases ~ "/latest: " ~ r.why().idup);
        if (r.status != 200) return came(Came.unasked, releases ~ "/latest: status " ~ r.status.to!string);
        auto tagged = releases ~ "/tag/v";
        if (!at.startsWith(tagged)) return came(Came.unasked, "its newest release is said to be at " ~ at);
        auto newest = at[tagged.length .. $];
        if (!isVersion(newest) || !newest.canFind('.')) return came(Came.unasked, at ~ " names no version");
        o.head = newest;
        auto release = releases ~ "/download/v" ~ newest;
        auto why = got(release ~ "/SHA256SUMS", 20, unwritten);
        if (why !is null) return came(unwritten ? Came.unwritten : Came.unbuilt, why);
        foreach (line; readText(scratch).lineSplitter) {
            auto said = line.split;
            if (said.length == 2 && said[1] == ARCHIVE) sha = said[0];
        }
        if (sha.length == 0) return came(Came.unbuilt, "its SHA256SUMS names no " ~ ARCHIVE);
        url = release ~ "/" ~ ARCHIVE;
    } catch (Exception e) {
        return came(Came.unasked, "what " ~ releases ~ " says was not read: " ~ e.msg);
    }

    auto stood = standing(path);
    if (o.head == stood) return came(Came.same, null);
    // "If steal is occurring, Mycelia prefers not to deploy."
    if (stolen.length && stood.length) return came(Came.held, stolen);
    try {
        auto why = got(url, 600, unwritten);
        if (why !is null) return came(unwritten ? Came.unwritten : Came.unbuilt, why);
        auto has = sha256Of(scratch);
        if (has != sha) return came(Came.refused, "its sha256 is " ~ has ~ ", and its release says " ~ sha);
        why = unpack(scratch, next);
        if (why !is null) return came(Came.refused, why);
        if (!exists(buildPath(next, "herdr-core"))) return came(Came.refused, "it holds no herdr-core");
        write(buildPath(next, "version"), o.head ~ "\n");
        auto tree = buildPath(path, o.head);
        if (exists(tree)) rmdirRecurse(tree);
        rename(next, tree);
        linkTo(path, o.head);
    } catch (Exception e) {
        return came(Came.unwritten, e.msg);
    }
    // 「[Opus 5.6] Kept: the one that stands, the one before, and any a core runs from.」
    try {
        string[] kept = [o.head, stood];
        auto root = rootOf(path);
        foreach (r; runningUnder(path)) kept ~= commitUnder(root, r.exe).idup;
        string[] old;
        foreach (e; dirEntries(path, SpanMode.shallow)) {
            auto name = baseName(e.name);
            if (isVersion(name) && !kept.canFind(name) && e.isDir) old ~= e.name;
        }
        foreach (dir; old) rmdirRecurse(dir);
    } catch (Exception) {
    }
    return came(Came.put, stood);
}

// 「[Opus 5.6] The line mycelia's log and `mycelia runs` get for what one asking came to.」
string herdrLine(string path, const Outcome o) {
    string line;
    final switch (o.came) {
        case Came.unasked:
            line = "its newest was not said (" ~ o.why ~ "); what stands stays";
            break;
        case Came.same:
            line = "what stands at " ~ path ~ " is the newest, " ~ o.head;
            break;
        case Came.unbuilt:
            line = o.head ~ " has no " ~ ARCHIVE ~ " (" ~ o.why ~ "); what stands stays";
            break;
        case Came.unwritten:
            line = o.head ~ " could not be written at " ~ path ~ " (" ~ o.why ~ "); what stands stays";
            break;
        case Came.refused:
            line = "what was fetched for " ~ o.head ~ " is not put: " ~ o.why ~ "; what stands stays";
            break;
        case Came.put:
            line = o.head ~ " stands at " ~ path ~ " in place of " ~ (o.why.length ? o.why : "nothing")
                ~ "; a core that runs from the one before runs on";
            break;
        case Came.held:
        case Came.unstayed:
        case Came.waits:
            line = o.head ~ " is not put yet: " ~ o.why ~ "; what stands stays";
            break;
    }
    return HERDR_CORE ~ ": " ~ line;
}
