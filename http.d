module http;

// The buffer, from where it is defined rather than through the store: nothing
// about making a request needs the schema, the controls, or what a hook wrote.
import sacred_error : SacredError;
import zbuf : ZBuf;

// Everything over HTTP goes through libcurl, in this process. It was the curl
// program behind a pipe, which cost a fork per request, put the token and the
// body in files under /tmp, and told every failure there is as "0, no answer".
// 「[Fable 5.2] Written against libcurl 8.18.0 and read again against 8.22.0, the one flake.lock」
// 「[Fable 5.2] pins; the numbers below are read off its curl.h, not remembered.」

extern (C) {
    void* curl_easy_init();
    // Variadic, as curl.h declares it. On arm64 macOS a variadic argument goes
    // on the stack; declared plain, the value lands in a register libcurl
    // never reads.
    int curl_easy_setopt(void* handle, int option, ...);
    int curl_easy_getinfo(void* handle, int info, ...);
    int curl_easy_perform(void* handle);
    void curl_easy_cleanup(void* handle);
    void* curl_slist_append(void* list, const(char)* line);
    void curl_slist_free_all(void* list);
    const(char)* curl_easy_strerror(int code);
}

private enum {
    CURLOPT_WRITEDATA      = 10_001,
    CURLOPT_URL            = 10_002,
    CURLOPT_CAINFO         = 10_065,
    CURLOPT_ERRORBUFFER    = 10_010,
    CURLOPT_WRITEFUNCTION  = 20_011,
    CURLOPT_TIMEOUT        = 13,
    CURLOPT_POSTFIELDS     = 10_015,
    CURLOPT_USERAGENT      = 10_018,
    CURLOPT_HTTPHEADER     = 10_023,
    CURLOPT_POSTFIELDSIZE  = 60,
    CURLOPT_NOSIGNAL       = 99,
    CURLOPT_PROTOCOLS_STR  = 10_318,
    CURLOPT_NOPROGRESS     = 43,
    CURLOPT_XFERINFODATA   = 10_057,
    CURLOPT_XFERINFOFUNCTION = 20_219,
    CURLOPT_NOBODY         = 44,
    CURLOPT_FOLLOWLOCATION = 52,
    CURLOPT_MAXREDIRS      = 68,
    CURLINFO_RESPONSE_CODE = 0x200000 + 2,
    CURLINFO_EFFECTIVE_URL = 0x100000 + 1,
    CURLINFO_RETRY_AFTER   = 0x600000 + 57,
    CURLOPT_FILETIME       = 69,
    CURLOPT_PREREQFUNCTION = 20_312,
    CURLOPT_PREREQDATA     = 10_313,
    CURLINFO_FILETIME_T    = 0x600000 + 14,
    CURL_ERROR_SIZE        = 256,
}

// A transfer its caller can stop: libcurl asks stop about once a second, and
// often while bytes move, and a nonzero answer ends it with
// CURLE_ABORTED_BY_CALLBACK. curl_xferinfo_callback, as curl.h declares it.
struct Abort {
    extern (C) int function(void* data, long dltotal, long dlnow, long ultotal, long ulnow) stop;
    void* data;
}
enum CURLE_ABORTED_BY_CALLBACK = 42;

// "4819 opened for 4845 asks"
// 「[Opus 5.5] The CA bundle the machine keeps: the one the person names in SSL_CERT_FILE or」
// 「[Opus 5.5] CURL_CA_BUNDLE, else the first of the places Linux keeps one that is there. The」
// 「[Opus 5.5] static release knew only /etc/ssl/cert.pem, which NixOS has none of: on k every」
// 「[Opus 5.5] handshake failed (Kept's strace, 2026-12-06 18:30). Null where none is: curl's own.」
const(char)* caInfo() {
    import core.stdc.stdlib : getenv;
    import core.sys.posix.unistd : access, R_OK;
    __gshared bool looked;
    __gshared const(char)* found;
    if (looked) return found;
    looked = true;
    foreach (name; ["SSL_CERT_FILE\0", "CURL_CA_BUNDLE\0"]) {
        auto e = getenv(name.ptr);
        if (e !is null && e[0] != 0 && access(e, R_OK) == 0) return found = e;
    }
    foreach (at; ["/etc/ssl/certs/ca-certificates.crt\0", "/etc/ssl/certs/ca-bundle.crt\0",
                  "/etc/pki/tls/certs/ca-bundle.crt\0", "/etc/ssl/ca-bundle.pem\0", "/etc/ssl/cert.pem\0"]) {
        if (access(at.ptr, R_OK) == 0) return found = at.ptr;
    }
    return null;
}

// 「[Opus 5.5] A token read from a file carries the newline the file ends with, and a newline」
// 「[Opus 5.5] inside a header value is a malformed request, not a bad token.」
public import token : trimToken;

// An absent token is an absent header. Sending `Authorization: Bearer ` with
// nothing after it earns a 401, which reads as "your token was rejected" when
// the truth is there was never a token to send.
void bearerLine(ref ZBuf line, const(char)[] token) {
    line.reset();
    auto tok = trimToken(token);
    if (tok.length == 0) return;
    line.put("Authorization: Bearer ");
    line.put(tok);
}

// What a request came to. A status is what the far end said; a code is what
// libcurl said about getting there, and `why` is that in its own words.
struct Http {
    int status;   // the HTTP status, 0 when nothing answered
    int code;     // libcurl's CURLcode, 0 when the transfer completed
    // "3. Redial backs off, and on a 429 waits as long as C says."
    // 「[Opus 5.5] The seconds the answer's Retry-After said to wait, as libcurl reads it; 0 when it」
    // 「[Opus 5.5] said none.」
    long retryAfter;
    // 「[Opus 5.5] When the far end says the file was last changed, in seconds since 1970; -1 where」
    // 「[Opus 5.5] it said nothing. Asked of getToFile only.」
    long filetime = -1;
    size_t len;   // body bytes in the caller's buffer
    // The body was larger than the buffer it was read into. Not a failure of
    // the far end and not a failure to reach it, so it is neither of those.
    bool overran;
    char[CURL_ERROR_SIZE] whyBuf = 0;
    size_t whyLen;
    const(char)[] why() const return { return whyBuf[0 .. whyLen]; }
}

private struct Sink {
    char[] dest;
    size_t len;
    bool overran;
}

// libcurl hands the body over in pieces. A piece that does not fit ends the
// transfer: a body cut short is not the answer, so none of it is kept.
private extern (C) size_t intoSink(char* ptr, size_t size, size_t nmemb, void* user) {
    auto sink = cast(Sink*) user;
    auto n = size * nmemb;
    if (sink.dest.length == 0) return n;   // a POST's reply is not wanted
    if (sink.len + n > sink.dest.length) {
        sink.overran = true;
        return 0;
    }
    foreach (i; 0 .. n) sink.dest[sink.len + i] = ptr[i];
    sink.len += n;
    return n;
}

// A request to a QNTX node: ground's key signs it. Every other far end (GitHub,
// Sentry, Jev) is handed its own token or nothing, never ground's DID.
//
// "A signature proves the key, and nothing reusable leaves the node."
struct ToNode {
    // The key that signs: ~/.qntx/key when null, a session's own when it names one (naming.d).
    const(char)* key;
    // 「[Opus 5.5] The origin the signature is for, when the node is reached at another: k is」
    // 「[Opus 5.5] reached at https://k.sbvh.nl and holds a signature to its own public origin.」
    const(char)[] audience;
}

// 「[Fable 5.2] What a request holds while it is out: where libcurl writes the answer and its」
// 「[Fable 5.2] own account of a failure, and the headers it reads until the transfer ends.」
struct Held {
    private Sink sink;
    private char[CURL_ERROR_SIZE] errBuf = 0;
    private void* headers;
    // 「[Fable 5.2] Why it went unsigned, kept with the request: one out in mycelia's loop」
    // 「[Fable 5.2] (asks.d) is settled into another Http than the one it was dressed with.」
    private char[CURL_ERROR_SIZE] unsignedBuf = 0;
    private size_t unsignedLen;
}

// 「[Opus 5.5] The Error in the request's own words for why.」
private void sayError(ref Http r, ref const SacredError e) {
    import signed : putError;
    static struct Into {
        Http* r;
        void put(const(char)[] s) {
            foreach (c; s) if (r.whyLen < r.whyBuf.length) r.whyBuf[r.whyLen++] = c;
        }
    }
    r.whyLen = 0;
    auto into = Into(&r);
    putError(into, e);
}

private void sayInto(ref Http r, const(char)[] s) {
    r.whyLen = 0;
    foreach (c; s) if (r.whyLen < r.whyBuf.length) r.whyBuf[r.whyLen++] = c;
}

// 「[Fable 5.2] A handle made into one request. `body_` null is a GET. `protocols` is what the」
// 「[Fable 5.2] url may speak: a caller that did not ask for files cannot be handed one by a」
// 「[Fable 5.2] url. False, with why in r, when it could not be; `held` lives until settle.」
bool dress(void* h, ref Held held, ref Http r, const(char)[] url, const(char)[] body_, bool isPost,
           const(char)[] token, bool signs, const(char)[] contentType,
           char[] dest, int timeoutSec, const(char)[] protocols, Abort abort = Abort.init,
           const(char)* key = null, const(char)[] audience = null) {
    // 「[Fable 5.2] libcurl reads C strings, and a slice carries no terminator. It copies」
    // 「[Fable 5.2] each as it is set, so these are free again when this returns.」
    __gshared ZBuf urlZ, protoZ, authZ, typeZ;
    if (url.length + 1 >= urlZ.data.length) {
        r.code = -1;
        sayInto(r, "the url is longer than ground can hand to libcurl");
        return false;
    }
    urlZ.reset();
    urlZ.put(url);
    protoZ.reset();
    protoZ.put(protocols);

    import signed : authLine;
    // 「[Opus 5.5] A request that could not be signed goes without a signature, and says why.」
    SacredError unsigned;
    scope (exit) unsigned.release();
    if (!authLine(authZ, url, token, signs, unsigned, key, audience)) {
        sayError(r, unsigned);
        held.unsignedLen = r.whyLen;
        foreach (i; 0 .. r.whyLen) held.unsignedBuf[i] = r.whyBuf[i];
    }
    if (authZ.len > 0) held.headers = curl_slist_append(held.headers, authZ.ptr());
    if (isPost && contentType.length > 0) {
        typeZ.reset();
        typeZ.put("Content-Type: ");
        typeZ.put(contentType);
        held.headers = curl_slist_append(held.headers, typeZ.ptr());
    }
    // A node's A2A is asked in the version ground speaks: one that names none
    // is taken for 0.3 and refused.
    {
        // Searched here: ug is built with this module and with no matcher.
        enum a2a = "/a2a/";
        bool asksA2A = false;
        foreach (i; 0 .. url.length) {
            if (i + a2a.length <= url.length && url[i .. i + a2a.length] == a2a) { asksA2A = true; break; }
        }
        if (asksA2A) held.headers = curl_slist_append(held.headers, "A2A-Version: 1.0\0".ptr);
    }

    held.sink.dest = dest;

    curl_easy_setopt(h, CURLOPT_URL, urlZ.ptr());
    if (auto ca = caInfo()) curl_easy_setopt(h, CURLOPT_CAINFO, ca);
    curl_easy_setopt(h, CURLOPT_PROTOCOLS_STR, protoZ.ptr());
    curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(h, CURLOPT_TIMEOUT, cast(long) timeoutSec);
    curl_easy_setopt(h, CURLOPT_ERRORBUFFER, &held.errBuf[0]);
    // GitHub refuses a request that names no agent, and the curl program
    // named itself without being asked.
    curl_easy_setopt(h, CURLOPT_USERAGENT, "ground\0".ptr);
    curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, &intoSink);
    curl_easy_setopt(h, CURLOPT_WRITEDATA, &held.sink);
    if (held.headers !is null) curl_easy_setopt(h, CURLOPT_HTTPHEADER, held.headers);
    if (abort.stop !is null) {
        curl_easy_setopt(h, CURLOPT_XFERINFOFUNCTION, abort.stop);
        curl_easy_setopt(h, CURLOPT_XFERINFODATA, abort.data);
        curl_easy_setopt(h, CURLOPT_NOPROGRESS, 0L);
    }
    if (isPost) {
        // The size goes first: without it libcurl measures the body with
        // strlen, and a slice carries no terminator to stop at.
        curl_easy_setopt(h, CURLOPT_POSTFIELDSIZE, cast(long) body_.length);
        curl_easy_setopt(h, CURLOPT_POSTFIELDS, body_.ptr);
    }
    return true;
}

// 「[Fable 5.2] What the request came to, once libcurl says its transfer ended with `code`.」
void settle(void* h, int code, ref Held held, ref Http r) {
    r.code = code;
    // 「[Fable 5.2] Said first, as dress said it: what libcurl has to say of a transfer that」
    // 「[Fable 5.2] failed comes after and stands in its place.」
    if (held.unsignedLen > 0) sayInto(r, held.unsignedBuf[0 .. held.unsignedLen]);
    long status = 0;
    curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status);
    r.status = cast(int) status;
    long retryAfter = 0;
    curl_easy_getinfo(h, CURLINFO_RETRY_AFTER, &retryAfter);
    r.retryAfter = retryAfter;
    if (held.headers !is null) {
        curl_slist_free_all(held.headers);
        held.headers = null;
    }

    if (held.sink.overran) {
        r.overran = true;
        r.len = 0;
        sayInto(r, "the answer was larger than the buffer ground read it into");
        return;
    }
    r.len = held.sink.len;

    if (r.code != 0) {
        // The buffer holds the specific account when libcurl wrote one, and
        // strerror the general one when it did not.
        size_t n = 0;
        while (n < held.errBuf.length && held.errBuf[n] != 0) n++;
        if (n > 0) sayInto(r, held.errBuf[0 .. n]);
        else {
            auto s = curl_easy_strerror(r.code);
            size_t m = 0;
            while (s !is null && s[m] != 0) m++;
            if (m > 0) sayInto(r, s[0 .. m]);
        }
    }
}

// 「[Fable 5.2] One request, waited for here.」
private Http perform(const(char)[] url, const(char)[] body_, bool isPost,
                     const(char)[] token, bool signs, const(char)[] contentType,
                     char[] dest, int timeoutSec, const(char)[] protocols, Abort abort = Abort.init,
                     const(char)* key = null, const(char)[] audience = null) {
    Http r;
    auto h = curl_easy_init();
    if (h is null) {
        r.code = -1;
        sayInto(r, "libcurl could not start a handle");
        return r;
    }
    scope (exit) curl_easy_cleanup(h);
    Held held;
    if (!dress(h, held, r, url, body_, isPost, token, signs, contentType, dest, timeoutSec, protocols, abort, key, audience)) {
        if (held.headers !is null) curl_slist_free_all(held.headers);
        return r;
    }
    settle(h, curl_easy_perform(h), held, r);
    return r;
}

enum WEB = "https,http";

// GET a url, the body into dest.
Http httpGet(const(char)[] url, const(char)[] token, char[] dest, int timeoutSec = 10) {
    return perform(url, null, false, token, false, null, dest, timeoutSec, WEB);
}

// The same, to a node.
Http httpGet(const(char)[] url, ToNode node, char[] dest, int timeoutSec = 10) {
    return perform(url, null, false, null, true, null, dest, timeoutSec, WEB, Abort.init, node.key, node.audience);
}

// The same, for a caller that names what the url may speak.
Http httpFetch(const(char)[] url, const(char)[] token, char[] dest, int timeoutSec,
               const(char)[] protocols) {
    return perform(url, null, false, token, false, null, dest, timeoutSec, protocols);
}

// libcurl's pieces, written to a file as they come: a comet is tens of megabytes,
// more than any buffer ground holds.
private extern (C) size_t intoFile(char* ptr, size_t size, size_t nmemb, void* user) {
    import core.stdc.stdio : FILE, fwrite;
    return fwrite(ptr, 1, size * nmemb, cast(FILE*) user);
}

// "so we kind of have an idea where 100mb are going for example."
// 「[Opus 5.6] Told the address of the far end of a download, and of each one it is sent on to, with the url」
// 「[Opus 5.6] it was asked by (went.d). It is called in the thread that downloads.」
__gshared void function(const(char)[] url, const(char)[] address) reached;

private extern (C) int atAddress(void* url, const(char)* far, const(char)*, int, int) {
    import core.stdc.string : strlen;
    if (reached !is null && far !is null) reached(*cast(const(char)[]*) url, far[0 .. strlen(far)]);
    return 0;
}

// GET a url, the body written to the file at path. A status that is not 200
// leaves whatever the far end said in the file; the caller reads the status first.
// 「[Fable 5.2] `follows`: a far end that sends the caller on is followed, five times at most.」
// 「[Fable 5.2] GitHub answers for a release's file with where it is kept.」
Http httpGetToFile(const(char)[] url, const(char)[] token, const(char)* path, int timeoutSec,
                   const(char)[] protocols = WEB, bool follows = false) {
    return getToFile(url, token, false, path, timeoutSec, protocols, follows);
}

// The same, to a node.
Http httpGetToFile(const(char)[] url, ToNode node, const(char)* path, int timeoutSec,
                   const(char)[] protocols = WEB) {
    return getToFile(url, null, true, path, timeoutSec, protocols);
}

// 「[Opus 5.6] Where a url sends its caller on to, asked without the page there: GitHub names a project's newest」
// 「[Opus 5.6] release so.」
Http httpLandsAt(const(char)[] url, int timeoutSec, const(char)[] protocols, out string at) {
    import std.string : fromStringz, toStringz;
    Http r;
    auto h = curl_easy_init();
    if (h is null) {
        r.code = -1;
        foreach (c; "libcurl could not start a handle") r.whyBuf[r.whyLen++] = c;
        return r;
    }
    scope (exit) curl_easy_cleanup(h);
    char[CURL_ERROR_SIZE] errBuf = 0;
    curl_easy_setopt(h, CURLOPT_URL, url.toStringz);
    if (auto ca = caInfo()) curl_easy_setopt(h, CURLOPT_CAINFO, ca);
    curl_easy_setopt(h, CURLOPT_PROTOCOLS_STR, protocols.toStringz);
    curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(h, CURLOPT_TIMEOUT, cast(long) timeoutSec);
    curl_easy_setopt(h, CURLOPT_ERRORBUFFER, &errBuf[0]);
    curl_easy_setopt(h, CURLOPT_USERAGENT, "ground\0".ptr);
    curl_easy_setopt(h, CURLOPT_NOBODY, 1L);
    curl_easy_setopt(h, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(h, CURLOPT_MAXREDIRS, 5L);
    r.code = curl_easy_perform(h);
    long status = 0;
    curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status);
    r.status = cast(int) status;
    const(char)* landed = null;
    curl_easy_getinfo(h, CURLINFO_EFFECTIVE_URL, &landed);
    if (landed !is null) at = landed.fromStringz.idup;
    foreach (c; errBuf[]) {
        if (r.code == 0 || c == 0 || r.whyLen == r.whyBuf.length) break;
        r.whyBuf[r.whyLen++] = c;
    }
    return r;
}

private Http getToFile(const(char)[] url, const(char)[] token, bool signs, const(char)* path, int timeoutSec,
                       const(char)[] protocols, bool follows = false) {
    import core.stdc.stdio : fopen, fclose;
    Http r;
    auto f = fopen(path, "wb");
    if (f is null) {
        r.code = -1;
        foreach (c; "the file to write the answer into would not open")
            if (r.whyLen < r.whyBuf.length) r.whyBuf[r.whyLen++] = c;
        return r;
    }
    scope (exit) fclose(f);
    __gshared ZBuf urlZ, authZ, protoZ;
    urlZ.reset();
    urlZ.put(url);
    protoZ.reset();
    protoZ.put(protocols);
    auto h = curl_easy_init();
    if (h is null) {
        r.code = -1;
        foreach (c; "libcurl could not start a handle")
            if (r.whyLen < r.whyBuf.length) r.whyBuf[r.whyLen++] = c;
        return r;
    }
    scope (exit) curl_easy_cleanup(h);
    void* headers = null;
    scope (exit) if (headers !is null) curl_slist_free_all(headers);
    import signed : authLine;
    SacredError unsigned;
    scope (exit) unsigned.release();
    if (!authLine(authZ, url, token, signs, unsigned)) sayError(r, unsigned);
    if (authZ.len > 0) headers = curl_slist_append(headers, authZ.ptr());

    char[CURL_ERROR_SIZE] errBuf = 0;
    curl_easy_setopt(h, CURLOPT_URL, urlZ.ptr());
    // 「[Fable 5.2] The machine's CA bundle, as every other request names it (dress): without it a」
    // 「[Fable 5.2] build was fetched from GitHub on no machine laid out as NixOS (the proof」
    // 「[Fable 5.2] release/fetched, 2026-12-12: "error setting certificate file: /etc/ssl/cert.pem").」
    if (auto ca = caInfo()) curl_easy_setopt(h, CURLOPT_CAINFO, ca);
    curl_easy_setopt(h, CURLOPT_PROTOCOLS_STR, protoZ.ptr());
    curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(h, CURLOPT_TIMEOUT, cast(long) timeoutSec);
    curl_easy_setopt(h, CURLOPT_ERRORBUFFER, &errBuf[0]);
    curl_easy_setopt(h, CURLOPT_USERAGENT, "ground\0".ptr);
    curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, &intoFile);
    if (follows) {
        curl_easy_setopt(h, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(h, CURLOPT_MAXREDIRS, 5L);
    }
    curl_easy_setopt(h, CURLOPT_WRITEDATA, f);
    curl_easy_setopt(h, CURLOPT_FILETIME, 1L);
    curl_easy_setopt(h, CURLOPT_PREREQFUNCTION, &atAddress);
    curl_easy_setopt(h, CURLOPT_PREREQDATA, cast(void*) &url);
    if (headers !is null) curl_easy_setopt(h, CURLOPT_HTTPHEADER, headers);

    r.code = curl_easy_perform(h);
    long status = 0;
    curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status);
    r.status = cast(int) status;
    long filetime = -1;
    curl_easy_getinfo(h, CURLINFO_FILETIME_T, &filetime);
    r.filetime = filetime;
    if (r.code != 0) {
        size_t n = 0;
        while (n < errBuf.length && errBuf[n] != 0) n++;
        foreach (c; errBuf[0 .. n]) if (r.whyLen < r.whyBuf.length) r.whyBuf[r.whyLen++] = c;
    }
    return r;
}

// POST a body to a url. The reply's body is not kept.
Http httpPost(const(char)[] url, const(char)[] body_, const(char)[] token,
              int timeoutSec = 10, const(char)[] contentType = "application/json") {
    return perform(url, body_, true, token, false, contentType, null, timeoutSec, WEB);
}

// The same, to a node.
Http httpPost(const(char)[] url, const(char)[] body_, ToNode node,
              int timeoutSec = 10, const(char)[] contentType = "application/json") {
    return perform(url, body_, true, null, true, contentType, null, timeoutSec, WEB, Abort.init, node.key, node.audience);
}

// The same, keeping the reply in dest. For a caller that owes somebody the
// far end's reason: a 400 with its words thrown away told nobody why 89 rows
// were refused for a week.
// abort, when given, can stop it before it ends.
Http httpPostInto(const(char)[] url, const(char)[] body_, const(char)[] token, char[] dest,
                  int timeoutSec = 10, const(char)[] contentType = "application/json", Abort abort = Abort.init) {
    return perform(url, body_, true, token, false, contentType, dest, timeoutSec, WEB, abort);
}

// The same, to a node.
Http httpPostInto(const(char)[] url, const(char)[] body_, ToNode node, char[] dest,
                  int timeoutSec = 10, const(char)[] contentType = "application/json", Abort abort = Abort.init) {
    return perform(url, body_, true, null, true, contentType, dest, timeoutSec, WEB, abort, node.key, node.audience);
}

// The HTTP status, or 0 when there was none. For a caller that reads only the
// status; one that owes somebody the reason asks httpPost.
int curlPost(const(char)[] url, const(char)[] body_, const(char)[] token,
             int timeoutSec = 10, const(char)[] contentType = "application/json") {
    return httpPost(url, body_, token, timeoutSec, contentType).status;
}

// The same, to a node.
int curlPost(const(char)[] url, const(char)[] body_, ToNode node,
             int timeoutSec = 10, const(char)[] contentType = "application/json") {
    return httpPost(url, body_, node, timeoutSec, contentType).status;
}

// The length written, or 0 when nothing arrived or it did not fit: a body cut
// short is not the answer either.
size_t curlGet(const(char)[] url, const(char)[] token, char[] dest, int timeoutSec = 10) {
    auto r = httpGet(url, token, dest, timeoutSec);
    if (r.code != 0 || r.overran) return 0;
    return r.len;
}

// --- Tests ---

unittest {
    // A request that failed says why in libcurl's own words and under its own
    // code. "0, no answer" was every failure there is, told as one.
    char[64] dest = 0;
    auto r = httpGet("http://127.0.0.1:1/", null, dest[], 5);
    assert(r.status == 0, "nothing answered, so there is no status");
    assert(r.code == 7, "CURLE_COULDNT_CONNECT, as libcurl numbers it");
    assert(r.why().length > 0, "and it says so in words");
    assert(!r.overran);
}

unittest {
    // The body arrives in the caller's buffer, whole.
    import errors : open, write, close, unlink, O_WRONLY, O_CREAT, O_TRUNC;
    enum path = "/tmp/ground-http-body-test\0";
    auto fd = open(path.ptr, O_WRONLY | O_CREAT | O_TRUNC, cast(uint) 0x1A4);
    assert(fd >= 0);
    write(fd, "hello".ptr, 5);
    close(fd);
    scope (exit) unlink(path.ptr);

    char[64] dest = 0;
    auto r = httpFetch("file:///tmp/ground-http-body-test", null, dest[], 5, "file");
    assert(r.code == 0);
    assert(r.len == 5);
    assert(dest[0 .. r.len] == "hello");
    assert(!r.overran);

    // A body larger than the buffer is its own outcome. Through a pipe it
    // killed the writer, and that read as the tool having failed.
    char[3] small = 0;
    auto cut = httpFetch("file:///tmp/ground-http-body-test", null, small[], 5, "file");
    assert(cut.overran, "the answer did not fit, and that is what is said");
    assert(cut.len == 0, "a body cut short is not the answer");

    // Only what ground speaks. A url that names a file is refused where the
    // caller did not ask for files.
    auto refused = httpGet("file:///tmp/ground-http-body-test", null, dest[], 5);
    assert(refused.code != 0, "file is not a protocol a caller gets by default");
}

unittest {
    // The token is a header and the header is memory: no config file, no body
    // file, nothing on a command line and nothing in /tmp.
    ZBuf line;
    bearerLine(line, "sekrit");
    assert(line.slice() == "Authorization: Bearer sekrit");

    // An absent token is an absent header. An empty Bearer earns a 401 that
    // reads as a rejected token when there was never one to reject.
    bearerLine(line, null);
    assert(line.len == 0);
    bearerLine(line, "  \n");
    assert(line.len == 0, "whitespace is not a credential");
    bearerLine(line, "sekrit\n");
    assert(line.slice() == "Authorization: Bearer sekrit", "a trailing newline is not part of it");
}

unittest {
    // trimToken: surrounding whitespace and a trailing newline are not
    // part of the credential. A file written by `echo` has one.
    assert(trimToken("abc") == "abc");
    assert(trimToken("abc\n") == "abc");
    assert(trimToken("  abc\r\n") == "abc");
    assert(trimToken("\n\n") == "");
    assert(trimToken("") == "");
    assert(trimToken("   ") == "");
}
