module hands_run_test;

// "yes, i want to reach any agent from anywhere"
//
// 「[Opus 5.6] Against a nats-server of the test's own ($NATS, or the one on PATH): what laye asks of an」
// 「[Opus 5.6] agent that is named with a program is handed to that program, and laye is answered as it ended.」

import carried : answerOf, carriedFrom, nkeyOf, pass;
import hands : again, agentsOf, lasts, unrunnable;

extern (C) {
    alias Signs = int function(const(char)*, ubyte*) nothrow @nogc;
    int test_asks(const(char)* url, const(char)* nkey, Signs s, const(char)* under, const(char)* what);
    int test_answer(char* out_, int size);
}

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
    import core.time : Duration, MonoTime, msecs, seconds;
    import dq.sign : readKey;
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    import std.algorithm : canFind;
    import std.conv : octal, to;
    import std.file : append, exists, mkdirRecurse, readText, remove, rmdirRecurse, setAttributes, tempDir, write;
    import std.json : parseJSON;
    import std.process : environment, kill, spawnProcess, thisProcessID, wait;
    import std.socket : InternetAddress, TcpSocket;
    import std.stdio : File, stderr;
    import std.string : splitLines, toStringz;
    import zbuf : ZBuf;

    string[] refused;
    auto two = agentsOf("did:key:z6MkA=/a/b  did:key:z6MkB=/c=d", refused);
    assert(two.length == 2 && refused.length == 0, two.to!string);
    assert(two[0].did == "did:key:z6MkA" && two[0].program == "/a/b" && two[1].program == "/c=d", two.to!string);
    assert(agentsOf("", refused).length == 0 && refused.length == 0);
    assert(agentsOf("Maria=/a did:key:=/a did:key:z6MkA did:key:z6MkA=b", refused).length == 0 && refused.length == 4, refused.to!string);

    auto home = tempDir ~ "/mycelia-hands-" ~ thisProcessID.to!string;
    mkdirRecurse(home ~ "/.qntx");
    scope (exit) rmdirRecurse(home);
    environment["HOME"] = home;
    write(home ~ "/.qntx/key", "0000000000000000000000000000000000000000000000000000000000000000\n");
    setAttributes(home ~ "/.qntx/key", octal!600);
    SacredError why;
    assert(readKey((home ~ "/.qntx/key").toStringz, laye, why));
    string me;
    {
        ZBuf did;
        putDID(did, laye.public_);
        me = did.slice().idup;
    }

    // 「[Opus 5.6] The far agent's program: it keeps what it was given, and does what `does` says.」
    auto program = home ~ "/hands", got = home ~ "/got", does = home ~ "/does";
    write(program, "#!/bin/sh\ncat >> '" ~ got ~ "'\n. '" ~ does ~ "'\n");
    setAttributes(program, octal!700);
    string[] given() { return got.exists ? readText(got).splitLines : null; }

    auto free = new TcpSocket;
    free.bind(new InternetAddress("127.0.0.1", 0));
    auto port = free.localAddress.toPortString;
    free.close();
    auto url = "nats://127.0.0.1:" ~ port;
    write(home ~ "/nats.conf", "listen: \"127.0.0.1:" ~ port ~ "\"\njetstream { store_dir: \"" ~ home ~ "/nats\" }\n"
        ~ "authorization { users: [ { nkey: " ~ nkeyOf(laye.public_) ~ " } ] }\n");
    environment["MYCELIA_NATS"] = url;
    enum far = "did:key:z6MkFar", nowhere = "did:key:z6MkNowhere";
    environment["MYCELIA_AGENTS"] = far ~ "=" ~ program ~ " " ~ nowhere ~ "=" ~ home ~ "/is-not-there";
    carriedFrom(home);
    auto log = File(home ~ "/nats.log", "w");
    auto server = spawnProcess([environment.get("NATS", "nats-server"), "-c", home ~ "/nats.conf"], File("/dev/null"), log, log);
    scope (exit) { kill(server); wait(server); }

    auto nkey = nkeyOf(laye.public_).toStringz;
    Duration longest;
    void passes() {
        auto from = MonoTime.currTime;
        pass();
        if (MonoTime.currTime - from > longest) longest = MonoTime.currTime - from;
    }
    bool asks(string id, string did, string more = "") {
        return test_asks(url.toStringz, nkey, &byLaye, ("handed." ~ did["did:key:".length .. $]).toStringz,
            (`{"id":"` ~ id ~ `","did":"` ~ did ~ `","to":"Far","name":"Maria to Far","note":"look at \"the\" disk"` ~ more ~ `}`).toStringz) != 0;
    }
    string answer(int within = 10) {
        char[2048] buf = void;
        auto by = MonoTime.currTime + within.seconds;
        while (MonoTime.currTime < by) {
            passes();
            auto n = test_answer(buf.ptr, buf.length);
            if (n < 0) return "nobody listens";
            if (n > 0) return buf[0 .. n].idup;
            Thread.sleep(20.msecs);
        }
        return "no answer";
    }
    string asked(string id, string did, string more = "") {
        char[2048] buf = void;
        while (test_answer(buf.ptr, buf.length) != 0) {}
        return asks(id, did, more) ? answer() : null;
    }

    // 「[Opus 5.6] It is listened for with no session of it here, and what is said lands as the program says.」
    write(does, "exit 0\n");
    auto by = MonoTime.currTime + 40.seconds;
    string first;
    while ((first = asked("a1", far)) != answerOf("a1", null, me)) {
        assert(MonoTime.currTime < by, "what was asked of an agent with a program was never answered as landed: " ~ first);
        Thread.sleep(100.msecs);
    }
    auto told = parseJSON(given()[$ - 1]);
    assert(told["id"].str == "a1" && told["detail"].str == `Maria to Far: look at "the" disk` && "until" !in told, given()[$ - 1]);
    // 「[Opus 5.6] A message with a time says it to the program, also once that is over: what landed before is」
    // 「[Opus 5.6] the program's to know.」
    asked("a2", far, `,"until":"2025-12-25T00:00:00Z"`);
    assert(parseJSON(given()[$ - 1])["until"].str == "2025-12-25T00:00:00Z", given()[$ - 1]);

    // "make it so the system cannot lie"
    // 「[Opus 5.6] Not handed on: laye is told why, in the program's own words, and the same at its next asks,」
    // 「[Opus 5.6] without the program run for each. After a while it is run again.」
    write(does, "echo 'no RCA is under way'\necho 'on t' >&2\nexit 3\n");
    auto before = given().length;
    auto no = answerOf("b1", "no RCA is under way\non t", me);
    assert(asked("b1", far) == no, "why the program did not hand it on is not said");
    foreach (_; 0 .. 3) assert(asked("b1", far) == no, "asked again, it is answered otherwise");
    assert(given().length == before + 1, "the program was run for each ask: " ~ (given().length - before).to!string);
    write(does, "exit 0\n");
    assert(asked("b2", far) == answerOf("b2", null, me), "one that did not land keeps another from landing");
    again = 0.seconds;
    assert(asked("b1", far) == answerOf("b1", null, me), "what did not land at first never does");
    write(does, "exit 7\n");
    assert(asked("b3", far) == answerOf("b3", program ~ " ended with 7 and did not say why", me), "an end with no word is not said as one");

    // 「[Opus 5.6] A program that is not there is said, and is no dead child of mycelia's.」
    auto absent = asked("c1", nowhere);
    assert(absent == answerOf("c1", unrunnable(home ~ "/is-not-there"), me) && absent.canFind("is-not-there"), absent);

    // "its loop can stall ?"
    // 「[Opus 5.6] One that hangs, with a child of its own that holds what it prints: the loop goes on, asks for」
    // 「[Opus 5.6] the same meanwhile are each answered as it is stopped, and what came after it lands.」
    lasts = 2.seconds;
    longest = 0.seconds;
    write(does, "if grep -q -F d1 '" ~ got ~ "' && [ ! -e '" ~ home ~ "/hung' ]; then touch '" ~ home ~ "/hung'; sleep 8 & sleep 8; fi\nexit 0\n");
    assert(asks("d1", far) && asks("d1", far) && asks("d2", far));
    string[] all;
    foreach (_; 0 .. 3) all ~= answer();
    auto stopped = answerOf("d1", program ~ " did not hand it on within 2 seconds", me);
    assert(all == [stopped, stopped, answerOf("d2", null, me)], all.to!string);
    assert(longest < 1.seconds, "a program that hung held mycelia for " ~ longest.to!string);
    stderr.writeln("hands: 0 failed");
}
