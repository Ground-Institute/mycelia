module deploys_run_test;

// "and why not have something like dq {node} {project} {PR} in order to have it talk to Mycelia or etcd or however we want to make the deployment available universally across the cluster"
// "so, think about how it can fail as well"
// 「[Opus 5.5] Deploys read, run: against the etcd the test starts (deploys_run_test.sh), as T, whose」
// 「[Opus 5.5] pbt names the service layedev. What puts.d would be asked is kept here instead.」

import deploys : deploysFrom, handTo, isReady, namesOf, pass, taking;
import core.stdc.stdio : printf;

__gshared int failed;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

__gshared char[1 << 18] answer = void;

// 「[Opus 5.5] The member that answers: the last the test names.」
string live() {
    import deploys : endpointsOf;
    import etcd : endpointsNamed;
    auto all = endpointsOf(endpointsNamed());
    return all[$ - 1];
}

// 「[Opus 5.5] etcd, asked as root, as the node asked for a deploy would put one.」
bool asked(const(char)[] path, const(char)[] body_, out size_t len) {
    import backlog : signInBodyInto;
    import std.file : readText;
    import std.process : environment;
    import std.string : strip;
    import http : httpPostInto;
    import json : jsonString;
    auto at = live();
    auto password = readText(environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"]).strip;
    char[512] signIn = 0;
    auto sn = signInBodyInto("root", password, signIn[]);
    auto let = httpPostInto(at ~ "/v3/auth/authenticate", signIn[0 .. sn], cast(const(char)[]) null, answer[]);
    if (let.code != 0 || let.status != 200) return false;
    auto given = jsonString(answer[0 .. let.len], "token").idup;
    auto r = httpPostInto(at ~ path, body_, given, answer[]);
    len = r.len;
    return r.code == 0 && r.status == 200 && !r.overran;
}

bool put(const(char)[] key, const(char)[] value) {
    import deploys : b64;
    size_t len;
    return asked("/v3/kv/put", `{"key":"` ~ b64(key) ~ `","value":"` ~ b64(value) ~ `"}`, len);
}

// 「[Opus 5.5] The value etcd holds at key, or null: the key is not there.」
string held(const(char)[] key) {
    import deploys : b64;
    import etcd : valueInto;
    size_t len;
    if (!asked("/v3/kv/range", `{"key":"` ~ b64(key) ~ `"}`, len)) return "etcd did not answer";
    auto value = new char[len + 1];
    auto n = valueInto(answer[0 .. len], value);
    return n == size_t.max ? null : value[0 .. n].idup;
}

// 「[Opus 5.6] Whether etcd takes the key out by itself: it is held under a lease.」
bool ends(const(char)[] key) {
    import deploys : b64;
    import json : jsonString;
    size_t len;
    return asked("/v3/kv/range", `{"key":"` ~ b64(key) ~ `"}`, len) && jsonString(answer[0 .. len], "lease").length > 0;
}

bool says(string outcome, string what) {
    import std.algorithm : canFind;
    return outcome !is null && outcome.canFind(what);
}

// 「[Opus 5.5] What deployNow was asked, in order. A project named refused/it is refused; any」
// 「[Opus 5.5] other is done.」
__gshared string[] calls;
__gshared bool ready_;
__gshared string race;

string standIn(const(char)[] asked, const(char)[] origin, const(char)[] place, const(char)[] machine) {
    calls ~= (asked ~ " " ~ origin ~ " " ~ place ~ " " ~ machine).idup;
    // 「[Opus 5.5] The key is asked again while what it asked is done.」
    if (origin == "a/race" && race.length) {
        put("/deploy/T/a/race", race);
        race = null;
    }
    if (origin == "refused/it") return "0\nthe machine's pbt does not say this machine serves refused/it";
    return ("200\n" ~ origin ~ " follows pull request " ~ asked ~ "\n").idup;
}

bool readyNow() { return ready_; }
string[] namesNow() { return ["layedev", "T"]; }

// 「[Opus 5.5] One pass, and its asks moved along until it is through, ten seconds at most.」
void passOnce(long now = 0) {
    import asks : turn, waitAsks;
    import core.time : MonoTime, seconds;
    pass(now);
    // 「[Opus 5.6] By the clock: a wait ends at each answer, so a count of waits is not seconds.」
    auto until = MonoTime.currTime + 10.seconds;
    while (MonoTime.currTime < until) {
        turn();
        if (!taking()) return;
        waitAsks(-1, 100);
    }
    check(false, "the pass was through within ten seconds");
}

// 「[Opus 5.5] Passes, as the loop's would: the first member answers nobody.」
void passes(int n = 3) {
    foreach (_; 0 .. n) passOnce();
}

int main() {
    import std.conv : to;
    handTo = &standIn;
    isReady = &readyNow;
    namesOf = &namesNow;
    deploysFrom();

    check(put("/deploy/T/teranos/QNTX", "2064 first-ask"), "a deploy of teranos/QNTX 2064 was asked of T");

    // 「[Opus 5.5] Before the first round, what T serves is not known: nothing is read.」
    passes();
    check(calls.length == 0 && held("/deploy/T/teranos/QNTX") == "2064 first-ask", "before the first round it is neither done nor taken");

    ready_ = true;
    passes();
    check(calls == ["2064 teranos/QNTX T T"], "after it, puts is asked for 2064 of teranos/QNTX, of T, once");
    check(held("/deploy/T/teranos/QNTX") is null, "the key is taken out");
    auto came = held("/deployed/T/teranos/QNTX");
    check(says(came, `"id":"first-ask"`) && says(came, `"done":true`) && says(came, `"machine":"T"`)
        && says(came, "follows pull request 2064"), "what came of it is under /deployed/ with the id it was asked with: " ~ came);
    check(ends("/deployed/T/teranos/QNTX"), "what came of it does not stay for ever: etcd takes it out");

    passes();
    check(calls.length == 1, "a deploy is done once");

    // 「[Opus 5.5] A service named in the pbt is asked by its name.」
    check(put("/deploy/layedev/Ground-Institute/laye", "5"), "laye 5 was asked of layedev");
    passes();
    check(calls.length == 2 && calls[1] == "5 Ground-Institute/laye layedev T", "puts is asked for it of layedev");

    // 「[Opus 5.5] What puts refuses is taken out, and why is said for the asker.」
    check(put("/deploy/T/refused/it", "9 r1"), "a project T does not serve was asked");
    passes();
    came = held("/deployed/T/refused/it");
    check(held("/deploy/T/refused/it") is null && says(came, `"done":false`) && says(came, "does not say this machine serves"),
        "it is taken out, and /deployed/ says why nothing was done: " ~ came);

    // 「[Opus 5.5] A key that names no project, and a value that asks for nothing, are taken out.」
    check(put("/deploy/T/teranos", "7"), "a key that names no project was put");
    check(put("/deploy/T/a/b", "the newest"), "a deploy that asks for no number was put");
    auto before = calls.length;
    passes();
    check(calls.length == before && held("/deploy/T/teranos") is null && held("/deploy/T/a/b") is null,
        "both are taken out, and puts is asked nothing");
    check(says(held("/deployed/T/teranos"), "names no project") && says(held("/deployed/T/a/b"), "neither a pull request"),
        "and /deployed/ says why");

    // 「[Opus 5.5] Another machine's deploys are not T's.」
    check(put("/deploy/K/teranos/QNTX", "9"), "a deploy was asked of K");
    passes();
    check(held("/deploy/K/teranos/QNTX") == "9", "T leaves it in etcd");

    // 「[Opus 5.5] The longest names a key holds: mycelia ended on one before.」
    {
        string a, b;
        foreach (_; 0 .. 100) { a ~= "a"; b ~= "b"; }
        check(put("/deploy/T/" ~ a ~ "/" ~ b, "123456789"), "a deploy with the longest names was asked");
        passes();
        check(calls[$ - 1] == "123456789 " ~ a ~ "/" ~ b ~ " T T", "puts is asked for it, and mycelia runs on");
    }

    // 「[Opus 5.5] An ask written again while the first is done is left, and done next.」
    check(put("/deploy/T/a/race", "1 one"), "a/race 1 was asked");
    race = "2 two";
    before = calls.length;
    passes();
    check(calls.length >= before + 2 && calls[before] == "1 a/race T T" && calls[before + 1] == "2 a/race T T",
        "the first is done, and the second, written meanwhile, after it");
    check(held("/deploy/T/a/race") is null && says(held("/deployed/T/a/race"), `"id":"two"`),
        "the key is taken out once the second is done");

    // 「[Opus 5.5] More keys than a pass reads are read at the next.」
    foreach (i; 0 .. 70) put("/deploy/T/many/p" ~ i.to!string, "3");
    before = calls.length;
    passes(8);
    size_t left;
    foreach (i; 0 .. 70) if (held("/deploy/T/many/p" ~ i.to!string) !is null) left++;
    check(calls.length == before + 70 && left == 0, "all seventy are done and taken out, over more than one pass");

    // 「[Opus 5.5] A value longer than mycelia reads is taken out, and said.」
    {
        auto big = new char[1 << 17];
        big[] = '1';
        check(put("/deploy/T/big/one", big), "a deploy holding 128 KiB was put");
        before = calls.length;
        passes();
        check(calls.length == before && held("/deploy/T/big/one") is null && says(held("/deployed/T/big/one"), "longer than mycelia reads"),
            "it is taken out, nothing is done, and /deployed/ says why");
    }

    // 「[Opus 5.5] What etcd gave mycelia to ask with lasts a second here: the pass after that is」
    // 「[Opus 5.5] refused, and the next is let in again.」
    {
        import core.sys.posix.unistd : sleep;
        check(put("/deploy/T/abcd-nl/raven", "9"), "raven 9 was asked of T");
        sleep(3);
        passes();
        check(calls[$ - 1] == "9 abcd-nl/raven T T" && held("/deploy/T/abcd-nl/raven") is null, "it is done once mycelia is let in again");
    }

    // "regardless of policy, we are being terribly inefficient"
    // 「[Opus 5.6] A machine whose rounds are 300 seconds apart: read at the round, not between two, and」
    // 「[Opus 5.6] over a connection that is gone when the round is.」
    {
        import asks : allAsked = asked, opened;
        import std.process : environment;
        environment["MYCELIA_ETCD_EVERY"] = "300";
        deploysFrom();
        // 「[Opus 5.6] The first member answers nobody: each round goes once more, a minute later, at the」
        // 「[Opus 5.6] next one. The first to get there takes up the connection the passes above kept.」
        passOnce(2700);
        passOnce(2760);
        before = calls.length;
        auto asks_ = allAsked();
        passOnce(3300);
        check(allAsked() - asks_ == 1, "a round begins at the first member, which answers nobody");
        passOnce(3301);
        passOnce(3359);
        check(allAsked() - asks_ == 1, "and nobody is asked again within the minute");
        asks_ = allAsked();
        auto opened_ = opened();
        passOnce(3360);
        check(allAsked() - asks_ == 3 && opened() - opened_ == 3, "a round lets its user in and reads two names, each over a connection of its own, so the round before kept none: "
            ~ (allAsked() - asks_).to!string ~ " asked, " ~ (opened() - opened_).to!string ~ " opened");
        check(put("/deploy/T/far/apart", "8 far"), "far/apart 8 was asked of T after its round");
        asks_ = allAsked();
        foreach (now; [3361, 3420, 3500, 3599]) passOnce(now);
        check(allAsked() == asks_ && calls.length == before, "between two rounds etcd is asked nothing");
        passOnce(3602);
        passOnce(3662);
        check(calls.length == before + 1 && calls[$ - 1] == "8 far/apart T T" && held("/deploy/T/far/apart") is null,
            "the next round does it and takes it out");
        environment["MYCELIA_ETCD_EVERY"] = "often";
        deploysFrom();
        asks_ = allAsked();
        foreach (now; [4000, 4001]) passOnce(now);
        check(allAsked() - asks_ >= 4, "what names no seconds changes nothing: each pass reads");
    }

    printf("deploys: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
