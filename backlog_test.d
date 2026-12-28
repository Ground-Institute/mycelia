module backlog_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation"
import etcd : Stays;
import backlog : carries, whyNot, placeOf, itemOf, kindNamed, itemNamed, keysBodyInto, keyBodyInto, leaseBodyInto, leaseEndBodyInto,
    swapBodyInto, swapped, numberSaid, Line, lineOf, Phase, Says, saysOf, saidWhy, withLine, machineNameInto, OVER_SECONDS,
    SCHEDULED, UNCHANGED_SECONDS, UNSCHEDULABLE;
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
    // 「[Opus 5.6] It carries work, or it says why not.」
    assert(carries(m) == (whyNot(m) is null));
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
// "So why not use exactly their words for it."
// 「[Opus 5.6] An item waits while its key says nothing under it, or only why a machine does not take it.」
string saidBy(string value) {
    const(char)[] item;
    Line last;
    final switch (saysOf(value, item, last)) {
        case Says.nothing: return "nothing";
        case Says.waits: return ("waits " ~ item).idup;
        case Says.more: return ("more " ~ item ~ " by " ~ last.machine).idup;
    }
}

static assert(saidBy("{\"html_url\":\"x\"}") == "waits {\"html_url\":\"x\"}");
static assert(saidBy("item\n") == "waits item");
static assert(saidBy("item\nPending k 1800000000 Unschedulable: its person is using it") == "waits item");
static assert(saidBy("item\nPending k 1800000000 Scheduled") == "more item by k");
static assert(saidBy("item\nPending l 1800000000 Unschedulable: it is disconnected\nRunning k 1800000009 act-1\n") == "more item by k");
static assert(saidBy("item\nRunning k 1800000000 act-1\nPending l 1800000001 Unschedulable: x") == "more item by k", "what another says after takes it from nobody");
static assert(saidBy("item\ntrying k 1800000000") == "more item by ", "a line that is not one of these is left alone");
static assert(saidBy("") == "nothing" && saidBy("\n") == "nothing" && saidBy("\nRunning k 1 x") == "nothing");

static assert(lineOf("Succeeded 1800000000 3 new", true) == Line(Phase.Succeeded, null, 1_800_000_000, "3 new"), "as ramen says it");
static assert(lineOf("succeeded k 1800000000").phase == Phase.none && lineOf("Running k").phase == Phase.none && lineOf("Running k x1").phase == Phase.none);
static assert(lineOf("Succeeded k 1").over && lineOf("Failed k 1").over && !lineOf("Running k 1").over);

static assert(saidWhy("item\nPending k 1 Unschedulable: it is disconnected", "k", "it is disconnected"));
static assert(!saidWhy("item\nPending k 1 Unschedulable: it is disconnected", "k", "its person is using it"));
static assert(!saidWhy("item\nPending k 1 Unschedulable: it is disconnected", "l", "it is disconnected"));

string with_(string value, Line l, string head = null) {
    char[256] buf = '.';
    auto n = withLine(value, l, head, buf[]);
    return buf[0 .. n].idup;
}

static assert(with_("item\n", Line(Phase.Pending, "k", 5, SCHEDULED)) == "item\nPending k 5 Scheduled");
static assert(with_("item\nPending k 1 Unschedulable: a", Line(Phase.Pending, "k", 5, "b"), UNSCHEDULABLE) == "item\nPending k 5 Unschedulable: b");
static assert(with_("item\nPending k 1 Unschedulable: a", Line(Phase.Pending, "k", 5, SCHEDULED)) == "item\nPending k 1 Unschedulable: a\nPending k 5 Scheduled",
    "why it waited stays under it");
static assert(with_("item\nPending l 1 Unschedulable: a", Line(Phase.Pending, "k", 5, "a"), UNSCHEDULABLE) == "item\nPending l 1 Unschedulable: a\nPending k 5 Unschedulable: a",
    "each machine says its own");
static assert(with_("item\nRunning k 1 act-1", Line(Phase.Running, "k", 5, "CrashLoopBackOff: one\ntwo")) == "item\nRunning k 5 CrashLoopBackOff: one\\ntwo",
    "an error of more lines is one line, and whole");
static assert(withLine("item", Line(Phase.Running, "k", 1, "act-1"), null, new char[8]) == 0, "what does not fit is not cut");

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
// "evict in like an hour after it's key is set to certain value"
static assert(OVER_SECONDS == 3600);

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
static assert(body_!swapBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==", 7L, "abc", Stays.underLease("7587869113133473034"))
    == `{"compare":[{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","target":"MOD","result":"EQUAL","mod_revision":"7"}],`
    ~ `"success":[{"request_put":{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","value":"YWJj","lease":"7587869113133473034"}}]}`);

static assert(body_!swapBodyInto("L2I=", 7L, "abc", Stays.untilTakenOut)
    == `{"compare":[{"key":"L2I=","target":"MOD","result":"EQUAL","mod_revision":"7"}],"success":[{"request_put":{"key":"L2I=","value":"YWJj"}}]}`);

// 「[Fable 5.2] etcd says a txn put it, and nothing of it when the key had moved.」
static assert(swapped(`{"header":{"cluster_id":"1","member_id":"2","revision":"8","raft_term":"2"},"succeeded":true,"responses":[{"response_put":{"header":{"revision":"8"}}}]}`));
static assert(!swapped(`{"header":{"cluster_id":"1","member_id":"2","revision":"8","raft_term":"2"}}`));
static assert(!swapped(`{"header":{"revision":"8"},"succeeded":false}`));

// 「[Fable 5.2] etcd says its 64 bit numbers as strings: a key's revision, a lease's id.」
static assert(numberSaid(`{"header":{"revision":"12"},"kvs":[{"key":"a","create_revision":"5","mod_revision":"7","version":"2","value":"eA=="}],"count":"1"}`, "mod_revision") == 7);
static assert(numberSaid(`{"header":{"revision":"12"},"ID":"7587869113133473034","TTL":"10800"}`, "ID") == 7587869113133473034);
static assert(numberSaid(`{"header":{"revision":"12"}}`, "ID") == -1);
