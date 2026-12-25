module carried_run_test;

// "Just use NATS"
// "yes, i want to reach any agent from anywhere"
//
// 「[Fable 5.2] Against a nats-server of the test's own ($NATS, or the one on PATH): what is said to a」
// 「[Fable 5.2] session that runs here is put in ground's store and is gone from NATS; what is said to」
// 「[Fable 5.2] one that does not run waits there, and comes when it does.」

import carried : answerOf, carriedFrom, nkeyOf, over, pass, toldOf, wantedOf;

extern (C) {
    alias Signs = int function(const(char)*, ubyte*) nothrow @nogc;
    long test_says(const(char)* url, const(char)* nkey, Signs s, const(char)* under, const(char)* id, const(char)* what);
    long test_has(const(char)* url, const(char)* nkey, Signs s, const(char)* key);
    long test_lasts(const(char)* url, const(char)* nkey, Signs s, const(char)* key, long anew);
    long test_made(const(char)* url, const(char)* nkey, Signs s, const(char)* key);
    int test_asks(const(char)* url, const(char)* nkey, Signs s, const(char)* under, const(char)* what);
    int test_answer(char* out_, int size);
    int test_tells(const(char)* under, const(char)* what, int n);
    long test_given(const(char)* url, const(char)* nkey, Signs s, const(char)* key);
}

// 「[Opus 5.6] What mycelia has to say of NATS now (carry.c).」
private extern (C) void carry_why(char* out_, size_t size);
private extern (C) nothrow @nogc void carry_done(void* message, int landed, const(char)* what, char* why, size_t size);
private extern (C) nothrow @nogc void* test_answered();

private __gshared {
    import dq.sign : Key;
    Key laye;
}

private extern (C) int byLaye(const(char)* nonce, ubyte* signature) nothrow @nogc {
    import core.stdc.string : strlen;
    import dq.sign : crypto_sign_detached;
    return crypto_sign_detached(signature, null, cast(const(ubyte)*) nonce, strlen(nonce), laye.secret.ptr) == 0;
}

void main() {
    import core.thread : Thread;
    import core.time : MonoTime, msecs, seconds;
    import std.algorithm : canFind;
    import dq.sign : readKey;
    import etc.c.sqlite3;
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    import std.conv : to;
    import std.file : copy, mkdirRecurse, rmdirRecurse, tempDir, write, remove, setAttributes;
    import std.process : environment, kill, spawnProcess, thisProcessID, wait;
    import std.socket : InternetAddress, TcpSocket;
    import std.stdio : File;
    import std.string : fromStringz, toStringz;
    import zbuf : ZBuf;

    // 「[Fable 5.2] RFC 8032's first key, as NATS writes it.」
    ubyte[32] first = cast(ubyte[]) x"d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a";
    assert(nkeyOf(first) == "UDLVVGABQKYQVN6VJP7NHSLEA45A5YLS6PNKMIZFV4BBU2HXA5IRUVAL", nkeyOf(first));
    assert(wantedOf(["did:key:z6MkA", "Maria", "did:key:", "did:key:z6MkB"]) == "z6MkA\nz6MkB\n");
    assert(toldOf("{").why.length && toldOf(`{"id":"l1"}`).why.length);
    assert(over("2026-12-25T00:00:00Z") && !over("2126-12-25T00:00:00Z") && !over(null));
    assert(answerOf("l1", null, null) == `{"id":"l1","landed":true}`, answerOf("l1", null, null));
    assert(answerOf("l1", "why", null) == `{"id":"l1","landed":false,"why":"why"}`, answerOf("l1", "why", null));

    auto home = tempDir ~ "/mycelia-carried-" ~ thisProcessID.to!string;
    scope (exit) rmdirRecurse(home);
    environment["HOME"] = home;
    void secret(string at, string last) {
        write(at, "000000000000000000000000000000000000000000000000000000000000000" ~ last ~ "\n");
        setAttributes(at, 384);
    }
    string didOf(string keyAt) {
        SacredError why;
        ZBuf did;
        auto key = keptKey(keyAt.toStringz, why);
        assert(key.held);
        putDID(did, key.public_);
        return did.slice().idup;
    }
    foreach (d; ["/.qntx/sessions/aa", "/.qntx/sessions/bb", "/.qntx/sessions/cc", "/.qntx/sessions/dd", "/.qntx/sessions/fd", "/.qntx/sessions/fe", "/.claude/sessions", "/.local/share/ground", "/nats"]) mkdirRecurse(home ~ d);
    secret(home ~ "/.qntx/key", "0");
    secret(home ~ "/.qntx/sessions/aa/key", "1");
    secret(home ~ "/.qntx/sessions/bb/key", "2");
    secret(home ~ "/.qntx/sessions/cc/key", "3");
    secret(home ~ "/.qntx/sessions/dd/key", "4");
    secret(home ~ "/.qntx/sessions/fd/key", "d");
    secret(home ~ "/.qntx/sessions/fe/key", "e");
    void starts(string session) {
        write(home ~ "/.claude/sessions/" ~ session ~ ".json", `{"sessionId":"` ~ session ~ `","pid":` ~ thisProcessID.to!string ~ `}`);
    }
    starts("aa");

    auto store = home ~ "/.local/share/ground/ground.db";
    sqlite3* db;
    assert(sqlite3_open(store.toStringz, &db) == SQLITE_OK);
    assert(sqlite3_exec(db, "CREATE TABLE attestations (id TEXT PRIMARY KEY, subjects TEXT, predicates TEXT, contexts TEXT, actors TEXT, timestamp TEXT, source TEXT, attributes TEXT)", null, null, null) == SQLITE_OK);
    string keptIn(sqlite3* db, string id) {
        sqlite3_stmt* s;
        assert(sqlite3_prepare_v2(db, "SELECT contexts || ' ' || attributes FROM attestations WHERE id = 'immediate:news:' || ?1", -1, &s, null) == SQLITE_OK);
        scope (exit) sqlite3_finalize(s);
        sqlite3_bind_text(s, 1, id.toStringz, -1, SQLITE_TRANSIENT);
        return sqlite3_step(s) == SQLITE_ROW ? sqlite3_column_text(s, 0).fromStringz.idup : null;
    }
    string kept(string id) { return keptIn(db, id); }

    // 「[Opus 5.6] What a mycelia before this one put down: for `fd` an hour ago, for `fe` two days ago. Neither」
    // 「[Opus 5.6] session runs now.」
    foreach (one; [["hx", "fd", "-1 hour"], ["hy", "fe", "-2 days"]])
        assert(sqlite3_exec(db, (`INSERT INTO attestations (id, subjects, predicates, contexts, timestamp, source, attributes) VALUES ('immediate:news:`
            ~ one[0] ~ `', '["ci"]', '["immediate:news"]', '["session:` ~ one[1] ~ `"]', strftime('%Y-%m-%dT%H:%M:%SZ','now','` ~ one[2]
            ~ `'), 'ug', '{}')`).toStringz, null, null, null) == SQLITE_OK);

    SacredError why;
    assert(readKey((home ~ "/.qntx/key").toStringz, laye, why));
    auto nkey = nkeyOf(laye.public_).toStringz;
    auto free = new TcpSocket;
    free.bind(new InternetAddress("127.0.0.1", 0));
    auto port = free.localAddress.toPortString;
    free.close();
    auto url = "nats://127.0.0.1:" ~ port;
    environment["MYCELIA_NATS"] = url;
    void takes(string key, string more = "", string may = "") {
        write(home ~ "/nats.conf", "listen: \"127.0.0.1:" ~ port ~ "\"\njetstream { store_dir: \"" ~ home ~ "/nats\" }\n"
            ~ "authorization { users: [ { nkey: " ~ key ~ may ~ " } ] }\n" ~ more);
    }
    takes(nkeyOf(laye.public_));

    // "so it should use NATS"
    // 「[Opus 5.6] A mycelia that is the machine's serves the home named to it (homes.d), and one that is not there.」
    auto person = home ~ "/person", theirs = person ~ "/.local/share/ground/ground.db";
    foreach (d; ["/.qntx/sessions/ee", "/.claude/sessions", "/.local/share/ground"]) mkdirRecurse(person ~ d);
    secret(person ~ "/.qntx/sessions/ee/key", "5");
    write(person ~ "/.claude/sessions/ee.json", `{"sessionId":"ee","pid":` ~ thisProcessID.to!string ~ `}`);
    copy(store, theirs);
    // 「[Opus 5.6] What the mycelia before put down there, for a session of that home that ended since.」
    mkdirRecurse(person ~ "/.qntx/sessions/eb");
    secret(person ~ "/.qntx/sessions/eb/key", "f");
    {
        sqlite3* its;
        assert(sqlite3_open(theirs.toStringz, &its) == SQLITE_OK);
        scope (exit) sqlite3_close(its);
        assert(sqlite3_exec(its, `INSERT INTO attestations (id, subjects, predicates, contexts, timestamp, source, attributes) VALUES ('immediate:news:hw', '["ci"]',
            '["immediate:news"]', '["session:eb"]', strftime('%Y-%m-%dT%H:%M:%SZ','now','-1 hour'), 'ug', '{}')`, null, null, null) == SQLITE_OK);
    }
    environment["MYCELIA_HOMES"] = home ~ "/gone:" ~ person;

    // 「[Fable 5.2] It begins with NATS off, and takes what comes once it is on.」
    carriedFrom(home);
    foreach (_; 0 .. 10) { pass(); Thread.sleep(100.msecs); }
    auto log = File(home ~ "/nats.log", "w");
    auto server = spawnProcess([environment.get("NATS", "nats-server"), "-c", home ~ "/nats.conf"], File("/dev/null"), log, log);
    scope (exit) { kill(server); wait(server); }

    string says(string id, string did) {
        return `{"id":"` ~ id ~ `","did":"` ~ did ~ `","to":"Maria","name":"Fia to Maria","note":"send \"the\" export"}`;
    }
    auto a = didOf(home ~ "/.qntx/sessions/aa/key"), b = didOf(home ~ "/.qntx/sessions/bb/key");
    void until(bool delegate() so, string what) {
        auto by = MonoTime.currTime + 40.seconds;
        while (!so()) {
            assert(MonoTime.currTime < by, what);
            pass();
            Thread.sleep(100.msecs);
        }
    }
    string under(string did) { return "said." ~ did["did:key:".length .. $]; }

    // "is the issue we were using NATS as a database in a sense?"
    // 「[Opus 5.6] What laye asks and is answered, with no stream made yet: nothing of it stays in NATS. An」
    // 「[Opus 5.6] ask is answered by a pass, or refused by NATS where nobody listens for the agent.」
    enum refused = "nobody listens";
    string askedAs(string did, string what) {
        char[2048] buf = void;
        // 「[Opus 5.6] An answer that came late to the ask before is not this one's.」
        while (test_answer(buf.ptr, buf.length) != 0) {}
        if (!test_asks(url.toStringz, nkey, &byLaye, ("handed." ~ did["did:key:".length .. $]).toStringz, what.toStringz)) return null;
        auto by = MonoTime.currTime + 10.seconds;
        while (MonoTime.currTime < by) {
            pass();
            auto n = test_answer(buf.ptr, buf.length);
            if (n < 0) return refused;
            if (n > 0) return buf[0 .. n].idup;
            Thread.sleep(20.msecs);
        }
        return "no answer";
    }
    string asked(string id, string did, string over_ = "2126-12-25T00:00:00Z") {
        return askedAs(did, says(id, did)[0 .. $ - 1] ~ `,"until":"` ~ over_ ~ `"}`);
    }
    string yes(string id) { return answerOf(id, null, didOf(home ~ "/.qntx/key")); }
    until(() => asked("ha", a) == yes("ha"), "what was asked of a session that runs here was never answered as landed");
    assert(kept("ha").canFind("aa") && kept("ha").canFind(`Fia to Maria: send \"the\" export`), kept("ha"));
    // "make it so the system cannot lie"
    // 「[Opus 5.6] A mycelia that restarted still answers for a session that ended, for the day in which laye can」
    // 「[Opus 5.6] ask: refused, laye would ask its person again about what was read.」
    auto ended = didOf(home ~ "/.qntx/sessions/fd/key");
    assert(asked("hx", ended) == yes("hx"), "what landed before mycelia restarted is not said to have, once its session ended");
    auto never_ = asked("hz", ended);
    assert(never_.canFind(`"landed":false`) && never_.canFind("does not run here any more"), never_);
    assert(asked("hy", didOf(home ~ "/.qntx/sessions/fe/key")) == refused, "a session is listened for longer than what it was sent lasts");
    auto endedThere = didOf(person ~ "/.qntx/sessions/eb/key");
    assert(asked("hw", endedThere) == yes("hw"), "what landed in a named home is not said to have, once its session ended");
    assert(asked("hv", endedThere).canFind("gone: ground's store is not there"), "that a home did not read is not said where a session was not found");
    auto once = kept("ha");
    assert(asked("ha", a) == yes("ha"), "asked again, what landed is not said to have");
    assert(kept("ha") == once, "asked again, it was put there again");
    assert(asked("hb", b) == refused, "a session that does not run is listened for");

    // 「[Opus 5.6] Its time on the row is over: its person is asked again, so it is not handed on as well.」
    auto late = asked("hc", a, "2026-12-25T00:00:00Z");
    assert(late.canFind(`"landed":false`) && late.canFind("its time on the row was over"), late);
    assert(kept("hc") is null, "what is past its time was handed on");
    // 「[Opus 5.6] A time that does not read is not taken for one that says none.」
    auto unread = asked("hf", a, "tomorrow");
    assert(unread.canFind(`"landed":false`) && unread.canFind("does not read: tomorrow"), unread);
    assert(kept("hf") is null, "what has a time that does not read was handed on");

    // 「[Opus 5.6] Ground's store does not take it: laye is told so and asks again, and then it lands.」
    void sql(string s) { assert(sqlite3_exec(db, s.toStringz, null, null, null) == SQLITE_OK, s); }
    sql("ALTER TABLE attestations RENAME TO away");
    auto unkept = asked("hd", a);
    sql("ALTER TABLE away RENAME TO attestations");
    assert(unkept.canFind(`"landed":false`) && unkept.canFind("ground's store"), unkept);
    assert(asked("hd", a) == yes("hd") && kept("hd") !is null, "what the store did not take never landed");

    long say(string id, string did) {
        return test_says(url.toStringz, nkey, &byLaye, under(did).toStringz, id.toStringz, says(id, did).toStringz);
    }
    long holds() { return test_says(url.toStringz, nkey, &byLaye, null, null, null); }
    until(() => say("la", a) >= 0, "NATS never took what is said");

    // "is the issue we were using NATS as a database in a sense?"
    // 「[Opus 5.6] The stream is there, and NATS keeps nothing in it of a session that runs: mycelia asks nothing」
    // 「[Opus 5.6] there, and what a laye older than this puts on it stands there until its day is over.」
    foreach (_; 0 .. 40) { pass(); Thread.sleep(100.msecs); }
    assert(test_made(url.toStringz, nkey, &byLaye, a["did:key:".length .. $].toStringz) == -1, "NATS keeps something of a session that runs here");

    // 「[Opus 5.6] A laye that asks puts it on the stream too, for a mycelia that only pulls. Both come here:」
    // 「[Opus 5.6] it stands once, and is gone from NATS.」
    assert(say("ha", a) >= 1);
    until(() => holds() == 0, "what landed as it was asked stays on the stream");
    assert(kept("ha") == once, "it came both ways and was put there twice");
    assert(say("lb", b) >= 1);

    until(() => kept("la") !is null, "what was said to a session that runs here never came");
    assert(kept("la").canFind("aa") && kept("la").canFind(`Fia to Maria: send \"the\" export`), kept("la"));
    until(() => holds() == 1, "what came is still on NATS");
    assert(kept("lb") is null, "a session that does not run was handed something");

    starts("bb");
    until(() => kept("lb") !is null, "what waited never came to the session that started");
    until(() => asked("hb", b) == yes("hb"), "what was asked of a session that started was never answered as landed");
    until(() => holds() == 0, "what came is still on NATS");

    // 「[Opus 5.6] To a session of the other home: in that home's store, and not in mycelia's own.」
    sqlite3* there;
    assert(sqlite3_open(theirs.toStringz, &there) == SQLITE_OK);
    scope (exit) sqlite3_close(there);
    assert(say("lz", didOf(person ~ "/.qntx/sessions/ee/key")) >= 1);
    until(() => keptIn(there, "lz") !is null, "what was said to a session of a named home never came");
    assert(keptIn(there, "lz").canFind("ee") && kept("lz") is null && keptIn(there, "la") is null, "it is in the wrong home's store");
    // 「[Opus 5.6] It ends, so that who runs below is counted in one home.」
    remove(person ~ "/.claude/sessions/ee.json");
    until(() => holds() == 0, "what came is still on NATS");

    // "we need to move on to completely using NATS"
    // 「[Fable 5.2] NATS keeps what a session said it has, and laye reads there that a message was」
    // 「[Fable 5.2] received: it is kept when the session ends, and when it runs again.」
    long has(string did) { return test_has(url.toStringz, nkey, &byLaye, did["did:key:".length .. $].toStringz); }
    auto had = has(a);
    assert(had >= 1, "NATS does not say the session has what came to it");
    remove(home ~ "/.claude/sessions/aa.json");
    foreach (_; 0 .. 20) { pass(); Thread.sleep(100.msecs); }
    assert(has(a) == had, "what a session said it has was taken from NATS as it ended");
    // 「[Opus 5.6] A laye that restarted before etcd had the answer asks again, of a session that ended since:」
    // 「[Opus 5.6] what landed is still said to have, and what did not is not put there. A day after it ended」
    // 「[Opus 5.6] (Makefile, carry_short.o) nobody listens for it.」
    assert(asked("ha", a) == yes("ha"), "what landed is not said to have, once its session ended");
    auto gone = asked("he", a);
    assert(gone.canFind(`"landed":false`) && gone.canFind("does not run here any more"), gone);
    assert(kept("he") is null, "a session that ended was handed something");
    until(() => asked("ha", a) == refused, "a session is listened for longer than what it was sent lasts");
    starts("aa");
    assert(say("lc", a) >= 1);
    until(() => kept("lc") !is null, "what was said to a session that runs again never came");
    until(() => has(a) > had, "NATS does not say the session has what came once it ran again");

    // "regardless of policy, we are being terribly inefficient"
    // 「[Opus 5.6] How long NATS keeps it can change between two mycelias, and back. NATS's C client refuses」
    // 「[Opus 5.6] to ask for what was made with another time (js.c), and nothing would come to that session:」
    // 「[Opus 5.6] it is given this mycelia's time, and still says what it has.」
    // 「[Opus 5.6] laye asks what a session has for the 24 hours that what it said stands (laye-said,」
    // 「[Opus 5.6] collected.rs, ON_THE_ROW), so it is kept a day after nobody asks for it, and no less.」
    enum day = 24 * 3600, week = 7 * day;
    long made(string did) { return test_made(url.toStringz, nkey, &byLaye, did["did:key:".length .. $].toStringz); }
    long lasts(long anew = 0) { return test_lasts(url.toStringz, nkey, &byLaye, a["did:key:".length .. $].toStringz, anew); }
    until(() => holds() == 0, "what came is still on NATS");
    had = has(a);
    assert(lasts() == day, "what a session said it has is not kept a day: " ~ lasts().to!string);
    auto since = made(a);
    remove(home ~ "/.claude/sessions/aa.json");
    foreach (_; 0 .. 30) { pass(); Thread.sleep(100.msecs); }
    assert(lasts(week) == week && lasts() == week, "NATS did not take a week");
    starts("aa");
    until(() => lasts() == day, "a session whose time was another is not given this mycelia's");
    assert(has(a) == had, "what a session said it has was lost as its time changed");
    assert(made(a) == since, "what NATS keeps of a session was made again as its time changed");
    assert(say("ld", a) >= 1);
    until(() => kept("ld") !is null, "what was said to a session whose time was another never came");
    until(() => has(a) > had, "NATS does not say the session has what came after its time changed");

    // "regardless of policy, we are being terribly inefficient"
    // 「[Opus 5.6] While a session runs, mycelia's ask waits at NATS, and that time does not let go what it has.」
    // 「[Opus 5.6] A new ask gives it a day again: from there an ask of twelve seconds has most of them to go.」
    enum brief = 3;
    until(() => holds() == 0, "what came is still on NATS");
    had = has(a);
    assert(lasts(week) == week, "NATS did not take a week");
    until(() => lasts() == day, "a session that runs was not asked for again");
    assert(lasts(brief) == brief, "NATS did not take three seconds");
    foreach (_; 0 .. 80) { pass(); Thread.sleep(100.msecs); }
    assert(lasts() == brief, "a new ask came in between, so this shows nothing of one that waits: " ~ lasts().to!string);
    assert(made(a) == since && has(a) == had, "what a session has was let go while it runs");

    // 「[Opus 5.6] Once it ran nowhere for that long NATS lets it go. When it runs again it is made anew,」
    // 「[Opus 5.6] and what waited comes, and nothing the session said it has.」
    long given(string did) { return test_given(url.toStringz, nkey, &byLaye, did["did:key:".length .. $].toStringz); }
    assert(given(a) > 1, "the session was handed less than was said to it");
    remove(home ~ "/.claude/sessions/aa.json");
    until(() => made(a) == -1, "what a session has was not let go once nobody asked for it");
    assert(say("lh", a) == 1);
    starts("aa");
    until(() => kept("lh") !is null, "what waited for a session that was let go never came");
    until(() => holds() == 0, "what came is still on NATS");
    until(() => lasts() == day && has(a) > had, "a session that was let go is not kept again");
    assert(made(a) != since && given(a) == 1, "a session was handed again what it said it has: " ~ given(a).to!string);

    // "we need to move on to completely using NATS"
    // 「[Opus 5.6] An ask ends by its time while its session runs, and what NATS keeps of that session stays:」
    // 「[Opus 5.6] it is not made again, and still says what the session has. `dd` runs nowhere, and what waits」
    // 「[Opus 5.6] for it stands before what `cc` has: made again, `cc` would say it has less than it said.」
    auto c = didOf(home ~ "/.qntx/sessions/cc/key"), d = didOf(home ~ "/.qntx/sessions/dd/key");
    until(() => holds() == 0, "what came is still on NATS");
    assert(say("le", d) == 1);
    starts("cc");
    until(() => made(c) > 0, "NATS keeps nothing of a session that runs");
    auto first_ = made(c), before = has(c);
    assert(say("lf", c) == 2);
    until(() => kept("lf") !is null, "what was said to a session made here never came");
    until(() => has(c) > before, "NATS does not say the session has what came to it");
    had = has(c);
    foreach (_; 0 .. 160) { pass(); Thread.sleep(100.msecs); }
    assert(has(c) == had, "what a session said it has was lost as its ask ended: " ~ had.to!string ~ ", then " ~ has(c).to!string);
    assert(made(c) == first_, "what NATS keeps of a session was made again as its ask ended");
    assert(say("lg", c) >= 1);
    until(() => kept("lg") !is null, "what was said to a session whose ask ended never came");

    // 「[Opus 5.6] What came just before an ask ended is taken from the list after it: the ask is over, and what」
    // 「[Opus 5.6] NATS's client held of it is let go. That it landed is still said to NATS, and touches none of」
    // 「[Opus 5.6] that (Makefile, WATCHED). An ask here lasts 12 seconds; nobody passes for 20.」
    until(() => holds() == 1, "what came is still on NATS");
    assert(say("m136", c) == 2);
    Thread.sleep(20.seconds);
    assert(kept("m136") is null, "it was handed on with nobody passing");
    until(() => kept("m136") !is null, "what came before an ask ended was never handed on");
    until(() => holds() == 1, "what came before an ask ended is still on NATS after it landed");
    // 「[Opus 5.6] A NATS that takes nothing of this mycelia for a while, and then does: once it does not know its」
    // 「[Opus 5.6] key, and once it answers a subscription with an error NATS's client does not know. What it」
    // 「[Opus 5.6] refused with is said meanwhile, and what is said to a session after it comes.」
    void again() {
        kill(server);
        wait(server);
        auto more = File(home ~ "/nats.log", "a");
        server = spawnProcess([environment.get("NATS", "nats-server"), "-c", home ~ "/nats.conf"], File("/dev/null"), more, more);
    }
    string whyNot() {
        char[2048] buf = 0;
        carry_why(buf.ptr, buf.length);
        return buf.ptr.fromStringz.idup;
    }
    string[] never;
    void refusedFor(string id, string word) {
        again();
        bool said_;
        foreach (_; 0 .. 150) { pass(); if (whyNot().canFind(word)) said_ = true; Thread.sleep(100.msecs); }
        if (!said_) never ~= "why NATS refused was not said: " ~ word ~ "; it said: " ~ whyNot();
        takes(nkeyOf(laye.public_));
        again();
        auto by = MonoTime.currTime + 40.seconds;
        while (say(id, c) < 0) { assert(MonoTime.currTime < by, "NATS did not come back"); Thread.sleep(200.msecs); }
        while (kept(id) is null && MonoTime.currTime < by) { pass(); Thread.sleep(100.msecs); }
        if (kept(id) is null) never ~= "nothing came any more once NATS had refused with: " ~ word ~ "; it said: " ~ whyNot();
    }
    takes(nkeyOf(first));
    refusedFor("m137a", "Authorization Violation");
    takes(nkeyOf(laye.public_), "max_subscriptions: 1\n");
    refusedFor("m137b", "maximum subscriptions exceeded");
    // 「[Opus 5.6] A NATS that is there and takes nothing. mycelia's one loop says to it what landed, and does not」
    // 「[Opus 5.6] wait for it longer than it waits for anything of NATS; what comes after NATS takes again, comes.」
    import core.sys.posix.signal : SIGCONT, SIGSTOP;
    __gshared long longest, tried;
    __gshared char[256] stood = 0;
    __gshared bool ended_;
    kill(server, SIGSTOP);
    auto confirms = new Thread({
        char[256] not = 0;
        auto end = MonoTime.currTime + 30.seconds;
        while (stood[0] == 0 && MonoTime.currTime < end) {
            auto from = MonoTime.currTime;
            carry_done(test_answered(), 1, "", not.ptr, not.length);
            auto took = (MonoTime.currTime - from).total!"msecs";
            if (took > longest) longest = took;
            tried++;
            stood[] = not[];
        }
        ended_ = true;
    });
    confirms.isDaemon = true;
    confirms.start();
    foreach (_; 0 .. 400) { if (ended_) break; Thread.sleep(100.msecs); }
    immutable stands = !ended_, answered = tried;
    kill(server, SIGCONT);
    if (stands) never ~= "a NATS that takes nothing held mycelia for 40 seconds, at answer " ~ answered.to!string;
    else {
        if (stood[0] == 0) never ~= "NATS took " ~ answered.to!string ~ " answers while it stood still, so this shows nothing";
        if (longest > 6000) never ~= "a NATS that takes nothing held mycelia for " ~ longest.to!string ~ " ms";
        auto by = MonoTime.currTime + 60.seconds;
        while (say("m137c", c) < 0) { assert(MonoTime.currTime < by, "NATS did not come back"); Thread.sleep(200.msecs); }
        while (kept("m137c") is null && MonoTime.currTime < by) { pass(); Thread.sleep(100.msecs); }
        if (kept("m137c") is null) never ~= "nothing came any more once NATS had stood still; it said: " ~ whyNot();
    }

    // "make it so the system cannot lie"
    // 「[Opus 5.6] What does not read is answered as that, and is not shown to a session as something else.」
    void no(string id, string answer, string word, string what) {
        if (!answer.canFind(`"landed":false`) || !answer.canFind(word)) never ~= what ~ ": " ~ answer;
        if (kept(id) !is null) never ~= what ~ ", and it was put before its session: " ~ kept(id);
    }
    until(() => asked("ra", a) == yes("ra"), "what was asked after NATS stood still was never answered as landed");
    foreach (i, time; [`1766660000`, `null`, `""`, `"tomorrow, at noon !!"`, `"2126-13-45T99:00:00Z"`]) {
        auto id = "rb" ~ i.to!string;
        no(id, askedAs(a, says(id, a)[0 .. $ - 1] ~ `,"until":` ~ time ~ `}`), "does not read", "a time that does not read, " ~ time ~ ", was taken for one");
    }
    foreach (i, more; [``, `,"name":"Fia to Maria"`, `,"name":"Fia to Maria","note":{"text":"send it"}`, `,"name":"","note":""`]) {
        auto id = "rc" ~ i.to!string;
        no(id, askedAs(a, `{"id":"` ~ id ~ `","did":"` ~ a ~ `"` ~ more ~ `}`), "what it says", "what says nothing that reads was taken for news, " ~ more);
    }
    // 「[Opus 5.6] laye has a message wait for its person again from the second its day ends (laye-said,」
    // 「[Opus 5.6] collected.rs, waits_again): it is over here in that second too.」
    {
        import std.datetime.systime : Clock;
        import std.datetime.timezone : UTC;
        if (!over(Clock.currTime(UTC()).toISOExtString()[0 .. 19] ~ "Z")) never ~= "a day that ends in this second is not over";
    }
    // 「[Opus 5.6] Two ids that ground's store would cut to the same one are not one message.」
    {
        import std.array : replicate;
        auto long_ = "f".replicate(300);
        no(long_, asked(long_ ~ "1", a), "longer", "an id longer than ground's store is given was taken");
    }

    // "An **ERROR** is a first-class primitive. Error is data."
    // 「[Opus 5.6] Why ground's store did not answer, or did not take it, is said in SQLite's own words. That」
    // 「[Opus 5.6] it could not be read is not that the message is not there: `ra` landed.」
    sql("ALTER TABLE attestations RENAME TO away");
    sql("CREATE VIEW attestations AS SELECT abs(-9223372036854775808) AS id");
    auto unasked = asked("ra", a);
    sql("DROP VIEW attestations");
    auto away = asked("rd", a);
    sql("ALTER TABLE away RENAME TO attestations");
    sql("CREATE TRIGGER full BEFORE INSERT ON attestations BEGIN SELECT RAISE(ABORT, 'no room left on it'); END");
    auto untaken = asked("re", a);
    sql("DROP TRIGGER full");
    if (!unasked.canFind("integer overflow")) never ~= "a store that failed as it was read is not said to have: " ~ unasked;
    no("rd", away, "no such table: attestations", "why ground's store did not take the question is not said");
    no("re", untaken, "no room left on it", "why ground's store did not take a message is not said");

    // 「[Opus 5.6] A session whose file or key does not read is not one that does not run.」
    write(home ~ "/.claude/sessions/aa.json", `{"sessionId":`);
    foreach (_; 0 .. 10) { pass(); Thread.sleep(100.msecs); }
    no("rf", asked("rf", a), "aa.json", "a session's file that does not read is said to be a session that does not run");
    starts("aa");
    write(home ~ "/.qntx/sessions/aa/key", "not a key\n");
    no("rg", asked("rg", a), `aa\/key: the key was not read`, "a session's key that does not read is said to be a session that does not run");
    secret(home ~ "/.qntx/sessions/aa/key", "1");
    until(() => asked("rf", a) == yes("rf"), "what waited for a session's file to read never landed");

    // "It lands in front of the user, contextually at the exact point of interaction as it happens."
    // 「[Opus 5.6] A no that laye was not told is in the log. mycelia has room for 256; what comes after says」
    // 「[Opus 5.6] nowhere to answer.」
    string logged(void delegate() run) {
        import core.stdc.stdio : fflush, stderr;
        import core.sys.posix.fcntl : open, O_CREAT, O_TRUNC, O_WRONLY;
        import core.sys.posix.unistd : close, dup, dup2;
        import std.file : readText;
        auto at = home ~ "/said.log";
        fflush(stderr);
        auto was = dup(2), to_ = open(at.toStringz, O_CREAT | O_TRUNC | O_WRONLY, 384);
        assert(was >= 0 && to_ >= 0);
        dup2(to_, 2);
        close(to_);
        {
            scope (exit) { fflush(stderr); dup2(was, 2); close(was); }
            run();
        }
        return readText(at);
    }
    // "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
    // 「[Opus 5.6] The same day is over for what comes over the stream, which keeps it longer than the row does:」
    // 「[Opus 5.6] its person has it again by then, and can have taken it back.」
    auto stale = logged({
        assert(test_says(url.toStringz, nkey, &byLaye, under(c).toStringz, "sa".ptr,
            (says("sa", c)[0 .. $ - 1] ~ `,"until":"2026-12-25T00:00:00Z"}`).toStringz) >= 1, "NATS did not take what is past its day");
        foreach (_; 0 .. 50) { pass(); Thread.sleep(100.msecs); }
    });
    if (!stale.canFind("sa for " ~ c ~ " is not handed on: its time on the row was over")) never ~= "what is past its day came over the stream and is not refused: " ~ stale;
    if (kept("sa") !is null) never ~= "what is past its day came over the stream and was put before its session";

    auto whole = logged({
        assert(test_tells(("handed." ~ a["did:key:".length .. $]).toStringz, "{}", 300), "NATS did not take what is asked");
        foreach (_; 0 .. 20) { Thread.sleep(100.msecs); pass(); }
    });
    if (!whole.canFind("as many messages as it has room for")) never ~= "what mycelia had no room for, and could not answer, is not in its log";

    // 「[Opus 5.6] A NATS that does not let mycelia hear what is asked says so once, beside the asking, and」
    // 「[Opus 5.6] nothing comes. It is said, and heard again once NATS lets it.」
    takes(nkeyOf(laye.public_), "", ", permissions: { subscribe: { deny: [\"handed.>\"] } }");
    again();
    bool forbidden;
    foreach (_; 0 .. 200) { pass(); if (whyNot().canFind("Permissions Violation")) { forbidden = true; break; } Thread.sleep(100.msecs); }
    if (!forbidden) never ~= "that NATS forbids what is asked of a session here is not said; it said: " ~ whyNot();
    takes(nkeyOf(laye.public_));
    again();
    until(() => asked("rh", a) == yes("rh"), "nothing asked was heard any more once NATS allowed it again");
    until(() => whyNot().length == 0, "that NATS forbade it is said after it allowed it");

    // 「[Opus 5.6] A NATS whose streams answer nothing holds up what is asked of no session: five start at」
    // 「[Opus 5.6] once, and each of those waits its three seconds for the stream.」
    string[] more_;
    void another(string name, string last) {
        mkdirRecurse(home ~ "/.qntx/sessions/" ~ name);
        secret(home ~ "/.qntx/sessions/" ~ name ~ "/key", last);
        more_ ~= didOf(home ~ "/.qntx/sessions/" ~ name ~ "/key");
        starts(name);
    }
    takes(nkeyOf(laye.public_), "", ", permissions: { publish: { deny: [\"$JS.>\"] } }");
    again();
    until(() => asked("ri", a) == yes("ri"), "what was asked with no stream to be had was never answered as landed");
    foreach (last; ["5", "6", "7", "8", "9"]) another("e" ~ last, last);
    auto began = MonoTime.currTime;
    foreach (i, did; more_) until(() => asked("rj" ~ i.to!string, did) == yes("rj" ~ i.to!string), "a session that started with no stream to be had was never listened for");
    auto took_ = (MonoTime.currTime - began).total!"msecs";
    if (took_ > 9000) never ~= "a stream that answers nothing held up what is asked of the sessions here for " ~ took_.to!string ~ " ms";
    takes(nkeyOf(laye.public_));
    again();
    until(() => asked("rk", a) == yes("rk"), "NATS did not come back");

    // 「[Opus 5.6] Here 8 are asked for on the stream and 10 are listened for (Makefile, carry_watched.o). With」
    // 「[Opus 5.6] 11 that run, the ninth and the tenth are answered for as the others are; one is not, which」
    // 「[Opus 5.6] laye is told by NATS, and mycelia's log says.」
    auto over_ = logged({
        foreach (last; ["a", "b", "c"]) another("e" ~ last, last);
        foreach (_; 0 .. 60) { pass(); Thread.sleep(100.msecs); }
    });
    int answered_, refused_;
    string other;
    foreach (i, did; [a, b, c] ~ more_) {
        auto id = "rl" ~ i.to!string, answer = asked(id, did);
        if (answer == yes(id)) answered_++;
        else if (answer == refused) refused_++;
        else other ~= answer ~ " ";
    }
    if (answered_ != 10 || refused_ != 1)
        never ~= "of 11 sessions " ~ answered_.to!string ~ " were answered for and " ~ refused_.to!string ~ " refused; " ~ other;
    if (!over_.canFind("1 sessions more run here than")) never ~= "that one session more runs than mycelia has room for is not in its log";
    import std.array : join;
    assert(never.length == 0, never.join("\n"));
}
