module far;

// "in the sense that i can say like, oh yeah, these know each other, or that is a far node"
// "not just the distance from L, but each relative to each other, bi-directional"
// "i say we can put this kind of reading in, as long as we do it sanely, I can't imagine it needing a lot or needing to be updated more often than once an hour"
//
// 「[Opus 5.6] How far each other machine of the tailnet is from this one, how busy this one was, and whose etcd and」
// 「[Opus 5.6] NATS it uses: said in etcd under /machine/far/<machine> once an hour, over what was said before. There is」
// 「[Opus 5.6] no history, and it stays when the machine goes: `at` says how old it is.」
//
// 「[Opus 5.6] tailscaled measures it (type=disco): a packet to each address it knows of the other, and its answer. That」
// 「[Opus 5.6] keeps no path awake after it (tailscale v1.102.3, magicsock/endpoint.go discoPing).」

import asks : askAs;
import deploys : Rounds;
import http : Http, ToNode;

// 「[Opus 5.6] Not under /machine/<machine>/, which each mycelia empties once in its life (running.d).」
enum PREFIX = "/machine/far/";
enum EVERY = 3600;
// 「[Opus 5.6] A mycelia that just started says it this many seconds later: how busy it was is known by then, and one」
// 「[Opus 5.6] that starts over and over measures nothing.」
enum FIRST = 60;
// 「[Opus 5.6] The first answer after a silence is slow: l had a at 100 ms and then at 42 (2026-12-27). The fastest counts.」
enum TIMES = 3;
// 「[Opus 5.6] Seconds an answer is waited for.」
enum PATIENCE = 5;

struct Other {
    string name, ip;
    bool up;
    double ms = -1;  // the fastest answer, less than 0 without one
    string relay;    // Tailscale's own server it came through, null where it came directly
    string why;      // why there is none
}

// 「[Opus 5.6] The other machines, by name, and what this one is called, of what tailscaled says at /status.」
bool othersOf(const(char)[] answer, out string self, out Other[] others) {
    import std.algorithm : sort;
    import std.json : JSONType, parseJSON;
    import went : labelOf;
    try {
        auto said = parseJSON(answer);
        self = labelOf(said["Self"]["DNSName"].str);
        auto peers = "Peer" in said;
        if (peers is null || peers.type == JSONType.null_) return self.length > 0;
        foreach (string key, one; peers.object) {
            auto o = Other(labelOf(one["DNSName"].str));
            if (o.name.length == 0) continue;
            if (auto ips = "TailscaleIPs" in one)
                if (ips.type == JSONType.array && ips.array.length) o.ip = ips.array[0].str;
            if (o.ip.length == 0) continue;
            if (auto up = "Online" in one) o.up = up.type == JSONType.true_;
            others ~= o;
        }
        others.sort!((a, b) => a.name < b.name);
        return self.length > 0;
    } catch (Exception) {
        return false;
    }
}

// 「[Opus 5.6] One answer of tailscaled's, at /ping, taken into what is known of that machine: a direct one over one」
// 「[Opus 5.6] through a relay, and of two alike the faster.」
void heard(ref Other o, const(char)[] answer) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (auto err = "Err" in said) if (err.type == JSONType.string && err.str.length) {
            if (o.ms < 0) o.why = err.str;
            return;
        }
        auto took = said["LatencySeconds"];
        auto ms = 1000 * (took.type == JSONType.integer ? cast(double) took.integer : took.floating);
        string relay;
        if (auto code = "DERPRegionCode" in said) if (code.type == JSONType.string && code.str.length) relay = code.str;
        auto better = o.ms < 0 || (relay is null && o.relay !is null) || ((relay is null) == (o.relay is null) && ms < o.ms);
        if (!better) return;
        o.ms = ms;
        o.relay = relay;
        o.why = null;
    } catch (Exception) {
        if (o.ms < 0) o.why = "what tailscaled said of it does not read";
    }
}

// 「[Opus 5.6] 7.3 of 7.274, and 0.42 of 0.4189 with two.」
string rounded(double x, int digits) {
    import std.conv : to;
    long by = 1;
    foreach (_; 0 .. digits) by *= 10;
    auto n = cast(long)(x * by + 0.5);
    auto rest = (n % by).to!string;
    while (rest.length < digits) rest = "0" ~ rest;
    return (n / by).to!string ~ "." ~ rest;
}

// 「[Opus 5.6] The machine an address names, http://q:2379 or nats://100.64.0.2:4222. Null for this one itself, and for」
// 「[Opus 5.6] one that is not on the tailnet.」
string whose(const(char)[] url, const Other[] others) {
    size_t from = 0;
    foreach (i; 0 .. url.length) if (i + 3 <= url.length && url[i .. i + 3] == "://") { from = i + 3; break; }
    size_t end = from;
    while (end < url.length && url[end] != ':' && url[end] != '/') end++;
    auto host = url[from .. end];
    foreach (o; others) if (o.ip == host || o.name == host) return o.name;
    return null;
}

// 「[Opus 5.6] What /machine/far/<machine> holds. `far` is in ms; `relayed` is as far as it is through a server of」
// 「[Opus 5.6] Tailscale's, for want of a direct way; `down` is who tailscaled says is not there, and was not asked.」
string farJson(const(char)[] self, long now, double busy, const Other[] others, const(char)[] etcd, const(char)[] nats) {
    import deploys : quoted;
    import sent : utc;
    string far, relayed, down, not;
    static void add(ref string to, string one) { to ~= (to.length ? "," : "") ~ one; }
    foreach (o; others) {
        auto name = quoted(o.name);
        if (!o.up) add(down, name);
        else if (o.ms < 0) add(not, name ~ ":" ~ quoted(o.why));
        else if (o.relay is null) add(far, name ~ ":" ~ rounded(o.ms, 1));
        else add(relayed, name ~ ":" ~ rounded(o.ms, 1));
    }
    return (`{"at":"` ~ utc(now) ~ `","is":` ~ quoted(self) ~ (busy >= 0 ? `,"busy":` ~ rounded(busy, 2) : "")
        ~ (etcd.length ? `,"etcd":` ~ quoted(etcd) : "") ~ (nats.length ? `,"nats":` ~ quoted(nats) : "")
        ~ `,"far":{` ~ far ~ `}` ~ (relayed.length ? `,"relayed":{` ~ relayed ~ `}` : "")
        ~ (not.length ? `,"not":{` ~ not ~ `}` : "") ~ (down.length ? `,"down":[` ~ down ~ `]` : "") ~ `}`).idup;
}

string putBody(const(char)[] machine, const(char)[] value) {
    import deploys : b64;
    return (`{"key":"` ~ b64(PREFIX ~ machine) ~ `","value":"` ~ b64(value) ~ `"}`).idup;
}

// 「[Opus 5.6] --- In mycelia's loop ---」

private __gshared {
    string machine_, user_, passwordFile_, pass_;
    string[] endpoints_;
    size_t at_;
    Rounds rounds;
    long began, now_;
    bool going, again;
    double busySum = 0;
    long busyTimes;
    string self_;
    Other[] others_;
    size_t asked_;   // which of them is asked
    int times_;      // and how often it was
    char[1 << 18] answer = void;
    string refusal;
}

private void sayOnce(string line) {
    import said : said;
    if (line == refusal) return;
    refusal = line;
    if (line.length) said("mycelia: how far the other machines are: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Opus 5.6] Whether a round is out.」
bool asking() { return going; }

// 「[Opus 5.6] Names the etcd and this machine once, as running.d does, and says what it does.」
void farFrom() {
    import deploys : endpointsOf, named;
    import etcd : endpointsNamed;
    import said : said;
    import std.process : environment;
    endpoints_ = null;
    auto all = endpointsOf(endpointsNamed());
    if (all.length == 0) return;
    auto machine = environment.get("MYCELIA_NODE", "");
    if (machine.length == 0) {
        import std.socket : Socket;
        machine = Socket.hostName;
        foreach (i, c; machine) if (c == '.') { machine = machine[0 .. i]; break; }
    }
    auto user = environment.get("QNTX_ETCD_USER", "");
    auto file = environment.get("QNTX_ETCD_PASSWORD_FILE", "");
    string why;
    if (!named(machine)) why = "this machine has no name";
    else if (user.length && file.length == 0) why = "QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file";
    if (why.length) {
        said("mycelia: how far the other machines are is not said in etcd: %.*s\n", cast(int) why.length, why.ptr);
        return;
    }
    endpoints_ = all;
    machine_ = machine;
    user_ = user;
    passwordFile_ = file;
    pass_ = null;
    at_ = 0;
    rounds = Rounds(EVERY);
    began = 0;
    busySum = 0;
    busyTimes = 0;
    going = false;
    refusal = null;
    said("mycelia: how far the other machines are is measured once an hour, and said in etcd at %.*s%.*s\n",
        cast(int) PREFIX.length, PREFIX.ptr, cast(int) machine_.length, machine_.ptr);
}

// 「[Opus 5.6] Once a pass: how busy the machine is counts along, and a round goes out when one is due.」
void pass(long now, double busy) {
    if (endpoints_.length == 0) return;
    if (began == 0) began = now;
    if (busy >= 0) {
        busySum += busy;
        busyTimes++;
    }
    if (going || !rounds.due(now) || (rounds.last == 0 && now - began < FIRST)) return;
    at_ = rounds.begin(now, at_);
    now_ = now;
    again = false;
    pass_ = null;
    going = askTailscaled("status", false, &gotOthers);
    if (!going) sayOnce("tailscaled was not asked: no ask was started");
}

private bool askTailscaled(string what, bool post, void function(ref const Http, void*) done) {
    import went : TAILSCALED_SAYS, tailscaled;
    return askAs(TAILSCALED_SAYS ~ what, post, post ? "" : null, null, false, ToNode(), answer[], PATIENCE, done, null, true, tailscaled);
}

private void gotOthers(ref const Http r, void*) {
    import std.conv : to;
    string why;
    if (r.code != 0 || r.status != 200 || r.overran) {
        why = r.why().idup;
        if (why.length == 0) why = r.overran ? "it said more than mycelia keeps" : "it answered " ~ r.status.to!string;
    } else if (!othersOf(answer[0 .. r.len], self_, others_)) why = "it does not read";
    if (why.length) {
        going = false;
        rounds.unreached();
        sayOnce("tailscaled did not say who they are: " ~ why);
        return;
    }
    asked_ = 0;
    times_ = 0;
    measure();
}

// 「[Opus 5.6] One after the other, so that no answer waits for another; then it is said.」
private void measure() {
    while (asked_ < others_.length) {
        auto o = &others_[asked_];
        if (o.up && times_ < TIMES) {
            times_++;
            if (askTailscaled("ping?ip=" ~ o.ip ~ "&type=disco", true, &gotAnswer)) return;
            o.why = "it was not asked: no ask was started";
        }
        asked_++;
        times_ = 0;
    }
    going = user_.length ? signIn() : say();
}

private void gotAnswer(ref const Http r, void*) {
    import std.conv : to;
    auto o = &others_[asked_];
    if (r.code == 0 && r.status == 200 && !r.overran) heard(*o, answer[0 .. r.len]);
    else {
        // 「[Opus 5.6] One that does not answer is not waited for again this round.」
        if (o.ms < 0) o.why = r.code != 0 ? r.why().idup : "tailscaled answered " ~ r.status.to!string ~ " " ~ answer[0 .. r.len].idup;
        times_ = TIMES;
    }
    measure();
}

private bool ask(string path, const(char)[] body_, void function(ref const Http, void*) done) {
    return askAs(endpoints_[at_] ~ path, true, body_, pass_.length ? pass_ : null, false, ToNode(), answer[], 10, done, null, true);
}

private bool answered(ref const Http r, string what) {
    import json : jsonString;
    import std.conv : to;
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    going = false;
    string why = r.why().idup;
    if (why.length == 0) why = "it answered " ~ r.status.to!string ~ " " ~ jsonString(answer[0 .. r.len], "message").idup;
    // 「[Opus 5.6] What was measured stands: the next member is asked at once, each once a round.」
    if (r.code != 0 && !r.overran && !again && endpoints_.length > 1) {
        again = true;
        at_ = (at_ + 1) % endpoints_.length;
        pass_ = null;
        going = user_.length ? signIn() : say();
        if (going) return false;
    }
    if (r.code != 0 && !r.overran) rounds.unreached();
    sayOnce("in etcd, " ~ what ~ ": " ~ why);
    return false;
}

private bool signIn() {
    import backlog : signInBodyInto;
    import std.file : readText;
    import std.string : strip;
    string password;
    try password = readText(passwordFile_).strip;
    catch (Exception e) {
        sayOnce("the password of etcd's user was not read: " ~ e.msg);
        return false;
    }
    auto request = new char[password.length * 6 + user_.length * 6 + 64];
    auto n = signInBodyInto(user_, password, request);
    auto asked = ask("/v3/auth/authenticate", request[0 .. n], &gotIn);
    // 「[Opus 5.6] asks.d copied what it sends.」
    request[] = 0;
    return asked;
}

private void gotIn(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "its user was not let in")) return;
    pass_ = jsonString(answer[0 .. r.len], "token").idup;
    if (pass_.length == 0) {
        going = false;
        sayOnce("in etcd, its user was not let in: etcd gave nothing to ask with");
        return;
    }
    going = say();
}

private bool say() {
    import carried : usesNow;
    auto value = farJson(self_, now_, busyTimes ? busySum / busyTimes : -1, others_, whose(endpoints_[at_], others_), whose(usesNow(), others_));
    return ask("/v3/kv/put", putBody(machine_, value), &gotSaid);
}

private void gotSaid(ref const Http r, void*) {
    if (!answered(r, "it was not said")) return;
    going = false;
    pass_ = null;
    busySum = 0;
    busyTimes = 0;
    string not;
    foreach (o; others_) if (o.up && o.ms < 0) not ~= (not.length ? "; " : "") ~ o.name ~ " did not answer: " ~ o.why;
    sayOnce(not);
}
