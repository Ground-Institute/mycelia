module app;

// "Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"
// "kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"
//
// 「[Opus 5.5] On a Mac mycelia is an app: the binary, the team's profile, and a signature naming」
// 「[Opus 5.5] the Keychain group the person's session lives in (Makefile, Mycelia.app). A build」
// 「[Opus 5.5] GitHub made is nobody's signature, and renamed onto the app's binary it would break」
// 「[Opus 5.5] the app's seal. So the build is put as the app is made: a copy of the app that runs,」
// 「[Opus 5.5] with the build in it, signed as the app that runs is signed, by the same authority」
// 「[Opus 5.5] with the same entitlements, on this Mac; asked its version from there; and then the」
// 「[Opus 5.5] two apps trade places in one rename. The app before is kept beside it, in .was.」

// 「[Opus 5.5] The app `place` is the program of: `<…>.app` where `place` is」
// 「[Opus 5.5] `<…>.app/Contents/MacOS/<name>`. Empty for any other file.」
string appOf(string place) {
    enum tail = "/Contents/MacOS/";
    size_t at = place.length;
    while (at > 0 && place[at - 1] != '/') at--;
    if (at == place.length || at < tail.length) return null;
    if (place[at - tail.length .. at] != tail) return null;
    auto app = place[0 .. at - tail.length];
    if (app.length < 5 || app[$ - 4 .. $] != ".app") return null;
    size_t base = app.length;
    while (base > 0 && app[base - 1] != '/') base--;
    if (app.length - base == 4) return null;
    return app;
}

// 「[Opus 5.5] Who signed the app, as codesign says it: its first Authority. "-" where nobody」
// 「[Opus 5.5] did (an ad-hoc signature, as a build made by the linker carries).」
string authorityIn(const(char)[] said) {
    enum key = "Authority=";
    size_t at = 0;
    while (at < said.length) {
        size_t end = at;
        while (end < said.length && said[end] != '\n') end++;
        auto line = said[at .. end];
        if (line.length > key.length && line[0 .. key.length] == key) return line[key.length .. $].idup;
        at = end + 1;
    }
    return "-";
}

// 「[Opus 5.5] The identifier an app is signed as, as codesign says it. Empty where it says none.」
string identifierIn(const(char)[] said) {
    enum key = "Identifier=";
    size_t at = 0;
    while (at < said.length) {
        size_t end = at;
        while (end < said.length && said[end] != '\n') end++;
        auto line = said[at .. end];
        if (line.length > key.length && line[0 .. key.length] == key) return line[key.length .. $].idup;
        at = end + 1;
    }
    return null;
}

// 「[Opus 5.5] Whether a file's first bytes are a Mac program's: thin 64-bit or 32-bit, or fat.」
bool machO(const(ubyte)[] head) {
    if (head.length < 4) return false;
    uint m = head[0] | (head[1] << 8) | (head[2] << 16) | (cast(uint) head[3] << 24);
    return m == 0xfeedfacf || m == 0xfeedface || m == 0xbebafeca;
}

version (OSX):

private struct Ran {
    int status;
    string said;
}

private Ran run(string[] args) {
    import std.process : execute, ProcessException;
    try {
        auto r = execute(args);
        return Ran(r.status, r.output);
    } catch (ProcessException e) {
        return Ran(-1, e.msg);
    }
}

private string firstLine(string s) {
    size_t end = 0;
    while (end < s.length && s[end] != '\n') end++;
    return s[0 .. end];
}

// 「[Opus 5.5] The app at `app` with the build at `next` as its program, signed as `app` is, and」
// 「[Opus 5.5] standing at `app` once `isIt` says the signed program is what was fetched.」
// 「[Opus 5.5] Empty when it stands; else why it does not, and `app` is as it was.」
string putApp(string app, string place, string next, scope bool delegate(string program, out string said) isIt) {
    import std.file : dirEntries, exists, getSize, isDir, mkdirRecurse, remove, rename, rmdirRecurse, SpanMode;
    import std.path : baseName, buildPath, dirName;
    import std.string : toStringz;

    auto folder = dirName(app);
    auto name = baseName(app);
    auto program = baseName(place);
    auto nextFolder = buildPath(folder, ".next");
    auto wasFolder = buildPath(folder, ".was");
    auto staged = buildPath(nextFolder, name);
    auto stagedProgram = buildPath(staged, "Contents", "MacOS", program);
    auto aside = buildPath(nextFolder, "aside");
    auto entitlements = buildPath(nextFolder, "entitlements.plist");

    void clear(string f) {
        try {
            if (exists(f)) rmdirRecurse(f);
        } catch (Exception) {
        }
    }
    clear(nextFolder);
    try {
        mkdirRecurse(aside);
    } catch (Exception e) {
        return "the app could not be copied beside the one that runs: " ~ e.msg;
    }
    auto copied = run(["/bin/cp", "-Rp", app, staged]);
    if (copied.status != 0) {
        clear(nextFolder);
        return "the app could not be copied beside the one that runs: " ~ firstLine(copied.said);
    }

    // 「[Opus 5.5] What mycelia keeps beside its program (the pull request it follows, a build」
    // 「[Opus 5.5] half fetched) is no code of the app: it is set aside while the app is signed」
    // 「[Opus 5.5] and checked, and comes back after.」
    string[] keptAside;
    try {
        foreach (e; dirEntries(buildPath(staged, "Contents", "MacOS"), SpanMode.shallow)) {
            if (baseName(e.name) == program) continue;
            rename(e.name, buildPath(aside, baseName(e.name)));
            if (baseName(e.name) != baseName(next)) keptAside ~= baseName(e.name);
        }
        rename(next, stagedProgram);
    } catch (Exception e) {
        clear(nextFolder);
        return "the build could not be put in the copied app: " ~ e.msg;
    }

    auto shown = run(["/usr/bin/codesign", "-dvv", app]);
    if (shown.status != 0) {
        clear(nextFolder);
        return "codesign does not say how the app that runs is signed: " ~ firstLine(shown.said);
    }
    auto authority = authorityIn(shown.said);
    auto ents = run(["/usr/bin/codesign", "-d", "--entitlements", entitlements, "--xml", app]);
    string[] sign = ["/usr/bin/codesign", "-f", "-s", authority];
    try {
        if (ents.status == 0 && exists(entitlements) && getSize(entitlements) > 0) sign ~= ["--entitlements", entitlements];
    } catch (Exception) {
    }
    auto signed = run(sign ~ staged);
    if (signed.status != 0) {
        clear(nextFolder);
        return "the copied app could not be signed as the one that runs is: " ~ firstLine(signed.said);
    }
    auto checked = run(["/usr/bin/codesign", "--verify", "--strict", staged]);
    if (checked.status != 0) {
        clear(nextFolder);
        return "the copied app, signed, does not hold: " ~ firstLine(checked.said);
    }
    string said;
    if (!isIt(stagedProgram, said)) {
        clear(nextFolder);
        return "signed, the build says it is: " ~ (said.length ? firstLine(said) : "nothing");
    }
    try {
        foreach (k; keptAside) rename(buildPath(aside, k), buildPath(staged, "Contents", "MacOS", k));
    } catch (Exception e) {
        clear(nextFolder);
        return "what mycelia keeps beside its program could not come back: " ~ e.msg;
    }

    // 「[Opus 5.5] The two apps trade places at once (APFS's RENAME_SWAP): there is no moment」
    // 「[Opus 5.5] at which no app stands where launchd starts mycelia from.」
    if (renamex_np(staged.toStringz, app.toStringz, RENAME_SWAP) != 0) {
        import core.stdc.errno : errno;
        import core.stdc.string : strerror;
        import std.string : fromStringz;
        auto why = strerror(errno).fromStringz.idup;
        clear(nextFolder);
        return "the signed app could not take the place of the one that runs: " ~ why;
    }
    clear(wasFolder);
    try {
        mkdirRecurse(wasFolder);
        rename(staged, buildPath(wasFolder, name));
    } catch (Exception) {
    }
    clear(nextFolder);
    // 「[Opus 5.5] The door, mycelia://, stays the app's: the app stands at the same path, with the」
    // 「[Opus 5.5] same identifier and Info.plist. LaunchServices is not asked again: lsregister -f,」
    // 「[Opus 5.5] started by mycelia on 2026-12-12, had not ended two minutes on, and mycelia waited.」
    return null;
}

// 「[Opus 5.5] A tree built on GitHub's Mac is signed ad hoc, a new signature at every commit, at a」
// 「[Opus 5.5] new path. This Mac's firewall lets nothing but loopback reach a program signed so: on」
// 「[Opus 5.5] L, 2026-12-12, from k, a listener signed ad hoc did not answer, and the same listener」
// 「[Opus 5.5] signed by L's identity at a path the firewall never listed did. So each program of」
// 「[Opus 5.5] a tree is signed as the app that runs is, by its authority, as <its identifier>.<the」
// 「[Opus 5.5] program's name>. Where mycelia runs from no app, or from one signed ad hoc, the tree」
// 「[Opus 5.5] is as GitHub built it. Empty when every program holds; else why not.」
string signTree(string tree, string self) {
    import std.file : dirEntries, SpanMode;
    import std.path : baseName;
    import std.stdio : File;

    auto app = appOf(self);
    if (!app.length) return null;
    auto shown = run(["/usr/bin/codesign", "-dvv", app]);
    if (shown.status != 0) return "codesign does not say how the app that runs is signed: " ~ firstLine(shown.said);
    auto authority = authorityIn(shown.said);
    if (authority == "-") return null;
    auto identifier = identifierIn(shown.said);
    if (!identifier.length) return "codesign names no identifier of the app that runs";
    try {
        foreach (e; dirEntries(tree, SpanMode.depth, false)) {
            if (e.isSymlink || !e.isFile || (e.attributes & 0o111) == 0) continue;
            ubyte[4] head;
            auto got = File(e.name, "rb").rawRead(head[]);
            if (!machO(got)) continue;
            auto signed = run(["/usr/bin/codesign", "-f", "-s", authority, "-i", identifier ~ "." ~ baseName(e.name), e.name]);
            if (signed.status != 0) return "its " ~ baseName(e.name) ~ " could not be signed as the app that runs is: " ~ firstLine(signed.said);
            auto checked = run(["/usr/bin/codesign", "--verify", "--strict", e.name]);
            if (checked.status != 0) return "its " ~ baseName(e.name) ~ ", signed, does not hold: " ~ firstLine(checked.said);
        }
    } catch (Exception e) {
        return "its programs could not be read: " ~ e.msg;
    }
    return null;
}

private enum uint RENAME_SWAP = 0x00000002;
private extern (C) int renamex_np(const(char)* from, const(char)* to, uint flags) nothrow @nogc;
