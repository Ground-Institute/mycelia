module backlog_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation"
import backlog : carries, placeOf, itemOf, kindNamed, itemNamed, keysBodyInto, keyBodyInto, leaseBodyInto, leaseEndBodyInto,
    swapBodyInto, swapped, numberSaid, Says, saysOf, tryingInto, machineNameInto, UNCHANGED_SECONDS;
import machine : Machine, Unread;

// "Why wouldn't we be able to use L ? When I am not using it myself."
// "well, it depends, if there's no network connectivity it would not be usefull"
// 「[Fable 5.2] A machine carries work when its person's screen is locked and it has a way out,」
// 「[Fable 5.2] each only when it was read.」
bool carriesWith(long at, uint unread, bool locked, bool connected, bool charger = true, long battery = 100) {
    Machine m;
    m.at = at;
    m.unread = unread;
    m.locked = locked;
    m.connected = connected;
    m.charger = charger;
    m.battery = battery;
    return carries(m);
}

static assert(carriesWith(1_800_000_000, 0, true, true));
static assert(!carriesWith(1_800_000_000, 0, false, true), "its person is using it");
static assert(!carriesWith(1_800_000_000, 0, true, false), "nothing to reach");
static assert(!carriesWith(0, 0, true, true), "not read yet");
static assert(!carriesWith(1_800_000_000, Unread.away, true, true), "what was not read is no yes");
static assert(!carriesWith(1_800_000_000, Unread.connected, true, true));
static assert(carriesWith(1_800_000_000, Unread.load | Unread.diskFree, true, true), "the parts it does not ask may be unread");
// "That is a limitation that is blocking for K, R, Q, T"
// 「[Fable 5.2] Linux says the lock and no seconds since the last input: it carries work by its lock.」
static assert(carriesWith(1_800_000_000, Unread.idle | Unread.pressure, true, true), "a Linux machine, locked");
static assert(!carriesWith(1_800_000_000, Unread.idle | Unread.pressure, false, true), "a Linux machine, its person at it");

// "for example Mycelia wont put more into ramen's backlog if we have less than 19% battery and no charger"
import backlog : LOW_BATTERY;
static assert(LOW_BATTERY == 19);
static assert(!carriesWith(1_800_000_000, 0, true, true, false, 18), "under 19% and no charger");
static assert(carriesWith(1_800_000_000, 0, true, true, false, 19), "19% is not less than 19%");
static assert(carriesWith(1_800_000_000, 0, true, true, true, 5), "low, on the charger");
static assert(!carriesWith(1_800_000_000, Unread.charger, true, true, true, 5), "low, and the charger not read, is no yes");
static assert(carriesWith(1_800_000_000, Unread.charger | Unread.battery, true, true, false, 0), "no battery, as k, runs none low");

// 「[Fable 5.2] A key says a kind and an item's name, both as ramen names them.」
string placed(string key) {
    const(char)[] kind, name;
    if (!placeOf(key, kind, name)) return null;
    return (kind ~ " " ~ name).idup;
}

static assert(placed("/backlog/linkedin/sbvh") == "linkedin sbvh");
static assert(placed("/backlog/linkedin/jan-de-vries_2.b") == "linkedin jan-de-vries_2.b");
static assert(placed("/backlog/linkedin") is null, "no item");
static assert(placed("/backlog/linkedin/") is null);
static assert(placed("/backlog//sbvh") is null, "no kind");
static assert(placed("/backlog/linkedin/a/b") is null, "a name is one file's");
static assert(placed("/backlog/linkedin/..") is null);
static assert(placed("/backlog/linkedin/.hidden") is null);
static assert(placed("/backlog/LinkedIn/sbvh") is null);
static assert(placed("/collected/linkedin/sbvh") is null);
static assert(kindNamed("linkedin") && !kindNamed("") && !kindNamed("linked in"));
static assert(itemNamed("sbvh") && !itemNamed("a/b") && !itemNamed("Sbvh"));

// 「[Fable 5.2] An item is its value's one line.」
string itemIn(string value) {
    const(char)[] item;
    return itemOf(value, item) ? item.idup : null;
}

static assert(itemIn("https://www.linkedin.com/in/sbvh/\n") == "https://www.linkedin.com/in/sbvh/");
static assert(itemIn("linkedin.com/in/sbvh") == "linkedin.com/in/sbvh");
static assert(itemIn("") is null && itemIn("\n") is null);
static assert(itemIn("one\ntwo") is null, "more than a line");

// "but does Mycelia also say like, hey, I'm trying this, and i will update the key once the outcome is known ?"
// 「[Fable 5.2] A key's value says an item waits while it is that item's one line. With a」
// 「[Fable 5.2] line under it, a machine tries it or it is done, and it is another's.」
string saidBy(string value) {
    const(char)[] item;
    final switch (saysOf(value, item)) {
        case Says.nothing: return "nothing";
        case Says.waits: return ("waits " ~ item).idup;
        case Says.more: return ("more " ~ item).idup;
    }
}

static assert(saidBy("{\"html_url\":\"x\"}") == "waits {\"html_url\":\"x\"}");
static assert(saidBy("item\n") == "waits item");
static assert(saidBy("item\ntrying k 1800000000") == "more item");
static assert(saidBy("item\ntrying k 1800000000\ndone success\n") == "more item");
static assert(saidBy("") == "nothing" && saidBy("\n") == "nothing" && saidBy("\ntrying k 1") == "nothing");

// 「[Fable 5.2] What this machine puts: the item's line, and under it who tries it since when.」
string trying(string item, string machine, long since) {
    char[256] buf = '.';
    auto n = tryingInto(item, machine, since, buf[]);
    return buf[0 .. n].idup;
}

static assert(trying("item", "k", 1_800_000_000) == "item\ntrying k 1800000000");
static assert(saidBy(trying("item", "k", 1_800_000_000)) == "more item", "what one machine put is left by the next");
static assert(tryingInto("item", "k", 1, new char[8]) == 0, "what does not fit is not cut");

// 「[Fable 5.2] A machine is named on a key by its host name, up to the first dot.」
string machineNamedBy(string host) {
    char[64] buf = '.';
    auto n = machineNameInto(host, buf[]);
    return buf[0 .. n].idup;
}

static assert(machineNamedBy("k") == "k");
static assert(machineNamedBy("Some-Machine.local") == "some-machine");
static assert(machineNamedBy("a b_c") == "a-b-c");
static assert(machineNamedBy("") == "" && machineNamedBy(".local") == "");

// "and/or also evict if it's key value hasn't been changed since like three hours?"
static assert(UNCHANGED_SECONDS == 10_800);

// 「[Fable 5.2] What etcd's JSON gateway is asked, every key and value base64.」
string body_(alias into, Args...)(Args args) {
    char[512] buf = '.';
    auto n = into(args, buf[]);
    return buf[0 .. n].idup;
}

static assert(body_!keysBodyInto(8L) == `{"key":"L2JhY2tsb2cv","range_end":"L2JhY2tsb2cw","keys_only":true,"min_mod_revision":"8"}`);
static assert(body_!keyBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==") == `{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA=="}`);
static assert(keyBodyInto("L2JhY2tsb2cv", new char[8]) == 0, "what does not fit is not cut");
static assert(body_!leaseBodyInto(cast(long) UNCHANGED_SECONDS) == `{"TTL":"10800"}`);
static assert(body_!leaseEndBodyInto("7587869113133473034") == `{"ID":"7587869113133473034"}`);
static assert(body_!swapBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==", 7L, "abc", "7587869113133473034")
    == `{"compare":[{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","target":"MOD","result":"EQUAL","mod_revision":"7"}],`
    ~ `"success":[{"request_put":{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","value":"YWJj","lease":"7587869113133473034"}}]}`);

// 「[Fable 5.2] etcd says a txn put it, and nothing of it when the key had moved.」
static assert(swapped(`{"header":{"cluster_id":"1","member_id":"2","revision":"8","raft_term":"2"},"succeeded":true,"responses":[{"response_put":{"header":{"revision":"8"}}}]}`));
static assert(!swapped(`{"header":{"cluster_id":"1","member_id":"2","revision":"8","raft_term":"2"}}`));
static assert(!swapped(`{"header":{"revision":"8"},"succeeded":false}`));

// 「[Fable 5.2] etcd says its 64 bit numbers as strings: a key's revision, a lease's id.」
static assert(numberSaid(`{"header":{"revision":"12"},"kvs":[{"key":"a","create_revision":"5","mod_revision":"7","version":"2","value":"eA=="}],"count":"1"}`, "mod_revision") == 7);
static assert(numberSaid(`{"header":{"revision":"12"},"ID":"7587869113133473034","TTL":"10800"}`, "ID") == 7587869113133473034);
static assert(numberSaid(`{"header":{"revision":"12"}}`, "ID") == -1);
