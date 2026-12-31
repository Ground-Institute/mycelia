module running;

// "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
//
// 「[Fable 5.2] The sessions that run on this machine, each a key of its own in etcd, /running/<did>,」
// 「[Fable 5.2] saying the machine. laye lets nothing go by itself to one that is not there」
// 「[Fable 5.2] (laye-said collected.rs). All stand under one lease, kept while this runs: a machine」
// 「[Fable 5.2] that sleeps or is gone says nothing any more, and etcd takes its sessions out.」

import asks : askAs;
import http : Http, ToNode;

enum PREFIX = "/running/";
// 「[Fable 5.2] The lease, in seconds, and how often it is kept: three are missed before it ends.」
enum LEASE = 60;
enum EVERY = 15;
// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
// 「[Opus 5.6] Where a mycelia from before kept what its machine said, /machine/<machine> and a history」
// 「[Opus 5.6] under it with no end: each takes its own out, once in its life.」
enum READINGS = "/machine/";
// "Mycelia already reads whether you're away from L, and could have owned that."
// 「[Opus 5.6] A machine that MYCELIA_SAYS_AWAY gives a number of seconds says /away/<machine> under the same」
// 「[Opus 5.6] lease while its person is away from it. One that MYCELIA_LEAVES_WHILE_AWAY gives a machine asks」
// 「[Opus 5.6] for that key once a minute (leaves.d).」
enum AWAY = "/away/";
enum AWAY_EVERY = 60;

// 「[Opus 5.6] A session stands under PREFIX; a key said whole stands as it is.」
string keyOf(const(char)[] one) {
    return (one.length && one[0] == '/' ? one : PREFIX ~ one).idup;
}

// 「[Fable 5.2] --- What etcd is asked, and what it answered ---」

string leaseBody() {
    import std.conv : text;
    return text(`{"TTL":"`, LEASE, `"}`);
}

string keepBody(const(char)[] lease) { return (`{"ID":"` ~ lease ~ `"}`).idup; }

string putBody(const(char)[] did, const(char)[] machine, const(char)[] lease) {
    import deploys : b64;
    return (`{"key":"` ~ b64(keyOf(did)) ~ `","value":"` ~ b64(machine) ~ `","lease":"` ~ lease ~ `"}`).idup;
}

string dropBody(const(char)[] did) {
    import deploys : b64;
    return (`{"key":"` ~ b64(keyOf(did)) ~ `"}`).idup;
}

// 「[Opus 5.6] What /v3/kv/deleterange is asked: the history of this machine alone, from / to the」
// 「[Opus 5.6] character after it. The reading itself goes with the lease it stands under.」
string readingsBody(const(char)[] machine) {
    import deploys : b64;
    return (`{"key":"` ~ b64(READINGS ~ machine ~ `/`) ~ `","range_end":"` ~ b64(READINGS ~ machine ~ `0`) ~ `"}`).idup;
}

// 「[Opus 5.6] What /v3/kv/range is asked for whether one key is there.」
string thereBody(const(char)[] key) {
    import deploys : b64;
    return (`{"key":"` ~ b64(key) ~ `","count_only":true}`).idup;
}

// 「[Fable 5.2] The lease etcd granted, by its id. Null when it says none.」
string leaseOf(const(char)[] answer) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (auto id = "ID" in said) if (id.type == JSONType.string) return id.str;
    } catch (Exception) {}
    return null;
}

// 「[Fable 5.2] Whether the lease stands after it was kept: one that ended has no TTL left.」
bool stands(const(char)[] answer) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        auto result = "result" in said;
        if (result is null) return false;
        if (auto ttl = "TTL" in *result) return ttl.type == JSONType.string && ttl.str != "0" && ttl.str.length > 0;
    } catch (Exception) {}
    return false;
}

// 「[Fable 5.2] What changes: who runs and is not said, and who is said and does not run.」
void changes(const string[] run, const string[] said, out string[] come, out string[] gone) {
    import std.algorithm : canFind;
    foreach (r; run) if (!said.canFind(r)) come ~= r;
    foreach (s; said) if (!run.canFind(s)) gone ~= s;
}

// 「[Fable 5.2] --- In mycelia's loop ---」

private __gshared {
    string[] endpoints_;
    size_t at_;
    string machine_, home_, user_, passwordFile_, pass_, lease_;
    string[] said_;    // the DIDs that stand under the lease
    string[] come_, gone_;
    bool going;
    long last;
    char[1 << 14] answer = void;
    string refusal;
    bool saidOverloaded; // what the last pass said of it
    bool readingsGone;   // whether etcd holds none of this machine's readings
    long awayAfter_;     // how long nobody is at this machine before its person is away, 0 where not said
    string awayFrom_;    // the machine whose person is asked for
    long awayAskedAt_, awaySaidAt_;
    bool away_;
}

// 「[Opus 5.6] Whether the person of the machine asked for is away, and whether etcd said it lately.」
bool personAway(long now, out bool known) {
    known = awayFrom_.length && awaySaidAt_ && now - awaySaidAt_ < 3 * AWAY_EVERY;
    return known && away_;
}

private bool personAwayHere() {
    import leaves : awayBy;
    import machine : machineNow, Unread;
    if (awayAfter_ <= 0) return false;
    auto has = machineNow();
    if (has.at == 0 || (has.unread & Unread.away)) return false;
    return awayBy(has.locked, has.idle, !(has.unread & Unread.idle), awayAfter_);
}

// 「[Fable 5.2] Names the etcd, this machine and its home once, as deploys.d does, and says what it does.」
void runningFrom(const(char)[] home) {
    import deploys : endpointsOf, named;
    import etcd : endpointsNamed;
    import said : said;
    import std.process : environment;
    auto all = endpointsOf(endpointsNamed());
    auto machine = environment.get("MYCELIA_NODE", "");
    if (machine.length == 0) {
        // 「[Fable 5.2] By its host name up to the first dot, as it stands on a key of the backlog.」
        import std.socket : Socket;
        machine = Socket.hostName;
        foreach (i, c; machine) if (c == '.') { machine = machine[0 .. i]; break; }
    }
    auto user = environment.get("QNTX_ETCD_USER", "");
    auto file = environment.get("QNTX_ETCD_PASSWORD_FILE", "");
    if (all.length == 0) return;
    const(char)[] why;
    if (!named(machine)) why = "this machine has no name";
    else if (user.length && file.length == 0) why = "QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file";
    if (why.length) {
        said("mycelia: the sessions that run here are not said in etcd: %.*s\n", cast(int) why.length, why.ptr);
        return;
    }
    endpoints_ = all;
    machine_ = machine;
    home_ = home.idup;
    user_ = user;
    passwordFile_ = file;
    awayFrom_ = environment.get("MYCELIA_LEAVES_WHILE_AWAY", "");
    auto after = environment.get("MYCELIA_SAYS_AWAY", "");
    if (after.length) {
        import std.conv : to;
        try awayAfter_ = after.to!long;
        catch (Exception) said("mycelia: MYCELIA_SAYS_AWAY names no number of seconds: %.*s\n", cast(int) after.length, after.ptr);
    }
    said("mycelia: the sessions that run here are said in etcd under %.*s\n", cast(int) PREFIX.length, PREFIX.ptr);
}

// 「[Fable 5.2] Whether a round is out.」
bool asking() { return going; }

// "a thump could work as well"
// "ramen will play it"
// "myceali should own it,"
// "RAMEN OWNS THE MACHINE IT RUNS ON"
// "[[Mycelia]] INFORMS RAMEN ABOUT SYSTEM RESOURCES AND USE"
// 「[Opus 5.5] (sbvh-nl/ramen SPEC.md.) On the turn to saying it is overloaded, mycelia runs what」
// 「[Opus 5.5] MYCELIA_OVERLOADED names (on k, ramen thump), and waits for none of it. Where nothing is」
// 「[Opus 5.5] named, nothing runs.」
private void sayHere(bool overloaded) {
    import std.process : Config, environment, spawnProcess;
    import std.stdio : File;
    import stills : unitsOf;
    auto before = saidOverloaded;
    saidOverloaded = overloaded;
    if (!overloaded || before) return;
    string named;
    try {
        named = environment.get("MYCELIA_OVERLOADED", "");
    } catch (Exception) {
    }
    auto command = unitsOf(named);
    if (command.length == 0) return;
    try {
        auto devnull = File("/dev/null", "r+");
        spawnProcess(command, devnull, devnull, devnull, null, Config.detached);
    } catch (Exception e) {
        import said : said;
        said("mycelia: %.*s did not run on the turn to overloaded: %.*s\n",
            cast(int) named.length, named.ptr, cast(int) e.msg.length, e.msg.ptr);
    }
}

// 「[Fable 5.2] Once a pass: a round every EVERY seconds, while none is out.」
void pass(long now) {
    import homes : runHere, served;
    import machine : machineNow;
    import puts : timeStolen;
    // "i am overloaded"
    // 「[Opus 5.5] That does not wait for its turn: k stopped answering 35 s after gaze's model was」
    // 「[Opus 5.5] started on it (2026-12-19 00:34:58).」
    sayHere(machineNow().tight.overloaded || timeStolen().length > 0);
    if (endpoints_.length == 0 || going || now - last < EVERY) return;
    last = now;
    // 「[Opus 5.6] What did not read of them is said where they are carried to (carried.d, pass).」
    string unread;
    auto run = runHere(served(home_), unread);
    if (personAwayHere()) run ~= AWAY ~ machine_;
    changes(run, said_, come_, gone_);
    // 「[Opus 5.6] Where nobody runs and nobody is said, etcd is asked nothing, and no lease is kept: on」
    // 「[Opus 5.6] G, which may send 1 GB a month, a round every 15 seconds had Tailscale ping q without end.」
    if (readingsGone && !awayDue(now) && come_.length + gone_.length + said_.length == 0) {
        lease_ = null;
        return;
    }
    going = user_.length && pass_.length == 0 ? signIn() : kept();
}

private bool awayDue(long now) { return awayFrom_.length && now - awayAskedAt_ >= AWAY_EVERY; }

private bool ask(string path, const(char)[] body_, void function(ref const Http, void*) done) {
    return askAs(endpoints_[at_] ~ path, true, body_, pass_.length ? pass_ : null, false, ToNode(), answer[], 10, done);
}

private void sayOnce(string line) {
    import said : said;
    if (line == refusal) return;
    refusal = line;
    if (line.length) said("mycelia: the sessions that run here, in etcd: %.*s\n", cast(int) line.length, line.ptr);
}

private bool answered(ref const Http r, string what) {
    import json : jsonString;
    import std.conv : to;
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    going = false;
    if (r.status == 401) pass_ = null;
    string why = r.why().idup;
    if (why.length == 0) why = "it answered " ~ r.status.to!string ~ " " ~ jsonString(answer[0 .. r.len], "message").idup;
    // 「[Fable 5.2] A member that does not answer gives way to the next one named. The lease is the」
    // 「[Fable 5.2] cluster's, and what it was asked with is that member's.」
    if (r.code != 0 && endpoints_.length > 1) {
        at_ = (at_ + 1) % endpoints_.length;
        pass_ = null;
    }
    sayOnce(what ~ ": " ~ why);
    return false;
}

private bool signIn() {
    import backlog : signInBodyInto;
    import std.file : readText;
    import std.string : strip;
    string password;
    try password = readText(passwordFile_).strip;
    catch (Exception e) {
        sayOnce("the password of its user was not read: " ~ e.msg);
        return false;
    }
    auto request = new char[password.length * 6 + user_.length * 6 + 64];
    auto n = signInBodyInto(user_, password, request);
    auto asked = ask("/v3/auth/authenticate", request[0 .. n], &gotIn);
    request[] = 0;
    return asked;
}

private void gotIn(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "its user was not let in")) return;
    pass_ = jsonString(answer[0 .. r.len], "token").idup;
    if (pass_.length == 0) {
        going = false;
        sayOnce("its user was not let in: etcd gave nothing to ask with");
        return;
    }
    going = kept();
}

private bool kept() {
    if (come_.length + gone_.length + said_.length == 0) return readingsOut();
    return lease_.length ? ask("/v3/lease/keepalive", keepBody(lease_), &gotKept)
        : ask("/v3/lease/grant", leaseBody(), &gotLease);
}

// 「[Opus 5.6] Asked last in a round: where it is refused, the sessions stand as they were said.」
private bool readingsOut() {
    if (!readingsGone) return ask("/v3/kv/deleterange", readingsBody(machine_), &gotReadingsOut);
    if (awayDue(last)) {
        awayAskedAt_ = last;
        return ask("/v3/kv/range", thereBody(AWAY ~ awayFrom_), &gotAway);
    }
    sayOnce(null);
    return false;
}

private void gotAway(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "whether its person is away was not said")) return;
    // 「[Opus 5.6] etcd says no count where the key is not there.」
    auto n = jsonString(answer[0 .. r.len], "count");
    away_ = n.length && n != "0";
    awaySaidAt_ = awayAskedAt_;
    going = false;
    sayOnce(null);
}

private void gotReadingsOut(ref const Http r, void*) {
    import json : jsonString;
    import said : said;
    if (!answered(r, "the readings of before were not taken out")) return;
    // 「[Opus 5.6] etcd says no number where there was none.」
    auto n = jsonString(answer[0 .. r.len], "deleted");
    if (n.length == 0) n = "0";
    said("mycelia: %.*s readings of %.*s from before were taken out of etcd\n", cast(int) n.length, n.ptr,
        cast(int) machine_.length, machine_.ptr);
    readingsGone = true;
    going = false;
    sayOnce(null);
}

private void gotLease(ref const Http r, void*) {
    if (!answered(r, "a lease was not given")) return;
    lease_ = leaseOf(answer[0 .. r.len]);
    if (lease_.length == 0) {
        going = false;
        sayOnce("a lease was not given: etcd said no id for it");
        return;
    }
    // 「[Fable 5.2] Nothing stands under a new one: each that runs is said again.」
    import std.algorithm : canFind;
    string[] all;
    foreach (one; said_ ~ come_) if (!gone_.canFind(one)) all ~= one;
    come_ = all;
    gone_ = null;
    said_ = null;
    next();
}

private void gotKept(ref const Http r, void*) {
    if (!answered(r, "its lease was not kept")) return;
    if (!stands(answer[0 .. r.len])) {
        lease_ = null;
        going = kept();
        return;
    }
    next();
}

private void next() {
    if (come_.length) { going = ask("/v3/kv/put", putBody(come_[0], machine_, lease_), &gotPut); return; }
    if (gone_.length) { going = ask("/v3/kv/deleterange", dropBody(gone_[0]), &gotDropped); return; }
    going = readingsOut();
}

private void gotPut(ref const Http r, void*) {
    if (!answered(r, "a session was not said")) {
        // 「[Fable 5.2] The lease it was put under may have ended in between: a new one is asked for.」
        lease_ = null;
        return;
    }
    said_ ~= come_[0];
    come_ = come_[1 .. $];
    next();
}

private void gotDropped(ref const Http r, void*) {
    import std.algorithm : remove;
    if (!answered(r, "a session that ended was not taken out")) return;
    auto one = gone_[0];
    said_ = said_.remove!(s => s == one);
    gone_ = gone_[1 .. $];
    next();
}
