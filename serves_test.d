// "mycelia defining itself in pbt"
// 「[Opus 5.5] mycelia reads what it follows from the pbt files of a folder, as ground's own」
// 「[Opus 5.5] reader reads them (Ground-Code source/pbt, kept here at the commit pbt.rev names).」

import serves : Followed, followedIn;
import sacred_error : SacredError;
import core.stdc.stdio : fclose, fopen, fputs, snprintf;
import core.stdc.stdlib : getenv;
import core.sys.posix.sys.stat : mkdir;
import core.sys.posix.unistd : getpid, rmdir, unlink;

__gshared char[256] dir = 0;

void put(const(char)* name, const(char)[] text) {
    char[512] path = 0;
    snprintf(path.ptr, path.length, "%s/%s", dir.ptr, name);
    auto f = fopen(path.ptr, "w");
    assert(f !is null);
    foreach (c; text) { char[2] one = [c, 0]; fputs(one.ptr, f); }
    fclose(f);
}

void drop(const(char)* name) {
    char[512] path = 0;
    snprintf(path.ptr, path.length, "%s/%s", dir.ptr, name);
    unlink(path.ptr);
}

bool same(const(char)[] a, const(char)[] b) { return a == b; }

extern (C) int main() {
    snprintf(dir.ptr, dir.length, "/tmp/mycelia-serves-%d", getpid());
    assert(mkdir(dir.ptr, octal700) == 0);
    scope (exit) rmdir(dir.ptr);

    Followed f;
    SacredError why;

    // 「[Opus 5.5] A folder that says nothing of mycelia.」
    put("a.pbt", "project {\n  origin: \"teranos/QNTX\"\n}\n");
    assert(followedIn(dir.ptr, f, why) && !f.found && !why.made);

    // 「[Opus 5.5] mycelia's project, said in two files, one of which says what it follows.」
    put("b.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  path: \"/src/mycelia\"\n}\n");
    put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n    follows: \"ml-stack\"\n  }\n}\n");
    put("notes.txt", "project {\n");
    assert(followedIn(dir.ptr, f, why), why.why);
    assert(f.found && f.serves && same(f.follows(), "ml-stack"));

    // 「[Opus 5.5] Found, and following nothing.」
    drop("c.pbt");
    assert(followedIn(dir.ptr, f, why) && f.found && !f.serves);

    // 「[Opus 5.5] Two files that disagree: the Error names the second file and its line.」
    put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n    follows: \"ml-stack\"\n  }\n}\n");
    put("d.pbt", "\nproject {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n    follows: \"main\"\n  }\n}\n");
    assert(!followedIn(dir.ptr, f, why));
    char[512] want = 0;
    auto n = snprintf(want.ptr, want.length, "%s/d.pbt:2 was not read", dir.ptr);
    assert(same(why.title, want[0 .. n]), why.title);
    assert(same(why.why, "two blocks of one origin say different follows"), why.why);
    why.release();

    // 「[Opus 5.5] Something named .pbt that is no file is refused before it is opened: a fifo」
    // 「[Opus 5.5] would wait for a writer, and has no size to read.」
    {
        char[512] odd = 0;
        snprintf(odd.ptr, odd.length, "%s/e.pbt", dir.ptr);
        assert(mkdir(odd.ptr, octal700) == 0);
        drop("d.pbt");
        assert(!followedIn(dir.ptr, f, why));
        assert(same(why.why, "it is not a file"), why.why);
        why.release();
        rmdir(odd.ptr);
    }

    // 「[Opus 5.5] A folder that is not there is said, not taken for one that says nothing.」
    foreach (name; ["a.pbt\0", "b.pbt\0", "c.pbt\0", "d.pbt\0", "notes.txt\0"]) drop(name.ptr);
    rmdir(dir.ptr);
    assert(!followedIn(dir.ptr, f, why) && why.made);
    assert(same(why.title, "the machine's pbt was not read"), why.title);
    why.release();
    return 0;
}

enum octal700 = 448;
