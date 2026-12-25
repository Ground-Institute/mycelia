module backlog_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation"
import etcd : Stays;
import backlog : carries, placeOf, itemOf, kindNamed, itemNamed, keysBodyInto, keyBodyInto, putBodyInto, deletedOne;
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

// 「[Fable 5.2] What etcd's JSON gateway is asked, every key and value base64.」
string body_(alias into, Args...)(Args args) {
    char[256] buf = '.';
    auto n = into(args, buf[]);
    return buf[0 .. n].idup;
}

static assert(body_!keysBodyInto() == `{"key":"L2JhY2tsb2cv","range_end":"L2JhY2tsb2cw","keys_only":true}`);
static assert(body_!keyBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==") == `{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA=="}`);
static assert(body_!putBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==", "abc", Stays.untilTakenOut) == `{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","value":"YWJj"}`);
static assert(body_!putBodyInto("L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==", "abc", Stays.underLease("42")) == `{"key":"L2JhY2tsb2cvbGlua2VkaW4vc2J2aA==","value":"YWJj","lease":"42"}`);
static assert(keyBodyInto("L2JhY2tsb2cv", new char[8]) == 0, "what does not fit is not cut");

// 「[Fable 5.2] etcd says how many keys a deleterange deleted, and no number for none.」
static assert(deletedOne(`{"header":{"cluster_id":"1","member_id":"2","revision":"7","raft_term":"2"},"deleted":"1"}`));
static assert(!deletedOne(`{"header":{"cluster_id":"1","member_id":"2","revision":"7","raft_term":"2"}}`));
