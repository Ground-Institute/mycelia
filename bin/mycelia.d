module bin.mycelia;

// "so, why would the part that asks the node, not be able to be its own tiny binary"
import mycelia : myceliaMain, verbOf, Verb, SOCKET, DOOR_PATH, homeUrlInto, ticketOf, resultUrlInto,
    sessionSaidPathInto, layePressUrlInto;
static import zbuf;
import refused : Reply;
import sacred_error : SacredError;
import http : Http;
import asks : Done;

// The Keychain, behind Touch ID (touch.c).
extern (C) int touch_keep(const(ubyte)* held, int n);
extern (C) int touch_take(ubyte* out_, int cap, const(char)* prompt, int* n);
extern (C) void touch_said(int st, char* out_, int cap);
extern (C) int touch_forget_seed();
extern (C) int touch_keep_finger(const(char)* boot, int n);
extern (C) int touch_take_finger(char* out_, int cap, int* n);
extern (C) int this_boot(char* out_, int cap);
extern (C) int caller_is_claude(int client, char* why, int cap);
// The url the system opened Mycelia.app with (door.m).
extern (C) int door_url(char* out_, int cap, double seconds);
// The person's own confirmation, by Touch ID or the Mac's password (door.m).
extern (C) int touch_ask(const(char)* reason, char* why, int cap);

// The person's session, once a touch has taken it out of the Keychain or the
// door has just collected it: held until mycelia stops, which a reboot or a
// restart is.
// laye's door session is a JWT naming laye and the person by did:key, about
// 500 bytes; the node's is shorter.
__gshared char[1024] session = void;
__gshared size_t sessionLen;

// Apple's words for an OSStatus.
const(char)[] saidOf(int st) {
    __gshared char[256] why = 0;
    why[] = 0;
    touch_said(st, why.ptr, why.length);
    size_t n = 0;
    while (why[n] != 0) n++;
    return why[0 .. n];
}

void putStatus(B)(ref B b, int st) {
    if (st < 0) { b.put("-"); b.putUint(cast(ulong) -st); } else b.putUint(cast(ulong) st);
}

// A press, made in the person's session: the node's status on the first line
// of reply, its body after; 0 and why when it was not asked.
// The person's session out of the Keychain, once a run: false, with why in
// 「[Opus 5.5] `why`, when it was not taken out.」
bool takeSession(ref zbuf.ZBuf why) {
    if (sessionLen > 0) return true;
    int n = 0;
    auto st = touch_take(cast(ubyte*) session.ptr, session.length,
        "mycelia: trust your presses until this Mac restarts\0".ptr, &n);
    if (st != 0 || n <= 0) {
        why.put("OSStatus ");
        putStatus(why, st);
        why.put(" ");
        why.put(saidOf(st));
        // errSecItemNotFound: nothing was ever collected at the door.
        why.put(st == -25300 ? " (mycelia connect collects one)" : "");
        return false;
    }
    sessionLen = n;
    // A session kept behind a touch on every read is kept again as one
    // read once a boot, so this touch is its last (touch.c touch_keep).
    auto kept = touch_keep(cast(const(ubyte)*) session.ptr, cast(int) sessionLen);
    if (kept != 0) {
        import said : said;
        said("mycelia: the session was not kept again to be read without a touch: OSStatus %d %.*s\n",
            kept, cast(int) saidOf(kept).length, saidOf(kept).ptr);
    }
    return true;
}

// "why isnt it one?"
// 「[Opus 5.5] What mycelia was doing when it asked laye, said in the hop of laye's refusal.」
enum COLLECTED = "collected for the person from";
enum TICKET = "spent the door's ticket at";

// "its loop can stall ?"
// 「[Fable 5.2] The one way mycelia asks laye: as the person, in the session the door kept,」
// 「[Fable 5.2] or, for the door's ticket, as nobody. It is started in mycelia's loop (asks.d),」
// 「[Fable 5.2] and `done` is handed laye's answer when it ends; the loop waits for neither.」
// 「[Fable 5.2] False, with mycelia's own Error of why, when it was not started.」
// 「[Fable 5.2] `named` is what an Error says was asked, where the url itself is not to be」
// 「[Fable 5.2] written down.」
bool askLaye(bool post, const(char)[] url, const(char)[] body_, bool asThePerson, char[] dest, int seconds,
             Done done, void* who, out SacredError failed, const(char)[] named = null) {
    if (named is null) named = url;
    import asks : askAs;
    import http : ToNode;
    import refused : ownError;
    __gshared zbuf.ZBuf why;
    why.reset();
    if (asThePerson && !takeSession(why)) {
        failed = ownError(named, "the person's session was not taken out of the Keychain", why.slice());
        return false;
    }
    // "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
    // 「[Opus 5.5] A session past its end is not shown to laye: mycelia says it is over, until」
    // 「[Opus 5.5] when, and what to run, where laye's 401 said it in words ag never drew.」
    if (asThePerson) {
        import lasts : until, over;
        import refused : sessionOver;
        import core.stdc.time : time;
        auto ends = until(session[0 .. sessionLen]);
        if (over(ends, cast(long) time(null))) {
            failed = sessionOver(named, ends);
            return false;
        }
    }
    const(char)[] token = asThePerson ? session[0 .. sessionLen] : null;
    if (askAs(url, post, body_, token, false, ToNode(), dest, seconds, done, who)) return true;
    failed = ownError(named, "laye was not asked", "mycelia has as many asks out as it holds");
    return false;
}

// 「[Fable 5.2] What laye's answer came to. True with laye's status and answer when laye did」
// 「[Fable 5.2] it; false with the Error of why not, laye's or mycelia's own (refused.d), and」
// 「[Fable 5.2] the status to answer with: laye's, or 0 when laye did not answer.」
bool laid(ref const Http r, const(char)[] url, const(char)[] doing, char[] dest,
          out int status, out const(char)[] answered, out SacredError failed) {
    import refused : fromLaye, ownError;
    if (r.overran) {
        failed = ownError(url, "laye's answer was not kept", "it is longer than mycelia keeps of one");
        return false;
    }
    if (r.status == 0) {
        __gshared zbuf.ZBuf title;
        title.reset();
        title.put(url);
        title.put(" was not reached");
        failed = ownError(url, title.slice(), r.why());
        return false;
    }
    status = r.status;
    answered = dest[0 .. r.len];
    if (status >= 200 && status < 300) return true;
    failed = fromLaye(doing, status, answered);
    return false;
}

// 「[Opus 5.5] A status as mycelia answers it, on its line.」
const(char)[] statusText(int status, ref char[16] into) {
    import core.stdc.stdio : snprintf;
    auto n = snprintf(into.ptr, into.length, "%d", status);
    return into[0 .. n < 0 ? 0 : n];
}

// 「[Fable 5.2] How much snprintf put into a buffer that holds cap.」
private size_t putLen(int n, size_t cap) {
    if (n < 0) return 0;
    return n >= cap ? cap - 1 : n;
}

// 「[Fable 5.2] What mycelia answers a caller it held while laye or the person was asked.」
private __gshared Reply later;

enum PRESS_BYTES = 65536;

// 「[Fable 5.2] A press out at laye, and ag's connection held for its answer.」
private struct PressOut {
    bool out_;
    int client = -1;
    char* got;
    long fromMs;
    char[640] url = 0;
    size_t urlLen;
    char[160] path = 0;
    size_t pathLen;
}

private __gshared PressOut[8] pressOut;

// 「[Opus 5.5] What laye answered is answered: laye's answer when it did it, else an Error,」
// 「[Opus 5.5] laye's or mycelia's (refused.d).」
bool press(const(char)[] path, const(char)[] body_, int client, ref Reply reply) {
    import core.stdc.stdio : snprintf;
    {
        import camefrom : whereItGoes;
        import std.process : environment;
        whereItGoes(environment.get("HOME", ""), path, body_);
    }
    import core.stdc.stdlib : malloc, free;
    import probe : host, laye;
    import refused : answer, ownError;

    SacredError failed;
    // 「[Opus 5.5] No node and no laye named: the press is carried nowhere, and says so.」
    if (laye() is null && host() is null) {
        failed = ownError(path, "the press was not carried", "no node is named: QNTX_HOST, or LAYE_HOST, in mycelia's environment");
        answer(reply, "0", failed);
        return false;
    }
    PressOut* slot = null;
    foreach (ref o; pressOut) if (!o.out_) { slot = &o; break; }
    if (slot is null) {
        failed = ownError(path, "the press was not carried", "mycelia has as many presses out at laye as it holds");
        answer(reply, "0", failed);
        return false;
    }
    *slot = PressOut.init;
    // "ag's presses go to laye, through a laye door for mycelia."
    if (laye() !is null) {
        slot.urlLen = layePressUrlInto(laye(), path, slot.url[]);
        if (slot.urlLen >= slot.url.length) slot.urlLen = 0;
    } else {
        auto h = host();
        slot.urlLen = putLen(snprintf(slot.url.ptr, slot.url.length, "%.*s%.*s", cast(int) h.length, h.ptr,
            cast(int) path.length, path.ptr), slot.url.length);
    }
    slot.pathLen = putLen(snprintf(slot.path.ptr, slot.path.length, "%.*s", cast(int) path.length, path.ptr),
        slot.path.length);
    slot.got = cast(char*) malloc(PRESS_BYTES);
    if (slot.got is null) {
        failed = ownError(path, "the press was not carried", "there is no memory to hold laye's answer");
        answer(reply, "0", failed);
        return false;
    }
    if (!askLaye(true, slot.url[0 .. slot.urlLen], body_, true, slot.got[0 .. PRESS_BYTES], 60, &pressAnswered, slot, failed)) {
        free(slot.got);
        slot.got = null;
        answer(reply, "0", failed);
        return false;
    }
    slot.out_ = true;
    slot.client = client;
    slot.fromMs = nowMs();
    return true;
}

private void pressAnswered(ref const Http r, void* who) {
    import core.stdc.stdio : snprintf;
    import core.stdc.stdlib : free;
    import mycelia : pressWasMade;
    import refused : answer;
    import said : said;

    auto o = cast(PressOut*) who;
    char[192] doing = 0;
    auto dl = putLen(snprintf(doing.ptr, doing.length, "carried %.*s to", cast(int) o.pathLen, o.path.ptr), doing.length);
    later.reset();
    int status;
    const(char)[] answered;
    SacredError failed;
    char[16] st = 0;
    if (laid(r, o.url[0 .. o.urlLen], doing[0 .. dl], o.got[0 .. PRESS_BYTES], status, answered, failed)) {
        later.put(statusText(status, st));
        later.put("\n");
        later.put(answered);
    } else {
        answer(later, statusText(status, st), failed);
    }
    said("mycelia press %.*s: answered %d in %ld ms\n", cast(int) o.pathLen, o.path.ptr, status,
        cast(long)(nowMs() - o.fromMs));
    say(o.client, later.slice());
    pressWasMade();
    free(o.got);
    *o = PressOut.init;
}

// "repo pills with pr per repo in it"
// 「[Fable 5.2] The open pull requests a session is part of, asked of Provenance (QNTX-Provenance」
// 「[Fable 5.2] #76) by ground's key, for the node's own origin: its answer as it was, or the」
// 「[Fable 5.2] Error of why not, Provenance's received or mycelia's own (refused.d).」
//
// "Today each mycelia pulls and mycelia pass is its own process and opens its own connection"
// "but this just sounds stupid."
// 「[Fable 5.2] Each ask was a `mycelia pulls <session>` of its own, which opened a connection」
// 「[Fable 5.2] to k and closed it. They are asked from mycelia's loop now (asks.d), over the」
// 「[Fable 5.2] connection it keeps to k, one ask a session at a time.」
enum PULLS_BYTES = 262144;

private struct PullsOut {
    bool out_;
    char[64] session = 0;
    size_t sessionLen;
    // 「[Fable 5.2] ag's connection, held until Provenance answers; -1 when ag had the kept answer.」
    int client = -1;
    char* got;
    long fromMs;
}

// 「[Fable 5.2] As many sessions as ag is paired for (mycelia.d paired).」
private __gshared PullsOut[16] pullsOut;

private long nowMs() {
    import core.sys.posix.sys.time : gettimeofday, timeval;
    timeval t;
    gettimeofday(&t, null);
    return t.tv_sec * 1000L + t.tv_usec / 1000;
}

// 「[Fable 5.2] Where the last good answer for a session is kept, and the file written beside it.」
private void keptAtInto(const(char)[] session, ref char[512] keptAt, ref char[512] writing) {
    import core.stdc.stdio : snprintf;
    snprintf(keptAt.ptr, keptAt.length, "%.*s/.local/state/ug/pulls-%.*s", cast(int) homeHeld.length, homeHeld.ptr,
        cast(int) session.length, session.ptr);
    snprintf(writing.ptr, writing.length, "%s.new", keptAt.ptr);
}

// 「[Fable 5.2] The whole answer to ag, and its connection closed.」
private void say(int client, const(char)[] body_) {
    import core.sys.posix.unistd : write, close;
    __gshared zbuf.ZBuf head;
    head.reset();
    head.put("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: close\r\nContent-Length: ");
    head.putUint(body_.length);
    head.put("\r\n\r\n");
    write(client, head.ptr(), head.len);
    write(client, body_.ptr, body_.length);
    close(client);
}

private const(char)[] pullsUrl(const(char)[] session) {
    import probe : provenance;
    __gshared zbuf.ZBuf url;
    url.reset();
    url.put(provenance());
    url.put("/api/provenance/pulls?session=");
    url.put(session);
    return url.slice();
}

bool pullsStart(const(char)[] session, int client, ref Reply reply) {
    import core.stdc.stdio : fopen, fread, fclose;
    import core.stdc.stdlib : malloc, free;
    import asks : ask;
    import http : ToNode;
    import probe : provenanceAudience;
    import refused : refusedHere;
    // 「[Opus 5.5] No Provenance named, none is asked.」
    {
        import probe : provenance;
        if (provenance() is null) {
            refusedHere(reply, "/pulls", "the pull requests were not asked", "no Provenance is named: PROVENANCE_HOST in mycelia's environment");
            return false;
        }
    }

    // 「[Opus 5.5] k answered /pulls in 38 s (19:5x) and ag's fetch gives up at 30 s, which the」
    // 「[Opus 5.5] engine fixes. The last good answer for the session is kept: when there is one,」
    // 「[Opus 5.5] ag is answered it at once, and k is asked for the next poll.」
    bool answered = false;
    {
        char[512] keptAt = 0, writing = 0;
        keptAtInto(session, keptAt, writing);
        __gshared char[PULLS_BYTES + 16] was = void;
        auto f = fopen(keptAt.ptr, "rb");
        if (f !is null) {
            auto n = fread(was.ptr, 1, was.length, f);
            fclose(f);
            if (n > 0 && n < was.length) {
                say(client, was[0 .. n]);
                answered = true;
            }
        }
    }

    bool same = false;
    PullsOut* slot = null;
    foreach (ref o; pullsOut) {
        if (o.out_ && o.session[0 .. o.sessionLen] == session) same = true;
        else if (!o.out_ && slot is null) slot = &o;
    }
    const(char)[] why = null;
    if (same) why = "Provenance has not yet answered this session's ask before this one";
    else if (slot is null) why = "mycelia has as many asks out at Provenance as it holds";
    else if (session.length > slot.session.length) why = "the session is longer than a session id";
    else {
        slot.got = cast(char*) malloc(PULLS_BYTES);
        // 「[Opus 5.5] The first ask fetches the pull requests' heads into the mirrors: 13 s on k.」
        if (slot.got is null) why = "there is no memory to hold Provenance's answer";
        else if (!ask(pullsUrl(session), ToNode(null, provenanceAudience()), slot.got[0 .. PULLS_BYTES], 90,
                      &pullsAnswered, slot)) {
            free(slot.got);
            slot.got = null;
            why = "the ask could not be started";
        }
    }
    if (why !is null) {
        // 「[Fable 5.2] ag has the kept answer, and asks again in a moment.」
        if (answered) return true;
        refusedHere(reply, "/pulls", "the pull requests were not asked", why);
        return false;
    }
    slot.out_ = true;
    foreach (i, c; session) slot.session[i] = c;
    slot.sessionLen = session.length;
    slot.client = answered ? -1 : client;
    slot.fromMs = nowMs();
    return true;
}

// 「[Fable 5.2] Provenance's answer as mycelia answers ag: said in the log, kept when it is」
// 「[Fable 5.2] good, and handed to ag where ag is still waiting for it.」
private void pullsAnswered(ref const Http r, void* who) {
    import core.stdc.stdio : fopen, fwrite, fclose, rename;
    import said : said;
    import core.stdc.stdlib : free;
    import refused : answer, fromPeer, ownError;

    auto o = cast(PullsOut*) who;
    auto session = o.session[0 .. o.sessionLen];
    auto url = pullsUrl(session);
    __gshared Reply reply;
    reply.reset();
    char[16] statusAt = 0;
    if (r.overran) {
        auto e = ownError(url, "Provenance's answer was not kept", "it is longer than mycelia keeps of one");
        answer(reply, "0", e);
    } else if (r.status == 0) {
        auto e = ownError(url, "Provenance was not reached", r.why());
        answer(reply, "0", e);
    } else if (r.status >= 200 && r.status < 300) {
        reply.put(statusText(r.status, statusAt));
        reply.put("\n");
        reply.put(o.got[0 .. r.len]);
    } else {
        auto e = fromPeer("Provenance", "asked for the session's pull requests from", r.status, o.got[0 .. r.len]);
        answer(reply, statusText(r.status, statusAt), e);
    }

    auto whole = reply.slice();
    size_t nl = 0;
    while (nl < whole.length && whole[nl] != '\n') nl++;
    // 「[Opus 5.5] Each ask said in mycelia's log: the session, what is answered first, how long」
    // 「[Opus 5.5] it took, and whether ag had the kept answer while k was asked.」
    said("mycelia pulls %.*s: answered %.*s in %ld ms%s\n", cast(int) session.length, session.ptr,
        cast(int) nl, whole.ptr, cast(long)(nowMs() - o.fromMs), o.client < 0 ? " (ag had the kept answer)".ptr : "".ptr);
    if (whole.length > 4 && whole[0 .. 4] == "200\n") {
        char[512] keptAt = 0, writing = 0;
        keptAtInto(session, keptAt, writing);
        auto f = fopen(writing.ptr, "wb");
        if (f !is null) {
            auto put = fwrite(whole.ptr, 1, whole.length, f);
            fclose(f);
            if (put == whole.length) rename(writing.ptr, keptAt.ptr);
        }
    }
    if (o.client >= 0) say(o.client, whole);
    free(o.got);
    *o = PullsOut.init;
}

// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] Provenance's lines (scening.go): every session of the namespace, asked of k by」
// 「[Opus 5.5] ground's key as the pull requests are. One answer serves every session's ag: kept」
// 「[Opus 5.5] in ~/.local/state/ug/lines, handed to ag at once, and k asked again at most once a」
// 「[Opus 5.5] minute, as it draws them again at most once a minute (sceneFresh).」
enum LINES_BYTES = 16 << 20;
enum LINES_EVERY_MS = 60 * 1000;

private struct LinesOut {
    bool out_;
    // 「[Opus 5.5] The session whose ag waits for its line.」
    char[64] session = 0;
    size_t sessionLen;
    // 「[Opus 5.5] ag's connection, held until Provenance answers; -1 when ag had the kept answer.」
    int client = -1;
    char* got;
    long fromMs;
}
private __gshared LinesOut linesOut;
private __gshared long linesAskedMs;

private void linesKeptInto(ref char[512] keptAt, ref char[512] writing) {
    import core.stdc.stdio : snprintf;
    snprintf(keptAt.ptr, keptAt.length, "%.*s/.local/state/ug/lines", cast(int) homeHeld.length, homeHeld.ptr);
    snprintf(writing.ptr, writing.length, "%s.new", keptAt.ptr);
}

// 「[Opus 5.5] Provenance's whole answer, status first, as ag is handed it: the status, then the」
// 「[Opus 5.5] session's own object alone (mycelia.d sessionOf), {} where the lines hold none.」
private void sayLine(int client, const(char)[] whole, const(char)[] session) {
    import mycelia : sessionOf;
    import zbuf : ZBufOf;
    size_t nl = 0;
    while (nl < whole.length && whole[nl] != '\n') nl++;
    __gshared ZBufOf!(LINES_BYTES + 64) toAg;
    toAg.reset();
    toAg.put(whole[0 .. nl]);
    toAg.put("\n");
    auto own = nl < whole.length ? sessionOf(whole[nl + 1 .. $], session) : null;
    toAg.put(own is null ? "{}" : own);
    say(client, toAg.slice());
}

private const(char)[] linesUrl() {
    import probe : provenance;
    __gshared zbuf.ZBuf url;
    url.reset();
    url.put(provenance());
    url.put("/api/lines/scene");
    return url.slice();
}

bool linesStart(const(char)[] session, int client, ref Reply reply) {
    import core.stdc.stdio : fopen, fread, fclose;
    import core.stdc.stdlib : malloc, free;
    import asks : ask;
    import http : ToNode;
    import probe : provenanceAudience;
    import refused : refusedHere;
    // 「[Opus 5.5] No Provenance named, none is asked.」
    {
        import probe : provenance;
        if (provenance() is null) {
            refusedHere(reply, "/lines", "the lines were not asked", "no Provenance is named: PROVENANCE_HOST in mycelia's environment");
            return false;
        }
    }

    bool answered = false;
    {
        char[512] keptAt = 0, writing = 0;
        linesKeptInto(keptAt, writing);
        auto f = fopen(keptAt.ptr, "rb");
        if (f !is null) {
            auto was = cast(char*) malloc(LINES_BYTES + 16);
            if (was !is null) {
                auto n = fread(was, 1, LINES_BYTES + 16, f);
                if (n > 0 && n < LINES_BYTES + 16) {
                    sayLine(client, was[0 .. n], session);
                    answered = true;
                }
                free(was);
            }
            fclose(f);
        }
    }
    const(char)[] why = null;
    if (linesOut.out_) why = "Provenance has not yet answered the ask before this one";
    else if (answered && nowMs() - linesAskedMs < LINES_EVERY_MS) return true;
    else {
        linesOut.got = cast(char*) malloc(LINES_BYTES);
        if (linesOut.got is null) why = "there is no memory to hold Provenance's answer";
        else if (!ask(linesUrl(), ToNode(null, provenanceAudience()), linesOut.got[0 .. LINES_BYTES], 90, &linesAnswered, &linesOut)) {
            free(linesOut.got);
            linesOut.got = null;
            why = "the ask could not be started";
        }
    }
    if (why !is null) {
        if (answered) return true;
        refusedHere(reply, "/lines", "the lines were not asked", why);
        return false;
    }
    linesOut.out_ = true;
    foreach (i, c; session) linesOut.session[i] = c;
    linesOut.sessionLen = session.length;
    linesOut.client = answered ? -1 : client;
    linesOut.fromMs = nowMs();
    linesAskedMs = linesOut.fromMs;
    return true;
}

// 「[Opus 5.5] Provenance's answer as mycelia answers ag: said in the log with its size, kept」
// 「[Opus 5.5] when it is good, and handed to ag where ag is still waiting for it.」
private void linesAnswered(ref const Http r, void* who) {
    import core.stdc.stdio : fopen, fwrite, fclose, rename;
    import said : said;
    import core.stdc.stdlib : free;
    import refused : answer, fromPeer, ownError;
    import zbuf : ZBufOf;

    auto o = cast(LinesOut*) who;
    auto url = linesUrl();
    // 「[Opus 5.5] A good answer may be megabytes, more than a Reply holds: it goes whole, status first.」
    __gshared ZBufOf!(LINES_BYTES + 64) good;
    __gshared Reply bad;
    good.reset();
    bad.reset();
    char[16] statusAt = 0;
    bool ok = false;
    if (r.overran) {
        auto e = ownError(url, "Provenance's lines were not kept", "they are longer than mycelia keeps of one answer");
        answer(bad, "0", e);
    } else if (r.status == 0) {
        auto e = ownError(url, "Provenance was not reached", r.why());
        answer(bad, "0", e);
    } else if (r.status >= 200 && r.status < 300) {
        good.put(statusText(r.status, statusAt));
        good.put("\n");
        good.put(o.got[0 .. r.len]);
        ok = !good.over;
        if (!ok) {
            auto e = ownError(url, "Provenance's lines were not kept", "they are longer than mycelia keeps of one answer");
            answer(bad, "0", e);
        }
    } else {
        auto e = fromPeer("Provenance", "asked for the lines from", r.status, o.got[0 .. r.len]);
        answer(bad, statusText(r.status, statusAt), e);
    }
    auto whole = ok ? good.slice() : bad.slice();
    size_t nl = 0;
    while (nl < whole.length && whole[nl] != '\n') nl++;
    said("mycelia lines: answered %.*s in %ld ms, %ld bytes%s\n", cast(int) nl, whole.ptr,
        cast(long)(nowMs() - o.fromMs), cast(long) r.len, o.client < 0 ? " (ag had the kept answer)".ptr : "".ptr);
    if (ok) {
        char[512] keptAt = 0, writing = 0;
        linesKeptInto(keptAt, writing);
        auto f = fopen(writing.ptr, "wb");
        if (f !is null) {
            auto put = fwrite(whole.ptr, 1, whole.length, f);
            fclose(f);
            if (put == whole.length) rename(writing.ptr, keptAt.ptr);
        }
    }
    if (o.client >= 0) {
        if (ok) sayLine(o.client, whole, o.session[0 .. o.sessionLen]);
        else say(o.client, whole);
    }
    free(o.got);
    *o = LinesOut.init;
}

__gshared const(char)[] homeHeld;

// "After a reboot, you put your finger on once."
// 「[Opus 5.6] The person confirms it here with a finger, and mycelia keeps which start of this Mac that」
// 「[Opus 5.6] was in. Until the next one, every session of Claude Code is let in with no asking.」
//
// "its loop can stall ?"
// 「[Fable 5.2] The asking waits for the person, and waited in mycelia's loop: until the」
// 「[Fable 5.2] finger came, no caller was answered. It waits on a thread of its own now,」
// 「[Fable 5.2] which wakes the loop when the person has answered; the loop hands ag the」
// 「[Fable 5.2] secret (pairTurn). One asking at a time.」
private __gshared int pairClient = -1;
private shared bool pairEnded;
private __gshared int pairStatus;
private __gshared char[256] pairWhy = 0;

private extern (C) void* pairMain(void*) {
    import asks : wake;
    import core.atomic : atomicStore;
    pairWhy[] = 0;
    pairStatus = touch_ask("let ag in Claude Code press for you, until this Mac restarts\0".ptr, pairWhy.ptr, pairWhy.length);
    atomicStore(pairEnded, true);
    wake();
    return null;
}

// 「[Opus 5.6] An ag of before keeps the second line as its secret and pairs again where it is empty.」
private enum LET_IN = "200\npaired";

bool pair(int client, ref Reply reply) {
    import core.atomic : atomicStore;
    import core.sys.posix.pthread : pthread_t, pthread_create, pthread_detach;
    import mycelia : fingerPut;
    import refused : refusedHere;
    if (fingerPut) {
        reply.put(LET_IN);
        return false;
    }
    if (pairClient >= 0) {
        refusedHere(reply, "/pair", "ag was not paired",
            "the person is being asked for a finger for the pairing before this one");
        return false;
    }
    atomicStore(pairEnded, false);
    pthread_t asking;
    if (pthread_create(&asking, null, &pairMain, null) != 0) {
        refusedHere(reply, "/pair", "ag was not paired", "the asking for the person's finger could not be started");
        return false;
    }
    pthread_detach(asking);
    pairClient = client;
    return true;
}

// 「[Opus 5.6] The person answered: ag is let in, or told why not.」
void pairTurn() {
    import core.atomic : atomicLoad, atomicStore;
    import mycelia : fingerPut;
    import refused : refusedHere;
    if (pairClient < 0 || !atomicLoad(pairEnded)) return;
    later.reset();
    if (pairStatus != 0) {
        size_t w = 0;
        while (w < pairWhy.length && pairWhy[w] != 0) w++;
        refusedHere(later, "/pair", "the person did not confirm pairing ag", pairWhy[0 .. w]);
    } else {
        import said : said;
        char[64] boot = 0;
        auto n = this_boot(boot.ptr, boot.length);
        auto kept = n > 0 ? touch_keep_finger(boot.ptr, n) : 0;
        fingerPut = true;
        if (n == 0) said("mycelia: the person put a finger on; which start of this Mac this is was not said, so it is held until mycelia stops\n");
        else said("mycelia: the person put a finger on, for as long as this Mac runs; kept in the Keychain: OSStatus %d %.*s\n",
            kept, cast(int) saidOf(kept).length, saidOf(kept).ptr);
        later.put(LET_IN);
    }
    say(pairClient, later.slice());
    pairClient = -1;
    atomicStore(pairEnded, false);
}

// "mycelia reads laye's collections, so ag shows them in the session."
// What is collected, asked of laye in the person's session and kept where ag
// reads it. The session is taken out of the Keychain once a run; refused, it
// is asked for again by a press or by mycelia connect, not every pass.
__gshared bool takeRefused;

// The session the watch at laye asks with (pushed.d): none until a press, a
// pass or mycelia connect has taken it out.
const(char)[] heldSession() { return session[0 .. sessionLen]; }

import probe : BODY_BYTES;
private __gshared bool collectsOut;
private __gshared long collectsAt;
private __gshared char[BODY_BYTES] collectsGot = void;

private const(char)[] collectsUrl() {
    import probe : laye;
    import mycelia : LAYE_COLLECTED;
    __gshared zbuf.ZBuf url;
    url.reset();
    url.put(laye());
    url.put(LAYE_COLLECTED);
    return url.slice();
}

// 「[Opus 5.5] What was not collected is kept as its Error, which ag reads as one.」
private void keepNotCollected(long now, ref SacredError failed) {
    import core.stdc.stdlib : free;
    import mycelia : keepAt, collectedPathInto;
    import refused : kept;
    __gshared char[512] path = void;
    auto p = collectedPathInto(homeHeld, path[]);
    auto text = kept(failed);
    if (p > 0) keepAt(path[0 .. p], now, text);
    free(text.ptr);
}

bool collects(const(char)[] home, long now) {
    import refused : ownError;
    import mycelia : collectedPathInto;
    import pushed : live;
    // 「[Fable 5.2] laye says each change as it happens while its watch is held.」
    if (live()) return true;
    // 「[Fable 5.2] One ask at a time: laye is asked again when it has answered the last.」
    if (collectsOut) return false;
    __gshared char[512] path = void;
    if (collectedPathInto(home, path[]) == 0) return true;
    auto url = collectsUrl();
    SacredError failed;
    // 「[Opus 5.5] A session the person did not let out is not asked for again every few」
    // 「[Opus 5.5] minutes; mycelia connect collects one.」
    if (sessionLen == 0 && takeRefused) {
        failed = ownError(url, "laye was not asked for what is collected",
            "no session of the person's is held; mycelia connect collects one");
    } else {
        collectsAt = now;
        if (askLaye(false, url, null, true, collectsGot[], 30, &collectsAnswered, null, failed)) {
            collectsOut = true;
            return true;
        }
        if (sessionLen == 0) takeRefused = true;
    }
    keepNotCollected(now, failed);
    return true;
}

private void collectsAnswered(ref const Http r, void*) {
    import mycelia : keepAt, collectedPathInto;
    collectsOut = false;
    int status;
    const(char)[] answered;
    SacredError failed;
    if (!laid(r, collectsUrl(), COLLECTED, collectsGot[], status, answered, failed)) {
        keepNotCollected(collectsAt, failed);
        return;
    }
    __gshared char[512] path = void;
    auto p = collectedPathInto(homeHeld, path[]);
    if (p > 0) keepAt(path[0 .. p], collectsAt, answered);
}

// What mycelia says of the session, beside the row: the moment, then the words.
void sessionSaid(const(char)[] words) {
    import mycelia : keepAt;
    import core.stdc.time : time;
    __gshared char[512] path = void;
    auto n = sessionSaidPathInto(homeHeld, path[]);
    if (n > 0) keepAt(path[0 .. n], cast(long) time(null), words);
}

// The browser came back to the door: the ticket is spent for the session,
// which is kept in the Keychain and held. What happened is said beside the
// row, for mycelia connect, and answered: the node's status on a line, then
// the words.
//
// 「[Fable 5.2] The ticket is spent in mycelia's loop (asks.d), and the one that handed the」
// 「[Fable 5.2] url over is answered when laye has. One ticket at a time.」
private __gshared int doorClient = -1;
private __gshared char[1024] doorAt = 0;
private __gshared size_t doorAtLen;
private __gshared char[8192] doorGot = void;
// 「[Opus 5.5] As large as an Error with the node's whole answer in it.」
private __gshared Reply doorSaid;

// 「[Fable 5.2] Where the ticket is spent, without the ticket: what is said of the door is」
// 「[Fable 5.2] written beside the row, and a ticket not yet spent buys the session.」
private const(char)[] doorNamed() {
    foreach (i, c; doorAt[0 .. doorAtLen]) if (c == '?') return doorAt[0 .. i];
    return doorAt[0 .. doorAtLen];
}

bool door(const(char)[] url, int client, ref Reply reply) {
    import probe : host, laye;
    if (doorClient >= 0) {
        reply.put("0\nthe door is spending the ticket that came before this one");
        return false;
    }
    doorSaid.reset();
    auto ticket = ticketOf(url);
    if (ticket.length == 0) {
        doorSaid.put("0\nthe browser came back to the door with no ticket: ");
        doorSaid.put(url);
        sessionSaid(doorSaid.slice());
        reply.put(doorSaid.slice());
        return false;
    }
    doorAtLen = laye() !is null ? resultUrlInto(laye(), ticket, doorAt[], true) : resultUrlInto(host(), ticket, doorAt[]);
    SacredError failed;
    if (!askLaye(false, doorAt[0 .. doorAtLen], null, false, doorGot[], 30, &doorAnswered, null, failed, doorNamed())) {
        import refused : kept;
        import core.stdc.stdlib : free;
        doorSaid.put("0\n");
        auto text = kept(failed);
        doorSaid.put(text);
        free(text.ptr);
        sessionSaid(doorSaid.slice());
        reply.put(doorSaid.slice());
        return false;
    }
    doorClient = client;
    return true;
}

private void doorAnswered(ref const Http r, void*) {
    import core.sys.posix.unistd : write, close;
    import json : jsonString;
    import mycelia : pressWasMade;
    doorSaid.reset();
    scope (exit) {
        sessionSaid(doorSaid.slice());
        write(doorClient, doorSaid.ptr(), doorSaid.len);
        close(doorClient);
        doorClient = -1;
        // 「[Fable 5.2] A session the door just collected is read with at once.」
        pressWasMade();
    }
    int status;
    const(char)[] body_;
    SacredError failed;
    char[16] statusAt = 0;
    if (!laid(r, doorNamed(), TICKET, doorGot[], status, body_, failed)) {
        // 「[Opus 5.5] What was not done is said as its Error, which mycelia connect reads as one.」
        import refused : kept;
        import core.stdc.stdlib : free;
        doorSaid.put(statusText(status, statusAt));
        doorSaid.put("\n");
        auto text = kept(failed);
        doorSaid.put(text);
        free(text.ptr);
        return;
    }
    auto held = jsonString(body_, "session");
    if (held is null || held.length == 0 || held.length > session.length) {
        doorSaid.put(statusText(status, statusAt));
        doorSaid.put("\nthe node did not hand over the session: ");
        doorSaid.put(body_);
        return;
    }
    auto st = touch_keep(cast(const(ubyte)*) held.ptr, cast(int) held.length);
    if (st != 0) {
        doorSaid.put("0\nthe session was not kept in the Keychain: OSStatus ");
        putStatus(doorSaid, st);
        doorSaid.put(" ");
        doorSaid.put(saidOf(st));
        return;
    }
    foreach (i, c; held) session[i] = c;
    sessionLen = held.length;
    takeRefused = false;
    doorSaid.put("200\nkept, signed in as ");
    auto name = jsonString(body_, "name");
    doorSaid.put(name !is null && name.length > 0 ? name : "nobody named");
    doorSaid.put(" (");
    doorSaid.put(jsonString(body_, "admitted_as"));
    doorSaid.put("); presses are made in this session");
}

// The socket of the mycelia that is running, connected; -1 when none answers.
int running(const(char)[] home) {
    import core.sys.posix.sys.socket : socket, connect, AF_UNIX, SOCK_STREAM, sockaddr;
    import core.sys.posix.sys.un : sockaddr_un;
    import core.sys.posix.unistd : close;
    sockaddr_un at;
    if (home.length == 0 || home.length + SOCKET.length + 2 > at.sun_path.length) return -1;
    size_t o = 0;
    foreach (c; home) at.sun_path[o++] = cast(byte) c;
    if (at.sun_path[o - 1] != '/') at.sun_path[o++] = '/';
    foreach (c; SOCKET) at.sun_path[o++] = cast(byte) c;
    at.sun_path[o] = 0;
    at.sun_family = AF_UNIX;
    auto fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    if (connect(fd, cast(sockaddr*) &at, cast(uint) sockaddr_un.sizeof) != 0) { close(fd); return -1; }
    return fd;
}

// The system started this Mycelia.app for a url while another mycelia runs:
// the url is that one's to collect.
int handOver(int fd) {
    import core.sys.posix.sys.socket : shutdown, SHUT_WR;
    import core.sys.posix.unistd : read, write, close;
    import core.stdc.stdio : fwrite, stderr;
    __gshared char[4096] url = void;
    auto n = door_url(url.ptr, url.length, 10.0);
    if (n <= 0) {
        close(fd);
        enum none = "mycelia: another mycelia is running, and no url came for its door\n";
        fwrite(none.ptr, 1, none.length, stderr);
        return 1;
    }
    write(fd, DOOR_PATH.ptr, DOOR_PATH.length);
    write(fd, "\n".ptr, 1);
    write(fd, url.ptr, n);
    shutdown(fd, SHUT_WR);
    __gshared char[4096] answer = void;
    size_t got = 0;
    while (got < answer.length) {
        auto r = read(fd, &answer[got], answer.length - got);
        if (r <= 0) break;
        got += r;
    }
    close(fd);
    fwrite(answer.ptr, 1, got, stderr);
    fwrite("\n".ptr, 1, 1, stderr);
    return 0;
}

// The person is sent home for the passkey, in the browser; the node sends the
// browser back to the door, and the mycelia that is running collects the
// session. This waits for what it says of it.
int connectMain(const(char)[] home) {
    import mycelia : keptOf;
    import core.stdc.stdio : fwrite, fflush, stdout, fopen, fread, fclose;
    import core.stdc.time : time;
    import core.sys.posix.unistd : close, sleep;
    import core.sys.posix.spawn : posix_spawn;
    import core.sys.posix.sys.wait : waitpid;
    void say(const(char)[] s) { fwrite(s.ptr, 1, s.length, stdout); fflush(stdout); }

    auto fd = running(home);
    if (fd < 0) { say("mycelia connect: no mycelia is running, so nobody is at the door to collect the session\n"); return 1; }

    // 「[Opus 5.5] The door is the running mycelia's, asked of it: the one that collects」
    // 「[Opus 5.5] the session says where the person signs in.」
    import core.sys.posix.unistd : read, write;
    import mycelia : HOME_PATH;
    enum asking = "POST " ~ HOME_PATH ~ " HTTP/1.1\r\nContent-Length: 0\r\n\r\n";
    write(fd, asking.ptr, asking.length);
    __gshared char[8192] got = void;
    size_t g = 0;
    while (g < got.length) {
        auto n = read(fd, &got[g], got.length - g);
        if (n <= 0) break;
        g += n;
    }
    close(fd);
    size_t at = 0;
    while (at + 4 <= g && got[at .. at + 4] != "\r\n\r\n") at++;
    auto answered = at + 4 <= g ? got[at + 4 .. g] : got[0 .. 0];
    size_t doorNl = 0;
    while (doorNl < answered.length && answered[doorNl] != '\n') doorNl++;
    if (doorNl >= answered.length || answered[0 .. doorNl] != "200") {
        import refused : here;
        auto e = here.receive("mycelia's door", doorNl < answered.length ? answered[doorNl + 1 .. $] : answered);
        say("mycelia connect: the running mycelia did not say where its door is: ");
        say(e.title);
        if (e.why.length) { say(": "); say(e.why); }
        say("\n");
        e.release();
        return 1;
    }
    __gshared char[512] url = 0;
    auto door = answered[doorNl + 1 .. $];
    if (door.length + 1 > url.length) { say("mycelia connect: the running mycelia's door is longer than an address\n"); return 1; }
    foreach (i, c; door) url[i] = c;
    url[door.length] = 0;
    auto u = door.length;
    auto since = cast(long) time(null);
    const(char)*[3] argv = ["/usr/bin/open\0".ptr, &url[0], null];
    int pid;
    if (posix_spawn(&pid, argv[0], null, null, cast(char**) argv.ptr, null) != 0) {
        say("mycelia connect: the browser could not be opened at "); say(url[0 .. u]); say("\n");
        return 1;
    }
    int status;
    waitpid(pid, &status, 0);
    say("The passkey is asked for in the browser, at "); say(url[0 .. u]);
    say("\nmycelia collects the session the node sends back.\n");

    __gshared char[512] path = void;
    sessionSaidPathInto(home, path[]);
    // The node keeps a journey home for ten minutes (QNTX homewardTTL).
    foreach (_; 0 .. 600) {
        sleep(1);
        auto f = fopen(&path[0], "rb");
        if (f is null) continue;
        // 「[Opus 5.5] As large as what the door keeps: an Error with the node's whole answer.」
        __gshared char[256 * 1024] buf = void;
        auto n = fread(&buf[0], 1, buf.length, f);
        fclose(f);
        auto kept = keptOf(buf[0 .. n]);
        if (kept.at < since) continue;
        // The node's status on a line, then what happened.
        auto words = kept.line;
        size_t nl = 0;
        while (nl < words.length && words[nl] != '\n') nl++;
        auto ok = words[0 .. nl] == "200";
        auto rest = nl < words.length ? words[nl + 1 .. $] : words;
        say(ok ? "mycelia connect: " : "mycelia connect: not connected: ");
        if (ok) say(rest);
        else {
            // 「[Opus 5.5] What the door kept is its Error: said here by its title and why,」
            // 「[Opus 5.5] and what laye answered in its place when that was no Error.」
            import refused : here;
            auto e = here.receive("mycelia's door", rest);
            say(e.title);
            if (e.why.length) { say(": "); say(e.why); }
            if (e.raw.length) { say("\n  laye answered: "); say(e.raw); }
            e.release();
        }
        say("\n");
        return ok ? 0 : 1;
    }
    say("mycelia connect: nothing came back to the door within ten minutes, which is as long as the node keeps the journey\n");
    return 1;
}

// "like, mycelia woul define itself in pbt right?"
// 「[Fable 5.2] Whether the machine's pbt says this machine serves mycelia, said and nothing done with it.」
int servesMain() {
    import core.stdc.stdio : printf, fprintf, stderr;
    import serves : Followed, followedIn, ORIGIN, pbtFolder;
    auto dir = pbtFolder();
    if (dir is null) {
        fprintf(stderr, "mycelia serves: there is no HOME, so the machine's pbt is not found; MYCELIA_PBT names it\n");
        return 1;
    }
    Followed f;
    SacredError why;
    scope (exit) why.release();
    if (!followedIn(dir, f, why)) {
        fprintf(stderr, "mycelia serves: %.*s: %.*s%s%.*s\n", cast(int) why.title.length, why.title.ptr,
            cast(int) why.why.length, why.why.ptr, why.raw.length ? ": ".ptr : "".ptr,
            cast(int) why.raw.length, why.raw.ptr);
        return 1;
    }
    if (!f.found) {
        fprintf(stderr, "mycelia serves: no project in %s names %.*s\n", dir, cast(int) ORIGIN.length, ORIGIN.ptr);
        return 1;
    }
    if (!f.serves) {
        fprintf(stderr, "mycelia serves: the project %.*s in %s has no serve block\n",
            cast(int) ORIGIN.length, ORIGIN.ptr, dir);
        return 1;
    }
    printf("%.*s is served on this machine\n", cast(int) ORIGIN.length, ORIGIN.ptr);
    return 0;
}

// "what does it mean for anything to run on this machine"
// 「[Fable 5.2] What runs on this machine, asked of the mycelia that runs for this user, and said.」
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
// 「[Fable 5.2] With a pull request's number, or main: asked of the mycelia that runs, to run that.」
int runsMain(const(char)[] home, const(char)[] pull = null) {
    import core.stdc.stdio : fputs, fwrite, stderr, stdout;
    import core.sys.posix.sys.socket : shutdown, SHUT_WR;
    import core.sys.posix.unistd : close, read, write;
    import mycelia : PULL_PATH, RUNS_PATH;
    auto fd = running(home);
    if (fd < 0) {
        fputs("mycelia: no mycelia runs for this user on this machine\n", stderr);
        return 1;
    }
    if (pull.length) {
        enum path = PULL_PATH ~ "\n";
        write(fd, path.ptr, path.length);
        write(fd, pull.ptr, pull.length);
    } else {
        enum asked = RUNS_PATH ~ "\n";
        write(fd, asked.ptr, asked.length);
    }
    shutdown(fd, SHUT_WR);
    char[16 * 1024] answer = void;
    size_t n = 0;
    while (n < answer.length) {
        auto got = read(fd, &answer[n], answer.length - n);
        if (got <= 0) break;
        n += got;
    }
    close(fd);
    enum ok = "200\n";
    if (n >= ok.length && answer[0 .. ok.length] == ok) {
        fwrite(&answer[ok.length], 1, n - ok.length, stdout);
        return 0;
    }
    size_t at = 0;
    while (at < n && answer[at] != '\n') at++;
    fputs("mycelia: the mycelia that runs did not do that: ", stderr);
    if (at < n) fwrite(&answer[at + 1], 1, n - at - 1, stderr);
    fputs("\n", stderr);
    return 1;
}

// "Sealed in a public release"
// 「[Opus 5.5] This machine's public key, as hex: the one a private project's trees are sealed for」
// 「[Opus 5.5] (seal.d). Made once where mycelia keeps it.」
int sealKeyMain() {
    import seal : hexOf, Keys, machineKeys;
    import std.stdio : stderr, writeln;
    Keys keys;
    auto why = machineKeys(keys);
    if (why !is null) {
        stderr.writeln("mycelia seal-key: ", why);
        return 1;
    }
    writeln(hexOf(keys.public_[]));
    return 0;
}

// 「[Opus 5.5] A tree sealed for every machine's key the file keys names, one a line; what a」
// 「[Opus 5.5] private project's release does with its trees before they stand where anyone reads.」
int sealMain(int argc, char** argv) {
    import seal : PUBLIC, sealFor, unhex;
    import std.file : readText;
    import std.stdio : stderr, writeln;
    import std.string : fromStringz, lineSplitter, strip;
    if (argc != 5) {
        stderr.writeln("usage: mycelia seal <keys> <tree> <sealed>");
        return 2;
    }
    ubyte[PUBLIC][] machines;
    try {
        foreach (line; readText(argv[2].fromStringz).lineSplitter) {
            auto k = line.strip;
            if (k.length == 0 || k[0] == '#') continue;
            ubyte[PUBLIC] one;
            if (!unhex(k, one)) {
                stderr.writeln("mycelia seal: ", argv[2].fromStringz, " names a key that is not 64 hex digits: ", k);
                return 1;
            }
            machines ~= one;
        }
    } catch (Exception e) {
        stderr.writeln("mycelia seal: ", e.msg);
        return 1;
    }
    auto why = sealFor(machines, argv[3].fromStringz.idup, argv[4].fromStringz.idup);
    if (why !is null) {
        stderr.writeln("mycelia seal: ", why);
        return 1;
    }
    writeln("mycelia seal: ", argv[4].fromStringz, " is sealed for ", machines.length, " machines");
    return 0;
}

extern (C) int main(int argc, char** argv) {
    import core.stdc.stdlib : getenv;
    import core.stdc.stdio : fputs, stderr;

    // "its not even like it needs to be -betterC"
    // 「[Fable 5.2] D's runtime is started here and ended as main leaves, so what mycelia is」
    // 「[Fable 5.2] written in from now on may be all of D.」
    import core.runtime : rt_init, rt_term;
    if (!rt_init()) {
        fputs("mycelia: D's runtime did not start\n", stderr);
        return 1;
    }
    scope (exit) rt_term();

    const(char)[] verb;
    if (argc >= 2 && argv[1] !is null) {
        size_t al = 0;
        while (argv[1][al] != 0) al++;
        verb = argv[1][0 .. al];
    }
    auto h = getenv("HOME\0".ptr);
    size_t hl = 0;
    if (h !is null) while (h[hl] != 0) hl++;
    homeHeld = h[0 .. hl];
    final switch (verbOf(verb)) {
        case Verb.connect:
            return connectMain(h[0 .. hl]);
        case Verb.serves:
            return servesMain();
        case Verb.released: {
            import core.stdc.stdio : printf;
            import released : RELEASED, BUILT;
            printf("mycelia %.*s (%.*s)\n", cast(int) RELEASED.length, RELEASED.ptr, cast(int) BUILT.length, BUILT.ptr);
            return 0;
        }
        case Verb.runs:
            return runsMain(h[0 .. hl]);
        case Verb.behind: {
            // 「[Fable 5.2] What mycelia keeps of how far behind sky is, as ground said it (sky.d).」
            import core.stdc.stdio : fprintf, printf, stderr;
            import core.stdc.time : time;
            import mycelia : keptOf;
            import sky : keptPathOf, wordOf;
            import std.file : exists, readText;
            auto path = keptPathOf(h[0 .. hl]);
            string text;
            try {
                if (path.exists) text = readText(path);
            } catch (Exception e) {
                fprintf(stderr, "mycelia behind: %.*s would not read: %.*s\n",
                    cast(int) path.length, path.ptr, cast(int) e.msg.length, e.msg.ptr);
                return 1;
            }
            auto kept = keptOf(text);
            auto word = wordOf(kept.at, kept.line, cast(long) time(null));
            if (word.status != 0) {
                fprintf(stderr, "mycelia behind: %.*s\n", cast(int) word.says.length, word.says.ptr);
                return word.status;
            }
            printf("%.*s\n", cast(int) word.says.length, word.says.ptr);
            return 0;
        }
        case Verb.activity: {
            // 「[Fable 5.2] What the mycelia in the loop asks the person on the phone, and ends (activity.d).」
            import activity : activityMain;
            string[] words;
            foreach (i; 2 .. argc) {
                if (argv[i] is null) break;
                size_t wl = 0;
                while (argv[i][wl] != 0) wl++;
                words ~= argv[i][0 .. wl].idup;
            }
            return activityMain(words, h[0 .. hl]);
        }
        case Verb.carry: {
            // 「[Fable 5.2] What waits in a ground that reaches no node is carried to one, signed by mycelia's key (carries.d).」
            import carries : carryMain;
            string[] words;
            foreach (i; 2 .. argc) {
                if (argv[i] is null) break;
                size_t wl = 0;
                while (argv[i][wl] != 0) wl++;
                words ~= argv[i][0 .. wl].idup;
            }
            return carryMain(words);
        }
        case Verb.incident: {
            // 「[Fable 5.2] An incident's note is brought to the node that keeps the vault, signed by mycelia's key (incident.d).」
            import incident : incidentMain;
            string[] words;
            foreach (i; 2 .. argc) {
                if (argv[i] is null) break;
                size_t wl = 0;
                while (argv[i][wl] != 0) wl++;
                words ~= argv[i][0 .. wl].idup;
            }
            return incidentMain(words, h[0 .. hl]);
        }
        case Verb.room: {
            // 「[Fable 5.2] A service after it is the service the work is for: mycelia room K.」
            import room : roomMain;
            const(char)[] forService;
            if (argc >= 3 && argv[2] !is null) {
                size_t fl = 0;
                while (argv[2][fl] != 0) fl++;
                forService = argv[2][0 .. fl];
            }
            return roomMain(forService);
        }
        case Verb.sealKey:
            return sealKeyMain();
        case Verb.seal:
            return sealMain(argc, argv);
        case Verb.pull: {
            const(char)[] which;
            if (argc >= 3 && argv[2] !is null) {
                size_t wl = 0;
                while (argv[2][wl] != 0) wl++;
                which = argv[2][0 .. wl];
            }
            if (which.length == 0) {
                fputs(USAGE.ptr, stderr);
                return 2;
            }
            // 「[Fable 5.2] A project after it is the project asked for: mycelia pull 7 o/other.」
            if (argc >= 4 && argv[3] !is null) {
                size_t pl = 0;
                while (argv[3][pl] != 0) pl++;
                which = (which ~ " " ~ argv[3][0 .. pl]).idup;
            }
            return runsMain(h[0 .. hl], which);
        }
        case Verb.unknown:
            fputs(USAGE.ptr, stderr);
            return 2;
        case Verb.ask:
            // One mycelia asks the node. Another started while it runs is the
            // system opening the door's url, and hands it over.
            auto fd = running(h[0 .. hl]);
            if (fd >= 0) return handOver(fd);
            {
                import puts : startedWith;
                startedWith(argv);
            }
            // "say it wants to request a grant, like k does"
            // "why would i not be able to see q grant requests here on the ag on this machine from q?"
            // 「[Fable 5.2] mycelia asks the node as a key of its own (signed.d), and only read one:」
            // 「[Fable 5.2] on q, which keeps none (2026-12-03), it would have asked nothing. Where」
            // 「[Fable 5.2] the machine keeps no key, one is made here, once. The node holds nothing」
            // 「[Fable 5.2] for a key just made, and that is what the person is asked to admit.」
            // 「[Fable 5.2] A key that is kept is never written over.」
            {
                import said : said;
                import signed : keyFile, keptKey, putDID, Key;
                static import dq.sign;
                import sacred_error : SacredError;
                SacredError none;
                scope (exit) none.release();
                if (!keptKey(keyFile(), none).held) {
                    Key made;
                    SacredError why;
                    scope (exit) why.release();
                    made.held = dq.sign.keepKey(keyFile(), made.key, why);
                    zbuf.ZBuf did;
                    did.reset();
                    if (made.held) {
                        putDID(did, made.public_());
                        said("mycelia: this machine kept no key, so one was made at ~/.qntx/key: %.*s\n",
                            cast(int) did.len, did.ptr());
                    } else {
                        zbuf.ZBuf told;
                        told.reset();
                        import signed : putError;
                        putError(told, why);
                        said("mycelia: this machine keeps no key mycelia can sign with, and none could be made at ~/.qntx/key: %.*s\n",
                            cast(int) told.len, told.ptr());
                    }
                }
            }
            // The seed kept before presses were made in the session goes,
            // said in mycelia's log when it went or could not.
            auto st = touch_forget_seed();
            if (st != -25300) {
                import said : said;
                said("mycelia: the person's old seed was %s: OSStatus %d %.*s\n",
                    st == 0 ? "removed from the Keychain".ptr : "not removed from the Keychain".ptr,
                    st, cast(int) saidOf(st).length, saidOf(st).ptr);
            }
            {
                import probe : laye;
                import mycelia : collectedPathInto;
                import pushed : watchAt;
                __gshared char[512] collected = void;
                auto cp = collectedPathInto(h[0 .. hl], collected[]);
                if (laye() !is null && cp > 0 && !watchAt(laye(), collected[0 .. cp], &heldSession))
                {
                    import said : said;
                    said("mycelia: the watch at laye did not start; what is collected is asked for every five minutes\n");
                }
            }
            {
                // "From then on Mycelia lets every real Claude session in, without asking."
                import mycelia : claudeCalled, fingerPut;
                import said : said;
                claudeCalled = &caller_is_claude;
                char[1024] kept = 0;
                char[64] boot = 0;
                int n = 0;
                auto took = touch_take_finger(kept.ptr, kept.length, &n);
                auto now = this_boot(boot.ptr, boot.length);
                fingerPut = took == 0 && now > 0 && kept[0 .. n] == boot[0 .. now];
                said("mycelia: a finger was %s since this Mac started: OSStatus %d %.*s\n",
                    fingerPut ? "put on".ptr : "not put on".ptr, took, cast(int) saidOf(took).length, saidOf(took).ptr);
            }
            {
                import mycelia : pullsAsked, alsoTurn;
                pullsAsked = &pullsStart;
                import mycelia : linesAsked;
                linesAsked = &linesStart;
                alsoTurn = &pairTurn;
            }
            return myceliaMain(h[0 .. hl], &press, &door, &pair, &collects);
    }
}

enum USAGE = `usage: mycelia           ask the node, pass after pass
       mycelia connect   sign in at the node with your passkey; the session is kept behind Touch ID
       mycelia version   which release this is
       mycelia runs      what runs on this machine as mycelia put it: the project, its commit, since when, from where
       mycelia behind    how far behind sky is, as this machine's mycelia keeps what ground said
       mycelia activity ask <word> <what it displays> <yes or no question>  ask the person on the phone as this machine (MYCELIA_RNS, MYCELIA_PHONE, MYCELIA_NODE); mycelia activity end ends what still waits
       mycelia incident <node> <command>  bring the incident's note <command> hands out to the node that keeps the vault, signed by this machine's key; the node's answer goes back to <command>
       mycelia pull <n>  run pull request <n> of mycelia on this machine, its head, while it is open; mycelia pull main follows main again
       mycelia pull <n> <owner/project>  the same for another project this machine serves
       mycelia room [service]  wait until this machine's mycelia says it has room for heavy work, saying what holds it; work for a service is not held by that service
       mycelia seal-key  this machine's public key, which a private project seals its trees for
       mycelia seal <keys> <tree> <sealed>  the tree sealed for each machine's key in the file keys, one a line
       mycelia serves    whether the machine's pbt says this machine serves mycelia (MYCELIA_PBT, else ground's ~/.local/share/ground/sand/local)
` ~ "\0";
