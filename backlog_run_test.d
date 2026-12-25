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
    auto f = fopen(getenv("BACKLOG_TEST_ROOT_PASSWORD_FILE"), "rb");
    if (f is null) return false;
    auto pn = fread(password.ptr, 1, password.length, f);
    fclose(f);
    while (pn > 0 && password[pn - 1] == '\n') pn--;
    char[512] signIn = 0;
    auto sn = signInBodyInto("root", password[0 .. pn], signIn[]);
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
    check(held(FIRST) is null, "and is in etcd no more");
    check(placed("linkedin/.first.placing") is null, "nothing is left beside it");
    check(held("/backlog/odd") == "x", "the key that names no kind and item is left in etcd");

    check(put(FIRST, "https://www.linkedin.com/in/another/\n"), "the same name was put into etcd again");
    passWith(true, true);
    check(placed("linkedin/first") == ITEM ~ "\n", "the item that stands is not written over");
    check(held(FIRST) is null, "and the second is taken out of etcd");

    // 「[Fable 5.2] What etcd gave mycelia to ask with lasts a second here. After three, etcd」
    // 「[Fable 5.2] takes it no more: that pass places nothing, and the next is let in again.」
    {
        import core.sys.posix.unistd : sleep;
        enum SECOND = "/backlog/linkedin/second";
        check(put(SECOND, "https://www.linkedin.com/in/second/\n"), "another item was put into etcd");
        sleep(3);
        passWith(true, true);
        check(placed("linkedin/second") is null && held(SECOND) !is null, "etcd let mycelia's user in a while ago: this pass places nothing");
        passWith(true, true);
        check(placed("linkedin/second") == "https://www.linkedin.com/in/second/\n" && held(SECOND) is null,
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
    check(held("/backlog/blocked/item") == "y", "an item that could not be placed is put back into etcd");
    // "and/or also evict if it's key value hasn't been changed since like three hours?"
    check(leaseOf("/backlog/blocked/item").length > 0, "and it goes by itself: put there without an end, it has one now");
    char[64] first = 0;
    auto was = leaseOf("/backlog/blocked/item");
    first[0 .. was.length] = was[];
    passWith(true, true);
    check(held("/backlog/blocked/item") == "y" && leaseOf("/backlog/blocked/item") == first[0 .. was.length],
        "put back once more it keeps the end it had, and does not start over");

    printf("backlog: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
