module deploys;

// "and why not have something like dq {node} {project} {PR} in order to have it talk to Mycelia or etcd or however we want to make the deployment available universally across the cluster"
// "the way to think of etcd is cluster wide right?"
// "except for R, R stands on its own because its part of the first-time-user experience testing of laye"
// "really make sure this is good and dependable"
// 「[Opus 5.5] A deploy is the key /deploy/<node>/<owner>/<project> in the cluster's etcd, holding」
// 「[Opus 5.5] a pull request's number or main, and the asking's id after it.」

import etcd : Stays, leaseBody;
import http : Http;

enum PREFIX = "/deploy/";
// 「[Opus 5.5] What came of each key is written under /deployed/, for whoever asked.」
enum DONE = "/deployed/";
// 「[Opus 5.6] Seconds that what came of an asking stays: a day, for whoever reads it later than the」
// 「[Opus 5.6] node that asked, which waits seconds.」
enum DONE_STAYS = 24 * 3600;
// 「[Opus 5.5] Keys read under one name at a pass, each read and taken out on its own. More wait」
// 「[Opus 5.5] for the next: those read are taken out.」
enum LIMIT = 16;

// 「[Opus 5.5] A node's name, a project's owner and its name: a-z, A-Z, 0-9, '.', '_' and '-', no」
// 「[Opus 5.5] dot first, as GitHub names an owner and a repository.」
bool named(const(char)[] s) {
    if (s.length == 0 || s.length > 100 || s[0] == '.') return false;
    foreach (c; s)
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-'))
            return false;
    return true;
}

// 「[Opus 5.5] The project a key under node's prefix asks for, owner/project, as a slice of it.」
bool projectOf(const(char)[] key, const(char)[] node, out const(char)[] project) {
    auto at = PREFIX.length + node.length + 1;
    if (key.length <= at || key[0 .. PREFIX.length] != PREFIX || key[PREFIX.length .. at - 1] != node || key[at - 1] != '/')
        return false;
    auto rest = key[at .. $];
    size_t slash = rest.length;
    foreach (i, c; rest) if (c == '/') { slash = i; break; }
    if (slash == rest.length || !named(rest[0 .. slash]) || !named(rest[slash + 1 .. $])) return false;
    project = rest;
    return true;
}

// 「[Opus 5.5] An asking's id: a-z, A-Z, 0-9 and '-', 64 at most.」
bool idNamed(const(char)[] s) {
    if (s.length == 0 || s.length > 64) return false;
    foreach (c; s)
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-')) return false;
    return true;
}

// 「[Opus 5.5] What a value asks for, a pull request's number or main, and the asking's id after」
// 「[Opus 5.5] it where there is one. False for anything else.」
bool askOf(const(char)[] value, out const(char)[] asked, out const(char)[] id) {
    bool space(char c) { return c == ' ' || c == '\n' || c == '\r' || c == '\t'; }
    while (value.length && space(value[0])) value = value[1 .. $];
    while (value.length && space(value[$ - 1])) value = value[0 .. $ - 1];
    size_t gap = value.length;
    foreach (i, c; value) if (space(c)) { gap = i; break; }
    auto first = value[0 .. gap];
    auto rest = value[gap .. $];
    while (rest.length && space(rest[0])) rest = rest[1 .. $];
    if (rest.length && !idNamed(rest)) return false;
    if (first != "main") {
        if (first.length == 0 || first.length > 9 || first[0] == '0') return false;
        foreach (c; first) if (c < '0' || c > '9') return false;
    }
    asked = first;
    id = rest;
    return true;
}

// 「[Opus 5.5] Where what came of a key is written: the same, under /deployed/.」
string doneOf(const(char)[] key) {
    if (key.length <= PREFIX.length || key[0 .. PREFIX.length] != PREFIX) return (DONE ~ "unnamed").idup;
    return (DONE ~ key[PREFIX.length .. $]).idup;
}

// 「[Opus 5.5] A string as JSON says it.」
string quoted(const(char)[] s) {
    enum HEX = "0123456789abcdef";
    string o = "\"";
    foreach (char c; s) {
        if (c == '"' || c == '\\') o ~= "\\" ~ c;
        else if (c < 0x20) o ~= "\\u00" ~ HEX[c >> 4] ~ HEX[c & 15];
        else o ~= c;
    }
    return o ~ "\"";
}

// 「[Opus 5.5] What came of one asking, as /deployed/ holds it: the id it was asked with, what」
// 「[Opus 5.5] was asked, whether mycelia does it, what it said, when, and which machine.」
string outcomeOf(const(char)[] id, const(char)[] asked, bool done, const(char)[] said, const(char)[] at, const(char)[] machine) {
    return `{"id":` ~ quoted(id) ~ `,"asked":` ~ quoted(asked) ~ `,"done":` ~ (done ? "true" : "false")
        ~ `,"said":` ~ quoted(said) ~ `,"at":` ~ quoted(at) ~ `,"machine":` ~ quoted(machine) ~ `}`;
}

string b64(const(char)[] s) {
    import etcd : base64Into;
    auto o = new char[(s.length + 2) / 3 * 4];
    auto n = base64Into(s, o);
    return o[0 .. n].idup;
}

// 「[Opus 5.5] What /v3/kv/range is asked: the keys under /deploy/<node>/, alone, LIMIT at most.」
string keysBody(const(char)[] node) {
    import std.conv : to;
    auto from = PREFIX ~ node ~ "/";
    // 「[Opus 5.5] The key after every key under the prefix: '/' + 1 is '0'.」
    auto to_ = PREFIX ~ node ~ "0";
    return `{"key":"` ~ b64(from) ~ `","range_end":"` ~ b64(to_) ~ `","keys_only":true,"limit":` ~ LIMIT.to!string ~ `}`;
}

// 「[Opus 5.5] What /v3/kv/range is asked for one key, base64 as etcd gave it.」
string keyBody(const(char)[] key64) {
    return (`{"key":"` ~ key64 ~ `"}`).idup;
}

// 「[Opus 5.5] What /v3/kv/txn is asked: while the key is at the revision it was read at, it is」
// 「[Opus 5.5] taken out and what came of it written. With no revision, it is taken as it is.」
string takeBody(const(char)[] key64, const(char)[] revision, const(char)[] done, const(char)[] outcome, Stays stays) {
    const(char)[] compare = revision.length
        ? `"compare":[{"key":"` ~ key64 ~ `","result":"EQUAL","target":"MOD","mod_revision":"` ~ revision ~ `"}],`
        : "";
    return (`{` ~ compare ~ `"success":[{"request_delete_range":{"key":"` ~ key64 ~ `"}},{"request_put":{"key":"`
        ~ b64(done) ~ `","value":"` ~ b64(outcome) ~ (stays.lease.length ? `","lease":"` ~ stays.lease : "") ~ `"}}]}`).idup;
}

// 「[Opus 5.5] Whether etcd did what the transaction asked: it says succeeded only when it did.」
bool succeeded(const(char)[] answer) {
    enum SAID = `"succeeded":true`;
    if (answer.length < SAID.length) return false;
    foreach (i; 0 .. answer.length - SAID.length + 1)
        if (answer[i .. i + SAID.length] == SAID) return true;
    return false;
}

// 「[Opus 5.5] The endpoints QNTX_ETCD_ENDPOINT names, in order, separated by commas.」
string[] endpointsOf(const(char)[] named) {
    string[] all;
    size_t from = 0;
    foreach (i; 0 .. named.length + 1) {
        if (i < named.length && named[i] != ',') continue;
        auto one = named[from .. i];
        while (one.length && one[0] == ' ') one = one[1 .. $];
        while (one.length && (one[$ - 1] == ' ' || one[$ - 1] == '/')) one = one[0 .. $ - 1];
        if (one.length) all ~= one.idup;
        from = i + 1;
    }
    return all;
}

// "why should we keep each node up to date about its Mycelia readings all the time? cant it be asked when needed? like for github actions distribution?"
// 「[Opus 5.6] A machine that pays for what it sends says how far apart its rounds are: seconds, in」
// 「[Opus 5.6] MYCELIA_ETCD_EVERY. Unsaid, a pass reads as it always did. After anything that goes to」
// 「[Opus 5.6] another machine Tailscale pings it for 45 seconds, and etcd pokes each connection it holds」
// 「[Opus 5.6] every 30, so such a round lets go of its connections. 0 when none is said, or it is no number.」
enum EVERY_NAMED = "MYCELIA_ETCD_EVERY";

long everyOf(const(char)[] said) {
    if (said.length == 0 || said.length > 6) return 0;
    long n;
    foreach (c; said) {
        if (c < '0' || c > '9') return 0;
        n = n * 10 + (c - '0');
    }
    return n;
}

// 「[Opus 5.6] Whether another round is due: they go by the machine's clock, at each whole number of」
// 「[Opus 5.6] every, so what else goes out as seldom (the builds, puts.d) goes out with them.」
bool roundDue(long now, long last, long every) {
    return every <= 0 || last == 0 || now / every != last / every;
}

// 「[Opus 5.6] Rounds far apart all begin at the first member named: on Z, 2026-12-26, one part of mycelia」
// 「[Opus 5.6] asked q and another l, and of the 65726 bytes Z sent in ten minutes 15700 kept its path to l」
// 「[Opus 5.6] awake. One that reached nobody goes once more, AGAIN seconds later and at the next member.」
enum AGAIN = 60;

struct Rounds {
    long every, last;
    private bool missed, again;

    bool due(long now) const { return roundDue(now, last, every) || missed && now - last >= AGAIN; }

    // 「[Opus 5.6] A round begins: the member it asks, where `at` was asked before it.」
    size_t begin(long now, size_t at) {
        again = !roundDue(now, last, every);
        last = now;
        missed = false;
        return every > 0 && !again ? 0 : at;
    }

    void unreached() { missed = every > 0 && !again; }

    // 「[Opus 5.6] Whether the next member is asked soon.」
    bool goesAgain() const { return missed; }
}

// 「[Opus 5.5] --- In mycelia's loop ---」

// 「[Opus 5.5] Who is asked for a deploy: puts.d's deployNow. A test hands something of its own.」
__gshared string function(const(char)[] asked, const(char)[] origin, const(char)[] place, const(char)[] machine) handTo;
// 「[Opus 5.5] Whether puts' first round is over, and the names its pbt gives services here.」
__gshared bool function() isReady;
__gshared string[] function() namesOf;

private __gshared {
    string[] endpoints_;
    size_t at_;
    string machine_;
    string user_;
    string passwordFile_;
    string pass_;
    bool going;
    Rounds rounds;
    char[1 << 16] answer = void;
    string[] names;
    size_t nameAt;
    string[] keys64;
    size_t keyAt;
    string key64, keyText, revision, done, outcome, asRead;
    Once refusal, waits;
}

private struct Once {
    string line;
}

// 「[Opus 5.5] Said once, until what is said changes.」
private void sayOnce(ref Once last, const(char)[] line) {
    import said : said;
    if (line == last.line) return;
    last.line = line.idup;
    auto at = endpoints_.length ? endpoints_[at_] : "";
    said("mycelia: deploys in etcd at %.*s: %.*s\n", cast(int) at.length, at.ptr, cast(int) line.length, line.ptr);
}

private bool answered(ref const Http r, const(char)[] what) {
    import std.conv : to;
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    // 「[Opus 5.5] 401: etcd takes what it gave mycelia to ask with no more; the next pass asks」
    // 「[Opus 5.5] to be let in again.」
    if (r.status == 401) pass_ = null;
    string why = r.why().idup;
    if (r.overran) why = "it answered with more than mycelia holds";
    else if (why.length == 0) {
        import json : jsonString;
        auto message = jsonString(answer[0 .. r.len], "message");
        why = "it answered " ~ r.status.to!string ~ " " ~ (message.length > 240 ? message[0 .. 240] : message).idup;
    }
    // 「[Opus 5.5] A member that did not answer gives way to the next one named. What one member」
    // 「[Opus 5.5] gave to ask with is that member's, so the next is let in anew.」
    if (r.code != 0 && !r.overran && endpoints_.length > 1) {
        auto was = endpoints_[at_];
        at_ = (at_ + 1) % endpoints_.length;
        pass_ = null;
        if (rounds.every <= 0) why ~= "; " ~ endpoints_[at_] ~ " is asked from now on, in place of " ~ was;
    }
    if (r.code != 0 && !r.overran) {
        rounds.unreached();
        if (rounds.goesAgain()) why ~= "; " ~ endpoints_[at_] ~ " is asked in " ~ AGAIN.to!string ~ " seconds";
    }
    sayOnce(refusal, what ~ ": " ~ why);
    going = false;
    return false;
}

private bool ask(const(char)[] path, const(char)[] body_, void function(ref const Http, void*) done_) {
    import asks : askAs;
    import http : ToNode;
    auto url = endpoints_[at_] ~ path;
    return askAs(url, true, body_, pass_.length ? pass_ : null, false, ToNode(), answer[], 10, done_, null, rounds.every > 0);
}

// 「[Opus 5.5] Whether a reading is out.」
bool taking() { return going; }

// 「[Opus 5.5] Names the etcd and this machine from QNTX_ETCD_ENDPOINT and MYCELIA_NODE, once,」
// 「[Opus 5.5] and says what it will do. With either not named, nothing is read.」
void deploysFrom() {
    import etcd : endpointsNamed;
    import said : said;
    import std.process : environment;
    if (handTo is null) {
        import puts : deployNow, ready, placesNamed;
        handTo = &deployNow;
        isReady = &ready;
        namesOf = &placesNamed;
    }
    auto all = endpointsOf(endpointsNamed());
    auto machine = environment.get("MYCELIA_NODE", "");
    if (all.length == 0 && machine.length == 0) return;
    if (all.length == 0 || machine.length == 0) {
        said("mycelia: no deploy is read from etcd: %s is not named\n", all.length == 0 ? "QNTX_ETCD_ENDPOINT\0".ptr : "MYCELIA_NODE\0".ptr);
        return;
    }
    if (!named(machine)) {
        said("mycelia: no deploy is read from etcd: MYCELIA_NODE, %.*s, is no name\n", cast(int) machine.length, machine.ptr);
        return;
    }
    // 「[Opus 5.5] It asks as the user QNTX_ETCD_USER names, as backlog.d does.」
    auto user = environment.get("QNTX_ETCD_USER", "");
    auto file = environment.get("QNTX_ETCD_PASSWORD_FILE", "");
    if (user.length && file.length == 0) {
        said("mycelia: no deploy is read from etcd: QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file\n");
        return;
    }
    endpoints_ = all;
    at_ = 0;
    auto apart = environment.get(EVERY_NAMED, "");
    rounds = Rounds(everyOf(apart));
    machine_ = machine;
    user_ = user;
    passwordFile_ = file;
    import std.array : join;
    auto at = all.join(", ");
    auto as = user.length ? user : "nobody";
    said("mycelia: deploys asked of %.*s, and of each service this machine's pbt names, are read from etcd at %.*s as %.*s\n",
        cast(int) machine.length, machine.ptr, cast(int) at.length, at.ptr, cast(int) as.length, as.ptr);
    if (rounds.every > 0)
        said("mycelia: deploys are read every %lld seconds, and the connection to etcd is let go of after each\n", rounds.every);
    else if (apart.length)
        said("mycelia: deploys are read at each pass: %s names no seconds: %.*s\n", EVERY_NAMED.ptr, cast(int) apart.length, apart.ptr);
}

// 「[Opus 5.5] Once a pass: a reading is started when none is out. Until puts' first round is」
// 「[Opus 5.5] over, what this machine serves is not known, and nothing is read.」
void pass(long now) {
    if (endpoints_.length == 0 || going) return;
    if (!isReady()) {
        sayOnce(waits, "waits for the first round, which says what this machine serves");
        return;
    }
    waits.line = null;
    if (!rounds.due(now)) return;
    at_ = rounds.begin(now, at_);
    // 「[Opus 5.6] What etcd gave to ask with ends unused in about the time of such a round.」
    if (rounds.every > 0) pass_ = null;
    names = [machine_];
    foreach (n; namesOf()) {
        bool had;
        foreach (m; names) if (m == n) had = true;
        if (!had && named(n)) names ~= n;
    }
    nameAt = 0;
    if (user_.length && pass_.length == 0) {
        going = signIn();
        return;
    }
    going = readName();
}

private bool signIn() {
    import backlog : signInBodyInto;
    import std.file : readText;
    import std.string : strip;
    string password;
    try {
        password = readText(passwordFile_).strip;
    } catch (Exception e) {
        sayOnce(refusal, "the password of its user was not read: " ~ e.msg);
        return false;
    }
    auto request = new char[password.length * 6 + user_.length * 6 + 64];
    auto n = signInBodyInto(user_, password, request);
    auto asked = ask("/v3/auth/authenticate", request[0 .. n], &gotIn);
    // 「[Opus 5.5] asks.d copied what it sends.」
    request[] = 0;
    return asked;
}

private void gotIn(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "its user was not let in")) return;
    auto given = jsonString(answer[0 .. r.len], "token");
    if (given.length == 0) {
        sayOnce(refusal, "its user was not let in: etcd gave nothing to ask with");
        going = false;
        return;
    }
    pass_ = given.idup;
    going = readName();
}

// 「[Opus 5.5] The keys under the next name, or the reading is over.」
private bool readName() {
    if (nameAt >= names.length) return false;
    return ask("/v3/kv/range", keysBody(names[nameAt]), &gotKeys);
}

private void gotKeys(ref const Http r, void*) {
    import etcd : keysInto;
    if (!answered(r, "the keys asked of " ~ names[nameAt] ~ " were not given")) return;
    auto into = new char[r.len + 1];
    auto n = keysInto(answer[0 .. r.len], into);
    if (n == size_t.max) {
        sayOnce(refusal, "the keys asked of " ~ names[nameAt] ~ " were not read");
        going = false;
        return;
    }
    refusal.line = null;
    keys64 = null;
    size_t from = 0;
    foreach (i; 0 .. n) {
        if (into[i] != '\n') continue;
        if (i > from) keys64 ~= into[from .. i].idup;
        from = i + 1;
    }
    if (from < n) keys64 ~= into[from .. n].idup;
    keyAt = 0;
    next();
}

// 「[Opus 5.5] The next key is read whole; with none left, the next name.」
private void next() {
    if (keyAt >= keys64.length) {
        nameAt++;
        going = readName();
        return;
    }
    key64 = keys64[keyAt++];
    if (!ask("/v3/kv/range", keyBody(key64), &gotKey)) going = false;
}

// 「[Opus 5.5] What a key asks is done first, and only then is the key taken out: a mycelia that」
// 「[Opus 5.5] stops between the two does it again, which asks for the same and changes nothing.」
private void gotKey(ref const Http r, void*) {
    import core.stdc.time : time;
    import etcd : unbase64Into, valueInto;
    import json : jsonString;
    import puts : clockOf;
    import said : said;
    auto node = names[nameAt];
    auto text = new char[key64.length];
    auto kn = unbase64Into(key64, text);
    keyText = kn == size_t.max ? null : text[0 .. kn].idup;
    auto at = clockOf(cast(long) time(null));
    // 「[Opus 5.5] A value longer than mycelia reads is taken out as it is, and said.」
    // 「[Opus 5.5] curl ends such an ask itself (23), and the member did answer.」
    if (r.overran) {
        if (keyText.length == 0) { next(); return; }
        said("mycelia: %.*s holds more than mycelia reads, and is taken out\n", cast(int) keyText.length, keyText.ptr);
        take(null, outcomeOf("", "", false, "its value is longer than mycelia reads", at, machine_));
        return;
    }
    if (!answered(r, "a deploy asked of " ~ node ~ " was not read")) return;
    auto body_ = answer[0 .. r.len];
    revision = jsonString(body_, "mod_revision").idup;
    // 「[Opus 5.5] No revision: the key went between the two readings.」
    if (revision.length == 0 || keyText.length == 0) { next(); return; }
    auto value = new char[r.len];
    auto vn = valueInto(body_, value);
    const(char)[] project, asked, id;
    if (!projectOf(keyText, node, project)) {
        said("mycelia: %.*s names no project, and is taken out\n", cast(int) keyText.length, keyText.ptr);
        take(revision, outcomeOf("", "", false, "the key names no project: /deploy/<node>/<owner>/<project>", at, machine_));
        return;
    }
    if (vn == size_t.max || !askOf(value[0 .. vn], asked, id)) {
        said("mycelia: %.*s asks for neither a pull request's number nor main, and is taken out\n",
            cast(int) keyText.length, keyText.ptr);
        take(revision, outcomeOf("", "", false, "it asks for neither a pull request's number nor main", at, machine_));
        return;
    }
    auto came = handTo(asked, project, node, machine_);
    auto ok = came.length >= 4 && came[0 .. 4] == "200\n";
    auto line = came;
    if (ok) line = line[4 .. $];
    else if (line.length >= 2 && line[0 .. 2] == "0\n") line = line[2 .. $];
    while (line.length && line[$ - 1] == '\n') line = line[0 .. $ - 1];
    said("mycelia: deploy of %.*s %.*s asked of %.*s%s%.*s: %.*s\n", cast(int) project.length, project.ptr,
        cast(int) asked.length, asked.ptr, cast(int) node.length, node.ptr, id.length ? " as ".ptr : "".ptr,
        cast(int) id.length, id.ptr, cast(int) line.length, line.ptr);
    take(revision, outcomeOf(id, asked, ok, line, at, machine_));
}

// 「[Opus 5.5] The key is taken out and what came of it written, in one transaction, while the」
// 「[Opus 5.5] key is as it was read: an ask written again meanwhile is left for the next pass.」
private void take(const(char)[] rev, string what) {
    done = doneOf(keyText);
    outcome = what;
    asRead = rev.idup;
    if (!ask("/v3/lease/grant", leaseBody(DONE_STAYS), &gotLease)) going = false;
}

// 「[Opus 5.6] A key written again meanwhile is left as it is, and the lease then holds nothing and ends.」
private void gotLease(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, keyText ~ " was not taken out, since etcd gave what came of it no end; it is read again")) return;
    auto id = jsonString(answer[0 .. r.len], "ID").idup;
    if (id.length == 0) {
        sayOnce(refusal, keyText ~ " was not taken out: etcd named no lease: " ~ answer[0 .. r.len < 240 ? r.len : 240]);
        going = false;
        return;
    }
    if (!ask("/v3/kv/txn", takeBody(key64, asRead, done, outcome, Stays.underLease(id)), &gotTaken)) going = false;
}

private void gotTaken(ref const Http r, void*) {
    import said : said;
    if (!answered(r, keyText ~ " was not taken out; it is read again")) return;
    if (!succeeded(answer[0 .. r.len]))
        said("mycelia: %.*s was asked again while it was done, and is read again\n", cast(int) keyText.length, keyText.ptr);
    next();
}
