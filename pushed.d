module pushed;

// "i see, so it's workable now, but isn't spectacular to demo or be a daily driver, this is very much an early prototype of the core idea."
//
// What is collected was asked of laye every five minutes (COLLECTED_EVERY),
// so what an agent said reached ag up to five minutes late. A thread of its
// own holds laye's watch open instead (laye /laye/collected/watch): laye says
// the person's whole each time it changes, and each is kept in `collected` as
// it arrives. While the watch is held, the passes do not ask.

import core.atomic : atomicExchange, atomicLoad, atomicStore;

enum WATCH_PATH = "/laye/collected/watch";

// Held while laye's watch is open and has said something.
private shared bool live_;

bool live() { return atomicLoad(live_); }

// "The ERROR is never collapsed, dropped, swallowed, truncated or suppressed;"
// "it lands in front of the user, contextually at the exact point of interaction as it happens."
// 「[Opus 5.6] Set when laye stops holding the watch, for the passes to ask at once: the list that」
// 「[Opus 5.6] stood was as old as the last thing the watch said, and read as current.」
private shared bool notHeld_;

// 「[Opus 5.6] Whether the watch was refused since this was last asked: said once.」
bool notHeldLately() { return atomicExchange(&notHeld_, false); }

// "right now it seems like the way collected messages and release work quite well, like realtime."
// 「[Opus 5.6] Set when what the watch says is not what it said before: a release stands on the row by」
// 「[Opus 5.6] then, and the loop is woken to look there now, and not at its next look (mycelia.d ROW_EVERY).」
private shared bool changed_;

// 「[Opus 5.6] Whether what is collected changed since this was last asked: said once.」
bool changedLately() { return atomicExchange(&changed_, false); }

// The data of the first whole event in said, and how much of said it took.
// null, and 0 taken, while no event is whole; a whole event that carries no
// data (a comment, laye saying it is still there) is taken with null.
const(char)[] nextEvent(const(char)[] said, out size_t taken) {
    taken = 0;
    foreach (i; 0 .. said.length) {
        if (i + 1 >= said.length || said[i] != '\n' || said[i + 1] != '\n') continue;
        taken = i + 2;
        auto event = said[0 .. i];
        enum data = "data: ";
        if (event.length >= data.length && event[0 .. data.length] == data) return event[data.length .. $];
        return null;
    }
    return null;
}

// --- The thread ---

extern (C) {
    void* curl_easy_init();
    int curl_easy_setopt(void* handle, int option, ...);
    int curl_easy_getinfo(void* handle, int info, ...);
    int curl_easy_perform(void* handle);
    const(char)* curl_easy_strerror(int code);
    void curl_easy_cleanup(void* handle);
    void* curl_slist_append(void* list, const(char)* line);
    void curl_slist_free_all(void* list);
}

// libcurl 8.18.0's numbers, as http.d reads them off curl.h.
private enum {
    CURLOPT_WRITEDATA       = 10_001,
    CURLOPT_URL             = 10_002,
    CURLOPT_CAINFO          = 10_065,
    CURLOPT_WRITEFUNCTION   = 20_011,
    CURLOPT_LOW_SPEED_LIMIT = 19,
    CURLOPT_LOW_SPEED_TIME  = 20,
    CURLOPT_HTTPHEADER      = 10_023,
    CURLOPT_CONNECTTIMEOUT  = 78,
    CURLOPT_NOSIGNAL        = 99,
    CURLOPT_USERAGENT       = 10_018,
    CURLOPT_PROTOCOLS_STR   = 10_318,
    CURLINFO_RESPONSE_CODE  = 0x200000 + 2,
}

// laye says something at least every 25 seconds; a watch silent for longer
// than this is gone, and is opened again.
enum SILENT_SECONDS = 90;
// How long between tries when the watch could not be held.
enum AGAIN_SECONDS = 5;

import probe : BODY_BYTES;

// The thread's own: nothing here is touched by a pass.
private __gshared char[BODY_BYTES + 4096] said_ = void;
private __gshared size_t saidLen;
private __gshared bool overran;
private __gshared char[512] keptPath = 0;
private __gshared size_t keptPathLen;
private __gshared char[BODY_BYTES] last_ = void;
private __gshared size_t lastLen;

// The moment and the text, written beside `collected` and moved over it.
private void keep(const(char)[] text_) {
    import core.stdc.stdio : fopen, fwrite, fclose, rename;
    import core.stdc.time : time;
    import mycelia : keptInto;
    __gshared char[520] path = void;
    __gshared char[528] beside = void;
    __gshared char[BODY_BYTES + 32] text = void;
    auto n = keptPathLen;
    if (n == 0 || n + 8 > path.length) return;
    foreach (i; 0 .. n) { path[i] = keptPath[i]; beside[i] = keptPath[i]; }
    path[n] = 0;
    foreach (i, c; ".pushed") beside[n + i] = c;
    beside[n + 7] = 0;
    auto t = keptInto(cast(long) time(null), text_, text[]);
    auto f = fopen(&beside[0], "wb");
    if (f is null) return;
    fwrite(text.ptr, 1, t, f);
    fclose(f);
    rename(&beside[0], &path[0]);
}

private extern (C) size_t intoSaid(char* ptr, size_t size, size_t nmemb, void* user) {
    auto n = size * nmemb;
    if (saidLen + n > said_.length) { overran = true; return 0; }
    foreach (i; 0 .. n) said_[saidLen + i] = ptr[i];
    saidLen += n;
    // 「[Opus 5.6] A refusal is no event: its words are held whole for its Error (notHeld), and an empty」
    // 「[Opus 5.6] line in them is not laye saying it is still there.」
    long status = 0;
    curl_easy_getinfo(user, CURLINFO_RESPONSE_CODE, &status);
    if (status != 200) return n;
    // Each whole event, kept as it arrives; what is not whole yet waits.
    while (true) {
        size_t taken;
        auto data = nextEvent(said_[0 .. saidLen], taken);
        if (taken == 0) break;
        if (data !is null) {
            // 「[Opus 5.6] A watch opened again says what it said before: nothing changed.」
            const same = data == last_[0 .. lastLen];
            // The last whole laye said, kept to be stamped again.
            if (data.length <= last_.length) {
                foreach (i, c; data) last_[i] = c;
                lastLen = data.length;
            }
            keep(data);
            atomicStore(live_, true);
            if (!same) {
                import asks : wake;
                atomicStore(changed_, true);
                wake();
            }
        } else if (lastLen > 0) {
            // "mycelia last asked the node 1140s ago: what it kept is not current"
            // laye saying it is still there, with nothing changed, is what was
            // kept being current: kept again with this moment.
            keep(last_[0 .. lastLen]);
        }
        foreach (i; taken .. saidLen) said_[i - taken] = said_[i];
        saidLen -= taken;
    }
    return n;
}

// 「[Opus 5.6] What mycelia was doing, said in the hop of laye's refusal, as bin/mycelia.d's COLLECTED.」
enum WATCHED = "watched what is collected for the person at";

// 「[Opus 5.6] The watch was not held: laye's refusal with its status and words, or why laye was not」
// 「[Opus 5.6] reached, as the Error a collect not done is kept as. It is said in the log each time the」
// 「[Opus 5.6] status is another, and kept where the watch was held before: then the passes ask at once,」
// 「[Opus 5.6] and what they bring stands. The refusals after it, one every AGAIN_SECONDS, leave it.」
private void notHeld(const(char)[] url, long status, int code, long before) {
    import core.stdc.stdlib : free;
    import refused : fromLaye, kept, ownError;
    import sacred_error : SacredError;
    import said : said;
    if (status == before) return;
    SacredError why;
    if (overran) why = ownError(url, "laye's refusal of the watch was not kept", "it is longer than mycelia keeps of one");
    else if (status == 0) {
        auto words = curl_easy_strerror(code);
        size_t n = 0;
        while (words[n] != 0) n++;
        why = ownError(url, "laye's watch was not reached", words[0 .. n]);
    } else why = fromLaye(WATCHED, cast(int) status, said_[0 .. saidLen]);
    auto text = kept(why);
    if (text is null) return;
    scope (exit) free(text.ptr);
    // 「[Opus 5.6] A line of the log holds 2048 (said.d): a longer Error is said over more of them, whole.」
    enum LINE = 1900;
    for (size_t at = 0; at < text.length; at += LINE) {
        auto part = text[at .. at + LINE < text.length ? at + LINE : $];
        said("mycelia: the watch at laye is not held: %.*s\n", cast(int) part.length, part.ptr);
    }
    if (before != 200) return;
    keep(text);
    atomicStore(notHeld_, true);
}

// The person's session, as the binary that holds it gives it: empty while
// none is held.
alias Session = const(char)[] function();

private __gshared Session session_;
private __gshared char[256] host_ = 0;
private __gshared size_t hostLen;

// 「[Fable 5.2] Its own name: etcd.d's and pushed.d's routines were both `watchMain`, one C symbol,」
// 「[Fable 5.2] and the binary kept one of the two. With an etcd named and no laye, mycelia」
// 「[Fable 5.2] started the other module's routine and ended at address 0 (l, 2026-12-10 21:14).」
private extern (C) void* pushedMain(void*) {
    import core.sys.posix.unistd : sleep;
    import zbuf : ZBuf;
    __gshared ZBuf url, auth;
    // 「[Opus 5.6] What the opening before this one came to: 200 when it was held.」
    long before = 200;
    while (true) {
        auto held = session_();
        // 「[Opus 5.5] A session past its end is not shown to laye; the passes say it is over (lasts.d).」
        import lasts : until, over;
        import core.stdc.time : time;
        if (held.length == 0 || over(until(held), cast(long) time(null))) {
            sleep(AGAIN_SECONDS);
            continue;
        }
        url.reset();
        url.put(host_[0 .. hostLen]);
        url.put(WATCH_PATH);
        auth.reset();
        auth.put("Authorization: Bearer ");
        auth.put(held);

        auto h = curl_easy_init();
        if (h is null) { sleep(AGAIN_SECONDS); continue; }
        void* headers = curl_slist_append(null, auth.ptr());
        headers = curl_slist_append(headers, "Accept: text/event-stream\0".ptr);
        saidLen = 0;
        overran = false;
        curl_easy_setopt(h, CURLOPT_URL, url.ptr());
        {
            import http : caInfo;
            if (auto ca = caInfo()) curl_easy_setopt(h, CURLOPT_CAINFO, ca);
        }
        curl_easy_setopt(h, CURLOPT_PROTOCOLS_STR, "https,http\0".ptr);
        curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(h, CURLOPT_CONNECTTIMEOUT, 10L);
        curl_easy_setopt(h, CURLOPT_LOW_SPEED_LIMIT, 1L);
        curl_easy_setopt(h, CURLOPT_LOW_SPEED_TIME, cast(long) SILENT_SECONDS);
        curl_easy_setopt(h, CURLOPT_USERAGENT, "mycelia\0".ptr);
        curl_easy_setopt(h, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, &intoSaid);
        curl_easy_setopt(h, CURLOPT_WRITEDATA, h);
        auto code = curl_easy_perform(h);
        long status = 0;
        curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status);
        curl_slist_free_all(headers);
        curl_easy_cleanup(h);
        atomicStore(live_, false);
        if (status != 200) notHeld(url.slice(), status, code, before);
        before = status;
        // A watch laye ended after its hour is opened again at once; anything
        // else waits, and the passes ask meanwhile.
        if (status != 200 || overran) sleep(AGAIN_SECONDS);
    }
}

// Starts the thread that holds laye's watch at host, keeping what it says at
// path. False when it did not start, and the passes ask laye as before.
bool watchAt(const(char)[] host, const(char)[] path, Session session) {
    import core.sys.posix.pthread : pthread_t, pthread_create;
    if (host.length >= host_.length || path.length >= keptPath.length || session is null) return false;
    foreach (i, c; host) host_[i] = c;
    hostLen = host.length;
    foreach (i, c; path) keptPath[i] = c;
    keptPathLen = path.length;
    session_ = session;
    pthread_t t;
    return pthread_create(&t, null, &pushedMain, null) == 0;
}
