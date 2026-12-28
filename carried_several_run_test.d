module carried_several_run_test;

// "it should be able to have like multiple ones right?"
// "what's the use otherwise ?"
//
// 「[Opus 5.6] Three nats-servers of the test's own ($NATS, or the one on PATH), named to mycelia in one list. The」
// 「[Opus 5.6] first does not know its key, the second does, the third is there for when the second goes. They are」
// 「[Opus 5.6] no cluster here, so each message is asked for at the server it is to come from.」

import carried : carriedFrom, nkeyOf, pass;

extern (C) {
    alias Signs = int function(const(char)*, ubyte*) nothrow @nogc;
    int test_asks(const(char)* url, const(char)* nkey, Signs s, const(char)* under, const(char)* what);
    private void carry_at(char* out_, size_t size) nothrow @nogc;
}

private __gshared {
    import dq.sign : Key;
    Key mine;
}

private extern (C) int byMe(const(char)* nonce, ubyte* signature) nothrow @nogc {
    import core.stdc.string : strlen;
    import dq.sign : crypto_sign_detached;
    return crypto_sign_detached(signature, null, cast(const(ubyte)*) nonce, strlen(nonce), mine.secret.ptr) == 0;
}

void main() {
    import core.thread : Thread;
    import core.time : MonoTime, msecs, seconds;
    import dq.sign : readKey;
    import etc.c.sqlite3;
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    import std.conv : to;
    import std.file : mkdirRecurse, rmdirRecurse, setAttributes, tempDir, write;
    import std.process : environment, kill, Pid, spawnProcess, thisProcessID, wait;
    import std.socket : InternetAddress, TcpSocket;
    import std.stdio : File;
    import std.string : fromStringz, toStringz;
    import zbuf : ZBuf;

    auto home = tempDir ~ "/mycelia-several-" ~ thisProcessID.to!string;
    scope (exit) rmdirRecurse(home);
    environment["HOME"] = home;
    foreach (d; ["/.qntx/sessions/aa", "/.claude/sessions", "/.local/share/ground"]) mkdirRecurse(home ~ d);
    foreach (i, at; ["/.qntx/key", "/.qntx/sessions/aa/key"]) {
        write(home ~ at, "000000000000000000000000000000000000000000000000000000000000000" ~ i.to!string ~ "\n");
        setAttributes(home ~ at, 384);
    }
    write(home ~ "/.claude/sessions/aa.json", `{"sessionId":"aa","pid":` ~ thisProcessID.to!string ~ `}`);
    SacredError why;
    assert(readKey((home ~ "/.qntx/key").toStringz, mine, why));
    ZBuf did;
    putDID(did, keptKey((home ~ "/.qntx/sessions/aa/key").toStringz, why).public_);
    auto a = did.slice().idup;

    sqlite3* db;
    assert(sqlite3_open((home ~ "/.local/share/ground/ground.db").toStringz, &db) == SQLITE_OK);
    scope (exit) sqlite3_close(db);
    assert(sqlite3_exec(db, "CREATE TABLE attestations (id TEXT PRIMARY KEY, subjects TEXT, predicates TEXT, contexts TEXT, actors TEXT, "
        ~ "timestamp TEXT, source TEXT, attributes TEXT)", null, null, null) == SQLITE_OK);
    bool kept(string id) {
        sqlite3_stmt* s;
        assert(sqlite3_prepare_v2(db, "SELECT 1 FROM attestations WHERE id = 'immediate:news:' || ?1", -1, &s, null) == SQLITE_OK);
        scope (exit) sqlite3_finalize(s);
        sqlite3_bind_text(s, 1, id.toStringz, -1, SQLITE_TRANSIENT);
        return sqlite3_step(s) == SQLITE_ROW;
    }

    // 「[Opus 5.6] RFC 8032's first key: nobody's here.」
    ubyte[32] another = cast(ubyte[]) x"d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a";
    string[3] urls;
    Pid[3] servers;
    void starts(size_t i) {
        auto log = File(home ~ "/nats-" ~ i.to!string ~ ".log", "a");
        servers[i] = spawnProcess([environment.get("NATS", "nats-server"), "-c", home ~ "/nats-" ~ i.to!string ~ ".conf"],
            File("/dev/null"), log, log);
    }
    void ends(size_t i) { kill(servers[i]); wait(servers[i]); }
    foreach (i; 0 .. 3) {
        auto free = new TcpSocket;
        free.bind(new InternetAddress("127.0.0.1", 0));
        auto port = free.localAddress.toPortString;
        free.close();
        urls[i] = "nats://127.0.0.1:" ~ port;
        write(home ~ "/nats-" ~ i.to!string ~ ".conf", "listen: \"127.0.0.1:" ~ port ~ "\"\njetstream { store_dir: \"" ~ home ~ "/nats-"
            ~ i.to!string ~ "\" }\nauthorization { users: [ { nkey: " ~ nkeyOf(i == 0 ? another : mine.public_) ~ " } ] }\n");
        starts(i);
    }
    scope (exit) foreach (i; 0 .. 3) ends(i);

    string on() {
        char[256] buf = 0;
        carry_at(buf.ptr, buf.length);
        return buf.ptr.fromStringz.idup;
    }
    void until(bool delegate() so, string what) {
        auto by = MonoTime.currTime + 40.seconds;
        while (!so()) {
            assert(MonoTime.currTime < by, what ~ "; it is on " ~ on());
            pass();
            Thread.sleep(100.msecs);
        }
    }
    // 「[Opus 5.6] As laye does: asked again until it is there. A server nobody listens on refuses it.」
    bool comes(size_t i, string id) {
        auto what = `{"id":"` ~ id ~ `","did":"` ~ a ~ `","name":"Fia to Maria","note":"send the export"}`;
        test_asks(urls[i].toStringz, nkeyOf(mine.public_).toStringz, &byMe, ("handed." ~ a["did:key:".length .. $]).toStringz, what.toStringz);
        return kept(id);
    }

    // 「[Opus 5.6] Before them all one that tells of a server elsewhere, as a server of a cluster tells of the」
    // 「[Opus 5.6] others, and goes again. Who dials what it told is counted, and nobody may.」
    auto tells = new TcpSocket, told = new TcpSocket;
    foreach (s; [tells, told]) { s.bind(new InternetAddress("127.0.0.1", 0)); s.listen(16); }
    __gshared bool over;
    __gshared int asked, dialed;
    auto info = `INFO {"server_id":"T","version":"2.14.6","proto":1,"headers":true,"max_payload":1048576,"auth_required":true,`
        ~ `"nonce":"abc","connect_urls":["127.0.0.1:` ~ told.localAddress.toPortString ~ `"]}` ~ "\r\n";
    auto telling = new Thread({
        import std.socket : Socket, SocketSet;
        while (!over) {
            auto set = new SocketSet;
            set.add(tells);
            set.add(told);
            if (Socket.select(set, null, null, 100.msecs) <= 0) continue;
            if (set.isSet(told)) { told.accept().close(); dialed++; }
            if (set.isSet(tells)) {
                auto one = tells.accept();
                char[2048] heard;
                one.send(info);
                one.receive(heard[]);
                one.send("PONG\r\n");
                Thread.sleep(300.msecs);
                one.close();
                asked++;
            }
        }
    });
    telling.start();
    scope (exit) { over = true; telling.join(); tells.close(); told.close(); }

    environment["MYCELIA_NATS"] = "nats://127.0.0.1:" ~ tells.localAddress.toPortString ~ "," ~ urls[0] ~ "," ~ urls[1] ~ "," ~ urls[2];
    carriedFrom(home);
    until(() => comes(1, "sa"), "the first refuses this key, and what is asked at the second did not come");
    until(() => on() == urls[1], "in the order given");
    assert(!comes(2, "sb"));

    ends(1);
    until(() => comes(2, "sb"), "the one it was on went, and what is asked at the next did not come");
    until(() => on() == urls[2], "it does not say which server it is on");

    // 「[Opus 5.6] The second is back, and mycelia stays where it is; it returns when the third goes.」
    starts(1);
    foreach (_; 0 .. 50) { comes(1, "sc"); pass(); Thread.sleep(100.msecs); }
    assert(on() == urls[2] && !kept("sc"), "it left a server that is there: it is on " ~ on());
    ends(2);
    until(() => comes(1, "sc"), "the third went, and what is asked at the second did not come");
    until(() => on() == urls[1], "it does not say which server it is on");
    starts(2);
    assert(asked > 0, "the one that tells of another was never dialed");
    assert(dialed == 0, "a server nobody named was dialed");
}
