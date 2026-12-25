module running;

// "Mycelia owns readings / it puts them in etcd"
// "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
//
// 「[Fable 5.2] The sessions that run on this machine, each a key of its own in etcd, /running/<did>,」
// 「[Fable 5.2] saying the machine. laye lets nothing go by itself to one that is not there」
// 「[Fable 5.2] (laye-said collected.rs). All stand under one lease, kept while this runs: a machine」
// 「[Fable 5.2] that sleeps or is gone says nothing any more, and etcd takes its sessions out.」

import asks : askAs;
import http : Http, ToNode;

enum PREFIX = "/running/";
// 「[Opus 5.5] What the machine has, as it was last read (machine.d), is the one key」
// 「[Opus 5.5] /machine/<machine>, under the same lease: a machine that is gone says nothing of itself.」
enum READING = "/machine/";
// 「[Fable 5.2] The lease, in seconds, and how often it is kept: three are missed before it ends.」
enum LEASE = 60;
enum EVERY = 15;
// "the etcd part isnt about knowing really fast low delta changes."
// "low delta's are fine to keep in mem"
// 「[Opus 5.5] A reading is put when what it says changes, when the memory it could give moved by STEP,」
// 「[Opus 5.5] or under a new lease; what moves less stays here. The lease is kept every EVERY seconds」
// 「[Opus 5.5] all the same: keeping it writes nothing etcd keeps.」
// "Too coarse, make it per 32 Mib"
enum STEP = 32L << 20;
// "we keep max a certain amount per reading"
// "each writer get's at most 1 mb each."
// 「[Opus 5.5] Each reading put is kept as well, at /machine/<machine>/<slot> under no lease: RING slots」
// 「[Opus 5.5] of at most LONGEST bytes, written round, so a machine keeps at most MOST of them.」
enum MOST = 1 << 20;
enum LONGEST = 1280;
enum RING = MOST / LONGEST;

// 「[Fable 5.2] --- What etcd is asked, and what it answered ---」

string leaseBody() {
    import std.conv : text;
    return text(`{"TTL":"`, LEASE, `"}`);
}

string keepBody(const(char)[] lease) { return (`{"ID":"` ~ lease ~ `"}`).idup; }

string putBody(const(char)[] did, const(char)[] machine, const(char)[] lease) {
    import deploys : b64;
    return (`{"key":"` ~ b64(PREFIX ~ did) ~ `","value":"` ~ b64(machine) ~ `","lease":"` ~ lease ~ `"}`).idup;
}

// 「[Opus 5.5] What the machine says of itself (ready.d), then the reading, from what the socket」
// 「[Opus 5.5] answers `machine`: each name and its number. Null before the first reading.」
//
// "so QNTX is given 5m at least to do things before it get's killed again."
// 「[Opus 5.6] While a service is let be, or mycelia asks what to put, its machine takes no work from」
// 「[Opus 5.6] elsewhere. `itself` is what the machine says apart from that, where it is not the same,」
// 「[Opus 5.6] and a node goes by it for its own work: on q on 2026-12-24 a node that was let be did」
// 「[Opus 5.6] none for six minutes after each start, and received no mail.」
string readingJson(const(char)[] answer, const(char)[] says = null, const(char)[] why = null,
                   const(char)[] itself = null, const(char)[] itselfWhy = null) {
    import deploys : quoted;
    enum OK = "200\n";
    if (answer.length <= OK.length || answer[0 .. OK.length] != OK) return null;
    string o;
    if (says.length) o = `{"says":` ~ quoted(says) ~ (why.length ? `,"why":` ~ quoted(why) : "");
    if (says.length && itself.length && itself != says)
        o ~= `,"itself":` ~ quoted(itself) ~ (itselfWhy.length ? `,"itself_why":` ~ quoted(itselfWhy) : "");
    size_t from = OK.length;
    foreach (i; OK.length .. answer.length) {
        if (answer[i] != '\n') continue;
        auto line = answer[from .. i];
        from = i + 1;
        foreach (gap, c; line) {
            if (c != ' ') continue;
            o ~= (o.length ? `,"` : `{"`) ~ line[0 .. gap] ~ `":` ~ line[gap + 1 .. $];
            break;
        }
    }
    return o.length ? o ~ "}" : null;
}

string readingBody(const(char)[] machine, const(char)[] reading, const(char)[] lease) {
    import deploys : b64;
    return (`{"key":"` ~ b64(READING ~ machine) ~ `","value":"` ~ b64(reading) ~ `","lease":"` ~ lease ~ `"}`).idup;
}

// 「[Opus 5.5] What a reading says, and the memory it could give: -1 where it says none.」
private struct Said {
    string says, why;
    long available = -1;
}

private Said saidOf(const(char)[] reading) {
    import std.json : JSONType, parseJSON;
    Said s;
    try {
        auto j = parseJSON(reading);
        if (auto v = `says` in j) if (v.type == JSONType.string) s.says = v.str;
        if (auto v = `why` in j) if (v.type == JSONType.string) s.why = v.str;
        if (auto v = `mem_available` in j) {
            if (v.type == JSONType.integer) s.available = v.integer;
            else if (v.type == JSONType.uinteger) s.available = cast(long) v.uinteger;
        }
    } catch (Exception) {}
    return s;
}

// 「[Opus 5.5] Whether now is put, where last is what was put before it; nothing put yet is null.」
bool owed(const(char)[] last, const(char)[] now) {
    if (now.length == 0) return false;
    if (last.length == 0) return true;
    auto was = saidOf(last), is_ = saidOf(now);
    if (was.says != is_.says || was.why != is_.why) return true;
    if ((was.available < 0) != (is_.available < 0)) return true;
    auto moved = is_.available - was.available;
    return (moved < 0 ? -moved : moved) >= STEP;
}

string slotKey(const(char)[] machine, long slot) {
    import std.conv : text;
    return text(READING, machine, `/`, slot);
}

// "Should I change mycelia so the reading and its ring slot go into etcd as one write?"
// "Yes"
// 「[Opus 5.5] What /v3/kv/txn is asked: the reading at /machine/<machine> under the lease, and in」
// 「[Opus 5.5] its slot under none. One transaction is one revision: etcd keeps one write for both.」
string bothBody(const(char)[] machine, const(char)[] reading, const(char)[] lease, long slot) {
    import deploys : b64;
    return (`{"success":[{"request_put":{"key":"` ~ b64(READING ~ machine) ~ `","value":"` ~ b64(reading)
        ~ `","lease":"` ~ lease ~ `"}},{"request_put":{"key":"` ~ b64(slotKey(machine, slot)) ~ `","value":"`
        ~ b64(reading) ~ `"}}]}`).idup;
}

// 「[Opus 5.5] What /v3/kv/range is asked: the slot written last, by when it was written.」
string lastSlotBody(const(char)[] machine) {
    import deploys : b64;
    return (`{"key":"` ~ b64(READING ~ machine ~ `/`) ~ `","range_end":"` ~ b64(READING ~ machine ~ `0`)
        ~ `","keys_only":true,"sort_order":"DESCEND","sort_target":"MOD","limit":1}`).idup;
}

// 「[Opus 5.5] The slot after the one written last: 0 where none is, -1 where the answer says no range.」
long slotAfter(const(char)[] answer, const(char)[] machine) {
    import std.base64 : Base64;
    import std.conv : to;
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if ((`header` in said) is null) return -1;
        auto kvs = `kvs` in said;
        if (kvs is null || kvs.type != JSONType.array || kvs.array.length == 0) return 0;
        auto key = cast(const(char)[]) Base64.decode(kvs.array[0][`key`].str);
        auto from = READING ~ machine ~ `/`;
        if (key.length <= from.length || key[0 .. from.length] != from) return -1;
        return (key[from.length .. $].to!long + 1) % RING;
    } catch (Exception) {}
    return -1;
}

string dropBody(const(char)[] did) {
    import deploys : b64;
    return (`{"key":"` ~ b64(PREFIX ~ did) ~ `"}`).idup;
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
    bool readingOwed;    // whether this round has yet to say the reading
    bool saidOverloaded; // what the last round said of it
    string put_, putting_; // the reading put last, and the one being put
    bool leaseNew;         // the lease is new: nothing stands under it yet
    bool slotting_;        // the reading being put goes into its slot with it
    long slot_ = -1;       // the slot it goes to; -1 until the one written last is read
}

// 「[Opus 5.5] What the machine has now, as the socket answers it.」
private string readingNow() {
    import machine : machineNow, saidInto;
    import puts : puttingNow, servicesHold, timeStolen;
    import ready : saysOf;
    char[1024] text = void;
    auto has = machineNow();
    auto now = saysOf(has, servicesHold(), puttingNow() ? "mycelia asks what to put, and puts it" : null, timeStolen());
    auto itself = saysOf(has, null, null, timeStolen());
    return readingJson(text[0 .. saidInto(has, text[])], now.says, now.why, itself.says, itself.why);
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
    said("mycelia: the sessions that run here are said in etcd under %.*s, and what this machine has at %.*s%.*s\n",
        cast(int) PREFIX.length, PREFIX.ptr, cast(int) READING.length, READING.ptr, cast(int) machine.length, machine.ptr);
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
    if (!overloaded || saidOverloaded) return;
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
    if (endpoints_.length == 0 || going) return;
    // "i am overloaded"
    // 「[Opus 5.5] That does not wait for its turn: k stopped answering 35 s after gaze's model was」
    // 「[Opus 5.5] started on it (2026-12-19 00:34:58).」
    auto overloaded = machineNow().tight.overloaded || timeStolen().length > 0;
    if (now - last < EVERY && overloaded == saidOverloaded) return;
    sayHere(overloaded);
    saidOverloaded = overloaded;
    last = now;
    // 「[Opus 5.6] What did not read of them is said where they are carried to (carried.d, pass).」
    string unread;
    changes(runHere(served(home_), unread), said_, come_, gone_);
    readingOwed = true;
    going = user_.length && pass_.length == 0 ? signIn() : kept();
}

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
    return lease_.length ? ask("/v3/lease/keepalive", keepBody(lease_), &gotKept)
        : ask("/v3/lease/grant", leaseBody(), &gotLease);
}

private void gotLease(ref const Http r, void*) {
    if (!answered(r, "a lease was not given")) return;
    lease_ = leaseOf(answer[0 .. r.len]);
    leaseNew = true;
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
    if (readingOwed) {
        readingOwed = false;
        auto reading = readingNow();
        if (reading.length && (leaseNew || owed(put_, reading))) putting_ = reading;
    }
    if (putting_.length) {
        slotting_ = putting_.length <= LONGEST;
        if (slotting_ && slot_ < 0) { going = ask("/v3/kv/range", lastSlotBody(machine_), &gotSlot); return; }
        going = slotting_ ? ask("/v3/kv/txn", bothBody(machine_, putting_, lease_, slot_), &gotReading)
            : ask("/v3/kv/put", readingBody(machine_, putting_, lease_), &gotReading);
        return;
    }
    going = false;
    sayOnce(null);
}

// 「[Opus 5.5] Said last in a round: where it is refused, the sessions stand as they were said.」
private void gotReading(ref const Http r, void*) {
    if (!answered(r, "what the machine has was not said")) {
        putting_ = null;
        return;
    }
    put_ = putting_;
    putting_ = null;
    leaseNew = false;
    if (slotting_) slot_ = (slot_ + 1) % RING;
    next();
}

private void gotSlot(ref const Http r, void*) {
    if (!answered(r, "the slot written last was not read")) {
        putting_ = null;
        return;
    }
    auto after = slotAfter(answer[0 .. r.len], machine_);
    if (after < 0) {
        putting_ = null;
        going = false;
        sayOnce("the slot written last was not read: etcd answered no range");
        return;
    }
    slot_ = after;
    next();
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
