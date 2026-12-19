module tree;

// "Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"
// 「[Fable 5.2] A project that is more than one file is built as a tree: a gzip of a tar.」
// 「[Fable 5.2] mycelia opens it itself, with zlib and nothing else: no tar on the machine is」
// 「[Fable 5.2] asked. What a tree may hold is files, folders, and links that stay inside it;」
// 「[Fable 5.2] a name or a link that leaves the tree refuses the whole tree.」

private extern (C) nothrow @nogc {
    alias gzFile = void*;
    gzFile gzopen(const(char)* path, const(char)* mode);
    int gzread(gzFile file, void* buf, uint len);
    int gzclose(gzFile file);
    const(char)* gzerror(gzFile file, int* errnum);
}

// 「[Fable 5.2] Whether a name stays inside the tree: not empty, not from the root, and no」
// 「[Fable 5.2] part of it is "..".」
bool inside(const(char)[] name) {
    if (name.length == 0 || name[0] == '/') return false;
    size_t from = 0;
    foreach (i; 0 .. name.length + 1) {
        if (i < name.length && name[i] != '/') continue;
        if (name[from .. i] == "..") return false;
        from = i + 1;
    }
    return true;
}

// 「[Fable 5.2] Whether a link at `name` to `target` stays inside the tree: every ".." of the」
// 「[Fable 5.2] target is answered by a folder the link stands in.」
bool linkInside(const(char)[] name, const(char)[] target) {
    if (target.length == 0 || target[0] == '/' || !inside(name)) return false;
    long depth = 0;
    foreach (c; name) if (c == '/') depth++;
    size_t from = 0;
    foreach (i; 0 .. target.length + 1) {
        if (i < target.length && target[i] != '/') continue;
        auto part = target[from .. i];
        from = i + 1;
        if (part.length == 0 || part == ".") continue;
        if (part == "..") {
            if (--depth < 0) return false;
        } else depth++;
    }
    return true;
}

// 「[Fable 5.2] A number as a tar header writes it: octal digits, ended by space or 0.」
long octalOf(const(ubyte)[] field) {
    long n = 0;
    foreach (b; field) {
        if (b == ' ' && n == 0) continue;
        if (b < '0' || b > '7') break;
        n = n * 8 + (b - '0');
    }
    return n;
}

// 「[Fable 5.2] A header field's text, up to its first 0.」
const(char)[] textOf(const(ubyte)[] field) {
    size_t n = 0;
    while (n < field.length && field[n] != 0) n++;
    return cast(const(char)[]) field[0 .. n];
}

// 「[Fable 5.2] The path a pax header says the next file has, where it says one: records of」
// 「[Fable 5.2] "<length> path=<value>\n".」
string paxPath(const(char)[] records) {
    size_t at = 0;
    while (at < records.length) {
        size_t len = 0, digits = at;
        while (digits < records.length && records[digits] >= '0' && records[digits] <= '9')
            len = len * 10 + (records[digits++] - '0');
        if (digits == at || len == 0 || at + len > records.length || digits >= records.length || records[digits] != ' ')
            return null;
        auto record = records[digits + 1 .. at + len];
        enum key = "path=";
        if (record.length > key.length && record[0 .. key.length] == key) {
            auto value = record[key.length .. $];
            if (value.length && value[$ - 1] == '\n') value = value[0 .. $ - 1];
            return value.idup;
        }
        at += len;
    }
    return null;
}

// "no, nothing matters in comparison to healhy k, to k up"
//
// 「[Opus 5.5] What mycelia writes of a tree goes to the disk in pieces, and after each the disk is」
// 「[Opus 5.5] left to others for as long as the piece took. Written at once, the kernel kept it and」
// 「[Opus 5.5] wrote it in one go: on 2026-12-19 a tree put 130 MB on k's disk within ten seconds, a」
// 「[Opus 5.5] commit of k's node took 29 s in it, and k answered nobody at 01:57:12.」
struct Pieces {
    enum PIECE = 4 << 20;
    private size_t owed;

    import std.stdio : File;

    // 「[Opus 5.5] `n` bytes more were written to `f`.」
    void wrote(ref File f, size_t n) {
        import core.thread : Thread;
        import core.time : MonoTime;
        owed += n;
        if (owed < PIECE) return;
        owed = 0;
        auto began = MonoTime.currTime;
        toDisk(f);
        Thread.sleep(MonoTime.currTime - began);
    }

    // 「[Opus 5.5] `f` is whole and will be closed: what is left of it starts on its way.」
    void ends(ref File f) {
        f.flush();
        version (linux) sync_file_range(f.fileno, 0, 0, SYNC_FILE_RANGE_WRITE);
    }

    private static void toDisk(ref File f) {
        f.flush();
        version (linux)
            sync_file_range(f.fileno, 0, 0,
                SYNC_FILE_RANGE_WAIT_BEFORE | SYNC_FILE_RANGE_WRITE | SYNC_FILE_RANGE_WAIT_AFTER);
        else {
            import core.sys.posix.unistd : fsync;
            fsync(f.fileno);
        }
    }
}

version (linux) private {
    extern (C) int sync_file_range(int fd, long offset, long nbytes, uint flags) nothrow @nogc;
    enum SYNC_FILE_RANGE_WAIT_BEFORE = 1;
    enum SYNC_FILE_RANGE_WRITE = 2;
    enum SYNC_FILE_RANGE_WAIT_AFTER = 4;
}

// 「[Fable 5.2] Opens the tree `archive` into the folder `into`, which is made and must not be」
// 「[Fable 5.2] there. Null where the whole tree stands in it; else why not, in words, and」
// 「[Fable 5.2] what was written of it is the caller's to take away.」
string unpack(string archive, string into) {
    import std.conv : octal, to;
    import std.file : exists, mkdirRecurse, setAttributes, symlink;
    import std.path : buildPath, dirName;
    import std.stdio : File;
    import std.string : fromStringz, toStringz;

    if (exists(into)) return into ~ " is already there";
    auto gz = gzopen(archive.toStringz, "rb");
    if (gz is null) return archive ~ " could not be opened";
    scope (exit) gzclose(gz);

    string said() {
        int code;
        auto words = gzerror(gz, &code);
        return code == 0 ? "it ends before its end" : words.fromStringz.idup;
    }
    // 「[Fable 5.2] Exactly `buf.length` bytes, or false.」
    bool whole(ubyte[] buf) {
        size_t have = 0;
        while (have < buf.length) {
            auto n = gzread(gz, buf.ptr + have, cast(uint)(buf.length - have));
            if (n <= 0) return false;
            have += n;
        }
        return true;
    }

    try {
        mkdirRecurse(into);
        ubyte[512] header;
        ubyte[65_536] buf = void;
        string longName;
        size_t entries;
        Pieces pieces;
        while (true) {
            if (!whole(header[])) return entries ? "the tree is cut off: " ~ said() : "it is no tree: " ~ said();
            bool empty = true;
            foreach (b; header) if (b != 0) { empty = false; break; }
            if (empty) break;
            if (textOf(header[257 .. 262]) != "ustar") return "it is no tar mycelia reads";

            auto size = octalOf(header[124 .. 136]);
            auto mode = cast(uint) octalOf(header[100 .. 108]) & octal!777;
            auto type = cast(char) header[156];
            auto prefix = textOf(header[345 .. 500]);
            string name = longName.length ? longName
                : (prefix.length ? prefix ~ "/" ~ textOf(header[0 .. 100]) : textOf(header[0 .. 100])).idup;
            auto padded = (size + 511) / 512 * 512;

            // 「[Fable 5.2] A name longer than a header holds comes in a record before its file.」
            if (type == 'L' || type == 'x' || type == 'g') {
                if (size > 1_048_576) return "a name in it is longer than mycelia reads";
                auto records = new ubyte[cast(size_t) padded];
                if (!whole(records)) return "the tree is cut off: " ~ said();
                if (type == 'L') longName = textOf(records[0 .. cast(size_t) size]).idup;
                else if (type == 'x') {
                    auto p = paxPath(cast(const(char)[]) records[0 .. cast(size_t) size]);
                    if (p.length) longName = p;
                }
                continue;
            }
            longName = null;
            while (name.length > 1 && name[$ - 1] == '/') name = name[0 .. $ - 1];
            if (name == "." || name == "./") {
                if (padded) return "it names itself as a file";
                continue;
            }
            if (name.length > 2 && name[0 .. 2] == "./") name = name[2 .. $];
            if (!inside(name)) return "it names " ~ name ~ ", which is not inside it";
            auto to_ = buildPath(into, name);
            entries++;

            if (type == '5') {
                mkdirRecurse(to_);
                setAttributes(to_, (mode ? mode : octal!755) | octal!700);
            } else if (type == '0' || type == 0) {
                mkdirRecurse(dirName(to_));
                auto f = File(to_, "wb");
                long left = size;
                while (left > 0) {
                    auto n = left < buf.length ? cast(size_t) left : buf.length;
                    if (!whole(buf[0 .. n])) return "the tree is cut off in " ~ name ~ ": " ~ said();
                    f.rawWrite(buf[0 .. n]);
                    pieces.wrote(f, n);
                    left -= n;
                }
                pieces.ends(f);
                f.close();
                setAttributes(to_, mode ? mode : octal!644);
                auto pad = cast(size_t)(padded - size);
                if (pad && !whole(buf[0 .. pad])) return "the tree is cut off after " ~ name ~ ": " ~ said();
            } else if (type == '2') {
                auto target = textOf(header[157 .. 257]).idup;
                if (!linkInside(name, target)) return "its link " ~ name ~ " leads to " ~ target ~ ", which is not inside it";
                mkdirRecurse(dirName(to_));
                symlink(target, to_);
            } else
                return "it holds " ~ name ~ ", which is no file, folder or link (" ~ (cast(int) type).to!string ~ ")";
        }
        if (entries == 0) return "it holds nothing";
        return null;
    } catch (Exception e) {
        return e.msg;
    }
}
