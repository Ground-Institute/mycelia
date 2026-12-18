module running_run_test;

// "Mycelia owns readings / it puts them in etcd"
// 「[Fable 5.2] The sessions that run, said: against the etcd the test starts (deploys_run_test.sh),」
// 「[Fable 5.2] whose first member answers nobody, with a home of its own.」

import core.stdc.stdio : printf;
import running : asking, changes, leaseOf, pass, PREFIX, READING, readingJson, runningFrom, stands;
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

// 「[Opus 5.5] What stands at /machine/T: the reading and its lease. Both empty where nothing does.」
string[2] reading() {
    import deploys : b64;
    import std.base64 : Base64;
    import std.json : parseJSON;
    auto said = parseJSON(asked("/v3/kv/range", `{"key":"` ~ b64(READING ~ "T") ~ `"}`));
    if (auto kvs = "kvs" in said)
        foreach (kv; kvs.array)
            return [cast(string) Base64.decode(kv["value"].str).idup, "lease" in kv ? kv["lease"].str : ""];
    return ["", ""];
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
    check(readingJson("0\nmycelia has not read the machine yet") is null, "and before the first, none is");

    runningFrom(home);
    rounds();
    check(held().length == 0, "where none runs none is said");
    check(reading()[0].length == 0, "nothing is said of a machine not read yet");

    // "Mycelia owns readings / it puts them in etcd"
    {
        import core.stdc.time : time;
        import machine : beat, machineNow;
        import std.json : parseJSON;
        auto was = cast(long) time(null);
        beat(home, was);
        rounds();
        auto first = reading();
        check(first[0].length && parseJSON(first[0])["at"].integer == was, "what the machine has is said, with when it was read");
        check(first[0].length && ("load" in parseJSON(first[0])) !is null, "and its load");
        check(first[1].length > 0, "under a lease");
        {
            import ready : NOT_READY, READY, WORKING;
            auto says = parseJSON(first[0])["says"].str;
            check(says == READY || says == WORKING || says == NOT_READY, "and the machine says one of the three: " ~ says);
        }
        beat(home, was + 15);
        rounds();
        check(parseJSON(reading()[0])["at"].integer == was + 15, "and the next reading stands in its place");
        asked("/v3/lease/revoke", `{"ID":"` ~ reading()[1] ~ `"}`);
        check(reading()[0].length == 0, "with the lease gone the machine says nothing");
        rounds();
        check(reading()[0].length > 0, "and says it again when it is back");
    }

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
    printf("running: %d failed\n", failed);
    return failed ? 1 : 0;
}
