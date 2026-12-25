module homes_test;

// "so it should use NATS"
//
// 「[Opus 5.6] Three homes: mycelia's own, and two persons'. Run as root it also shows whose the files are that」
// 「[Opus 5.6] mycelia leaves in a home.」

import homes : asIn, endedHere, holding, Home, homesOf, runHere;

private void keyed(string home, string session, string last) {
    import std.file : mkdirRecurse, setAttributes, write;
    auto at = home ~ "/.qntx/sessions/" ~ session;
    mkdirRecurse(at);
    write(at ~ "/key", "000000000000000000000000000000000000000000000000000000000000000" ~ last ~ "\n");
    setAttributes(at ~ "/key", 384);
}

private void starts(string claude, string session) {
    import std.conv : to;
    import std.file : mkdirRecurse, write;
    import std.process : thisProcessID;
    mkdirRecurse(claude ~ "/sessions");
    write(claude ~ "/sessions/" ~ session ~ ".json", `{"sessionId":"` ~ session ~ `","pid":` ~ thisProcessID.to!string ~ `}`);
}

private string didOf(string home, string session) {
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    import std.string : toStringz;
    import zbuf : ZBuf;
    SacredError why;
    ZBuf did;
    auto key = keptKey((home ~ "/.qntx/sessions/" ~ session ~ "/key").toStringz, why);
    assert(key.held);
    putDID(did, key.public_);
    return did.slice().idup;
}

unittest {
    string[] refused;
    assert(homesOf("/var/lib/mycelia", "", refused) == [Home("/var/lib/mycelia", true)]);
    assert(refused.length == 0, "no home named is no refusal");
    assert(homesOf("/m", "/home/a:/home/b", refused) == [Home("/m", true), Home("/home/a", false), Home("/home/b", false)]);
    assert(refused.length == 0);
    assert(homesOf("/m", "brandon:/home/b:/m:/home/b:", refused) == [Home("/m", true), Home("/home/b", false)],
        "one named twice is served once, and mycelia's own is its own");
    assert(refused == ["brandon"], "what is no home is said");
}

unittest {
    import core.sys.posix.unistd : geteuid;
    import std.algorithm : canFind;
    import std.conv : to;
    import std.file : mkdirRecurse, rmdirRecurse, setAttributes, tempDir;
    import std.process : thisProcessID;
    auto root = tempDir ~ "/mycelia-homes-" ~ thisProcessID.to!string;
    scope (exit) rmdirRecurse(root);
    auto own = root ~ "/mycelia", person = root ~ "/person", other = root ~ "/other";
    mkdirRecurse(own);
    keyed(person, "aa", "1");
    keyed(person, "bb", "2");
    starts(person ~ "/.claude", "aa");
    keyed(other, "cc", "3");
    starts(other ~ "/.claude", "cc");
    auto a = didOf(person, "aa"), b = didOf(person, "bb"), c = didOf(other, "cc");
    string[] refused;
    string why;

    auto alone = homesOf(own, "", refused);
    assert(runHere(alone, why).length == 0 && why.length == 0, "a home nobody named is served");
    assert(holding(alone) == alone);

    auto all = homesOf(own, person ~ ":" ~ other, refused);
    assert(runHere(all, why) == [a, c] && why.length == 0, why);
    assert(!runHere(all, why).canFind(b), "its process never was");
    assert(holding(all) == all[1 .. $], "mycelia's own home holds no session, and is asked for one");

    // 「[Opus 5.6] A session without a key is nobody mycelia can be asked for: a node's agent has none.」
    mkdirRecurse(other ~ "/.qntx/sessions/dd");
    starts(other ~ "/.claude", "dd");
    assert(runHere(all, why) == [a, c] && why.length == 0, "a session that holds no key is served, or said not to read");

    // 「[Opus 5.6] One home that does not read hides no other, and is never taken for a session that runs nowhere.」
    auto some = homesOf(own, root ~ "/gone:" ~ person, refused);
    assert(runHere(some, why) == [a] && why.canFind(root ~ "/gone"), why);

    if (geteuid() != 0) {
        setAttributes(person ~ "/.qntx/sessions", 0);
        scope (exit) setAttributes(person ~ "/.qntx/sessions", 448);
        assert(runHere(all, why) == [c] && why.canFind("Permission denied"), why);
    }
}

// 「[Opus 5.6] As root, on Linux: what is put in ground's store in a home is put there as the home's owner. The」
// 「[Opus 5.6] owner writes there after, also where mycelia was the first to open the store since its -wal went.」
version (linux) unittest {
    import core.sys.posix.sys.stat : stat, stat_t;
    import core.sys.posix.unistd : chown, geteuid;
    import etc.c.sqlite3;
    import sql : leaveNews, newsSeen;
    import std.conv : to;
    import std.file : dirEntries, exists, mkdirRecurse, rmdirRecurse, setAttributes, SpanMode, tempDir, write;
    import std.process : execute, thisProcessID;
    import std.stdio : stderr;
    import std.string : toStringz;
    if (geteuid() != 0) { stderr.writeln("homes_test: not root, so whose the files are is not shown here"); return; }
    enum OWNER = 65_534;
    auto root = tempDir ~ "/mycelia-owned-" ~ thisProcessID.to!string;
    scope (exit) rmdirRecurse(root);
    auto person = root ~ "/person", ground = person ~ "/.local/share/ground", store = ground ~ "/ground.db";
    mkdirRecurse(ground);
    setAttributes(root, 493);
    keyed(person, "aa", "1");
    starts(person ~ "/.claude", "aa");
    auto its = didOf(person, "aa");
    void sql_(string what) {
        sqlite3* db;
        assert(sqlite3_open(store.toStringz, &db) == SQLITE_OK);
        assert(sqlite3_exec(db, what.toStringz, null, null, null) == SQLITE_OK, what);
        sqlite3_close(db);
    }
    sql_("PRAGMA journal_mode=WAL; CREATE TABLE attestations (id TEXT PRIMARY KEY, subjects TEXT, predicates TEXT, contexts TEXT, "
        ~ "actors TEXT, timestamp TEXT, source TEXT, attributes TEXT)");
    assert(!exists(store ~ "-wal"), "the last close took the -wal, and mycelia makes it");
    foreach (e; dirEntries(person, SpanMode.depth)) chown(e.name.toStringz, OWNER, OWNER);
    chown(person.toStringz, OWNER, OWNER);
    setAttributes(person, 448);
    write(root ~ "/mycelias", "its own");
    setAttributes(root ~ "/mycelias", 384);

    string[] refused;
    auto homes = homesOf(root, person, refused);
    auto h = homes[1];
    // "not seeing it"
    // 「[Opus 5.6] The session of a person, seen by a mycelia that is root's. On T, 2026-12-25, none was: each」
    // 「[Opus 5.6] key was refused as another user's, and what was let go for it stayed on NATS.」
    string unread_, unkept;
    assert(runHere(homes, unread_) == [its] && unread_.length == 0, unread_);
    bool left, reached;
    const(char)[] untaken;
    auto why = asIn(h, {
        left = leaveNews(h.at, "l1", "aa", null, "said", untaken);
        reached = (root ~ "/mycelias").readable;
    });
    assert(why is null && left, why ~ untaken);
    assert(!reached, "in a person's home mycelia opens what that person cannot");
    assert((root ~ "/mycelias").readable, "mycelia is not itself again");
    assert(exists(store ~ "-wal"));
    foreach (e; dirEntries(ground, SpanMode.shallow)) {
        stat_t of;
        assert(stat(e.name.toStringz, &of) == 0 && of.st_uid == OWNER && of.st_gid == OWNER, e.name ~ " is " ~ of.st_uid.to!string ~ "'s");
    }

    bool there;
    const(char)[] unread;
    asIn(h, { there = newsSeen(h.at, "l1", unread); });
    assert(there && unread.length == 0);

    // 「[Opus 5.6] The owner's own process, after mycelia: it reads what was left, and writes.」
    auto after = execute(["setpriv", "--reuid=65534", "--regid=65534", "--clear-groups", "python3", "-I", "-c",
        "import sqlite3,sys; d=sqlite3.connect(sys.argv[1]); d.execute('INSERT INTO attestations(id) VALUES(1)'); d.commit(); "
        ~ "print(d.execute('SELECT count(*) FROM attestations').fetchone()[0])", store]);
    assert(after.status == 0 && after.output == "2\n", after.output);
}

version (linux) private bool readable(string at) {
    import core.stdc.stdio : fclose, fopen;
    import std.string : toStringz;
    auto f = fopen(at.toStringz, "rb");
    if (f is null) return false;
    fclose(f);
    return true;
}
