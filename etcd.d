module etcd;

// "our gap is kv"
//
// Where the node keeps what is collected in etcd, a key for each agent under
// /collected/ (QNTX server/collected_keys_etcd.go, the value what collected
// list says of the agent), mycelia does not ask the node for it. A thread of
// its own reads the keys, watches them from the revision it read, and keeps
// them in `collected` each time one changes. It is the only writer of
// `collected` then, and touches none of the buffers the passes use.
//
// "regardless of policy, we are being terribly inefficient"
// 「[Opus 5.6] It asked as nobody, and etcd refused it every five seconds from two machines for at least」
// 「[Opus 5.6] four days (139442 times on q by 2026-12-25), said in no log. It asks as the user that」
// 「[Opus 5.6] backlog.d and deploys.d ask as, and begins where somebody reads what it keeps (mycelia.d).」

import core.stdc.stdio : fopen, fwrite, fclose, rename;

enum PREFIX = "/collected/";
// The key after every key under the prefix: '/' + 1 is '0'.
enum PREFIX_END = "/collected0";

// QNTX_ETCD_ENDPOINT names the etcd, as it does for QNTX's own tests
// (scripts/with-etcd.sh). Null when it names none.
// 「[Opus 5.5] It may name more than one member, separated by commas: the first is the one asked」
// 「[Opus 5.5] here, and deploys.d asks the next where one does not answer.」
const(char)[] endpoint() {
    auto all = endpointsNamed();
    size_t n = 0;
    while (n < all.length && all[n] != ',') n++;
    return n > 0 ? all[0 .. n] : null;
}

// 「[Opus 5.5] Everything QNTX_ETCD_ENDPOINT names, as it is written.」
const(char)[] endpointsNamed() {
    import core.stdc.stdlib : getenv;
    auto e = getenv("QNTX_ETCD_ENDPOINT\0".ptr);
    if (e is null) return null;
    size_t n = 0;
    while (e[n] != 0) n++;
    return e[0 .. n];
}

private enum ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

// src as base64, with padding. 0 when it does not fit.
size_t base64Into(const(char)[] src, char[] dest) {
    auto need = (src.length + 2) / 3 * 4;
    if (need > dest.length) return 0;
    size_t o = 0;
    for (size_t i = 0; i < src.length; i += 3) {
        uint v = cast(ubyte) src[i] << 16;
        if (i + 1 < src.length) v |= cast(ubyte) src[i + 1] << 8;
        if (i + 2 < src.length) v |= cast(ubyte) src[i + 2];
        dest[o++] = ALPHABET[(v >> 18) & 63];
        dest[o++] = ALPHABET[(v >> 12) & 63];
        dest[o++] = i + 1 < src.length ? ALPHABET[(v >> 6) & 63] : '=';
        dest[o++] = i + 2 < src.length ? ALPHABET[v & 63] : '=';
    }
    return o;
}

private int sextet(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}

// base64 as the bytes it stands for. size_t.max when it is not base64, or
// does not fit: a value cut short is not the value.
size_t unbase64Into(const(char)[] src, char[] dest) {
    if (src.length % 4 != 0) return size_t.max;
    size_t o = 0;
    for (size_t i = 0; i < src.length; i += 4) {
        int[4] s;
        size_t pad = 0;
        foreach (j; 0 .. 4) {
            auto c = src[i + j];
            if (c == '=' && i + 4 == src.length && j >= 2) { s[j] = 0; pad++; continue; }
            if (pad > 0) return size_t.max;
            s[j] = sextet(c);
            if (s[j] < 0) return size_t.max;
        }
        uint v = (s[0] << 18) | (s[1] << 12) | (s[2] << 6) | s[3];
        auto bytes = 3 - pad;
        if (o + bytes > dest.length) return size_t.max;
        dest[o++] = cast(char)((v >> 16) & 0xff);
        if (bytes > 1) dest[o++] = cast(char)((v >> 8) & 0xff);
        if (bytes > 2) dest[o++] = cast(char)(v & 0xff);
    }
    return o;
}

private struct Out {
    char[] dest;
    size_t o;
    bool full;
    void put(const(char)[] t) {
        foreach (c; t) { if (o < dest.length) dest[o++] = c; else full = true; }
    }
    void putB64(const(char)[] t) {
        auto n = base64Into(t, dest[o .. $]);
        if (n == 0 && t.length > 0) full = true;
        o += n;
    }
}

// "if we want to keep things longer that is an intentional act, not something the system should decide to just linger on."
// "but since when do we think it's okay to just trust callers with this?"
// "then we need to fix it on all caller"
// 「[Opus 5.6] How long what is written to etcd stays there. etcd has no setting for it and keeps what」
// 「[Opus 5.6] nobody gave an end, so a write here takes one of these, and there is none to leave out.」
struct Stays {
    private const(char)[] lease_;
    @disable this();
    private this(const(char)[] id) { lease_ = id; }
    // 「[Opus 5.6] Under a lease etcd gave (leaseBody): it takes the key out once that is over.」
    static Stays underLease(const(char)[] id) { assert(id.length > 0, "a lease has an id"); return Stays(id); }
    // 「[Opus 5.6] Until something takes it out: said on purpose, where it is written.」
    static Stays untilTakenOut() { return Stays(null); }
    const(char)[] lease() const { return lease_; }
}

// 「[Opus 5.6] What /v3/lease/grant is asked, for so many seconds. Its answer's ID is the lease.」
string leaseBody(uint seconds) {
    import std.conv : to;
    return `{"TTL":"` ~ seconds.to!string ~ `"}`;
}

// "Bound the prefix read so it stays under the gRPC decoding limit" (CodeRabbit,
// QNTX #1768): one range carrying every value passes 4 MiB with a few agents.
// What /v3/kv/range is asked first: every key under the prefix, alone.
size_t keysBodyInto(char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.putB64(PREFIX);
    w.put(`","range_end":"`);
    w.putB64(PREFIX_END);
    w.put(`","keys_only":true}`);
    return w.full ? 0 : w.o;
}

private void putNumber(ref Out w, long v) {
    char[24] d = 0;
    size_t dl = 0;
    if (v <= 0) d[dl++] = '0';
    else while (v > 0 && dl < d.length) { d[dl++] = cast(char)('0' + v % 10); v /= 10; }
    foreach_reverse (i; 0 .. dl) w.put(d[i .. i + 1]);
}

// And then each key alone, base64 as etcd gave it, at the revision the keys
// were read at: what is kept is one moment of the store.
size_t keyBodyInto(const(char)[] keyB64, long at, char[] dest) {
    auto w = Out(dest);
    w.put(`{"key":"`);
    w.put(keyB64);
    w.put(`","revision":"`);
    putNumber(w, at);
    w.put(`"}`);
    return w.full ? 0 : w.o;
}

// What /v3/watch is asked: every key under the prefix, from revision from.
size_t watchBodyInto(long from, char[] dest) {
    auto w = Out(dest);
    w.put(`{"create_request":{"key":"`);
    w.putB64(PREFIX);
    w.put(`","range_end":"`);
    w.putB64(PREFIX_END);
    w.put(`","start_revision":"`);
    putNumber(w, from);
    w.put(`"}}`);
    return w.full ? 0 : w.o;
}

// The store's revision an answer was read at: the header's, which comes
// first. -1 when there is none.
long revisionOf(const(char)[] answer) {
    import json : jsonString;
    auto r = jsonString(answer, "revision");
    if (r is null || r.length == 0) return -1;
    long v = 0;
    foreach (c; r) {
        if (c < '0' || c > '9') return -1;
        v = v * 10 + (c - '0');
    }
    return v;
}

// Where the next string under key begins after at, and where it ends; the
// answer's length when there is none.
private size_t nextString(const(char)[] answer, const(char)[] key, size_t at, out size_t end) {
    for (size_t i = at; i + key.length + 2 < answer.length; i++) {
        if (answer[i] != '"' || answer[i + 1 .. i + 1 + key.length] != key || answer[i + 1 + key.length] != '"') continue;
        size_t j = i + key.length + 2;
        while (j < answer.length && answer[j] == ' ') j++;
        if (j >= answer.length || answer[j] != ':') continue;
        j++;
        while (j < answer.length && answer[j] == ' ') j++;
        if (j >= answer.length || answer[j] != '"') continue;
        end = j + 1;
        while (end < answer.length && answer[end] != '"') end++;
        return j + 1;
    }
    end = answer.length;
    return answer.length;
}

// Each key of a range of keys, base64 as etcd gave it, a line each. size_t.max
// when they do not fit: keys cut short are not the keys.
size_t keysInto(const(char)[] answer, char[] dest) {
    auto w = Out(dest);
    size_t at = 0;
    while (true) {
        size_t end;
        auto start = nextString(answer, "key", at, end);
        if (start >= answer.length) break;
        w.put(answer[start .. end]);
        w.put("\n");
        at = end + 1;
    }
    return w.full ? size_t.max : w.o;
}

// The value of the one key a range answered with, as the text it stands for.
// size_t.max when there is none, it is not base64, or it does not fit.
size_t valueInto(const(char)[] answer, char[] dest) {
    size_t end;
    auto start = nextString(answer, "value", 0, end);
    if (start >= answer.length) return size_t.max;
    return unbase64Into(answer[start .. end], dest);
}

// A watch's message says something changed: it carries events, or etcd ended
// the watch. The first, that it was created, says nothing.
bool said(const(char)[] message) {
    foreach (needle; [`"events"`, `"canceled"`]) {
        if (needle.length > message.length) continue;
        foreach (i; 0 .. message.length - needle.length + 1)
            if (message[i .. i + needle.length] == needle) return true;
    }
    return false;
}

// --- The thread ---

extern (C) {
    void* curl_easy_init();
    int curl_easy_setopt(void* handle, int option, ...);
    int curl_easy_getinfo(void* handle, int info, ...);
    int curl_easy_perform(void* handle);
    void curl_easy_cleanup(void* handle);
    void* curl_slist_append(void* list, const(char)* line);
    void curl_slist_free_all(void* list);
    const(char)* curl_easy_strerror(int code);
}

// libcurl 8.18.0's numbers, as http.d reads them off curl.h.
private enum {
    CURLOPT_WRITEDATA      = 10_001,
    CURLOPT_URL            = 10_002,
    CURLOPT_CAINFO         = 10_065,
    CURLOPT_WRITEFUNCTION  = 20_011,
    CURLOPT_TIMEOUT        = 13,
    CURLOPT_POSTFIELDS     = 10_015,
    CURLOPT_HTTPHEADER     = 10_023,
    CURLOPT_POSTFIELDSIZE  = 60,
    CURLOPT_NOSIGNAL       = 99,
    CURLOPT_PROTOCOLS_STR  = 10_318,
    CURLINFO_RESPONSE_CODE = 0x200000 + 2,
}

// The most a range answer may be: every agent's value, base64.
enum ANSWER_BYTES = 8 << 20;
// 「[Opus 5.6] The most that is held of what a watch says.」
enum WATCH_HELD = 65536;
// How long one watch waits before the keys are read again whole.
enum WATCH_SECONDS = 300;

// 「[Opus 5.6] How long until etcd is asked again. An etcd that is away comes back by itself; what it」
// 「[Opus 5.6] refuses, a person changes: its user, that user's role, or the password.」
enum AGAIN_SECONDS = 5;
enum REFUSED_SECONDS = 300;

uint againAfter(int status) {
    return status >= 400 && status < 500 ? REFUSED_SECONDS : AGAIN_SECONDS;
}

// The thread's own: nothing here is touched by a pass.
private __gshared char[ANSWER_BYTES] answerBuf = void;
private __gshared size_t answerLen;
private __gshared bool answerOverran;
private __gshared bool watchSaid;
// The last bytes of the previous piece, so a word split across pieces is seen.
private __gshared char[16] carry = 0;
private __gshared size_t carryLen;

private extern (C) size_t intoAnswer(char* ptr, size_t size, size_t nmemb, void* user) {
    auto n = size * nmemb;
    if (answerLen + n > answerBuf.length) { answerOverran = true; return 0; }
    foreach (i; 0 .. n) answerBuf[answerLen + i] = ptr[i];
    answerLen += n;
    return n;
}

private extern (C) size_t intoWatch(char* ptr, size_t size, size_t nmemb, void* user) {
    auto n = size * nmemb;
    // 「[Opus 5.6] The first of it is held, for what etcd says where it refuses the watch.」
    foreach (i; 0 .. n) if (answerLen < WATCH_HELD) answerBuf[answerLen++] = ptr[i];
    __gshared char[16 + 65536] seen = void;
    // What came, a window at a time, with what the last piece ended on.
    size_t at = 0;
    while (at < n) {
        auto take = n - at < 65536 ? n - at : 65536;
        foreach (i; 0 .. carryLen) seen[i] = carry[i];
        foreach (i; 0 .. take) seen[carryLen + i] = ptr[at + i];
        auto all = seen[0 .. carryLen + take];
        if (said(all)) { watchSaid = true; return 0; }
        carryLen = all.length < carry.length ? all.length : carry.length;
        foreach (i; 0 .. carryLen) carry[i] = all[all.length - carryLen + i];
        at += take;
    }
    return n;
}

private struct Asked {
    int status;
    int code;
    char[256] why = 0;
    size_t whyLen;
}

// One POST of body to endpoint ~ path, the answer into the thread's buffer or
// watched for a change.
private Asked ask(const(char)[] host, const(char)[] path, const(char)[] body_, bool watching, int seconds) {
    Asked r;
    void say(const(char)[] s) { foreach (c; s) if (r.whyLen < r.why.length) r.why[r.whyLen++] = c; }
    __gshared char[512] url = void;
    if (host.length + path.length + 1 > url.length) { r.code = -1; say("the etcd endpoint is longer than mycelia holds"); return r; }
    size_t u = 0;
    foreach (c; host) url[u++] = c;
    foreach (c; path) url[u++] = c;
    url[u] = 0;

    auto h = curl_easy_init();
    if (h is null) { r.code = -1; say("libcurl could not start a handle"); return r; }
    scope (exit) curl_easy_cleanup(h);
    void* headers = curl_slist_append(null, "Content-Type: application/json\0".ptr);
    if (tokenLen > 0) {
        enum AS = "Authorization: ";
        __gshared char[AS.length + token_.length + 1] as = void;
        as[0 .. AS.length] = AS[];
        as[AS.length .. AS.length + tokenLen] = token_[0 .. tokenLen];
        as[AS.length + tokenLen] = 0;
        headers = curl_slist_append(headers, as.ptr);
    }
    scope (exit) curl_slist_free_all(headers);

    answerLen = 0;
    answerOverran = false;
    watchSaid = false;
    carryLen = 0;
    curl_easy_setopt(h, CURLOPT_URL, &url[0]);
    {
        import http : caInfo;
        if (auto ca = caInfo()) curl_easy_setopt(h, CURLOPT_CAINFO, ca);
    }
    curl_easy_setopt(h, CURLOPT_PROTOCOLS_STR, "http,https\0".ptr);
    curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(h, CURLOPT_TIMEOUT, cast(long) seconds);
    curl_easy_setopt(h, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, watching ? &intoWatch : &intoAnswer);
    curl_easy_setopt(h, CURLOPT_POSTFIELDSIZE, cast(long) body_.length);
    curl_easy_setopt(h, CURLOPT_POSTFIELDS, body_.ptr);
    r.code = curl_easy_perform(h);
    long status = 0;
    curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status);
    r.status = cast(int) status;
    if (r.code != 0 && !watchSaid) {
        auto s = curl_easy_strerror(r.code);
        size_t m = 0;
        while (s !is null && s[m] != 0) m++;
        say(s[0 .. m]);
    }
    return r;
}

// The moment and the text at path, written beside it and moved over, from the
// thread's own buffers.
private void keepAt(const(char)[] at, long now, const(char)[] text_) {
    __gshared char[512] path = void;
    __gshared char[520] beside = void;
    __gshared char[ANSWER_BYTES + 32] text = void;
    auto n = at.length;
    if (n == 0 || n + 6 > path.length) return;
    foreach (i, c; at) { path[i] = c; beside[i] = c; }
    path[n] = 0;
    foreach (i, c; ".etcd") beside[n + i] = c;
    beside[n + 5] = 0;
    import mycelia : keptInto;
    auto t = keptInto(now, text_, text[]);
    auto f = fopen(&beside[0], "wb");
    if (f is null) return;
    fwrite(text.ptr, 1, t, f);
    fclose(f);
    rename(&beside[0], &path[0]);
}

private __gshared char[512] keptPath = 0;
private __gshared size_t keptPathLen;
private __gshared char[256] host_ = 0;
private __gshared size_t hostLen;
// 「[Opus 5.6] Who etcd is asked as: nobody where no user is named.」
private __gshared char[256] user_ = 0;
private __gshared size_t userLen;
private __gshared char[512] passwordFile = 0;
private __gshared char[2048] token_ = 0;
private __gshared size_t tokenLen;

// "The ERROR is never collapsed, dropped, swallowed, truncated or suppressed;"
// 「[Opus 5.6] What went wrong with etcd, as the Error a collect not done is (refused.d): kept where what」
// 「[Opus 5.6] is collected would be, and said in the log, once until it is another. How long until etcd is」
// 「[Opus 5.6] asked again.」
private uint notDone(const(char)[] doing, ref Asked r) {
    if (r.whyLen > 0) return tell(doing, r.status, r.why[0 .. r.whyLen], null);
    if (answerOverran) return tell(doing, r.status, "etcd answered with more than mycelia holds", null);
    auto answered = answerBuf[0 .. answerLen];
    return tell(doing, r.status, answerLen > 0 ? wordsOf(answered) : "etcd said nothing with it", answered);
}

private uint notDone(const(char)[] doing, const(char)[] why) {
    return tell(doing, 0, why, null);
}

// "make it so the system cannot lie"
// 「[Opus 5.6] etcd answers with no Error of sacred-error's: what it says of a refusal is its `message`. All it」
// 「[Opus 5.6] said, where there is none.」
const(char)[] wordsOf(const(char)[] answered) {
    import json : jsonString;
    auto message = jsonString(answered, "message");
    return message.length > 0 ? message : answered;
}

// 「[Opus 5.6] What was kept at path goes, where nobody reads it: it would stand as what holds now.」
void forget(const(char)[] path) {
    import core.stdc.errno : ENOENT, errno;
    import core.stdc.string : strerror, strlen;
    import core.sys.posix.unistd : unlink;
    import said : line = said;
    char[512] at = 0;
    if (path.length >= at.length) return;
    at[0 .. path.length] = path[];
    if (unlink(at.ptr) == 0 || errno == ENOENT) return;
    auto why = strerror(errno);
    line("mycelia: what was kept of what is collected is still there: %.*s: %.*s\n", cast(int) path.length, path.ptr, cast(int) strlen(why), why);
}

private __gshared char[4096] told = 0;
private __gshared size_t toldLen;

private uint tell(const(char)[] doing, int status, const(char)[] words, const(char)[] answered) {
    import core.stdc.stdio : snprintf;
    import core.stdc.stdlib : free;
    import core.stdc.time : time;
    import refused : here, kept;
    import sacred_error : pass, Severity, What;
    import said : line = said;
    What what;
    what.severity = Severity.error;
    what.context.surface = host_[0 .. hostLen];
    what.title = "etcd did not give what is collected";
    what.why = words;
    what.raw = answered;
    auto made = here.make(what);
    scope (exit) made.release();
    char[512] hop = 0;
    auto h = status > 0
        ? snprintf(hop.ptr, hop.length, "mycelia %.*s etcd, which answered %d", cast(int) doing.length, doing.ptr, status)
        : snprintf(hop.ptr, hop.length, "mycelia %.*s etcd", cast(int) doing.length, doing.ptr);
    auto why = pass(made, hop[0 .. h < 0 ? 0 : h < hop.length ? h : hop.length - 1]);
    auto text = kept(why);
    if (text is null) return againAfter(status);
    scope (exit) free(text.ptr);
    keepAt(keptPath[0 .. keptPathLen], cast(long) time(null), text);

    // 「[Opus 5.6] The Error carries its moment, so it is what it says that is compared.」
    __gshared char[4096] now = 0;
    auto n = snprintf(now.ptr, now.length, "%.*s %d %zu %.*s", cast(int) doing.length, doing.ptr, status,
        words.length, cast(int) words.length, words.ptr);
    size_t len = n < 0 ? 0 : n < now.length ? n : now.length - 1;
    if (now[0 .. len] == told[0 .. toldLen]) return againAfter(status);
    told[0 .. len] = now[0 .. len];
    toldLen = len;
    // 「[Opus 5.6] A line of the log holds 2048 (said.d): a longer Error is said over more of them, whole.」
    enum LINE = 1900;
    for (size_t at = 0; at < text.length; at += LINE) {
        auto part = text[at .. at + LINE < text.length ? at + LINE : $];
        line("mycelia: what is collected was not read from etcd: %.*s\n", cast(int) part.length, part.ptr);
    }
    return againAfter(status);
}

// 「[Opus 5.6] etcd is asked to let the user in, with the password its file holds now, as backlog.d does.」
// 「[Opus 5.6] 0 when it did, else how long until it is asked again.」
private uint signIn() {
    import backlog : signInBodyInto;
    import core.stdc.stdio : fread;
    import json : jsonString;
    enum DOING = "asked to let its user in at";
    char[1024] password = 0;
    auto f = fopen(passwordFile.ptr, "rb");
    if (f is null) {
        notDone(DOING, "the password of its user was not read");
        return REFUSED_SECONDS;
    }
    auto pn = fread(password.ptr, 1, password.length, f);
    fclose(f);
    while (pn > 0 && (password[pn - 1] == '\n' || password[pn - 1] == '\r' || password[pn - 1] == ' ')) pn--;
    char[8192] request = 0;
    auto n = signInBodyInto(user_[0 .. userLen], password[0 .. pn], request[]);
    auto r = ask(host_[0 .. hostLen], "/v3/auth/authenticate", request[0 .. n], false, 10);
    password[] = 0;
    request[] = 0;
    if (r.code != 0 || r.status != 200 || answerOverran) return notDone(DOING, r);
    auto given = jsonString(answerBuf[0 .. answerLen], "token");
    if (given.length == 0 || given.length > token_.length) return notDone(DOING, "etcd gave nothing to ask with");
    token_[0 .. given.length] = given[];
    tokenLen = given.length;
    return 0;
}

// 「[Fable 5.2] Its own name: etcd.d's and pushed.d's routines were both `watchMain`, one C symbol,」
// 「[Fable 5.2] and the binary kept one of the two. With an etcd named and no laye, mycelia」
// 「[Fable 5.2] started the other module's routine and ended at address 0 (l, 2026-12-10 21:14).」
private extern (C) void* collectedMain(void*) {
    import core.sys.posix.unistd : sleep;
    while (true) if (auto wait = round()) sleep(wait);
}

// 「[Opus 5.6] The keys and their values read and kept, and watched until one changes. How long until the」
// 「[Opus 5.6] next, 0 for at once.」
private uint round() {
    import core.stdc.time : time;
    __gshared char[1024] request = void;
    __gshared char[ANSWER_BYTES] kept = void;
    // The keys of one read, base64, a line each: names alone, far under a value.
    __gshared char[1 << 20] keys = void;
    enum KEYS = "asked for the keys of what is collected of", VALUE = "asked for a value of what is collected of",
        WATCH = "watched what is collected at";

    immutable before = tokenLen > 0;
    if (userLen > 0 && !before) if (auto wait = signIn()) return wait;
    // 「[Opus 5.6] What etcd lets a user in with ends: refused with an old one, it is let in anew at once.」
    bool old(ref const Asked r) {
        if (!before || r.status < 400 || r.status >= 500) return false;
        tokenLen = 0;
        return true;
    }

    auto rb = keysBodyInto(request[]);
    auto r = ask(host_[0 .. hostLen], "/v3/kv/range", request[0 .. rb], false, 10);
    auto now = cast(long) time(null);
    if (r.code != 0 || r.status != 200 || answerOverran) return old(r) ? 0 : notDone(KEYS, r);
    auto from = revisionOf(answerBuf[0 .. answerLen]);
    auto kn = keysInto(answerBuf[0 .. answerLen], keys[]);
    if (from < 0 || kn == size_t.max) return notDone(KEYS, "etcd gave keys mycelia does not read, or more of them than it holds");
    // 「[Opus 5.6] Each value alone, at the revision the keys were read at.」
    auto w_ = Out(kept[]);
    w_.put(`{"collected":[`);
    bool first = true;
    size_t at = 0;
    while (at < kn) {
        size_t eol = at;
        while (eol < kn && keys[eol] != '\n') eol++;
        auto one = keys[at .. eol];
        at = eol + 1;
        auto ob = keyBodyInto(one, from, request[]);
        auto v = ask(host_[0 .. hostLen], "/v3/kv/range", request[0 .. ob], false, 10);
        if (v.code != 0 || v.status != 200 || answerOverran) return old(v) ? 0 : notDone(VALUE, v);
        if (!first) w_.put(",");
        first = false;
        auto n = w_.full ? size_t.max : valueInto(answerBuf[0 .. answerLen], kept[w_.o .. $]);
        if (n == size_t.max) return notDone(VALUE, "etcd gave a value mycelia does not read, or more than it holds");
        w_.o += n;
    }
    w_.put("]}");
    if (w_.full) return notDone(VALUE, "etcd gave more than mycelia holds of what is collected");
    keepAt(keptPath[0 .. keptPathLen], now, kept[0 .. w_.o]);
    if (toldLen > 0) {
        import said : line = said;
        line("mycelia: what is collected is read from etcd again\n");
        toldLen = 0;
    }

    // 「[Opus 5.6] Watched from the revision after the one read, until something」
    // 「[Opus 5.6] changes, the watch ends, or it waited WATCH_SECONDS.」
    auto wb = watchBodyInto(from + 1, request[]);
    auto w = ask(host_[0 .. hostLen], "/v3/watch", request[0 .. wb], true, WATCH_SECONDS);
    // 「[Opus 5.6] 28 is CURLE_OPERATION_TIMEDOUT: the watch waited its time.」
    if (watchSaid || w.code == 28) return 0;
    if (w.code != 0 || w.status != 200) return old(w) ? 0 : notDone(WATCH, w);
    return notDone(WATCH, answerLen > 0 ? answerBuf[0 .. answerLen] : "etcd ended the watch and said nothing");
}

// Starts the thread that keeps what is collected from etcd at host, kept at
// path. False when it did not start, and the passes ask the node as before.
// 「[Opus 5.6] It asks as the user QNTX_ETCD_USER names, as backlog.d does, and says as whom.」
bool watchFrom(const(char)[] host, const(char)[] path) {
    import core.stdc.stdlib : getenv;
    import core.stdc.string : strlen;
    import core.sys.posix.pthread : pthread_t, pthread_create;
    import said : line = said;
    if (host.length >= host_.length || path.length >= keptPath.length) {
        line("mycelia: what is collected is not read from etcd: the etcd or the home is named longer than mycelia holds\n");
        return false;
    }
    auto as = getenv("QNTX_ETCD_USER\0".ptr);
    auto file = getenv("QNTX_ETCD_PASSWORD_FILE\0".ptr);
    immutable an = as is null ? 0 : strlen(as), fn = file is null ? 0 : strlen(file);
    if (an > 0 && (fn == 0 || an > user_.length || fn >= passwordFile.length)) {
        line("mycelia: what is collected is not read from etcd: QNTX_ETCD_USER names a user, and QNTX_ETCD_PASSWORD_FILE no file mycelia holds the name of\n");
        return false;
    }
    user_[0 .. an] = as[0 .. an];
    userLen = an;
    passwordFile[0 .. fn] = file[0 .. fn];
    passwordFile[fn] = 0;
    foreach (i, c; host) host_[i] = c;
    hostLen = host.length;
    foreach (i, c; path) keptPath[i] = c;
    keptPathLen = path.length;
    pthread_t t;
    if (pthread_create(&t, null, &collectedMain, null) != 0) {
        line("mycelia: what is collected is not read from etcd: no thread was made for it\n");
        return false;
    }
    line("mycelia: a session runs here, so what is collected is read from etcd at %.*s as %.*s\n", cast(int) hostLen, host_.ptr,
        cast(int)(userLen > 0 ? userLen : 6), userLen > 0 ? user_.ptr : "nobody".ptr);
    return true;
}
