module backlog_run_test;

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation"
//
// 「[Fable 5.2] The pickup, run: against the etcd QNTX_ETCD_ENDPOINT names and into the folder」
// 「[Fable 5.2] RAMEN_BACKLOG names, both the test's own (backlog_run_test.sh). The machine's」
// 「[Fable 5.2] reading is handed to it, as mycelia's loop hands the one it just took, and the」
// 「[Fable 5.2] asks are moved along as that loop moves them (asks.d).」

import backlog : machineNamed, placesFrom, pass, picking;
import etcd : Stays;
import machine : Machine;
import core.stdc.stdio : printf;

__gshared int failed;

void check(bool ok, const(char)* what) {
    printf("%s %s\n", ok ? "ok  ".ptr : "FAIL".ptr, what);
    if (!ok) failed++;
}

__gshared char[1 << 16] answer = void;

// 「[Fable 5.2] etcd, asked as whoever puts an item there would: its JSON gateway, base64, as」
// 「[Fable 5.2] the test's root, let in anew for each ask: what etcd gives lasts a second here.」
bool asked(const(char)[] path, const(char)[] body_, out size_t len) {
    return askedAs("root", "BACKLOG_TEST_ROOT_PASSWORD_FILE", path, body_, len);
}

// 「[Fable 5.2] And asked as mycelia's own user, whose role reaches /backlog/ and nothing else.」
bool askedAsPicks(const(char)[] path, const(char)[] body_, out size_t len) {
    return askedAs("picks", "QNTX_ETCD_PASSWORD_FILE", path, body_, len);
}

bool askedAs(const(char)[] user, const(char)* passwordFile, const(char)[] path, const(char)[] body_, out size_t len) {
    import backlog : signInBodyInto;
    import core.stdc.stdio : fclose, fopen, fread;
    import core.stdc.stdlib : getenv;
    import etcd : endpoint;
    import http : httpPostInto;
    import json : jsonString;
    char[512] url = 0;
    auto at = endpoint();
    url[0 .. at.length] = at[];

    char[256] password = 0;
    auto f = fopen(getenv(passwordFile), "rb");
    if (f is null) return false;
    auto pn = fread(password.ptr, 1, password.length, f);
    fclose(f);
    while (pn > 0 && password[pn - 1] == '\n') pn--;
    char[512] signIn = 0;
    auto sn = signInBodyInto(user, password[0 .. pn], signIn[]);
    enum IN = "/v3/auth/authenticate";
    url[at.length .. at.length + IN.length] = IN[];
    auto let = httpPostInto(url[0 .. at.length + IN.length], signIn[0 .. sn], cast(const(char)[]) null, answer[]);
    if (let.code != 0 || let.status != 200) return false;
    char[2048] with_ = 0;
    auto given = jsonString(answer[0 .. let.len], "token");
    with_[0 .. given.length] = given[];

    url[at.length .. at.length + path.length] = path[];
    auto r = httpPostInto(url[0 .. at.length + path.length], body_, with_[0 .. given.length], answer[]);
    len = r.len;
    return r.code == 0 && r.status == 200 && !r.overran;
}

size_t keyBody(const(char)[] key, const(char)[] value, bool withValue, char[] dest) {
    import etcd : base64Into;
    size_t o = 0;
    void put(const(char)[] t) { dest[o .. o + t.length] = t[]; o += t.length; }
    put(`{"key":"`);
    o += base64Into(key, dest[o .. $]);
    if (withValue) {
        put(`","value":"`);
        o += base64Into(value, dest[o .. $]);
    }
    put(`"}`);
    return o;
}

bool put(const(char)[] key, const(char)[] value) {
    char[4096] body_ = 0;
    size_t len;
    return asked("/v3/kv/put", body_[0 .. keyBody(key, value, true, body_[])], len);
}

// 「[Fable 5.2] The value etcd holds at key, or nothing: the key is not there.」
const(char)[] held(const(char)[] key) {
    import etcd : valueInto;
    __gshared char[4096] value = void;
    char[4096] body_ = 0;
    size_t len;
    if (!asked("/v3/kv/range", body_[0 .. keyBody(key, null, false, body_[])], len)) return "etcd did not answer";
    auto n = valueInto(answer[0 .. len], value[]);
    return n == size_t.max ? null : value[0 .. n];
}

// 「[Fable 5.2] The revision etcd says key was last put at, or -1: the key is not there.」
long putAt(const(char)[] key) {
    import backlog : numberSaid;
    char[4096] body_ = 0;
    size_t len;
    if (!asked("/v3/kv/range", body_[0 .. keyBody(key, null, false, body_[])], len)) return -1;
    return numberSaid(answer[0 .. len], "mod_revision");
}

// 「[Fable 5.2] What etcd says of a lease, by one of its own names: "grantedTTL", the seconds」
// 「[Fable 5.2] it was granted for; "TTL", the seconds it has left, -1 once it is gone.」
const(char)[] leaseSays(const(char)[] lease, const(char)[] what) {
    import backlog : leaseEndBodyInto;
    import json : jsonString;
    char[64] body_ = 0;
    size_t len;
    auto b = leaseEndBodyInto(lease, body_[]);
    if (!asked("/v3/lease/timetolive", body_[0 .. b], len)) return "etcd did not answer";
    return jsonString(answer[0 .. len], what);
}

// 「[Fable 5.2] The seconds the lease key is under was granted for, as etcd says them; nothing」
// 「[Fable 5.2] for a key under no lease: one etcd keeps until it is deleted.」
const(char)[] goesAfter(const(char)[] key) {
    import json : jsonString;
    __gshared char[24] lease = 0;
    char[4096] body_ = 0;
    size_t len;
    if (!asked("/v3/kv/range", body_[0 .. keyBody(key, null, false, body_[])], len)) return "etcd did not answer";
    auto id = jsonString(answer[0 .. len], "lease");
    if (id.length == 0 || id.length > lease.length) return null;
    lease[0 .. id.length] = id[];
    return leaseSays(lease[0 .. id.length], "grantedTTL");
}

// 「[Opus 5.6] The lease the key is held under, or nothing: it has no end.」
const(char)[] leaseOf(const(char)[] key) {
    import json : jsonString;
    __gshared char[64] id = void;
    char[4096] body_ = 0;
    size_t len;
    if (!asked("/v3/kv/range", body_[0 .. keyBody(key, null, false, body_[])], len)) return "etcd did not answer";
    auto l = jsonString(answer[0 .. len], "lease");
    if (l.length > id.length) return "longer than a lease's id";
    id[0 .. l.length] = l[];
    return id[0 .. l.length];
}

// 「[Opus 5.6] What a key holds: under's lines, and l by this machine at the reading passWith hands.」
const(char)[] saying(const(char)[] under, const(char)[] line) {
    return (under ~ "\n" ~ replaced(line, machineNamed())).idup;
}

// 「[Opus 5.6] `Phase reason` as this machine says it at that reading.」
const(char)[] replaced(const(char)[] line, const(char)[] machine, long since = 1_800_000_000) {
    import std.conv : to;
    foreach (i, c; line)
        if (c == ' ') return line[0 .. i] ~ " " ~ machine ~ " " ~ since.to!string ~ line[i .. $];
    return line;
}

// 「[Opus 5.6] What a key holds once this machine has its item, and ramen said nothing of it yet.」
const(char)[] scheduled(const(char)[] under) { return saying(under, "Pending Scheduled"); }

// 「[Opus 5.6] ramen says this of linkedin/<name>, beside its backlog.」
void ramenSays(const(char)[] name, const(char)[] line) {
    import std.file : mkdirRecurse, write;
    import std.path : buildPath, dirName;
    import std.string : fromStringz;
    auto folder = buildPath(dir.ptr.fromStringz.idup.dirName, "phase", "linkedin");
    mkdirRecurse(folder);
    write(buildPath(folder, name.idup), line ~ "\n");
}

__gshared char[1024] dir = 0;

// 「[Fable 5.2] What the file at a path under the backlog holds, or nothing: it is not there.」
const(char)[] placed(const(char)* under) {
    import core.stdc.stdio : fclose, fopen, fread, snprintf;
    __gshared char[4096] text = void;
    char[2048] path = 0;
    snprintf(path.ptr, path.length, "%s/%s", dir.ptr, under);
    auto f = fopen(path.ptr, "rb");
    if (f is null) return null;
    auto n = fread(text.ptr, 1, text.length, f);
    fclose(f);
    return text[0 .. n];
}

// 「[Fable 5.2] One pass of mycelia's with this reading, and its asks moved along until the」
// 「[Fable 5.2] pickup is through, for ten seconds at most.」
void passWith(bool locked, bool connected, bool charger = true, long battery = 100, long at = 1_800_000_000) {
    import asks : turn, waitAsks;
    Machine m;
    m.at = at;
    m.unread = 0;
    m.locked = locked;
    m.connected = connected;
    m.charger = charger;
    m.battery = battery;
    pass(m);
    foreach (_; 0 .. 100) {
        turn();
        if (!picking()) return;
        waitAsks(-1, 100);
    }
    check(false, "the pickup was through within ten seconds");
}

int main() {
    import core.stdc.stdio : fclose, fopen, snprintf;
    import core.stdc.stdlib : getenv;
    import etcd : endpoint;

    auto to = getenv("RAMEN_BACKLOG");
    if (endpoint() is null || to is null) {
        printf("FAIL QNTX_ETCD_ENDPOINT and RAMEN_BACKLOG name the test's etcd and backlog (backlog_run_test.sh)\n");
        return 1;
    }
    snprintf(dir.ptr, dir.length, "%s", to);
    placesFrom();

    enum FIRST = "/backlog/linkedin/first";
    enum ITEM = "https://www.linkedin.com/in/first/";
    check(put(FIRST, ITEM ~ "\n"), "an item was put into etcd");
    check(put("/backlog/odd", "x"), "and a key that names no kind and item");

    // "Why wouldn't we be able to use L ? When I am not using it myself."
    // 「[Opus 5.6] And its key says why: "it can wait if the machine is too busy".」
    passWith(false, true);
    enum USED = "Pending Unschedulable: its person is using it";
    check(placed("linkedin/first") is null && held(FIRST) == saying(ITEM, USED), "its person uses the machine: the item stays in etcd, and says so");
    check(goesAfter(FIRST).length == 0, "and it was given no end, and has none now");
    auto once = putAt(FIRST);
    passWith(false, true);
    check(putAt(FIRST) == once, "the same reason is not put again");
    // "well, it depends, if there's no network connectivity it would not be usefull"
    passWith(true, false);
    check(placed("linkedin/first") is null && held(FIRST) == saying(ITEM, "Pending Unschedulable: it is disconnected"), "no way out: the item stays in etcd");
    // "for example Mycelia wont put more into ramen's backlog if we have less than 19% battery and no charger"
    passWith(true, true, false, 18);
    enum LOW = "Pending Unschedulable: it is low on battery";
    check(placed("linkedin/first") is null && held(FIRST) == saying(ITEM, LOW), "18% and no charger: the item stays in etcd");

    passWith(true, true);
    check(placed("linkedin/first") == ITEM ~ "\n", "the machine carries work: the item stands in ramen's backlog");
    // "but does Mycelia also say like, hey, I'm trying this, and i will update the key once the outcome is known ?"
    check(held(FIRST) == scheduled(saying(ITEM, LOW)), "and its key stays in etcd, and says under the item that it is Scheduled here");
    // "and/or also evict if it's key value hasn't been changed since like three hours?"
    check(goesAfter(FIRST) == "10800", "under a lease of three hours: etcd deletes it that long after it last changed");
    check(placed("linkedin/.first.placing") is null, "nothing is left beside it");
    check(held("/backlog/odd") == "x", "the key that names no kind and item is left in etcd");

    // 「[Fable 5.2] A key with a line under its item is another machine's, or is done.」
    enum OTHERS = "/backlog/linkedin/others";
    enum OTHERS_SAYS = "https://www.linkedin.com/in/others/\nRunning another-machine 1700000000 act-1";
    enum DONE = "/backlog/github-job/7";
    enum DONE_SAYS = "{\"html_url\":\"x\"}\nRunning another-machine 1700000000 act-1\nSucceeded another-machine 1700000009";
    check(put(OTHERS, OTHERS_SAYS) && put(DONE, DONE_SAYS), "an item another machine tries, and one that is done, were put into etcd");
    passWith(true, true);
    check(placed("linkedin/others") is null && held(OTHERS) == OTHERS_SAYS, "what another machine tries is not placed, and its key is left as it is");
    check(placed("github-job/7") is null && held(DONE) == DONE_SAYS, "and neither is what is done");

    // "and i will update the key once the outcome is known ?"
    {
        auto had = scheduled(saying(ITEM, LOW));
        ramenSays("first", "Succeeded 1700000000 9 new");
        passWith(false, true);
        check(held(FIRST) == had, "what ramen said of the item before it was Scheduled is of another time");
        ramenSays("first", "Running 1800000005 act-1");
        passWith(false, true);
        check(held(FIRST) == had ~ "\n" ~ replaced("Running act-1", machineNamed(), 1_800_000_005), "ramen runs it: its key says so, while its person uses the machine");
        ramenSays("first", "Running 1800000060 CrashLoopBackOff: BROWSER: no session was made:\nit timed out");
        passWith(true, true);
        auto crashed = held(FIRST).idup;
        check(crashed == had ~ "\n" ~ replaced("Running CrashLoopBackOff: BROWSER: no session was made:\\nit timed out", machineNamed(), 1_800_000_060),
            "it failed and is tried again: still Running, with the error whole");
        auto put_ = putAt(FIRST);
        passWith(true, true);
        check(putAt(FIRST) == put_, "what is on the key is not put again");
        passWith(true, true, true, 100, 1_800_000_000 + 3601);
        check(putAt(FIRST) > put_ && held(FIRST) == crashed && goesAfter(FIRST) == "10800", "while ramen has it, its three hours start over every hour");
        {
            import core.sys.posix.unistd : link, unlink;
            import std.path : buildPath;
            import std.string : fromStringz, toStringz;
            auto at = buildPath(dir.ptr.fromStringz.idup, "linkedin", "first").toStringz;
            auto away = buildPath(dir.ptr.fromStringz.idup, "away").toStringz;
            check(link(at, away) == 0 && unlink(at) == 0, "the item left ramen's backlog, and ramen did not say how it ended");
            auto last = putAt(FIRST);
            passWith(true, true, true, 100, 1_800_000_000 + 2 * 3601);
            check(putAt(FIRST) == last, "its three hours do not start over: its key goes");
            check(link(away, at) == 0, "the item stands again");
        }
        ramenSays("first", "Succeeded 1800000700 3 new");
        passWith(true, true);
        check(held(FIRST) == crashed ~ "\n" ~ replaced("Succeeded 3 new", machineNamed(), 1_800_000_700), "it is over, and its key says what came of it");
        check(goesAfter(FIRST) == "3600", "and goes an hour after");
    }

    enum ANOTHER = "https://www.linkedin.com/in/another/";
    check(put(FIRST, ANOTHER ~ "\n"), "the same name was put into etcd again");
    passWith(true, true);
    check(placed("linkedin/first") == ITEM ~ "\n", "the item that stands is not written over");
    check(held(FIRST) == scheduled(ANOTHER), "and the key of the second says it is Scheduled here");

    // 「[Fable 5.2] What mycelia asks when another machine's line got there first, asked by the」
    // 「[Fable 5.2] test as mycelia's own user: its put, at the revision it read the key at, is」
    // 「[Fable 5.2] not taken once the key moved, and the lease it had for it is ended.」
    {
        import backlog : leaseBodyInto, leaseEndBodyInto, swapBodyInto, swapped, UNCHANGED_SECONDS;
        import etcd : base64Into;
        import json : jsonString;
        enum RACED = "/backlog/linkedin/raced";
        check(put(RACED, "https://www.linkedin.com/in/raced/"), "an item was put into etcd");
        auto readAt = putAt(RACED);
        check(put(RACED, "https://www.linkedin.com/in/raced/\nPending another-machine 1700000000 Scheduled"), "another machine said it has it");
        char[64] grant = 0;
        size_t len;
        check(askedAsPicks("/v3/lease/grant", grant[0 .. leaseBodyInto(UNCHANGED_SECONDS, grant[])], len), "mycelia's user is given a lease");
        char[24] lease = 0;
        auto id = jsonString(answer[0 .. len], "ID");
        lease[0 .. id.length] = id[];
        char[128] key64 = 0;
        auto kn = base64Into(RACED, key64[]);
        char[4096] swap = 0;
        auto sn = swapBodyInto(key64[0 .. kn], readAt, "https://www.linkedin.com/in/raced/\nPending late 1800000000 Scheduled", Stays.underLease(lease[0 .. id.length]), swap[]);
        check(askedAsPicks("/v3/kv/txn", swap[0 .. sn], len) && !swapped(answer[0 .. len]), "its put at the revision it read is not taken");
        check(held(RACED) == "https://www.linkedin.com/in/raced/\nPending another-machine 1700000000 Scheduled", "the key holds what the first said");
        char[64] end = 0;
        check(askedAsPicks("/v3/lease/revoke", end[0 .. leaseEndBodyInto(lease[0 .. id.length], end[])], len), "mycelia's user ends the lease nothing is under");
        check(leaseSays(lease[0 .. id.length], "TTL") == "-1", "and etcd holds that lease no more");
    }

    // 「[Fable 5.2] What etcd gave mycelia to ask with lasts a second here. After three, etcd」
    // 「[Fable 5.2] takes it no more: that pass places nothing, and the next is let in again.」
    {
        import core.sys.posix.unistd : sleep;
        enum SECOND = "/backlog/linkedin/second";
        enum SECOND_ITEM = "https://www.linkedin.com/in/second/";
        check(put(SECOND, SECOND_ITEM ~ "\n"), "another item was put into etcd");
        sleep(3);
        passWith(true, true);
        check(placed("linkedin/second") is null && held(SECOND) == SECOND_ITEM ~ "\n", "etcd let mycelia's user in a while ago: this pass places nothing");
        passWith(true, true);
        check(placed("linkedin/second") == SECOND_ITEM ~ "\n" && held(SECOND) == scheduled(SECOND_ITEM),
            "the next pass is let in again, and places it");
    }

    // 「[Fable 5.2] The user's role reaches /backlog/ and nothing else.」
    check(put("/collected/someone", "theirs"), "a key outside /backlog/ was put into etcd");
    passWith(true, true);
    check(held("/collected/someone") == "theirs", "and is not touched");

    // 「[Fable 5.2] A file where a kind's folder would be: nothing can be placed under it.」
    {
        char[2048] path = 0;
        snprintf(path.ptr, path.length, "%s/blocked", dir.ptr);
        auto f = fopen(path.ptr, "wb");
        check(f !is null, "a file stands where a kind's folder would be");
        if (f !is null) fclose(f);
    }
    check(put("/backlog/blocked/item", "y\n"), "an item of that kind was put into etcd");
    passWith(true, true);
    {
        import std.algorithm : endsWith, startsWith;
        auto says = held("/backlog/blocked/item").idup;
        check(says.startsWith("y\n" ~ replaced("Pending Unschedulable: /", machineNamed())) && says.endsWith("/blocked/.item.placing: Not a directory"),
            "an item that could not be placed waits again, and its key says why");
        check(goesAfter("/backlog/blocked/item") == "10800", "it was given no end, and has three hours now");
        auto first = leaseOf("/backlog/blocked/item").idup;
        passWith(true, true);
        check(held("/backlog/blocked/item") == says, "and the next pass tries it again");
        check(leaseOf("/backlog/blocked/item") == first, "put back once more it keeps the end it had, and does not start over");
    }

    printf("backlog: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
