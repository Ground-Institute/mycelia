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
// 「[Fable 5.2] Taken is deleted: only the mycelia etcd says deleted it to places it, so of」
// 「[Fable 5.2] several machines one does. One that could not be placed is put back. With」
// 「[Fable 5.2] either of the two not named, nothing is picked up. It is asked in mycelia's own」
// 「[Fable 5.2] loop (asks.d), which waits for none of it.」
//
// "names and collections and just smaller things, messages say's status"
// 「[Fable 5.2] Where etcd authenticates, mycelia asks as the etcd user QNTX_ETCD_USER names,」
// 「[Fable 5.2] with the password the file QNTX_ETCD_PASSWORD_FILE names holds, as a node asks」
// 「[Fable 5.2] as the user of its am.toml's [etcd]. That user's role is what lets it reach」
// 「[Fable 5.2] /backlog/ and nothing else. With no user named it asks as nobody.」

import etcd : Stays, leaseBody;
import http : Http;
import machine : Machine, Unread;

enum PREFIX = "/backlog/";
// "and/or also evict if it's key value hasn't been changed since like three hours?"
// 「[Opus 5.6] Seconds that an item put back stays, where it came without an end of its own.」
enum BACK_STAYS = 3 * 3600;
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
}

// 「[Fable 5.2] What /v3/kv/range is asked first: every key under the prefix, alone.」
size_t keysBodyInto(char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.putB64(PREFIX);
    w.put(`","range_end":"`);
    w.putB64(PREFIX_END);
    w.put(`","keys_only":true}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/kv/range is asked for one key's value, and /v3/kv/deleterange to take」
// 「[Fable 5.2] the key out: the key, base64 as etcd gave it.」
size_t keyBodyInto(const(char)[] keyB64, char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.put(keyB64);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// 「[Fable 5.2] What /v3/kv/put is asked, to put an item back that could not be placed.」
size_t putBodyInto(const(char)[] keyB64, const(char)[] value, Stays stays, char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.put(keyB64);
    w.put(`","value":"`);
    w.putB64(value);
    if (stays.lease.length) { w.put(`","lease":"`); w.put(stays.lease); }
    w.put(`"}`);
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

// 「[Fable 5.2] Whether etcd says this deleterange deleted the key: one key, "deleted":"1".」
// 「[Fable 5.2] It says no number when it deleted none: another mycelia took it first.」
bool deletedOne(const(char)[] answer) {
    import json : jsonString;
    return jsonString(answer, "deleted") == "1";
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
    char[ITEM_BYTES + 64] itemBuf = void;
    const(char)[] item;
    // 「[Opus 5.6] The lease the item was held under in etcd: put back, it goes when it would have.」
    char[32] leaseBuf = void;
    const(char)[] itemLease;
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
    user_[0 .. an] = as[0 .. an];
    userLen = an;
    passwordFile[0 .. fn] = file[0 .. fn];
    passwordFile[fn] = 0;
    passwordFileLen = fn;
    said("mycelia: while this machine carries work, %.*s is picked up from etcd at %.*s as %.*s into %.*s\n",
        cast(int) PREFIX.length, PREFIX.ptr, cast(int) hostLen, host_.ptr,
        cast(int)(userLen > 0 ? userLen : 6), userLen > 0 ? user_.ptr : "nobody".ptr, cast(int) dirLen, dir_.ptr);
}

// 「[Fable 5.2] Once a pass, with what the machine was just read to have: a pickup is started」
// 「[Fable 5.2] when this machine carries work and none is out.」
void pass(ref const Machine m) {
    carrying = carries(m);
    if (hostLen == 0 || dirLen == 0 || going || !carrying) return;
    if (userLen > 0 && passLen == 0) {
        going = signIn();
        return;
    }
    readKeys();
}

private void readKeys() {
    char[256] request = 0;
    auto n = keysBodyInto(request[]);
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
    // 「[Fable 5.2] etcd answers again: what it refused before is said anew if it comes back.」
    refusal.len = 0;
    keysLen = n;
    keysAt = 0;
    next();
}

// 「[Fable 5.2] The next key of the read is asked for its value; with none left, or a machine」
// 「[Fable 5.2] that carries work no more, the pickup is over.」
private void next() {
    import etcd : unbase64Into;
    while (true) {
        if (keysAt >= keysLen || !carrying) { going = false; return; }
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
    auto n = valueInto(answer[0 .. r.len], itemBuf[]);
    // 「[Fable 5.2] No value: the key went between the two asks, taken by another.」
    if (n == size_t.max) { next(); return; }
    if (!itemOf(itemBuf[0 .. n], item)) {
        sayOnce(left, "an item is not one line, and is left there", keyText[0 .. PREFIX.length + kind.length + 1 + name.length]);
        next();
        return;
    }
    import json : jsonString;
    auto held = jsonString(answer[0 .. r.len], "lease");
    itemLease = null;
    if (held.length > 0 && held.length <= leaseBuf.length) {
        leaseBuf[0 .. held.length] = held[];
        itemLease = leaseBuf[0 .. held.length];
    }
    char[600] request = 0;
    auto b = keyBodyInto(key64[0 .. key64Len], request[]);
    if (!ask("/v3/kv/deleterange", request[0 .. b], &gotTaken)) going = false;
}

private void gotTaken(ref const Http r, void*) {
    import said : said;
    if (!answered(r, "an item was not taken")) return;
    // 「[Fable 5.2] Another mycelia took it first: it is that one's to place.」
    if (!deletedOne(answer[0 .. r.len])) { next(); return; }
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
            if (itemLease.length) { putBack(itemLease); return; }
            if (!ask("/v3/lease/grant", leaseBody(BACK_STAYS), &gotLease)) {
                lost("etcd was not asked");
                going = false;
            }
            return;
    }
    next();
}

private void gotLease(ref const Http r, void*) {
    import json : jsonString;
    auto id = r.code == 0 && r.status == 200 ? jsonString(answer[0 .. r.len], "ID") : null;
    if (id.length == 0) {
        lost("etcd gave it no lease");
        going = false;
        return;
    }
    putBack(id);
}

private void putBack(const(char)[] lease) {
    char[ITEM_BYTES * 2 + 700] request = 0;
    auto b = putBodyInto(key64[0 .. key64Len], item, Stays.underLease(lease), request[]);
    if (!ask("/v3/kv/put", request[0 .. b], &gotBack)) {
        lost("etcd was not asked");
        going = false;
    }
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

// 「[Fable 5.2] Taken out of etcd, not placed, and not put back: said whole, so it is not gone unseen.」
private void lost(const(char)[] why) {
    import said : said;
    said("mycelia: %.*s/%.*s was taken out of etcd and is in neither now (%.*s): %.*s\n", cast(int) kind.length, kind.ptr,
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
