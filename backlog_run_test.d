module backlog_run_test;

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation"
//
// 「[Fable 5.2] The pickup, run: against the etcd QNTX_ETCD_ENDPOINT names and into the folder」
// 「[Fable 5.2] RAMEN_BACKLOG names, both the test's own (backlog_run_test.sh). The machine's」
// 「[Fable 5.2] reading is handed to it, as mycelia's loop hands the one it just took, and the」
// 「[Fable 5.2] asks are moved along as that loop moves them (asks.d).」

import backlog : placesFrom, pass, picking;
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

// 「[Fable 5.2] What a key holds once this machine tries its item, at the reading passWith hands.」
const(char)[] tried(const(char)[] item) {
    import backlog : machineNamed, tryingInto;
    __gshared char[4096] value = void;
    return value[0 .. tryingInto(item, machineNamed(), 1_800_000_000, value[])];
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
void passWith(bool locked, bool connected, bool charger = true, long battery = 100) {
    import asks : turn, waitAsks;
    Machine m;
    m.at = 1_800_000_000;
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
    passWith(false, true);
    check(placed("linkedin/first") is null && held(FIRST) == ITEM ~ "\n", "its person uses the machine: the item stays in etcd");
    // "well, it depends, if there's no network connectivity it would not be usefull"
    passWith(true, false);
    check(placed("linkedin/first") is null && held(FIRST) == ITEM ~ "\n", "no way out: the item stays in etcd");
    // "for example Mycelia wont put more into ramen's backlog if we have less than 19% battery and no charger"
    passWith(true, true, false, 18);
    check(placed("linkedin/first") is null && held(FIRST) == ITEM ~ "\n", "18% and no charger: the item stays in etcd");

    passWith(true, true);
    check(placed("linkedin/first") == ITEM ~ "\n", "the machine carries work: the item stands in ramen's backlog");
    // "but does Mycelia also say like, hey, I'm trying this, and i will update the key once the outcome is known ?"
    check(held(FIRST) == tried(ITEM), "and its key stays in etcd, and says under the item that this machine tries it");
    // "and/or also evict if it's key value hasn't been changed since like three hours?"
    check(goesAfter(FIRST) == "10800", "under a lease of three hours: etcd deletes it that long after it last changed");
    check(placed("linkedin/.first.placing") is null, "nothing is left beside it");
    check(held("/backlog/odd") == "x", "the key that names no kind and item is left in etcd");

    // 「[Fable 5.2] A key with a line under its item is another machine's, or is done.」
    enum OTHERS = "/backlog/linkedin/others";
    enum OTHERS_SAYS = "https://www.linkedin.com/in/others/\ntrying another-machine 1700000000";
    enum DONE = "/backlog/github-job/7";
    enum DONE_SAYS = "{\"html_url\":\"x\"}\ntrying another-machine 1700000000\ndone success";
    check(put(OTHERS, OTHERS_SAYS) && put(DONE, DONE_SAYS), "an item another machine tries, and one that is done, were put into etcd");
    passWith(true, true);
    check(placed("linkedin/others") is null && held(OTHERS) == OTHERS_SAYS, "what another machine tries is not placed, and its key is left as it is");
    check(placed("github-job/7") is null && held(DONE) == DONE_SAYS, "and neither is what is done");

    enum ANOTHER = "https://www.linkedin.com/in/another/";
    check(put(FIRST, ANOTHER ~ "\n"), "the same name was put into etcd again");
    passWith(true, true);
    check(placed("linkedin/first") == ITEM ~ "\n", "the item that stands is not written over");
    check(held(FIRST) == tried(ANOTHER), "and the key of the second says this machine tried it");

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
        check(put(RACED, "https://www.linkedin.com/in/raced/\ntrying another-machine 1700000000"), "another machine said it tries it");
        char[64] grant = 0;
        size_t len;
        check(askedAsPicks("/v3/lease/grant", grant[0 .. leaseBodyInto(UNCHANGED_SECONDS, grant[])], len), "mycelia's user is given a lease");
        char[24] lease = 0;
        auto id = jsonString(answer[0 .. len], "ID");
        lease[0 .. id.length] = id[];
        char[128] key64 = 0;
        auto kn = base64Into(RACED, key64[]);
        char[4096] swap = 0;
        auto sn = swapBodyInto(key64[0 .. kn], readAt, "https://www.linkedin.com/in/raced/\ntrying late 1800000000", lease[0 .. id.length], swap[]);
        check(askedAsPicks("/v3/kv/txn", swap[0 .. sn], len) && !swapped(answer[0 .. len]), "its put at the revision it read is not taken");
        check(held(RACED) == "https://www.linkedin.com/in/raced/\ntrying another-machine 1700000000", "the key holds what the first said");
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
        check(placed("linkedin/second") == SECOND_ITEM ~ "\n" && held(SECOND) == tried(SECOND_ITEM),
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
    check(held("/backlog/blocked/item") == "y", "an item that could not be placed is put back as it waited");
    check(goesAfter("/backlog/blocked/item") == "10800", "under a lease of three hours");
    passWith(true, true);
    check(held("/backlog/blocked/item") == "y", "and the next pass tries it again");

    printf("backlog: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
