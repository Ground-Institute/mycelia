module claude;

// "if anything Claude needs to be managed by Mycelia"
// "but i dont want pinning, i just want it to always have the latest"
// 「[Opus 5.6] Claude Code, put on this machine as every other project is: by its commit, at <path>/<commit>/, with the」
// 「[Opus 5.6] link <path>/current on the one that stands. Anthropic offers no built-<branch> on GitHub: it serves a」
// 「[Opus 5.6] file `latest`, and one `stable`, that name a version, and for each version a manifest.json with its」
// 「[Opus 5.6] commit and the sha256 of each platform's binary. The pbt names the file to follow where it names a」
// 「[Opus 5.6] branch for another project:」
// 「[Opus 5.6]   project { origin: "anthropics/claude-code"」
// 「[Opus 5.6]     service T { path: "/var/lib/claude-code" follows: ["latest"] } }」
// 「[Opus 5.6]   <path>/current/bin/claude   the binary, as Anthropic signed and served it」
// 「[Opus 5.6]   <path>/current/version      its version」
//
// 「[Opus 5.6] What runs from it is a session, a person's or an agent's work, and no service: nothing is asked to end」
// 「[Opus 5.6] for a newer version, and a version a session still runs from is kept.」

import puts : ARCH, Came, isCommit, OS, Outcome, Where;

enum CLAUDE_CODE = "anthropics/claude-code";
enum LATEST = "latest";

// 「[Opus 5.6] This machine as Anthropic names it: linux-x64, darwin-arm64.」
enum PLATFORM = (OS == "macos" ? "darwin" : "linux") ~ "-" ~ (ARCH == "aarch64" ? "arm64" : "x64");

// 「[Opus 5.6] What one asking came to, and the version asked for, where one was said.」
struct ClaudeOutcome {
    Outcome o;
    alias o this;
    string version_;
}

// 「[Opus 5.6] Where the releases are asked: Anthropic's own place, or beside the builds MYCELIA_BUILDS names.」
string releasesAt(const Where where) {
    return where.builds == Where.init.builds ? "https://downloads.claude.ai/claude-code-releases"
        : where.builds ~ "/claude-code-releases";
}

// 「[Opus 5.6] A version as Anthropic says one, 2.1.358: it begins with a digit and becomes a part of an address,」
// 「[Opus 5.6] so nothing but letters, digits, dots and dashes is one.」
bool isVersion(const(char)[] s) {
    if (s.length == 0 || s.length > 64 || s[0] < '0' || s[0] > '9') return false;
    foreach (c; s)
        if (!(c >= '0' && c <= '9') && !(c >= 'a' && c <= 'z') && c != '.' && c != '-') return false;
    return true;
}

// 「[Opus 5.6] The file followed: what the pbt says, and `latest` where it says none.」
string channelOf(const(string)[] follows) {
    return follows.length == 0 || follows[0] == "main" ? LATEST : follows[0];
}

// 「[Opus 5.6] One asking for Claude Code, which stands at `path`. `why` of a put is the commit that stood before.」
ClaudeOutcome putClaude(const Where where, string path, const(char)[] channel, string stolen = null) {
    import http : httpGetToFile;
    import stands : COMMIT, linkTo, runningUnder, commitUnder, rootOf, standing;
    import std.algorithm : canFind;
    import std.conv : octal, to;
    import std.file : dirEntries, exists, isDir, mkdirRecurse, readText, remove, rename, rmdirRecurse, setAttributes, SpanMode, write;
    import std.json : JSONType, parseJSON;
    import std.path : baseName, buildPath;
    import std.string : strip, toStringz;

    ClaudeOutcome c;
    ClaudeOutcome came(Came what, string why) {
        c.came = what;
        c.why = why;
        return c;
    }
    try {
        mkdirRecurse(path);
    } catch (Exception e) {
        return came(Came.unwritten, e.msg);
    }
    auto releases = releasesAt(where);
    auto scratch = buildPath(path, ".asked");
    void dropAsked() {
        try {
            if (exists(scratch)) remove(scratch);
        } catch (Exception) {
        }
    }
    scope (exit) dropAsked();
    // 「[Opus 5.6] Null where the answer is in `file`, else why it is not.」
    string got(string url, string file, int seconds, out bool unwritten) {
        auto r = httpGetToFile(url, null, file.toStringz, seconds, where.protocols, true);
        unwritten = r.code == -1;
        if (r.code != 0) return url ~ ": " ~ r.why().idup;
        return r.status == 200 || r.status == 0 ? null : url ~ ": status " ~ r.status.to!string;
    }
    bool unwritten;
    string commit, sha;
    try {
        auto why = got(releases ~ "/" ~ channel.idup, scratch, 20, unwritten);
        if (why !is null) return came(unwritten ? Came.unwritten : Came.unasked, why);
        auto said = readText(scratch).strip;
        if (!isVersion(said)) return came(Came.unasked, releases ~ "/" ~ channel.idup ~ " names no version");
        c.version_ = said;
        why = got(releases ~ "/" ~ said ~ "/manifest.json", scratch, 20, unwritten);
        if (why !is null) return came(unwritten ? Came.unwritten : Came.unasked, why);
        auto manifest = parseJSON(readText(scratch));
        commit = manifest["commit"].str;
        if (!isCommit(commit)) return came(Came.unasked, "the manifest of " ~ said ~ " names no commit");
        c.head = commit;
        auto ours = PLATFORM in manifest["platforms"];
        if (ours is null) return came(Came.unbuilt, "its manifest names no " ~ PLATFORM);
        sha = (*ours)["checksum"].str;
    } catch (Exception e) {
        return came(Came.unasked, "what " ~ releases ~ " says was not read: " ~ e.msg);
    }

    auto stood = standing(path);
    if (commit == stood) return came(Came.same, null);
    // "If steal is occurring, Mycelia prefers not to deploy."
    if (stolen.length && stood.length) return came(Came.held, stolen);

    auto next = buildPath(path, ".next");
    void drop() {
        try {
            if (exists(next)) rmdirRecurse(next);
        } catch (Exception) {
        }
    }
    drop();
    try {
        auto binary = buildPath(next, "bin", "claude");
        mkdirRecurse(buildPath(next, "bin"));
        auto why = got(releases ~ "/" ~ c.version_ ~ "/" ~ PLATFORM ~ "/claude", binary, 600, unwritten);
        if (why !is null) {
            drop();
            return came(unwritten ? Came.unwritten : Came.unbuilt, why);
        }
        auto has = sha256Of(binary);
        if (has != sha) {
            drop();
            return came(Came.refused, "its sha256 is " ~ has ~ ", and the manifest says " ~ sha);
        }
        setAttributes(binary, octal!755);
        write(buildPath(next, COMMIT), commit ~ "\n");
        write(buildPath(next, "version"), c.version_ ~ "\n");
        auto tree = buildPath(path, commit);
        if (exists(tree)) rmdirRecurse(tree);
        rename(next, tree);
        linkTo(path, commit);
    } catch (Exception e) {
        drop();
        return came(Came.unwritten, e.msg);
    }
    // 「[Opus 5.6] Kept: the one that stands, the one before, and any a session runs from.」
    try {
        string[] kept = [commit, stood];
        auto root = rootOf(path);
        foreach (r; runningUnder(path)) kept ~= commitUnder(root, r.exe).idup;
        string[] old;
        foreach (e; dirEntries(path, SpanMode.shallow)) {
            auto name = baseName(e.name);
            if (isCommit(name) && !kept.canFind(name) && e.isDir) old ~= e.name;
        }
        foreach (dir; old) rmdirRecurse(dir);
    } catch (Exception) {
    }
    return came(Came.put, stood);
}

// 「[Opus 5.6] The line mycelia's log and `mycelia runs` get for what one asking came to.」
string claudeLine(string path, const ClaudeOutcome c, const(char)[] channel) {
    auto it = "Claude Code " ~ c.version_ ~ (c.head.length ? " (" ~ c.head ~ ")" : "");
    string line;
    final switch (c.came) {
        case Came.unasked:
            line = "Anthropic did not say its " ~ channel.idup ~ " (" ~ c.why ~ "); what stands stays";
            break;
        case Came.same:
            line = "what stands at " ~ path ~ " is Anthropic's " ~ channel.idup ~ ", " ~ it;
            break;
        case Came.unbuilt:
            line = it ~ " is not served for " ~ PLATFORM ~ " (" ~ c.why ~ "); what stands stays";
            break;
        case Came.unwritten:
            line = it ~ " could not be written at " ~ path ~ " (" ~ c.why ~ "); what stands stays";
            break;
        case Came.refused:
            line = "what was fetched for " ~ it ~ " is not put: " ~ c.why ~ "; what stands stays";
            break;
        case Came.put:
            line = it ~ " stands at " ~ path ~ " in place of " ~ (c.why.length ? c.why : "nothing")
                ~ "; what runs from the one before runs on";
            break;
        case Came.held:
        case Came.unstayed:
        case Came.waits:
            line = it ~ " is not put yet: " ~ c.why ~ "; what stands stays";
            break;
    }
    return CLAUDE_CODE ~ ": " ~ line;
}

// 「[Opus 5.6] The sha256 of a file, as a manifest writes one, read in parts: the binary is over 300 MB.」
private string sha256Of(string file) {
    import std.digest : LetterCase, toHexString;
    import std.digest.sha : SHA256;
    import std.stdio : File;
    SHA256 digest;
    digest.start();
    foreach (part; File(file, "rb").byChunk(1 << 16)) digest.put(part);
    return digest.finish().toHexString!(LetterCase.lower).idup;
}
