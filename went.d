module went;

// "so we kind of have an idea where 100mb are going for example."
// "i still think it would be a good idea to have this cost thing be exposed in usage"
// 「[Opus 5.6] Where what a machine sent went, by name: the tailnet's machines, GitHub, Tailscale's own」
// 「[Opus 5.6] relays, and the rest. The bytes are the kernel's, one counter an address and port, in the sets」
// 「[Opus 5.6] the machine's image makes in inet egress beside `card`: `sent` or `sent6` of what left by its」
// 「[Opus 5.6] card, `tailnet` of what was said inside the tunnel. The names are tailscaled's own, asked on」
// 「[Opus 5.6] its socket, and for GitHub the addresses mycelia's downloads were given (http.d).」
//
// 「[Opus 5.6] It holds nothing: the limit goes by `card` alone (sent.d), and what is not known here is in」
// 「[Opus 5.6] the rest.」

import asks : askAs;
import http : Http, ToNode;

enum KEPT = ".local/state/ug/went";
enum GITHUB = "github";
enum RELAY = "relay";
enum REST = "rest";
// 「[Opus 5.6] As many lines as QNTX Usage shows of one machine.」
enum LINES = 6;

version (OSX) __gshared const(char)* tailscaled = "/var/run/tailscaled.socket";
else __gshared const(char)* tailscaled = "/run/tailscale/tailscaled.sock";
enum TAILSCALED_SAYS = "http://local-tailscaled.sock/localapi/v0/";
// 「[Opus 5.6] Seconds between two readings of where Tailscale's relays are.」
enum RELAYS_EVERY = 3600;

// 「[Opus 5.6] What one counter of the kernel's gave a name this month: `before` and what it said last.」
struct Row {
    string name;    // null where it has none, kept only for where the month began
    long before;    // less than 0 where the month began later than the counter
    long last;
}

struct Went {
    string month;
    Row[string] sent, said;           // by address and port, and by address inside the tunnel
    long[string] sentPast, saidPast;  // by name, of counters that are gone: a reboot
}

// 「[Opus 5.6] What the kernel's sets say now.」
struct Table {
    long[string] sent;     // 192.0.2.6:443 and [2001:db8::1]:443
    long[string] tailnet;  // 100.64.0.6
}

struct Line {
    string name;
    long sent;  // by the card
    long said;  // of it, what was said inside the tunnel
}

// 「[Opus 5.6] The address of 192.0.2.6:443 or [2001:db8::1]:443.」
const(char)[] addressOf(const(char)[] at) {
    size_t n = at.length;
    while (n > 0 && at[n - 1] != ':') n--;
    if (n == 0) return at;
    auto address = at[0 .. n - 1];
    return address.length > 1 && address[0] == '[' && address[$ - 1] == ']' ? address[1 .. $ - 1] : address;
}

private bool has(const(char)[] s, char c) {
    foreach (one; s) if (one == c) return true;
    return false;
}

// 「[Opus 5.6] Who is at an address and port. Machines behind one router share its address, and are told」
// 「[Opus 5.6] apart by the port; what goes to another port of such an address is nobody's by name.」
string whoAt(const string[string] outside, string at) {
    if (auto it = at in outside) return *it;
    if (auto it = addressOf(at).idup in outside) return *it;
    return null;
}

private Row[string] counted(const Row[string] kept, ref long[string] past, const long[string] now, bool newMonth,
                            string delegate(string) who) {
    Row[string] rows;
    foreach (at, row; kept) {
        auto it = at in now;
        // 「[Opus 5.6] Lower than it was, or gone: the kernel's table began again.」
        if (it is null || *it < row.last) {
            if (row.name.length && !newMonth) past[row.name] = past.get(row.name, 0) + row.before + row.last;
            continue;
        }
        rows[at] = Row(row.name, newMonth ? -*it : row.before, *it);
    }
    foreach (at, n; now) {
        auto name = who(at);
        if (auto it = at in rows) {
            if (name.length) it.name = name;
        } else if (newMonth || name.length) rows[at] = Row(name, newMonth ? -n : 0, n);
    }
    return rows;
}

// 「[Opus 5.6] What is kept, with what the kernel says now. A counter keeps the name it was last given:」
// 「[Opus 5.6] tailscaled says where a machine is only while something goes there.」
Went counted(const Went w, string month, const Table now, const string[string] outside, const string[string] inside) {
    Went next;
    next.month = month;
    auto newMonth = w.month.length > 0 && w.month != month;
    if (!newMonth) {
        foreach (name, n; w.sentPast) next.sentPast[name] = n;
        foreach (name, n; w.saidPast) next.saidPast[name] = n;
    }
    next.sent = counted(w.sent, next.sentPast, now.sent, newMonth, at => whoAt(outside, at));
    next.said = counted(w.said, next.saidPast, now.tailnet, newMonth, delegate string(string at) => inside.get(at, null));
    return next;
}

// 「[Opus 5.6] Each name something was sent to, the most first.」
Line[] linesOf(const Went w) {
    long[string] sent, said;
    foreach (name, n; w.sentPast) sent[name] = n;
    foreach (name, n; w.saidPast) said[name] = n;
    foreach (row; w.sent) if (row.name.length) sent[row.name] = sent.get(row.name, 0) + row.before + row.last;
    foreach (row; w.said) if (row.name.length) said[row.name] = said.get(row.name, 0) + row.before + row.last;
    Line[] lines;
    foreach (name, n; sent) {
        if (n <= 0) continue;
        auto one = Line(name, n, said.get(name, 0));
        size_t at = lines.length;
        while (at > 0 && (lines[at - 1].sent < n || (lines[at - 1].sent == n && lines[at - 1].name > name))) at--;
        lines = lines[0 .. at] ~ one ~ lines[at .. $];
    }
    return lines;
}

// 「[Opus 5.6] `to` as teranos/QNTX server/usage_machines.go reads it: at most LINES, the last the rest, and」
// 「[Opus 5.6] together exactly what was sent. Names that add up to more than that are not said.」
string toJson(const Line[] lines, long total) {
    import std.conv : to;
    string named;
    long left = total;
    foreach (i, one; lines) {
        if (i == LINES - 1) break;
        named ~= `{"name":"` ~ one.name ~ `","sent":` ~ one.sent.to!string;
        if (one.said > 0) named ~= `,"said":` ~ one.said.to!string;
        named ~= `},`;
        left -= one.sent;
    }
    if (left < 0) return toJson(null, total);
    return `[` ~ named ~ `{"name":"` ~ REST ~ `","sent":` ~ left.to!string ~ `}]`;
}

// 「[Opus 5.6] The sets of inet egress, of what nft -j says of the whole table; false where it says no table.」
bool tableOf(const(char)[] answer, out Table t) {
    import std.conv : to;
    import std.json : JSONType, JSONValue, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (said.type != JSONType.object) return false;
        bool found = false;
        foreach (one; said["nftables"].array) {
            if (one.type != JSONType.object) continue;
            if ("table" in one) found = true;
            auto set = "set" in one;
            if (set is null) continue;
            auto name = (*set)["name"].str;
            auto card = name == "sent" || name == "sent6";
            if (!card && name != "tailnet") continue;
            auto all = "elem" in *set;
            if (all is null) continue;
            foreach (e; all.array) {
                auto elem = e["elem"];
                auto parts = elem["val"]["concat"].array;
                auto address = parts[0].str;
                auto bytes = elem["counter"]["bytes"].integer;
                if (!card) {
                    t.tailnet[address] = t.tailnet.get(address, 0) + bytes;
                    continue;
                }
                auto port = parts[2].type == JSONType.string ? parts[2].str : parts[2].integer.to!string;
                auto at = (has(address, ':') ? "[" ~ address ~ "]" : address) ~ ":" ~ port;
                t.sent[at] = t.sent.get(at, 0) + bytes;
            }
        }
        return found;
    } catch (Exception) {
        t = Table.init;
        return false;
    }
}

// 「[Opus 5.6] k of k.tail.example.org.: a name the tailnet gives once.」
string labelOf(string dnsName) {
    size_t n = 0;
    while (n < dnsName.length && dnsName[n] != '.') {
        auto c = dnsName[n];
        if (!(c >= 'a' && c <= 'z') && !(c >= '0' && c <= '9') && c != '-') return null;
        n++;
    }
    return dnsName[0 .. n];
}

// 「[Opus 5.6] The tailnet's machines, of what tailscaled says at /status: the address and port each is reached」
// 「[Opus 5.6] at directly now, beside the ones it was reached at before, and its addresses inside.」
bool peersOf(const(char)[] answer, ref string[string] outside, ref string[string] inside) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (said.type != JSONType.object) return false;
        auto peers = "Peer" in said;
        if (peers is null || peers.type == JSONType.null_) return true;
        foreach (string key, one; peers.object) {
            auto name = labelOf(one["DNSName"].str);
            if (name.length == 0) continue;
            if (auto its = "TailscaleIPs" in one)
                if (its.type == JSONType.array) foreach (ip; its.array) inside[ip.str] = name;
            auto at = "CurAddr" in one ? one["CurAddr"].str : null;
            if (at.length) outside[at] = name;
        }
        return true;
    } catch (Exception) {
        return false;
    }
}

// 「[Opus 5.6] With each address by itself too, where one machine alone is behind it.」
string[string] alsoAlone(const string[string] outside) {
    string[string] all;
    foreach (at, name; outside) {
        all[at] = name;
        auto address = addressOf(at).idup;
        auto other = address in all;
        all[address] = other is null || *other == name ? name : null;
    }
    return all;
}

// 「[Opus 5.6] Tailscale's relays, of what tailscaled says at /derpmap.」
bool relaysOf(const(char)[] answer, ref string[string] outside) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (said.type != JSONType.object) return false;
        foreach (string id, region; said["Regions"].object) {
            auto nodes = "Nodes" in region;
            if (nodes is null || nodes.type != JSONType.array) continue;
            foreach (node; nodes.array)
                foreach (which; ["IPv4", "IPv6"])
                    if (auto ip = which in node) if (ip.str.length) outside[ip.str] = RELAY;
        }
        return true;
    } catch (Exception) {
        return false;
    }
}

bool isGithub(const(char)[] url) {
    size_t from = size_t.max;
    foreach (i; 0 .. url.length)
        if (i + 3 <= url.length && url[i .. i + 3] == "://") { from = i + 3; break; }
    if (from == size_t.max) return false;
    auto end = from;
    while (end < url.length && url[end] != '/' && url[end] != ':') end++;
    auto host = url[from .. end];
    foreach (its; ["github.com", "githubusercontent.com"]) {
        if (host == its) return true;
        if (host.length > its.length && host[$ - its.length .. $] == its && host[$ - its.length - 1] == '.') return true;
    }
    return false;
}

private string rowsJson(const Row[string] rows) {
    import std.conv : to;
    string all;
    foreach (at, row; rows)
        all ~= (all.length ? `,` : ``) ~ `["` ~ row.name ~ `","` ~ at ~ `",` ~ row.before.to!string ~ `,` ~ row.last.to!string ~ `]`;
    return `[` ~ all ~ `]`;
}

private string pastJson(const long[string] past) {
    import std.conv : to;
    string all;
    foreach (name, n; past) all ~= (all.length ? `,"` : `"`) ~ name ~ `":` ~ n.to!string;
    return `{` ~ all ~ `}`;
}

string wentJson(const Went w) {
    return `{"month":"` ~ w.month ~ `","sent":` ~ rowsJson(w.sent) ~ `,"said":` ~ rowsJson(w.said)
        ~ `,"sentPast":` ~ pastJson(w.sentPast) ~ `,"saidPast":` ~ pastJson(w.saidPast) ~ "}\n";
}

bool wentFrom(const(char)[] text, out Went w) {
    import std.json : JSONValue, parseJSON;
    static Row[string] rows(JSONValue all) {
        Row[string] o;
        foreach (one; all.array) o[one[1].str] = Row(one[0].str, one[2].integer, one[3].integer);
        return o;
    }
    static long[string] past(JSONValue all) {
        long[string] o;
        foreach (string name, n; all.object) o[name] = n.integer;
        return o;
    }
    try {
        auto said = parseJSON(text);
        w.month = said["month"].str;
        w.sent = rows(said["sent"]);
        w.said = rows(said["said"]);
        w.sentPast = past(said["sentPast"]);
        w.saidPast = past(said["saidPast"]);
        return true;
    } catch (Exception) {
        w = Went.init;
        return false;
    }
}

// 「[Opus 5.6] --- In mycelia's loop ---」

private __gshared {
    string path_;
    Went went_;
    string[string] peersOutside, peersInside, relays;
    long relaysAt;
    bool asking_;
    char[1 << 18] answer = void;
    string refusal;
}

// 「[Opus 5.6] The addresses GitHub answered mycelia at. The thread that downloads writes them (puts.d), and the」
// 「[Opus 5.6] loop reads them.」
private struct Address {
    char[46] is_;
    size_t len;
}
private __gshared Address[64] github;
private __gshared size_t githubs;

import core.sync.mutex : Mutex;
private __gshared Mutex guards;

private void reached(const(char)[] url, const(char)[] address) {
    if (!isGithub(url) || address.length == 0 || address.length > Address.is_.length) return;
    guards.lock();
    scope (exit) guards.unlock();
    foreach (ref one; github) if (one.is_[0 .. one.len] == address) return;
    auto one = &github[githubs++ % github.length];
    one.is_[0 .. address.length] = address[];
    one.len = address.length;
}

private void sayOnce(string line) {
    import said : said;
    if (line == refusal) return;
    refusal = line;
    if (line.length) said("mycelia: where what this machine sends goes: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Opus 5.6] Reads what is kept, once. What does not read is said, and the names count from now.」
void wentAt(const(char)[] home) {
    import http : told = reached;
    import std.file : exists, readText;
    path_ = (home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/" ~ KEPT;
    went_ = Went.init;
    peersOutside = peersInside = relays = null;
    relaysAt = 0;
    asking_ = false;
    refusal = null;
    githubs = 0;
    github[] = Address.init;
    if (guards is null) guards = new Mutex;
    told = &reached;
    try {
        if (path_.exists && !wentFrom(readText(path_), went_)) sayOnce(path_ ~ " does not read, so the names are counted from now");
    } catch (Exception e) {
        sayOnce("what was kept of it was not read, so the names are counted from now: " ~ e.msg);
    }
}

// 「[Opus 5.6] Counted with what nft -j said of the whole table, and kept.」
void count(const(char)[] table, const(char)[] month) {
    import std.file : mkdirRecurse, rename, write;
    import std.path : dirName;
    Table now;
    if (!tableOf(table, now)) {
        sayOnce("nft did not say the sets of inet egress: " ~ table[0 .. table.length > 200 ? 200 : table.length].idup);
        return;
    }
    string[string] outside;
    foreach (at, name; relays) outside[at] = name;
    {
        guards.lock();
        scope (exit) guards.unlock();
        foreach (ref one; github) if (one.len) outside[one.is_[0 .. one.len].idup] = GITHUB;
    }
    foreach (at, name; alsoAlone(peersOutside)) outside[at] = name;
    went_ = counted(went_, month.idup, now, outside, peersInside);
    try {
        mkdirRecurse(path_.dirName);
        write(path_ ~ ".next", wentJson(went_));
        rename(path_ ~ ".next", path_);
    } catch (Exception e) {
        sayOnce("it was not kept: " ~ e.msg);
    }
}

// 「[Opus 5.6] Each name something was sent to, for `to` of /sent/<machine>.」
Line[] lines() { return linesOf(went_); }

// 「[Opus 5.6] Whether tailscaled was asked and has not answered.」
bool asking() { return asking_; }

// 「[Opus 5.6] Asks tailscaled who is where, for the next count. A name that comes later loses nothing: its」
// 「[Opus 5.6] counter is the kernel's. But tailscaled says where a machine is only while something goes there and」
// 「[Opus 5.6] about a minute after (T, 2026-12-26). Asked as a round began, Z named l, and not q, which got the」
// 「[Opus 5.6] most: so it is asked each minute and as a round ends, and what it said is remembered.」
void askNames(long now) {
    if (asking_) return;
    auto which = relaysAt == 0 || now - relaysAt >= RELAYS_EVERY || now < relaysAt;
    if (which) relaysAt = now;
    asking_ = askAs(TAILSCALED_SAYS ~ (which ? "derpmap" : "status"), false, null, null, false, ToNode(), answer[], 5,
        which ? &gotRelays : &gotPeers, null, true, tailscaled);
}

private bool answered(ref const Http r, string what) {
    import std.conv : to;
    asking_ = false;
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    string why = r.why().idup;
    sayOnce("tailscaled did not say " ~ what ~ ": " ~ (why.length ? why : "it answered " ~ r.status.to!string));
    return false;
}

private void gotRelays(ref const Http r, void*) {
    string[string] now;
    auto at = relaysAt;
    // 「[Opus 5.6] Asked again the next time where it did not say them: at a boot it is not up yet.」
    relaysAt = 0;
    if (!answered(r, "its relays")) return;
    if (!relaysOf(answer[0 .. r.len], now)) {
        sayOnce("what tailscaled said of its relays does not read");
        return;
    }
    relays = now;
    relaysAt = at;
    askNames(at);
}

private void gotPeers(ref const Http r, void*) {
    string[string] inside;
    auto outside = peersOutside.dup;
    if (!answered(r, "its peers")) return;
    if (!peersOf(answer[0 .. r.len], outside, inside)) {
        sayOnce("what tailscaled said of its peers does not read");
        return;
    }
    peersOutside = outside;
    peersInside = inside;
    sayOnce(null);
}
