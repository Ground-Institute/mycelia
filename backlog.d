module backlog;

// "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog, and it cares about resource utilisation and can deprioritise or prioritise processes running on the machine it runs on."
// "ramen would in fact be owning it's own backlog, and it would not care about resource utilisation and just work as hard as it can."
// "Why wouldn't we be able to use L ? When I am not using it myself."
// "well, it depends, if there's no network connectivity it would not be usefull"
//
// 「[Fable 5.2] An item waits in etcd as a key, /backlog/<kind>/<name>, its value the item on」
// 「[Fable 5.2] one line, in the etcd QNTX_ETCD_ENDPOINT names. While this machine carries work」
// 「[Fable 5.2] (carries, below), mycelia takes each out of etcd and places it in the backlog」
// 「[Fable 5.2] RAMEN_BACKLOG names, a folder of ramen's, as <kind>/<name> (ramen's backlog.d).」
// 「[Fable 5.2] With either of the two not named, nothing is picked up. It is asked in mycelia's」
// 「[Fable 5.2] own loop (asks.d), which waits for none of it.」
//
// "but does Mycelia also say like, hey, I'm trying this, and i will update the key once the outcome is known ?"
// 「[Fable 5.2] Taken is said on the key, and the key stays: under the item's line mycelia puts」
// 「[Fable 5.2] one of its own, "trying <this machine> <when>". It is put only while the key is」
// 「[Fable 5.2] as mycelia read it, so of several machines one's line gets there, and that one」
// 「[Fable 5.2] places the item. A key with more than its item's line is another's, or is done,」
// 「[Fable 5.2] and is left. One that could not be placed is put back as it waited.」
//
// "can't and etcd key's be made to evict in like an hour after it's key is set to certain value"
// "and/or also evict if it's key value hasn't been changed since like three hours?"
// 「[Fable 5.2] mycelia takes no key out. What it puts is under a lease of three hours, so」
// 「[Fable 5.2] etcd deletes the key itself three hours after it last changed. The outcome is」
// 「[Fable 5.2] whoever knows it's to put (for a job of GitHub's, the node: QNTX」
// 「[Fable 5.2] server/github_backlog.go), with its own time.」
//
// "names and collections and just smaller things, messages say's status"
// 「[Fable 5.2] Where etcd authenticates, mycelia asks as the etcd user QNTX_ETCD_USER names,」
// 「[Fable 5.2] with the password the file QNTX_ETCD_PASSWORD_FILE names holds, as a node asks」
// 「[Fable 5.2] as the user of its am.toml's [etcd]. That user's role is what lets it reach」
// 「[Fable 5.2] /backlog/ and nothing else. With no user named it asks as nobody.」

import http : Http;
import machine : Machine, Unread;

enum PREFIX = "/backlog/";
// 「[Fable 5.2] The key after every key under the prefix: '/' + 1 is '0'.」
enum PREFIX_END = "/backlog0";

// 「[Fable 5.2] This machine carries work when its person is not using it and it has a way out:」
// 「[Fable 5.2] their screen is locked, and the kernel holds a default route. A part that was not」
// 「[Fable 5.2] read is no yes, and neither is a machine not read yet.」
bool carries(ref const Machine m) {
    if (m.at == 0) return false;
    if (m.unread & (Unread.away | Unread.connected)) return false;
    if (lowWithoutCharger(m)) return false;
    return m.locked && m.connected;
}

// "for example Mycelia wont put more into ramen's backlog if we have less than 19% battery and no charger"
// 「[Opus 5.5] A battery read under LOW_BATTERY, with no charger read in. A machine with no」
// 「[Opus 5.5] battery, as k, has none to run low.」
enum LOW_BATTERY = 19;

bool lowWithoutCharger(ref const Machine m) {
    if (m.unread & Unread.battery) return false;
    if (m.battery >= LOW_BATTERY) return false;
    return (m.unread & Unread.charger) || !m.charger;
}

// 「[Fable 5.2] A kind's name, as ramen names one (its bounds.d, kindNamed): a-z, 0-9 and '-'.」
bool kindNamed(const(char)[] s) {
    if (s.length == 0 || s.length > 64) return false;
    foreach (c; s)
        if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')) return false;
    return true;
}

// 「[Fable 5.2] An item's name, as ramen names one (its backlog.d, itemNamed): a file's name,」
// 「[Fable 5.2] of a-z, 0-9, '-', '_' and '.', and no dot first.」
bool itemNamed(const(char)[] s) {
    if (s.length == 0 || s.length > 200 || s[0] == '.') return false;
    foreach (c; s)
        if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.')) return false;
    return true;
}

// 「[Fable 5.2] The kind and the name a key says, as slices of it. False for a key that says」
// 「[Fable 5.2] neither: it is nothing to place, and is left where it is.」
bool placeOf(const(char)[] key, out const(char)[] kind, out const(char)[] name) {
    if (key.length <= PREFIX.length || key[0 .. PREFIX.length] != PREFIX) return false;
    auto rest = key[PREFIX.length .. $];
    size_t slash = rest.length;
    foreach (i, c; rest) if (c == '/') { slash = i; break; }
    if (slash == rest.length) return false;
    kind = rest[0 .. slash];
    name = rest[slash + 1 .. $];
    return kindNamed(kind) && itemNamed(name);
}

// "and/or also evict if it's key value hasn't been changed since like three hours?"
enum UNCHANGED_SECONDS = 3 * 60 * 60;
// 「[Fable 5.2] What starts the line a machine puts under an item it places.」
enum TRYING = "trying ";

// 「[Fable 5.2] What a key's value says: nothing mycelia reads as an item; an item that waits,」
// 「[Fable 5.2] its one line; or an item with more under it, which a machine tries or is done.」
enum Says { nothing, waits, more }

Says saysOf(const(char)[] value, out const(char)[] item) {
    while (value.length > 0 && (value[$ - 1] == '\n' || value[$ - 1] == '\r' || value[$ - 1] == ' ')) value = value[0 .. $ - 1];
    size_t eol = value.length;
    foreach (i, c; value) if (c == '\n') { eol = i; break; }
    if (!itemOf(value[0 .. eol], item)) return Says.nothing;
    return eol == value.length ? Says.waits : Says.more;
}

// 「[Fable 5.2] The value a key holds once this machine tries its item: the item's line, and」
// 「[Fable 5.2] under it who tries it and since when. 0 when it does not fit.」
size_t tryingInto(const(char)[] item, const(char)[] machine, long since, char[] dest) {
    auto w = Out(dest);
    w.put(item);
    w.put("\n");
    w.put(TRYING);
    w.put(machine);
    w.put(" ");
    w.putNumber(since);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] A machine's name as it goes on a key: its host name up to the first dot, in」
// 「[Fable 5.2] a-z, 0-9 and '-'. Its length, 0 for a host with no name.」
size_t machineNameInto(const(char)[] host, char[] dest) {
    size_t n = 0;
    foreach (said; host) {
        char c = said;
        if (c == '.' || n >= dest.length) break;
        if (c >= 'A' && c <= 'Z') c = cast(char)(c - 'A' + 'a');
        dest[n++] = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ? c : '-';
    }
    return n;
}

// 「[Fable 5.2] The item a value is: its one line, without the newline it may end with. False」
// 「[Fable 5.2] for none, for more than a line, and for more than ramen is handed.」
enum ITEM_BYTES = 1024;
bool itemOf(const(char)[] value, out const(char)[] item) {
    while (value.length > 0 && (value[$ - 1] == '\n' || value[$ - 1] == '\r' || value[$ - 1] == ' ')) value = value[0 .. $ - 1];
    if (value.length == 0 || value.length > ITEM_BYTES) return false;
    foreach (c; value) if (c < 0x20 || c == 0x7f) return false;
    item = value;
    return true;
}

private struct Out {
    char[] dest;
    size_t o;
    bool full;
    void put(const(char)[] t) {
        foreach (c; t) { if (o < dest.length) dest[o++] = c; else full = true; }
    }
    void putB64(const(char)[] t) {
        import etcd : base64Into;
        auto n = base64Into(t, dest[o .. $]);
        if (n == 0 && t.length > 0) full = true;
        o += n;
    }
    void putNumber(long v) {
        char[24] d = 0;
        size_t dl = 0;
        if (v <= 0) d[dl++] = '0';
        else while (v > 0 && dl < d.length) { d[dl++] = cast(char)('0' + v % 10); v /= 10; }
        foreach_reverse (i; 0 .. dl) put(d[i .. i + 1]);
    }
}

// 「[Fable 5.2] What /v3/kv/range is asked first: every key under the prefix, alone, that」
// 「[Fable 5.2] changed at revision from or after it. A key stays in etcd after it was tried,」
// 「[Fable 5.2] so what a pickup went through is not asked for again until it changes.」
size_t keysBodyInto(long from, char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.putB64(PREFIX);
    w.put(`","range_end":"`);
    w.putB64(PREFIX_END);
    w.put(`","keys_only":true,"min_mod_revision":"`);
    w.putNumber(from);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/kv/range is asked for one key's value: the key, base64 as etcd gave it.」
size_t keyBodyInto(const(char)[] keyB64, char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.put(keyB64);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/lease/grant is asked: a lease of this many seconds, for one put.」
size_t leaseBodyInto(long seconds, char[] dest) {
    auto w = Out(dest);
    w.put(`{"TTL":"`);
    w.putNumber(seconds);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/lease/revoke is asked, to end a lease nothing was put under.」
size_t leaseEndBodyInto(const(char)[] lease, char[] dest) {
    auto w = Out(dest);
    w.put(`{"ID":"`);
    w.put(lease);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/kv/txn is asked: the key is put as value under the lease, only while」
// 「[Fable 5.2] it is at the revision it was read at. Another that put it since moved it, and」
// 「[Fable 5.2] then nothing is put.」
size_t swapBodyInto(const(char)[] keyB64, long at, const(char)[] value, const(char)[] lease, char[] dest) {
    auto w = Out(dest);
    w.put(`{"compare":[{"key":"`);
    w.put(keyB64);
    w.put(`","target":"MOD","result":"EQUAL","mod_revision":"`);
    w.putNumber(at);
    w.put(`"}],"success":[{"request_put":{"key":"`);
    w.put(keyB64);
    w.put(`","value":"`);
    w.putB64(value);
    w.put(`","lease":"`);
    w.put(lease);
    w.put(`"}}]}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/auth/authenticate is asked: the user and its password, as JSON says a」
// 「[Fable 5.2] string, so a password with a quote in it is still that password.」
size_t signInBodyInto(const(char)[] user, const(char)[] password, char[] dest) {
    auto w = Out(dest);
    void putString(const(char)[] t) {
        enum HEX = "0123456789abcdef";
        foreach (c; t) {
            char[1] one = c;
            if (c == '"' || c == '\\') { w.put("\\"); w.put(one[]); }
            else if (c < 0x20) {
                char[6] u = ['\\', 'u', '0', '0', HEX[c >> 4], HEX[c & 15]];
                w.put(u[]);
            }
            else w.put(one[]);
        }
    }
    w.put(`{"name":"`);
    putString(user);
    w.put(`","password":"`);
    putString(password);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] Whether etcd says the txn put it: "succeeded":true. It says nothing of it」
// 「[Fable 5.2] when the key had moved: another's line got there first.」
bool swapped(const(char)[] answer) {
    enum KEY = `"succeeded"`;
    for (size_t i = 0; i + KEY.length < answer.length; i++) {
        if (answer[i .. i + KEY.length] != KEY) continue;
        size_t j = i + KEY.length;
        while (j < answer.length && answer[j] == ' ') j++;
        if (j >= answer.length || answer[j] != ':') continue;
        j++;
        while (j < answer.length && answer[j] == ' ') j++;
        return j + 4 <= answer.length && answer[j .. j + 4] == "true";
    }
    return false;
}

// 「[Fable 5.2] A number etcd says as a string, as it says each of its 64 bit ones: the」
// 「[Fable 5.2] revision a key was last put at, a lease's id. -1 when it says none.」
long numberSaid(const(char)[] answer, const(char)[] key) {
    import json : jsonString;
    auto r = jsonString(answer, key);
    if (r is null || r.length == 0 || r.length > 19) return -1;
    long v = 0;
    foreach (c; r) {
        if (c < '0' || c > '9') return -1;
        v = v * 10 + (c - '0');
    }
    return v;
}

// 「[Fable 5.2] --- The pickup, in mycelia's loop ---」

private __gshared {
    char[256] host_ = 0;
    size_t hostLen;
    char[1024] dir_ = 0;
    size_t dirLen;
    // 「[Fable 5.2] The etcd user mycelia asks as, and the file its password is in; and what etcd」
    // 「[Fable 5.2] gave it to ask with once it was let in, held until etcd takes it no more.」
    char[128] user_ = 0;
    size_t userLen;
    char[1024] passwordFile = 0;
    size_t passwordFileLen;
    char[2048] pass_ = 0;
    size_t passLen;
    // 「[Fable 5.2] A pickup is out: the next is not started until it is through.」
    bool going;
    // 「[Fable 5.2] Whether the machine carried work at its last reading.」
    bool carrying;
    char[1 << 16] answer = void;
    // 「[Fable 5.2] The keys of one read, base64, a line each.」
    char[1 << 16] keys = void;
    size_t keysLen, keysAt;
    char[512] key64 = void;
    size_t key64Len;
    char[400] keyText = void;
    const(char)[] kind, name;
    // 「[Fable 5.2] What the key holds, the item its first line, and the revision it was read at.」
    char[ITEM_BYTES + 512] valueBuf = void;
    const(char)[] item;
    long valueAt;
    // 「[Fable 5.2] The lease this key is put under, as etcd gave its id.」
    char[24] lease_ = 0;
    size_t leaseLen;
    // 「[Fable 5.2] The revision the keys of this pickup were read at, and the one every key was」
    // 「[Fable 5.2] gone through at: keys that changed after it are the next pickup's.」
    long readAt, through;
    // 「[Fable 5.2] This machine's name, and when it was last read to carry work.」
    char[64] machine_ = 0;
    size_t machineLen;
    long carriedAt;
    // 「[Fable 5.2] What was last said of etcd not answering, and of a key left there.」
    Once refusal, left;
}

private struct Once {
    char[512] line = 0;
    size_t len;
}

// 「[Fable 5.2] A refusal is said once, until what is refused or why changes: a pickup is」
// 「[Fable 5.2] tried again every pass the machine carries work.」
private void sayOnce(ref Once last, const(char)[] what, const(char)[] why) {
    import said : said;
    char[512] line = 0;
    size_t n = 0;
    foreach (c; what) if (n < line.length) line[n++] = c;
    foreach (c; ": ") if (n < line.length) line[n++] = c;
    foreach (c; why) if (n < line.length) line[n++] = c;
    if (n == last.len && line[0 .. n] == last.line[0 .. n]) return;
    last.line[0 .. n] = line[0 .. n];
    last.len = n;
    said("mycelia: the backlog in etcd at %.*s: %.*s\n", cast(int) hostLen, host_.ptr, cast(int) n, line.ptr);
}

// 「[Fable 5.2] Whether etcd answered. When it did not, why is said, and the pickup is over.」
private bool answered(ref const Http r, const(char)[] what) {
    if (r.code == 0 && r.status == 200 && !r.overran) return true;
    // 「[Fable 5.2] 401: etcd takes what it gave mycelia to ask with no more. It is let go of,」
    // 「[Fable 5.2] and the next pass asks to be let in again.」
    if (r.status == 401) passLen = 0;
    char[320] status = 0;
    const(char)[] why = r.why();
    if (r.overran) why = "it answered with more than mycelia holds";
    else if (why.length == 0) {
        import core.stdc.stdio : snprintf;
        import json : jsonString;
        // 「[Fable 5.2] etcd's own words for why, where it gave some.」
        auto message = jsonString(answer[0 .. r.len], "message");
        auto n = snprintf(status.ptr, status.length, "it answered %d %.*s", r.status,
            cast(int)(message.length < 240 ? message.length : 240), message.ptr);
        why = status[0 .. n > 0 && n < status.length ? n : 0];
    }
    sayOnce(refusal, what, why);
    going = false;
    return false;
}

private bool ask(const(char)[] path, const(char)[] body_, void function(ref const Http, void*) done) {
    import asks : askAs;
    import http : ToNode;
    char[512] url = 0;
    if (hostLen + path.length >= url.length || body_.length == 0) return false;
    url[0 .. hostLen] = host_[0 .. hostLen];
    url[hostLen .. hostLen + path.length] = path[];
    // 「[Fable 5.2] No key of ground's signs it: etcd is not a node. It is asked with what etcd」
    // 「[Fable 5.2] gave the user it let in, or as nobody.」
    return askAs(url[0 .. hostLen + path.length], true, body_, passLen > 0 ? pass_[0 .. passLen] : null, false,
        ToNode(), answer[], 10, done);
}

// 「[Fable 5.2] Whether a pickup is out.」
bool picking() { return going; }

// 「[Fable 5.2] Names the etcd and ramen's backlog from mycelia's environment, once, and says」
// 「[Fable 5.2] what it will do. mycelia knows neither by itself.」
void placesFrom() {
    import core.stdc.stdlib : getenv;
    import etcd : endpoint;
    import said : said;
    auto at = endpoint();
    auto to = getenv("RAMEN_BACKLOG\0".ptr);
    size_t tn = 0;
    while (to !is null && to[tn] != 0) tn++;
    if (at is null && tn == 0) return;
    if (at is null || tn == 0) {
        said("mycelia: no backlog is picked up: %s is not named\n", at is null ? "QNTX_ETCD_ENDPOINT\0".ptr : "RAMEN_BACKLOG\0".ptr);
        return;
    }
    if (at.length >= host_.length || tn >= dir_.length) {
        said("mycelia: no backlog is picked up: the etcd or the backlog is named longer than mycelia holds\n");
        return;
    }
    host_[0 .. at.length] = at[];
    hostLen = at.length;
    dir_[0 .. tn] = to[0 .. tn];
    dirLen = tn;
    auto as = getenv("QNTX_ETCD_USER\0".ptr);
    auto file = getenv("QNTX_ETCD_PASSWORD_FILE\0".ptr);
    size_t an = 0, fn = 0;
    while (as !is null && as[an] != 0) an++;
    while (file !is null && file[fn] != 0) fn++;
    if (an > 0 && (fn == 0 || an >= user_.length || fn >= passwordFile.length)) {
        said("mycelia: no backlog is picked up: QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file mycelia holds the name of\n");
        hostLen = 0;
        return;
    }
    {
        import core.sys.posix.unistd : gethostname;
        char[256] hostName = 0;
        size_t hn = 0;
        if (gethostname(hostName.ptr, hostName.length - 1) == 0) while (hostName[hn] != 0) hn++;
        machineLen = machineNameInto(hostName[0 .. hn], machine_[]);
        if (machineLen == 0) {
            said("mycelia: no backlog is picked up: this machine has no host name to say who tries an item\n");
            hostLen = 0;
            return;
        }
    }
    user_[0 .. an] = as[0 .. an];
    userLen = an;
    passwordFile[0 .. fn] = file[0 .. fn];
    passwordFile[fn] = 0;
    passwordFileLen = fn;
    said("mycelia: while this machine carries work, %.*s is picked up from etcd at %.*s as %.*s into %.*s, tried as %.*s\n",
        cast(int) PREFIX.length, PREFIX.ptr, cast(int) hostLen, host_.ptr,
        cast(int)(userLen > 0 ? userLen : 6), userLen > 0 ? user_.ptr : "nobody".ptr, cast(int) dirLen, dir_.ptr,
        cast(int) machineLen, machine_.ptr);
}

// 「[Fable 5.2] This machine's name as it goes on a key it tries.」
const(char)[] machineNamed() { return machine_[0 .. machineLen]; }

// 「[Fable 5.2] Once a pass, with what the machine was just read to have: a pickup is started」
// 「[Fable 5.2] when this machine carries work and none is out.」
void pass(ref const Machine m) {
    carrying = carries(m);
    if (hostLen == 0 || dirLen == 0 || going || !carrying) return;
    carriedAt = m.at;
    if (userLen > 0 && passLen == 0) {
        going = signIn();
        return;
    }
    readKeys();
}

private void readKeys() {
    char[256] request = 0;
    auto n = keysBodyInto(through + 1, request[]);
    going = ask("/v3/kv/range", request[0 .. n], &gotKeys);
}

// 「[Fable 5.2] etcd is asked to let the user in, with the password its file holds now: read」
// 「[Fable 5.2] each time, so a password that was changed is the one asked with.」
private bool signIn() {
    import core.stdc.stdio : fclose, fopen, fread;
    char[1024] password = 0;
    auto f = fopen(passwordFile.ptr, "rb");
    if (f is null) {
        sayOnce(refusal, "the password of its user was not read", passwordFile[0 .. passwordFileLen]);
        return false;
    }
    auto pn = fread(password.ptr, 1, password.length, f);
    fclose(f);
    while (pn > 0 && (password[pn - 1] == '\n' || password[pn - 1] == '\r' || password[pn - 1] == ' ')) pn--;
    char[2600] request = 0;
    auto n = signInBodyInto(user_[0 .. userLen], password[0 .. pn], request[]);
    auto asked = ask("/v3/auth/authenticate", request[0 .. n], &gotIn);
    // 「[Fable 5.2] asks.d copied what it sends: the password stays nowhere of mycelia's.」
    password[] = 0;
    request[] = 0;
    return asked;
}

private void gotIn(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "its user was not let in")) return;
    auto given = jsonString(answer[0 .. r.len], "token");
    if (given.length == 0 || given.length > pass_.length) {
        sayOnce(refusal, "its user was not let in", "etcd gave nothing to ask with");
        going = false;
        return;
    }
    pass_[0 .. given.length] = given[];
    passLen = given.length;
    readKeys();
}

private void gotKeys(ref const Http r, void*) {
    import etcd : keysInto;
    if (!answered(r, "its keys were not given")) return;
    auto n = keysInto(answer[0 .. r.len], keys[]);
    if (n == size_t.max) {
        sayOnce(refusal, "its keys were not read", "there are more of them than mycelia holds");
        going = false;
        return;
    }
    readAt = numberSaid(answer[0 .. r.len], "revision");
    if (readAt < 0) {
        sayOnce(refusal, "its keys were not read", "etcd said no revision with them");
        going = false;
        return;
    }
    // 「[Fable 5.2] etcd answers again: what it refused before is said anew if it comes back.」
    refusal.len = 0;
    keysLen = n;
    keysAt = 0;
    next();
}

// 「[Fable 5.2] The next key of the read is asked for its value; with none left, or a machine」
// 「[Fable 5.2] that carries work no more, the pickup is over. With none left every key was」
// 「[Fable 5.2] gone through, and the next pickup asks for what changed since.」
private void next() {
    import etcd : unbase64Into;
    while (true) {
        if (!carrying) { going = false; return; }
        if (keysAt >= keysLen) { through = readAt; going = false; return; }
        size_t eol = keysAt;
        while (eol < keysLen && keys[eol] != '\n') eol++;
        auto one = keys[keysAt .. eol];
        keysAt = eol + 1;
        if (one.length == 0 || one.length > key64.length) continue;
        key64[0 .. one.length] = one[];
        key64Len = one.length;
        auto kn = unbase64Into(one, keyText[]);
        if (kn == size_t.max || !placeOf(keyText[0 .. kn], kind, name)) {
            sayOnce(left, "a key names no kind and item, and is left there", kn == size_t.max ? one : keyText[0 .. kn]);
            continue;
        }
        char[600] request = 0;
        auto n = keyBodyInto(key64[0 .. key64Len], request[]);
        if (!ask("/v3/kv/range", request[0 .. n], &gotValue)) going = false;
        return;
    }
}

private void gotValue(ref const Http r, void*) {
    import etcd : valueInto;
    if (!answered(r, "an item was not given")) return;
    auto n = valueInto(answer[0 .. r.len], valueBuf[]);
    // 「[Fable 5.2] No value: the key went between the two asks.」
    if (n == size_t.max) { next(); return; }
    final switch (saysOf(valueBuf[0 .. n], item)) {
        case Says.nothing:
            sayOnce(left, "a key's first line is no item, and it is left there", keyText[0 .. PREFIX.length + kind.length + 1 + name.length]);
            next();
            return;
        // 「[Fable 5.2] A machine tries it, or it is done.」
        case Says.more:
            next();
            return;
        case Says.waits:
            break;
    }
    valueAt = numberSaid(answer[0 .. r.len], "mod_revision");
    if (valueAt <= 0) { next(); return; }
    char[64] request = 0;
    auto b = leaseBodyInto(UNCHANGED_SECONDS, request[]);
    if (!ask("/v3/lease/grant", request[0 .. b], &gotLease)) going = false;
}

// 「[Fable 5.2] With the lease, the key is put as the item and this machine's line under it.」
private void gotLease(ref const Http r, void*) {
    import json : jsonString;
    if (!answered(r, "a lease was not given")) return;
    auto id = jsonString(answer[0 .. r.len], "ID");
    if (numberSaid(answer[0 .. r.len], "ID") <= 0 || id.length > lease_.length) {
        sayOnce(refusal, "a lease was not given", "etcd said no id for it");
        going = false;
        return;
    }
    lease_[0 .. id.length] = id[];
    leaseLen = id.length;
    char[ITEM_BYTES + 128] trying = 0;
    auto t = tryingInto(item, machine_[0 .. machineLen], carriedAt, trying[]);
    char[ITEM_BYTES * 2 + 1600] request = 0;
    auto b = swapBodyInto(key64[0 .. key64Len], valueAt, trying[0 .. t], lease_[0 .. leaseLen], request[]);
    if (t == 0 || !ask("/v3/kv/txn", request[0 .. b], &gotTried)) going = false;
}

private void gotTried(ref const Http r, void*) {
    import said : said;
    if (!answered(r, "an item was not said to be tried")) return;
    // 「[Fable 5.2] Another's line got there first: it is that one's to place. The lease this」
    // 「[Fable 5.2] machine's line would have been under holds nothing, and is ended.」
    if (!swapped(answer[0 .. r.len])) {
        char[64] request = 0;
        auto b = leaseEndBodyInto(lease_[0 .. leaseLen], request[]);
        if (!ask("/v3/lease/revoke", request[0 .. b], &gotEnded)) going = false;
        return;
    }
    auto triedAt = numberSaid(answer[0 .. r.len], "revision");
    const(char)[] why;
    final switch (place(why)) {
        case Placed.placed:
            said("mycelia: placed %.*s/%.*s in ramen's backlog: %.*s\n", cast(int) kind.length, kind.ptr,
                cast(int) name.length, name.ptr, cast(int) item.length, item.ptr);
            break;
        case Placed.stood:
            said("mycelia: %.*s/%.*s stands in ramen's backlog already, and is not placed again\n",
                cast(int) kind.length, kind.ptr, cast(int) name.length, name.ptr);
            break;
        case Placed.failed:
            said("mycelia: %.*s/%.*s could not be placed in ramen's backlog, and is put back: %.*s\n",
                cast(int) kind.length, kind.ptr, cast(int) name.length, name.ptr, cast(int) why.length, why.ptr);
            // 「[Fable 5.2] Back to its item's line alone, while the key is still as this machine put it.」
            char[ITEM_BYTES * 2 + 1600] request = 0;
            auto b = swapBodyInto(key64[0 .. key64Len], triedAt, item, lease_[0 .. leaseLen], request[]);
            if (!ask("/v3/kv/txn", request[0 .. b], &gotBack)) {
                lost("etcd was not asked");
                going = false;
            }
            return;
    }
    next();
}

private void gotEnded(ref const Http r, void*) {
    if (!answered(r, "a lease nothing is under was not ended")) return;
    next();
}

private void gotBack(ref const Http r, void*) {
    if (r.code != 0 || r.status != 200) {
        lost("etcd did not take it");
        going = false;
        return;
    }
    // 「[Fable 5.2] Put back, and the pickup is over: the next key would fail to be placed as well.」
    going = false;
}

// 「[Fable 5.2] Said to be tried by this machine, not placed, and not put back: said whole, so」
// 「[Fable 5.2] it is not left unseen. Its key goes when its three hours are over.」
private void lost(const(char)[] why) {
    import said : said;
    said("mycelia: %.*s/%.*s says this machine tries it and was not placed (%.*s): %.*s\n", cast(int) kind.length, kind.ptr,
        cast(int) name.length, name.ptr, cast(int) why.length, why.ptr, cast(int) item.length, item.ptr);
}

private enum Placed { placed, stood, failed }

// 「[Fable 5.2] The item written beside where it goes, under a name ramen does not read, and」
// 「[Fable 5.2] linked in: a link to a name that stands fails, so an item is never written over.」
private Placed place(out const(char)[] why) {
    import core.stdc.errno : errno, EEXIST;
    import core.stdc.stdio : fopen, fwrite, fclose, snprintf;
    import core.stdc.string : strerror, strlen;
    import core.sys.posix.sys.stat : mkdir;
    import core.sys.posix.unistd : link, unlink;
    __gshared char[1600] folder = void, beside = void, final_ = void;
    const(char)[] failed(const(char)* what) {
        __gshared char[256] said_ = 0;
        auto e = strerror(errno);
        auto n = snprintf(said_.ptr, said_.length, "%s: %s", what, e);
        return said_[0 .. n > 0 && n < said_.length ? n : 0];
    }
    snprintf(folder.ptr, folder.length, "%.*s", cast(int) dirLen, dir_.ptr);
    if (mkdir(folder.ptr, 0x1c0) != 0 && errno != EEXIST) { why = failed(folder.ptr); return Placed.failed; }
    snprintf(folder.ptr, folder.length, "%.*s/%.*s", cast(int) dirLen, dir_.ptr, cast(int) kind.length, kind.ptr);
    if (mkdir(folder.ptr, 0x1c0) != 0 && errno != EEXIST) { why = failed(folder.ptr); return Placed.failed; }
    snprintf(beside.ptr, beside.length, "%s/.%.*s.placing", folder.ptr, cast(int) name.length, name.ptr);
    snprintf(final_.ptr, final_.length, "%s/%.*s", folder.ptr, cast(int) name.length, name.ptr);
    auto f = fopen(beside.ptr, "wb");
    if (f is null) { why = failed(beside.ptr); return Placed.failed; }
    auto wrote = fwrite(item.ptr, 1, item.length, f) == item.length && fwrite("\n".ptr, 1, 1, f) == 1;
    if (fclose(f) != 0 || !wrote) { why = failed(beside.ptr); unlink(beside.ptr); return Placed.failed; }
    auto linked = link(beside.ptr, final_.ptr);
    auto stood = linked != 0 && errno == EEXIST;
    if (linked != 0 && !stood) { why = failed(final_.ptr); unlink(beside.ptr); return Placed.failed; }
    unlink(beside.ptr);
    return stood ? Placed.stood : Placed.placed;
}
