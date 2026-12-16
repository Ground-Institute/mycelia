// "like, mycelia woul define itself in pbt right?"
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

    // 「[Fable 5.2] mycelia's project, said in two files, one of which says it is served.」
    put("b.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  path: \"/src/mycelia\"\n}\n");
    put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n  }\n}\n");
    put("notes.txt", "project {\n");
    assert(followedIn(dir.ptr, f, why), why.why);
    assert(f.found && f.serves);

    // "while Mycelia could own all of it, while being agnostic."
    // 「[Fable 5.2] Every project the folder says is served, mycelia's or not; one only named is not.」
    {
        import serves : Served, servedIn;
        Served all;
        put("s.pbt", "project {\n  origin: \"o/thing\"\n  serve {\n  }\n}\n");
        assert(servedIn(dir.ptr, f, all, why), why.why);
        assert(f.found && f.serves);
        assert(all.count == 2, "mycelia and o/thing are served; teranos/QNTX is only named");
        assert(same(all.origin(0), "Ground-Institute/mycelia") || same(all.origin(1), "Ground-Institute/mycelia"));
        assert(same(all.origin(0), "o/thing") || same(all.origin(1), "o/thing"));
        drop("s.pbt");
    }

    // "and for Mycelia to be able to target a secondary branch for following besides main"
    // 「[Opus 5.5] A project of services, as K's: each service where its tree stands, what it」
    // 「[Opus 5.5] follows, and the one whose run it requires. mycelia's own follows dev.」
    {
        import serves : Entry, entriesIn;
        put("s.pbt", "project {\n  origin: \"o/thing\"\n\n  service devkq {\n    path: \"/var/lib/devkq-tree\"\n"
            ~ "    follows: [\"dev-qpsk-stack\"]\n  }\n\n  service K {\n    path: \"/var/lib/qntx-tree\"\n"
            ~ "    follows: [\"k-stack\"]\n    healthy_for: \"9m\"\n    requires {\n      service_ran_hash devkq {\n        health {\n"
            ~ "          get: \"/health\"\n          status: 200\n          for: \"30s\"\n        }\n      }\n    }\n  }\n}\n");
        put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  service mycelia {\n    follows: [\"dev\", \"main\"]\n  }\n}\n");
        Entry mine;
        auto all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made, why.why);
        assert(f.found && f.serves);
        assert(same(mine.name, "mycelia") && mine.follows == ["dev", "main"], "mycelia follows dev, then main");
        assert(all.length == 2, "devkq and K; teranos/QNTX is only named");
        assert(same(all[0].name, "devkq") && same(all[0].path, "/var/lib/devkq-tree") && all[0].follows == ["dev-qpsk-stack"]);
        assert(all[0].ranBy.length == 0);
        assert(same(all[1].name, "K") && same(all[1].path, "/var/lib/qntx-tree") && all[1].follows == ["k-stack"]);
        assert(same(all[1].ranBy, "devkq") && same(all[1].healthGet, "/health"));
        assert(all[1].healthStatus == 200 && all[1].healthSeconds == 30);
        assert(all[1].health && !all[0].health);
        // "i would want to have longer healthy time between deploys on k, namely not the 5m of healthy but like 9m."
        assert(all[1].healthyFor == 540 && all[0].healthyFor == 0);

        // "It defaults to 5% when not set."
        // 「[Opus 5.5] max_steal is mycelia's own to say, for the machine: another's is refused, not passed over.」
        assert(mine.maxSteal == 5, "not said, it is 5%");
        put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  service mycelia {\n    max_steal: \"12%\"\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made, why.why);
        assert(f.serves && mine.maxSteal == 12 && mine.follows == ["main"]);
        put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  service mycelia {\n    max_steal: 0%\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made && mine.maxSteal == 0, "0% is said, and is not the default");
        put("e.pbt", "project {\n  origin: \"o/other\"\n  service x {\n    path: \"/x\"\n    max_steal: \"9%\"\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(all is null && why.made && same(why.why, "max_steal is said by mycelia's own service, for the machine"), why.why);
        assert(same(why.raw, "x"), why.raw);
        why.release();
        why = SacredError.init;
        drop("e.pbt");
        put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made && mine.maxSteal == 5, "a serve has none to say");

        // 「[Opus 5.5] A requirement that says no health: ran is what stayed running.」
        put("s.pbt", "project {\n  origin: \"o/thing\"\n  service layedev {\n    path: \"/a\"\n  }\n"
            ~ "  service T {\n    path: \"/b\"\n    requires {\n      service_ran_hash layedev {\n      }\n    }\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made, why.why);
        assert(all.length == 2 && same(all[1].ranBy, "layedev") && !all[1].health);

        // "developed according to spec, faithful to how projec { .. } is defined."
        // 「[Opus 5.5] The project as the goal writes it: quoted names, and follows with no colon.」
        put("s.pbt", "project {\n  origin: \"o/thing\"\n\n  service \"devkq\" {\n"
            ~ "    path: \"/var/lib/devkq-tree\"\n    follows [\"dev-qpsk-stack\"]\n  }\n\n  service \"K\" {\n"
            ~ "    path: \"/var/lib/qntx-tree\"\n    follows [\"k-stack\"]\n    requires {\n"
            ~ "      service_ran_hash \"devkq\" {\n        health {\n          get: \"/health\"\n"
            ~ "          status: 200\n          for: \"30s\"\n        }\n      }\n    }\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made, why.why);
        assert(all.length == 2, "devkq and K, as the goal writes them");
        assert(same(all[0].origin, "o/thing") && same(all[0].name, "devkq"));
        assert(same(all[0].path, "/var/lib/devkq-tree") && all[0].follows == ["dev-qpsk-stack"] && all[0].ranBy.length == 0);
        assert(same(all[1].name, "K") && same(all[1].path, "/var/lib/qntx-tree") && all[1].follows == ["k-stack"]);
        assert(same(all[1].ranBy, "devkq") && same(all[1].healthGet, "/health"));
        assert(all[1].healthStatus == 200 && all[1].healthSeconds == 30 && all[1].health);

        // 「[Opus 5.5] A project that says serve and names no service is one that follows main.」
        put("s.pbt", "project {\n  origin: \"o/thing\"\n  path: \"/srv/thing\"\n  serve {\n  }\n}\n");
        all = entriesIn(dir.ptr, f, mine, why);
        assert(!why.made, why.why);
        assert(all.length == 1 && same(all[0].origin, "o/thing") && all[0].name.length == 0);
        assert(all[0].follows == ["main"] && same(all[0].path, "/srv/thing"));
        drop("s.pbt");
        put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  serve {\n  }\n}\n");
    }

    // 「[Fable 5.2] Found, and not served.」
    drop("c.pbt");
    assert(followedIn(dir.ptr, f, why) && f.found && !f.serves);

    // 「[Opus 5.5] Two files that disagree: the Error names the second file and its line.」
    put("c.pbt", "project {\n  origin: \"Ground-Institute/mycelia\"\n  path: \"/src/mycelia\"\n}\n");
    put("d.pbt", "\nproject {\n  origin: \"Ground-Institute/mycelia\"\n  path: \"/b\"\n}\n");
    assert(!followedIn(dir.ptr, f, why));
    char[512] want = 0;
    auto n = snprintf(want.ptr, want.length, "%s/d.pbt:2 was not read", dir.ptr);
    assert(same(why.title, want[0 .. n]), why.title);
    assert(same(why.why, "two blocks of one origin say different paths"), why.why);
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
