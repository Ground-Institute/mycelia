module serves;

// "like, mycelia woul define itself in pbt right?"
// "i accept serve"
// 「[Fable 5.2] Whether the machine's pbt says this machine serves mycelia: its project, by its origin, and the」
// 「[Opus 5.5] serve block in it. The pbt is read by libpbt, at the commit of Ground-Code flake.lock pins.」

import pbt.common : find, Project, Reader;
import pbt.said : gather;
import sacred_error : SacredError;

// "and for Mycelia to be able to target a secondary branch for following besides main"
// "so the stacks wont actually die in a sense"
// 「[Opus 5.5] What runs on this machine from a project's trees: one service of it, as the pbt says」
// 「[Opus 5.5] it. A project that says serve and names no service is one service that follows main.」
struct Entry {
    string origin;
    // 「[Opus 5.5] The service's name; empty for a project that names none.」
    string name;
    // 「[Opus 5.5] Where its tree stands; empty for mycelia's own, which stands where it runs.」
    string path;
    // 「[Opus 5.5] The branches it follows, as written: main where none is.」
    string[] follows;
    // 「[Opus 5.5] The service whose having run a commit is required before it is put here.」
    string ranBy;
    // 「[Opus 5.5] Whether the requirement says a health; without one, ran is what stayed running.」
    bool health;
    string healthGet;
    int healthStatus;
    int healthSeconds;
    // "we always want to let a healthy server run for 5m before it next decides to switch again"
    // 「[Opus 5.5] How long what stands answers healthy before another commit is put; 0 where not said.」
    int healthyFor;
    // "If steal is occurring, Mycelia prefers not to deploy."
    // 「[Opus 5.5] The most of the machine's time, in percent, that may be stolen while a commit is put.」
    // 「[Opus 5.5] mycelia's own service says it, for every one put on the machine.」
    int maxSteal = MAX_STEAL;
}

// "It defaults to 5% when not set."
enum MAX_STEAL = 5;

// 「[Opus 5.5] The same reading, as an Entry for every service the pbt says runs here. mycelia's」
// 「[Opus 5.5] own is the service of its project with no path, or the project's serve.」
Entry[] entriesIn(const(char)* dir, ref Followed f, ref Entry mine, ref SacredError why) nothrow {
    import core.stdc.stdlib : free;
    import refused : here;

    f = Followed.init;
    mine = Entry.init;
    why.release();
    why = SacredError.init;
    Entry[] found;

    enum MAX_FILES = 64;
    char[256][MAX_FILES] names = void;
    size_t count;
    if (!listed(dir, names, count, why)) return null;
    char[][MAX_FILES] texts;
    scope (exit) foreach (t; texts[0 .. count]) free(t.ptr);
    Project[64] projects;
    size_t n;
    char[1280] path = 0;
    foreach (i; 0 .. count) {
        const p = pathOf(path, dir, names[i]);
        if (!readAll(path.ptr, texts[i], why)) return null;
        auto r = Reader(texts[i]);
        if (!gather(r, projects[], n, p, here, why)) return null;
    }

    foreach (ref p; projects[0 .. n]) {
        if (p.origin.length == 0) continue;
        const ours = p.origin == ORIGIN;
        if (p.services.count == 0) {
            if (!p.serve.present) continue;
            auto e = Entry(p.origin.idup, null, p.path.idup, ["main"]);
            if (ours) {
                f.serves = true;
                mine = e;
            } else found ~= e;
            continue;
        }
        foreach (ref sv; p.services.list) {
            Entry e;
            e.origin = p.origin.idup;
            e.name = sv.name.idup;
            e.path = sv.path.idup;
            foreach (b; sv.follows[0 .. sv.followed]) e.follows ~= b.idup;
            if (e.follows.length == 0) e.follows = ["main"];
            e.healthyFor = sv.healthyFor;
            if (sv.requires.present) {
                e.ranBy = sv.requires.ranBy.idup;
                e.health = sv.requires.health.present;
                e.healthGet = sv.requires.health.get.idup;
                e.healthStatus = sv.requires.health.status;
                e.healthSeconds = sv.requires.health.seconds;
            }
            if (sv.maxSteal >= 0) e.maxSteal = sv.maxSteal;
            if (ours && e.path.length == 0) {
                f.serves = true;
                mine = e;
            } else {
                if (sv.maxSteal >= 0) {
                    failed(why, "the machine's pbt was not read", "max_steal is said by mycelia's own service, for the machine", sv.name);
                    return null;
                }
                found ~= e;
            }
        }
    }
    f.found = find(projects[0 .. n], ORIGIN) !is null;
    return found;
}

@nogc nothrow:

// 「[Opus 5.5] mycelia's own repository, as a project names it.」
enum ORIGIN = "Ground-Institute/mycelia";

// 「[Opus 5.5] What was found of mycelia's project.」
struct Followed {
    bool found;
    bool serves;
}

// 「[Opus 5.5] Where the machine's pbt is: MYCELIA_PBT, or the folder ground's make install keeps」
// 「[Opus 5.5] the machine's own controls in.」
const(char)* pbtFolder() {
    import core.stdc.stdio : snprintf;
    import core.stdc.stdlib : getenv;
    __gshared char[1024] folder = 0;
    auto named = getenv("MYCELIA_PBT");
    if (named !is null) return named;
    auto home = getenv("HOME");
    if (home is null) return null;
    snprintf(folder.ptr, folder.length, "%s/.local/share/ground/sand/local", home);
    return folder.ptr;
}

// "while Mycelia could own all of it, while being agnostic."
// 「[Fable 5.2] Every project the machine's pbt says this machine serves, by its origin, as」
// 「[Fable 5.2] the pbt says them: mycelia knows none of them but its own.」
struct Served {
    enum MOST = 32;
    char[128][MOST] origins = 0;
    size_t[MOST] lengths;
    size_t count;
    const(char)[] origin(size_t i) const return { return origins[i][0 .. lengths[i]]; }
    // 「[Fable 5.2] Where the pbt says the project stands on this machine: its path. Empty where」
    // 「[Fable 5.2] it says none.」
    char[512][MOST] paths = 0;
    size_t[MOST] pathLengths;
    const(char)[] path(size_t i) const return { return paths[i][0 .. pathLengths[i]]; }
}

// 「[Opus 5.5] Reads every .pbt in dir, in name order, as one. False, with why, where a file」
// 「[Opus 5.5] could not be read or says something wrong; a folder that says nothing of mycelia」
// 「[Opus 5.5] is true, and not found.」
bool followedIn(const(char)* dir, ref Followed f, ref SacredError why) {
    Served all;
    return servedIn(dir, f, all, why);
}

// 「[Fable 5.2] The same reading, with every project it says is served.」
bool servedIn(const(char)* dir, ref Followed f, ref Served all, ref SacredError why) {
    import core.stdc.stdlib : free;
    import refused : here;

    f = Followed.init;
    all = Served.init;
    why.release();
    why = SacredError.init;

    enum MAX_FILES = 64;
    char[256][MAX_FILES] names = void;
    size_t count;
    if (!listed(dir, names, count, why)) return false;

    // 「[Opus 5.5] A project's fields are slices of the text read, so every text is kept to the end.」
    char[][MAX_FILES] texts;
    scope (exit) foreach (t; texts[0 .. count]) free(t.ptr);
    Project[64] projects;
    size_t n;
    char[1280] path = 0;
    foreach (i; 0 .. count) {
        const p = pathOf(path, dir, names[i]);
        if (!readAll(path.ptr, texts[i], why)) return false;
        auto r = Reader(texts[i]);
        if (!gather(r, projects[], n, p, here, why)) return false;
    }

    foreach (ref p; projects[0 .. n]) {
        if (!p.serve.present || p.origin.length == 0 || p.origin.length > all.origins[0].length) continue;
        if (all.count >= Served.MOST) return failed(why, "the machine's pbt was not read", "it serves more projects than mycelia keeps");
        if (p.path.length > all.paths[0].length) return failed(why, "the machine's pbt was not read", "a project's path is longer than mycelia keeps", p.path);
        foreach (i, c; p.origin) all.origins[all.count][i] = c;
        foreach (i, c; p.path) all.paths[all.count][i] = c;
        all.pathLengths[all.count] = p.path.length;
        all.lengths[all.count++] = p.origin.length;
    }
    auto mine = find(projects[0 .. n], ORIGIN);
    if (mine is null) return true;
    f.found = true;
    f.serves = mine.serve.present;
    return true;
}

private:

// 「[Opus 5.5] The names of the .pbt files in dir, in name order.」
bool listed(const(char)* dir, ref char[256][64] names, ref size_t count, ref SacredError why) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror, strlen;
    import core.sys.posix.dirent : closedir, opendir, readdir;

    auto d = opendir(dir);
    if (d is null) {
        auto said = strerror(errno);
        return failed(why, "the machine's pbt was not read", said[0 .. strlen(said)], dir[0 .. strlen(dir)]);
    }
    scope (exit) closedir(d);
    for (auto e = readdir(d); e !is null; e = readdir(d)) {
        auto name = e.d_name.ptr[0 .. strlen(e.d_name.ptr)];
        if (name.length < 5 || name[$ - 4 .. $] != ".pbt" || name[0] == '.') continue;
        if (count >= names.length) return failed(why, "the machine's pbt was not read", "more files than mycelia reads");
        if (name.length >= names[count].length) return failed(why, "the machine's pbt was not read", "a file's name is longer than mycelia keeps", name);
        foreach (i, c; name) names[count][i] = c;
        names[count][name.length] = 0;
        count++;
    }
    // 「[Opus 5.5] Name order, as ground's wind reads a folder.」
    foreach (i; 1 .. count)
        for (size_t j = i; j > 0 && before(names[j], names[j - 1]); j--) {
            foreach (k; 0 .. names[j].length) {
                const t = names[j][k];
                names[j][k] = names[j - 1][k];
                names[j - 1][k] = t;
            }
        }
    return true;
}

bool before(ref const char[256] a, ref const char[256] b) {
    foreach (i; 0 .. a.length) {
        if (a[i] != b[i]) return a[i] < b[i];
        if (a[i] == 0) return false;
    }
    return false;
}

const(char)[] pathOf(ref char[1280] path, const(char)* dir, ref const char[256] name) {
    import core.stdc.stdio : snprintf;
    const n = snprintf(path.ptr, path.length, "%s/%s", dir, name.ptr);
    return path[0 .. n < path.length ? n : path.length - 1];
}

// 「[Opus 5.5] The whole of a file, in memory the caller frees.」
bool readAll(const(char)* path, ref char[] into, ref SacredError why) {
    import core.stdc.errno : errno;
    import core.stdc.stdio : fclose, fopen, fread, fseek, ftell, rewind, SEEK_END;
    import core.stdc.stdlib : malloc;
    import core.stdc.string : strerror, strlen;

    import core.sys.posix.sys.stat : S_IFMT, S_IFREG, stat, stat_t;

    // 「[Opus 5.5] Only a file is opened: a fifo would wait for a writer, and has no size.」
    stat_t st;
    if (stat(path, &st) != 0) {
        auto said = strerror(errno);
        return failed(why, "the machine's pbt was not read", said[0 .. strlen(said)], path[0 .. strlen(path)]);
    }
    if ((st.st_mode & S_IFMT) != S_IFREG)
        return failed(why, "the machine's pbt was not read", "it is not a file", path[0 .. strlen(path)]);

    auto file = fopen(path, "rb");
    if (file is null) {
        auto said = strerror(errno);
        return failed(why, "the machine's pbt was not read", said[0 .. strlen(said)], path[0 .. strlen(path)]);
    }
    scope (exit) fclose(file);
    const size = fseek(file, 0, SEEK_END) == 0 ? ftell(file) : -1;
    if (size < 0) {
        auto said = strerror(errno);
        return failed(why, "the machine's pbt was not read", said[0 .. strlen(said)], path[0 .. strlen(path)]);
    }
    rewind(file);
    auto p = cast(char*) malloc(size > 0 ? size : 1);
    if (p is null) return failed(why, "the machine's pbt was not read", "there was no memory for it", path[0 .. strlen(path)]);
    into = p[0 .. size];
    if (fread(p, 1, size, file) != size)
        return failed(why, "the machine's pbt was not read", "it was not read to its end", path[0 .. strlen(path)]);
    return true;
}

bool failed(ref SacredError why, const(char)[] title, const(char)[] said, const(char)[] raw = null) {
    import refused : here;
    import sacred_error : Severity, What;
    What what;
    what.severity = Severity.error;
    what.context.surface = "mycelia";
    what.title = title;
    what.why = said;
    what.raw = raw;
    why.release();
    why = here.make(what);
    return false;
}
