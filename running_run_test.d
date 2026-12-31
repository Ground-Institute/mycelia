module running_run_test;

// 「[Fable 5.2] The sessions that run, said: against the etcd the test starts (deploys_run_test.sh),」
// 「[Fable 5.2] whose first member answers nobody, with a home of its own.」

import core.stdc.stdio : printf;
import running : asking, AWAY, changes, keyOf, leaseOf, pass, personAway, PREFIX, READINGS, runningFrom, stands;
import says : readingJson;
import std.conv : text, to;

__gshared int failed;
__gshared char[1 << 16] answer = void;
__gshared long clock = 1000;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

// 「[Fable 5.2] etcd, asked as root.」
string asked(const(char)[] path, const(char)[] body_) {
    import backlog : signInBodyInto;
    import deploys : endpointsOf;
    import etcd : endpointsNamed;
    import http : httpPostInto;
    import json : jsonString;
    import std.file : readText;
    import std.process : environment;
    import std.string : strip;
    auto at = endpointsOf(endpointsNamed())[$ - 1];
    char[512] signIn = 0;
    auto sn = signInBodyInto("root", readText(environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"]).strip, signIn[]);
    auto let = httpPostInto(at ~ "/v3/auth/authenticate", signIn[0 .. sn], cast(const(char)[]) null, answer[]);
    auto given = jsonString(answer[0 .. let.len], "token").idup;
    auto r = httpPostInto(at ~ path, body_, given, answer[]);
    return answer[0 .. r.len].idup;
}

// 「[Fable 5.2] What stands under /running/: a DID, the machine, and its lease, each.」
string[3][] held() {
    import deploys : b64;
    import std.base64 : Base64;
    import std.json : parseJSON;
    auto said = parseJSON(asked("/v3/kv/range", `{"key":"` ~ b64(PREFIX) ~ `","range_end":"` ~ b64("/running0") ~ `"}`));
    string[3][] all;
    if (auto kvs = "kvs" in said)
        foreach (kv; kvs.array) {
            auto key = cast(string) Base64.decode(kv["key"].str).idup;
            all ~= [key[PREFIX.length .. $], cast(string) Base64.decode(kv["value"].str).idup, "lease" in kv ? kv["lease"].str : ""];
        }
    return all;
}

// 「[Opus 5.6] The keys under /machine/, whosever they are.」
string[] readings() {
    import deploys : b64;
    import std.base64 : Base64;
    import std.json : parseJSON;
    auto said = parseJSON(asked("/v3/kv/range", `{"key":"` ~ b64(READINGS) ~ `","range_end":"` ~ b64("/machine0") ~ `","keys_only":true}`));
    string[] all;
    if (auto kvs = "kvs" in said) foreach (kv; kvs.array) all ~= cast(string) Base64.decode(kv["key"].str).idup;
    return all;
}

void puts(string key, string value) {
    import deploys : b64;
    asked("/v3/kv/put", `{"key":"` ~ b64(key) ~ `","value":"` ~ b64(value) ~ `"}`);
}

// 「[Opus 5.6] How many leases etcd keeps.」
size_t leases() {
    import std.json : parseJSON;
    auto said = parseJSON(asked("/v3/lease/leases", "{}"));
    auto all = "leases" in said;
    return all is null ? 0 : all.array.length;
}

void rounds(int n = 4) {
    import asks : turn, waitAsks;
    foreach (_; 0 .. n) {
        clock += 20;
        pass(clock);
        foreach (__; 0 .. 100) {
            turn();
            if (!asking()) break;
            waitAsks(-1, 100);
        }
        check(!asking(), "a round is through within ten seconds");
    }
}

int main() {
    import core.sys.posix.unistd : getpid;
    import std.file : mkdirRecurse, remove, rmdirRecurse, setAttributes, tempDir, write;
    string[] come, gone;
    changes(["a", "b"], ["b", "c"], come, gone);
    check(come == ["a"] && gone == ["c"], "who came and who went");
    check(leaseOf(`{"ID":"7587862"}`) == "7587862" && leaseOf(`{"error":"x"}`) is null, "a lease is read by its id");
    check(stands(`{"result":{"ID":"1","TTL":"60"}}`) && !stands(`{"result":{"ID":"1"}}`), "one that ended has no TTL");

    auto home = text(tempDir(), "/mycelia-running-", getpid());
    scope (exit) rmdirRecurse(home);
    mkdirRecurse(home ~ "/.claude/sessions");
    mkdirRecurse(home ~ "/.qntx/sessions/aa");
    enum ZERO = "0000000000000000000000000000000000000000000000000000000000000000";
    write(home ~ "/.qntx/sessions/aa/key", ZERO ~ "\n");
    setAttributes(home ~ "/.qntx/sessions/aa/key", 384);
    enum DID = "did:key:z6MkiTBz1ymuepAQ4HEHYSF1H8quG5GLVVQR3djdX3mDooWp";
    auto file = home ~ "/.claude/sessions/1.json";

    check(readingJson("200\nat 7\nwaiting_disk 0.6709\n") == `{"at":7,"waiting_disk":0.6709}`, "a reading is said as JSON");
    check(readingJson("200\nat 7\n", "i am not ready for work", "K is ill") == `{"says":"i am not ready for work","why":"K is ill","at":7}`,
        "and what the machine says of itself comes first");
    check(readingJson("200\nat 7\n", "i am not ready for work", "K is let be", "I am ready for work")
          == `{"says":"i am not ready for work","why":"K is let be","itself":"I am ready for work","at":7}`,
        "what the machine says apart from its services is said beside it");
    check(readingJson("200\nat 7\n", "i am not ready for work", "its person is using it; K is let be", "i am not ready for work", "its person is using it")
          == `{"says":"i am not ready for work","why":"its person is using it; K is let be","at":7}`,
        "and not where it is the same");
    check(readingJson("0\nmycelia has not read the machine yet") is null, "and before the first, none is");

    // "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
    // 「[Opus 5.6] What a mycelia from before kept, of this machine and of two whose names begin or go on」
    // 「[Opus 5.6] as this one's.」
    puts(READINGS ~ "T/0", `{"says":"I am ready for work"}`);
    puts(READINGS ~ "T/818", `{"says":"I am ready for work"}`);
    puts(READINGS ~ "T2/0", `{"says":"I am ready for work"}`);
    puts(READINGS ~ "K", `{"says":"I am ready for work"}`);
    check(readings().length == 4, "four readings of before stand in etcd");
    {
        import core.stdc.time : time;
        import machine : beat;
        beat(home, cast(long) time(null));
    }
    runningFrom(home);
    rounds();
    check(held().length == 0, "where none runs none is said");
    check(readings() == [READINGS ~ "K", READINGS ~ "T2/0"], text("this machine's readings are taken out, and no other's: ", readings()));
    check(leases() == 0, "and where none runs no lease is asked for");

    write(file, text(`{"pid":`, getpid(), `,"sessionId":"aa"}`));
    rounds();
    auto now = held();
    check(now.length == 1 && now[0][0] == DID && now[0][1] == "T", "one that runs is said by its key, with the machine");
    check(now.length == 1 && now[0][2].length > 0, "under a lease");

    // 「[Fable 5.2] The machine slept past its lease: etcd took it out, and it is said again.」
    asked("/v3/lease/revoke", `{"ID":"` ~ now[0][2] ~ `"}`);
    check(held().length == 0, "with the lease gone it is said no more");
    rounds();
    check(held().length == 1, "and is said again when the machine is back");

    remove(file);
    rounds();
    check(held().length == 0, "one that ended is taken out");
    check(readings().length == 2, "and no reading was put by any of it");

    // "so it should own it"
    // 「[Opus 5.6] The machine whose person is away is L here: its key is put as root, as L's mycelia would.」
    check(keyOf("did:key:z") == PREFIX ~ "did:key:z" && keyOf(AWAY ~ "L") == "/away/L", "a session stands under its prefix, a whole key as it is");
    bool known;
    check(!personAway(clock, known) && !known, "nobody is asked for, so nothing is known");
    {
        import std.process : environment;
        environment["MYCELIA_LEAVES_WHILE_AWAY"] = "L";
    }
    runningFrom(home);
    rounds();
    check(!personAway(clock, known) && known, "with no key of L its person is there");
    puts(AWAY ~ "L", "L");
    puts(AWAY ~ "L2", "L2");
    rounds();
    check(personAway(clock, known) && known, "with one its person is away");
    check(!personAway(clock + 600, known) && !known, "what was said ten minutes ago is not known now");
    {
        import deploys : b64;
        asked("/v3/kv/deleterange", `{"key":"` ~ b64(AWAY ~ "L") ~ `"}`);
    }
    rounds();
    check(!personAway(clock, known) && known, "and back once it is gone, whoever else is away");
    printf("running: %d failed\n", failed);
    return failed ? 1 : 0;
}
