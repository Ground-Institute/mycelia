module sent;

// "set our own limiter, and see where things would fail first."
// "yeh, but how to be free for real"
// "i still think it would be a good idea to have this cost thing be exposed in usage"
// 「[Opus 5.6] What a machine sent this UTC month, said in etcd, and the limit it holds itself to, read」
// 「[Opus 5.6] there. QNTX Usage puts /limit/<machine> and reads /sent/<machine> (teranos/QNTX」
// 「[Opus 5.6] server/usage_machines.go). The kernel does the holding, so a mycelia that is gone lets」
// 「[Opus 5.6] nothing through: the machine's image makes the nftables table inet egress, with a counter」
// 「[Opus 5.6] `card` on each packet its card lets out, and a quota `spent` that drops the rest.」
// 「[Opus 5.6] Where MYCELIA_NFT names no nft, this does nothing.」
//
// 「[Opus 5.6] The quota is not the count: it counts what it dropped too, and says it used exactly its」
// 「[Opus 5.6] limit while it holds (nft 1.1.7 on T, 2026-12-26). So `card` is what is counted, and the quota」
// 「[Opus 5.6] is set to what is left, from nothing used.」

import asks : askAs;
import etcd : leaseBody, Stays;
import deploys : Rounds;
import http : Http, ToNode;
import went : askNames, Line, linesNow = lines, toJson;

enum LIMIT = "/limit/";
enum SENT = "/sent/";
enum KEPT = ".local/state/ug/sent";
// 「[Opus 5.6] Seconds that what was sent stays said: a week, so a machine that is gone is still seen to be.」
enum SENT_STAYS = 7 * 24 * 3600;
// 「[Opus 5.6] Seconds between two counts, and between two rounds to etcd where the machine names none」
// 「[Opus 5.6] (MYCELIA_ETCD_EVERY, deploys.d). What is sent between the last count and a reboot is not counted.」
enum EVERY = 60;

// 「[Opus 5.6] What is kept on the machine, across a reboot and a mycelia that starts again.」
struct Kept {
    string month;     // the UTC month counted, 2026-12
    long before;      // sent this month before `card` began at nothing; less than 0 where the month began later
    long card;        // what `card` said last
    long image;       // the limit the machine's image came with
    long put = -1;    // what the quota was last set to
    long next = -1;   // what it was being set to
    long said = -1;   // the limit etcd said last, -1 for none
}

long sentOf(const Kept k) { return k.before + k.card; }
long limitOf(const Kept k) { return k.said >= 0 ? k.said : k.image; }
bool heldOf(const Kept k) { return sentOf(k) >= limitOf(k); }
long leftOf(const Kept k) { return heldOf(k) ? 0 : limitOf(k) - sentOf(k); }

// 「[Opus 5.6] What is kept, with what nft says now. A counter lower than it was began again: a reboot, or」
// 「[Opus 5.6] a switch that made the table anew. A quota that is not one mycelia set is the image's.」
Kept counted(Kept k, const(char)[] month, long card, long quota) {
    if (card < k.card) k.before += k.card;
    if (quota != k.put && quota != k.next) k.image = quota;
    k.card = card;
    if (k.month != month) {
        if (k.month.length) k.before = -card;
        k.month = month.idup;
    }
    return k;
}

// 「[Opus 5.6] Whether the quota is to be set again: it holds where it should not or the other way round, or」
// 「[Opus 5.6] is more than a hundredth of the limit off. It does not count what goes past it, as SSH does on G.」
bool setAgain(const Kept k, long quota, long used) {
    auto left = leftOf(k), gives = used >= quota ? 0 : quota - used;
    if ((left == 0) != (gives == 0)) return true;
    auto off = left > gives ? left - gives : gives - left;
    return off > limitOf(k) / 100;
}

// 「[Opus 5.6] What was last said in etcd.」
struct Said {
    long at;
    string month;
    long sent, limit;
    bool held;
    size_t names;
}

// 「[Opus 5.6] Said again when it moved a hundredth of the limit, when what holds changed, when it went to more」
// 「[Opus 5.6] names, and each new hour.」
bool sayAgain(const Said s, const Kept k, long now, size_t names) {
    if (s.at == 0 || now / 3600 != s.at / 3600) return true;
    if (s.month != k.month || s.limit != limitOf(k) || s.held != heldOf(k)) return true;
    if (names > s.names) return true;
    auto step = limitOf(k) / 100;
    return step > 0 && sentOf(k) - s.sent >= step;
}

// 「[Opus 5.6] The bytes /limit/<machine> says, or -1 where it says none that can be read. A limit of a month」
// 「[Opus 5.6] that is over holds on until QNTX says the new month's.」
long egressOf(const(char)[] value) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(value);
        if (said.type != JSONType.object) return -1;
        if (auto egress = "egress" in said)
            if (egress.type == JSONType.integer && egress.integer >= 0) return egress.integer;
    } catch (Exception) {
    }
    return -1;
}

// 「[Opus 5.6] `bytes` and `used` of what nft -j says of one counter or quota; false where it says none.」
bool nftSaid(const(char)[] answer, string kind, out long bytes, out long used) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(answer);
        if (said.type != JSONType.object) return false;
        auto all = "nftables" in said;
        if (all is null || all.type != JSONType.array) return false;
        foreach (one; all.array) {
            if (one.type != JSONType.object) continue;
            auto it = kind in one;
            if (it is null || it.type != JSONType.object) continue;
            auto b = "bytes" in *it;
            if (b is null || b.type != JSONType.integer) return false;
            bytes = b.integer;
            if (auto u = "used" in *it) if (u.type == JSONType.integer) used = u.integer;
            return true;
        }
    } catch (Exception) {
    }
    return false;
}

// 「[Opus 5.6] A moment in UTC, whole or its month alone.」
string utc(long at) {
    import std.datetime.date : Date, DateTime, TimeOfDay;
    import core.time : seconds;
    return (DateTime(Date(1970, 1, 1), TimeOfDay(0, 0, 0)) + at.seconds).toISOExtString ~ "Z";
}

string monthOf(long at) { return utc(at)[0 .. 7]; }

// 「[Opus 5.6] What /sent/<machine> holds, with where it went (went.d).」
string sentJson(const Kept k, long now, const Line[] lines) {
    import std.conv : to;
    return `{"month":"` ~ k.month ~ `","sent":` ~ sentOf(k).to!string ~ `,"limit":` ~ limitOf(k).to!string ~ `,"held":` ~ (heldOf(k) ? "true" : "false")
        ~ `,"at":"` ~ utc(now) ~ `","to":` ~ toJson(lines, sentOf(k)) ~ `}`;
}

string keptJson(const Kept k) {
    import std.conv : to;
    return `{"month":"` ~ k.month ~ `","before":` ~ k.before.to!string ~ `,"card":` ~ k.card.to!string ~ `,"image":` ~ k.image.to!string
        ~ `,"put":` ~ k.put.to!string ~ `,"next":` ~ k.next.to!string ~ `,"said":` ~ k.said.to!string ~ "}\n";
}

// 「[Opus 5.6] False where the text is not whole: a count that is not known is not taken for none.」
bool keptFrom(const(char)[] text, out Kept k) {
    import std.json : JSONType, parseJSON;
    try {
        auto said = parseJSON(text);
        k.month = said["month"].str;
        k.before = said["before"].integer;
        k.card = said["card"].integer;
        k.image = said["image"].integer;
        k.put = said["put"].integer;
        k.next = said["next"].integer;
        k.said = said["said"].integer;
        return true;
    } catch (Exception) {
        k = Kept.init;
        return false;
    }
}

// 「[Opus 5.6] What /v3/kv/put is asked.」
string putBody(const(char)[] machine, const(char)[] value, Stays stays) {
    import deploys : b64;
    return (`{"key":"` ~ b64(SENT ~ machine) ~ `","value":"` ~ b64(value) ~ `"`
        ~ (stays.lease.length ? `,"lease":"` ~ stays.lease ~ `"` : "") ~ `}`).idup;
}

string limitBody(const(char)[] machine) {
    import deploys : b64;
    return (`{"key":"` ~ b64(LIMIT ~ machine) ~ `"}`).idup;
}

// 「[Opus 5.6] --- In mycelia's loop ---」

private __gshared {
    string nft_, path_, machine_, user_, passwordFile_, pass_;
    string[] endpoints_;
    size_t at_;
    Rounds rounds;
    long countedAt, now_;
    bool going, again;
    Kept kept_;
    Said said_;
    char[1 << 14] answer = void;
    string refusal, refusalHere;
}

private void sayOnce(ref string last, string line) {
    import said : said;
    if (line == last) return;
    last = line;
    if (line.length) said("mycelia: what this machine sends: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Opus 5.6] Whether a round is out.」
bool asking() { return going; }

// 「[Opus 5.6] Names nft, this machine, the etcd and what is kept, once, and says what it does.」
void sentFrom(const(char)[] home) {
    import deploys : endpointsOf, EVERY_NAMED, everyOf, named;
    import etcd : endpointsNamed;
    import said : said;
    import std.file : exists, readText;
    import std.process : environment;
    nft_ = null;
    auto nft = environment.get("MYCELIA_NFT", "");
    if (nft.length == 0) return;
    auto machine = environment.get("MYCELIA_NODE", "");
    auto all = endpointsOf(endpointsNamed());
    auto user = environment.get("QNTX_ETCD_USER", "");
    auto file = environment.get("QNTX_ETCD_PASSWORD_FILE", "");
    string why;
    if (!named(machine)) why = "MYCELIA_NODE names no machine";
    else if (all.length == 0) why = "QNTX_ETCD_ENDPOINT names no etcd";
    else if (user.length && file.length == 0) why = "QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file";
    path_ = (home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/" ~ KEPT;
    kept_ = Kept.init;
    if (why.length == 0) {
        try {
            if (path_.exists && !keptFrom(readText(path_), kept_)) why = path_ ~ " does not read, and what was sent before is in it";
        } catch (Exception e) {
            why = "what was kept of it was not read: " ~ e.msg;
        }
    }
    if (why.length) {
        said("mycelia: what this machine sends is not counted, and its image's limit holds: %.*s\n", cast(int) why.length, why.ptr);
        return;
    }
    machine_ = machine;
    endpoints_ = all;
    at_ = 0;
    user_ = user;
    passwordFile_ = file;
    pass_ = null;
    rounds = Rounds(everyOf(environment.get(EVERY_NAMED, "")));
    countedAt = 0;
    said_ = Said.init;
    refusal = refusalHere = null;
    import went : wentAt;
    wentAt(home);
    nft_ = nft;
    said("mycelia: what this machine sends is counted, and held to what %.*s%.*s says, else to its image's limit\n",
        cast(int) LIMIT.length, LIMIT.ptr, cast(int) machine_.length, machine_.ptr);
}

// 「[Opus 5.6] Once a pass: counted every EVERY seconds, and a round to etcd when one is due and none is out.」
void pass(long now) {
    if (nft_.length == 0) return;
    now_ = now;
    auto far = rounds.every > 0;
    auto due = !going && (far ? rounds.due(now) : rounds.last == 0 || now - rounds.last >= EVERY);
    if (!due && countedAt != 0 && now >= countedAt && now - countedAt < EVERY) return;
    countedAt = now;
    askNames(now);
    if (!countHere() || !due) return;
    countWhere();
    at_ = rounds.begin(now, at_);
    again = false;
    if (far) pass_ = null;
    going = user_.length && pass_.length == 0 ? signIn() : readLimit();
}

private bool nftRan(string[] asked, out string output) {
    import std.process : execute;
    import std.string : strip;
    try {
        auto r = execute([nft_] ~ asked);
        output = r.output;
        if (r.status == 0) return true;
        output = r.output.strip;
    } catch (Exception e) {
        output = e.msg;
    }
    return false;
}

private bool nftNow(string kind, string name, out long bytes, out long used) {
    string output;
    if (nftRan(["-j", "list", kind, "inet", "egress", name], output) && nftSaid(output, kind, bytes, used)) return true;
    sayOnce(refusalHere, "nft did not say the " ~ kind ~ " " ~ name ~ " of inet egress, so nothing is said of it in etcd and the limit stands as it is: " ~ output);
    return false;
}

private bool countHere() {
    long card, quota, used, none;
    if (!nftNow("counter", "card", card, none) || !nftNow("quota", "spent", quota, used)) return false;
    auto k = counted(kept_, monthOf(now_), card, quota);
    if (!keep(k)) return false;
    if (!hold(quota, used)) return false;
    sayOnce(refusalHere, null);
    return true;
}

// 「[Opus 5.6] Where it went, each time a round goes out and not each minute: nft took 0.14 s to say 5000」
// 「[Opus 5.6] addresses (T, 2026-12-26). What went since the last one before a reboot is in the rest.」
private void countWhere() {
    import went : count;
    string table;
    // 「[Opus 5.6] What nft says where it fails is no table, and count says it.」
    nftRan(["-j", "list", "table", "inet", "egress"], table);
    count(table, kept_.month);
}

private bool keep(Kept k) {
    import std.file : mkdirRecurse, rename, write;
    import std.path : dirName;
    if (k == kept_) return true;
    kept_ = k;
    try {
        mkdirRecurse(path_.dirName);
        write(path_ ~ ".next", keptJson(k));
        rename(path_ ~ ".next", path_);
        return true;
    } catch (Exception e) {
        sayOnce(refusalHere, "it was not kept: " ~ e.msg);
        return false;
    }
}

// 「[Opus 5.6] The quota is set to what is left. What it is being set to is kept first: a mycelia that ends in」
// 「[Opus 5.6] between does not take its own number for the image's.」
private bool hold(long quota, long used) {
    import said : said;
    import std.conv : to;
    if (!setAgain(kept_, quota, used)) return true;
    auto left = leftOf(kept_);
    auto k = kept_;
    k.next = left;
    if (!keep(k)) return false;
    string output;
    if (!nftRan(["add", "quota", "inet", "egress", "spent", "{", "over", left.to!string, "bytes", "}"], output)
        || !nftRan(["reset", "quota", "inet", "egress", "spent"], output)) {
        sayOnce(refusalHere, "its limit was not set: " ~ output);
        return false;
    }
    k.put = left;
    if (!keep(k)) return false;
    said("mycelia: this machine sent %lld bytes of the %lld it may in %.*s (%s), and has %lld left%s\n", sentOf(kept_), limitOf(kept_),
        cast(int) kept_.month.length, kept_.month.ptr, kept_.said >= 0 ? "as etcd says".ptr : "as its image says".ptr, left,
        left == 0 ? ": it is held".ptr : "".ptr);
    return true;
}

private bool ask(string path, const(char)[] body_, void function(ref const Http, void*) done) {
    return askAs(endpoints_[at_] ~ path, true, body_, pass_.length ? pass_ : null, false, ToNode(), answer[], 10, done, null, rounds.every > 0);
}

private bool answered(ref const Http r, string what) {
    import json : jsonString;
    import std.conv : to;
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    going = false;
    // 「[Opus 5.6] What etcd lets a user in with ends. It is let in anew at once, once a round: a person who」
    // 「[Opus 5.6] pauses a machine does not wait another round for it.」
    if (r.status == 401 && pass_.length) {
        pass_ = null;
        if (!again) {
            again = true;
            going = signIn();
            return false;
        }
    }
    string why = r.why().idup;
    if (why.length == 0) why = "it answered " ~ r.status.to!string ~ " " ~ jsonString(answer[0 .. r.len], "message").idup;
    if (r.code != 0 && !r.overran && endpoints_.length > 1) {
        at_ = (at_ + 1) % endpoints_.length;
        pass_ = null;
    }
    if (r.code != 0 && !r.overran) rounds.unreached();
    sayOnce(refusal, "in etcd, " ~ what ~ ": " ~ why);
    return false;
}

private bool signIn() {
    import backlog : signInBodyInto;
    import std.file : readText;
    import std.string : strip;
    string password;
    try password = readText(passwordFile_).strip;
    catch (Exception e) {
        sayOnce(refusal, "the password of etcd's user was not read: " ~ e.msg);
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
        sayOnce(refusal, "in etcd, its user was not let in: etcd gave nothing to ask with");
        return;
    }
    going = readLimit();
}

private bool readLimit() { return ask("/v3/kv/range", limitBody(machine_), &gotLimit); }

private void gotLimit(ref const Http r, void*) {
    import etcd : valueInto;
    if (!answered(r, "its limit was not read, and the one it has holds")) return;
    askNames(now_);
    auto value = new char[r.len + 1];
    auto n = valueInto(answer[0 .. r.len], value);
    auto k = kept_;
    k.said = n == size_t.max ? -1 : egressOf(value[0 .. n]);
    if (n != size_t.max && k.said < 0)
        sayOnce(refusal, ("in etcd, its limit names no bytes, so its image's holds: " ~ value[0 .. n]).idup);
    else sayOnce(refusal, null);
    going = false;
    if (!keep(k) || !countHere()) return;
    if (sayAgain(said_, kept_, now_, linesNow().length)) going = ask("/v3/lease/grant", leaseBody(SENT_STAYS), &gotLease);
}

private void gotLease(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "what it sent was given no end, so it is not said")) return;
    auto id = jsonString(answer[0 .. r.len], "ID").idup;
    if (id.length == 0) {
        going = false;
        sayOnce(refusal, "in etcd, what it sent was given no end, so it is not said: etcd named no lease");
        return;
    }
    auto lines = linesNow();
    saying = Said(now_, kept_.month, sentOf(kept_), limitOf(kept_), heldOf(kept_), lines.length);
    going = ask("/v3/kv/put", putBody(machine_, sentJson(kept_, now_, lines), Stays.underLease(id)), &gotSaid);
}

private __gshared Said saying;

private void gotSaid(ref const Http r, void*) {
    if (!answered(r, "what it sent was not said")) return;
    said_ = saying;
    going = false;
}
