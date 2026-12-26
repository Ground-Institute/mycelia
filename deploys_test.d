module deploys_test;

// 「[Opus 5.5] CTFE tests — failure shows as a compile error.」

// "dq {node} {project} {PR}"
import deploys : named, projectOf, askOf, idNamed, doneOf, quoted, outcomeOf, keysBody, keyBody, takeBody, succeeded, endpointsOf, everyOf, roundDue, Rounds;
import etcd : Stays, leaseBody;

const(char)[] projectSaid(const(char)[] key, const(char)[] node) {
    const(char)[] p;
    return projectOf(key, node, p) ? p : "none";
}

// 「[Opus 5.5] A key under one of this machine's names names the project asked for.」
static assert(projectSaid("/deploy/T/teranos/QNTX", "T") == "teranos/QNTX");
static assert(projectSaid("/deploy/devkq/teranos/QNTX", "devkq") == "teranos/QNTX");
static assert(projectSaid("/deploy/K/teranos/QNTX", "T") == "none", "another node's");
static assert(projectSaid("/deploy/TT/teranos/QNTX", "T") == "none", "a node whose name starts as this one's");
static assert(projectSaid("/deploy/T/teranos", "T") == "none", "no project");
static assert(projectSaid("/deploy/T/teranos/QNTX/more", "T") == "none", "more than a project");
static assert(projectSaid("/deploy/T/../QNTX", "T") == "none", "no name");
static assert(projectSaid("/backlog/T/teranos/QNTX", "T") == "none");

// 「[Opus 5.5] A name is a hundred characters at most, as GitHub's.」
string longName(size_t n) {
    string s;
    foreach (_; 0 .. n) s ~= "a";
    return s;
}
static assert(named(longName(100)) && !named(longName(101)));
static assert(named("dev-qpsk-stack") && named("Q") && !named(".hidden") && !named("a/b") && !named(""));

// 「[Opus 5.5] A value asks for a pull request by its number, or for main, with the id after it.」
string askSaid(const(char)[] value) {
    const(char)[] asked, id;
    return askOf(value, asked, id) ? (asked ~ "|" ~ id).idup : "none";
}
static assert(askSaid("2064\n") == "2064|");
static assert(askSaid(" 2064 ") == "2064|");
static assert(askSaid("main") == "main|");
static assert(askSaid("2064 0b5c-77aa") == "2064|0b5c-77aa");
static assert(askSaid("main 0b5c") == "main|0b5c");
static assert(askSaid("0") == "none" && askSaid("") == "none" && askSaid("12a") == "none");
static assert(askSaid("main branch now") == "none", "an id is one word");
static assert(askSaid("7 a/b") == "none", "an id is a-z, 0-9 and '-'");
static assert(askSaid("1234567890") == "none", "longer than a number mycelia reads");
static assert(!idNamed(longName(65)) && idNamed(longName(64)));

static assert(doneOf("/deploy/T/teranos/QNTX") == "/deployed/T/teranos/QNTX");
static assert(doneOf("/x") == "/deployed/unnamed");

static assert(quoted("a\"b\\c\n") == `"a\"b\\c\u000a"`);
static assert(outcomeOf("id1", "7", true, "it is", "2026-12-13 20:00Z", "T")
    == `{"id":"id1","asked":"7","done":true,"said":"it is","at":"2026-12-13 20:00Z","machine":"T"}`);

// 「[Opus 5.5] base64 of "/deploy/T/" and of "/deploy/T0"」
static assert(keysBody("T") == `{"key":"L2RlcGxveS9ULw==","range_end":"L2RlcGxveS9UMA==","keys_only":true,"limit":16}`);
static assert(keyBody("a2V5") == `{"key":"a2V5"}`);
// 「[Opus 5.5] base64 of "/deployed/x" and of "o"」
static assert(takeBody("a2V5", "7", "/deployed/x", "o", Stays.underLease("42"))
    == `{"compare":[{"key":"a2V5","result":"EQUAL","target":"MOD","mod_revision":"7"}],"success":[{"request_delete_range":{"key":"a2V5"}},{"request_put":{"key":"L2RlcGxveWVkL3g=","value":"bw==","lease":"42"}}]}`);
static assert(takeBody("a2V5", null, "/deployed/x", "o", Stays.untilTakenOut)
    == `{"success":[{"request_delete_range":{"key":"a2V5"}},{"request_put":{"key":"L2RlcGxveWVkL3g=","value":"bw=="}}]}`);

static assert(succeeded(`{"header":{},"succeeded":true,"responses":[]}`));
static assert(!succeeded(`{"header":{},"responses":[]}`), "etcd leaves out a false");

static assert(endpointsOf("http://a:2379, http://b:2379/") == ["http://a:2379", "http://b:2379"]);
static assert(endpointsOf("http://a:2379") == ["http://a:2379"]);
static assert(endpointsOf("") == []);

// "if we want to keep things longer that is an intentional act, not something the system should decide to just linger on."
// 「[Opus 5.6] A write that does not say how long it stays is no write.」
static assert(!__traits(compiles, takeBody("a2V5", "7", "/deployed/x", "o")));
static assert(!__traits(compiles, { Stays s; }));
static assert(leaseBody(86400) == `{"TTL":"86400"}`);

// "regardless of policy, we are being terribly inefficient"
static assert(everyOf("300") == 300 && everyOf("") == 0 && everyOf("often") == 0 && everyOf("-5") == 0 && everyOf("9999999") == 0);
static assert(roundDue(3001, 3000, 0) && roundDue(1, 0, 300), "each pass where none is said, and the first");
static assert(!roundDue(3299, 3000, 300) && roundDue(3300, 3299, 300), "at each whole number of it");
static assert(roundDue(2000, 3000, 300), "a clock put back does not keep it waiting");

// 「[Opus 5.6] Where each round begins, of members 0 and 1, when each named in `missed` reached nobody.」
string begun(long every, long[] at, long[] missed) {
    auto r = Rounds(every);
    size_t member;
    string s;
    foreach (now; at) {
        if (!r.due(now)) { s ~= "-"; continue; }
        member = r.begin(now, member);
        s ~= cast(char) ('0' + member);
        foreach (m; missed) if (m == now) { r.unreached(); member = 1 - member; }
    }
    return s;
}
static assert(begun(300, [3000, 3001, 3300, 3360], []) == "0-0-", "a round that was answered does not go again");
static assert(begun(300, [3000, 3059, 3060, 3061, 3120], [3000]) == "0-1--", "one that reached nobody goes once more, at the next");
static assert(begun(300, [3000, 3060, 3120, 3300], [3000, 3060]) == "01-0", "once, and the round after it begins at the first");
static assert(begun(0, [3000, 3001, 3002], [3000]) == "011", "with no rounds apart, the next is asked from then on");
