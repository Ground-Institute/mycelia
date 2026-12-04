module bin.mycelia;

// "so, why would the part that asks the node, not be able to be its own tiny binary"
import mycelia : myceliaMain, verbOf, Verb, SOCKET, DOOR_PATH, homeUrlInto, ticketOf, resultUrlInto,
    sessionSaidPathInto, layePressUrlInto;
static import zbuf;
import refused : Reply;
import sacred_error : SacredError;
import http : Http;

// The Keychain, behind Touch ID (touch.c).
extern (C) int touch_keep(const(ubyte)* held, int n);
extern (C) int touch_take(ubyte* out_, int cap, const(char)* prompt, int* n);
extern (C) void touch_said(int st, char* out_, int cap);
extern (C) int touch_forget_seed();
extern (C) int touch_keep_paired(const(ubyte)* held, int n);
extern (C) int touch_take_paired(ubyte* out_, int cap, int* n);
// The url the system opened Mycelia.app with (door.m).
extern (C) int door_url(char* out_, int cap, double seconds);
// The person's own confirmation, by Touch ID or the Mac's password (door.m).
extern (C) int touch_ask(const(char)* reason, char* why, int cap);
extern (C) void arc4random_buf(void* buf, size_t n);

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
        import core.stdc.stdio : fprintf, stderr;
        fprintf(stderr, "mycelia: the session was not kept again to be read without a touch: OSStatus %d %.*s\n",
            kept, cast(int) saidOf(kept).length, saidOf(kept).ptr);
    }
    return true;
}

// "why isnt it one?"
// 「[Opus 5.5] What mycelia was doing when it asked laye, said in the hop of laye's refusal.」
enum COLLECTED = "collected for the person from";
enum TICKET = "spent the door's ticket at";

// 「[Opus 5.5] The one way mycelia asks laye: as the person, in the session the door kept,」
// 「[Opus 5.5] or, for the door's ticket, as nobody. True with laye's status and answer when」
// 「[Opus 5.5] laye did it; false with the Error of why not, laye's or mycelia's own」
// 「[Opus 5.5] (refused.d), and the status to answer with: laye's, or 0 when laye was not」
// 「[Opus 5.5] asked or did not answer.」
bool atLaye(bool post, const(char)[] url, const(char)[] body_, bool asThePerson, const(char)[] doing,
            char[] dest, out int status, out const(char)[] answered, out SacredError failed) {
    import http : Http, httpGet, httpPostInto;
    import refused : fromLaye, ownError;
    __gshared zbuf.ZBuf why;
    why.reset();
    if (asThePerson && !takeSession(why)) {
        failed = ownError(url, "the person's session was not taken out of the Keychain", why.slice());
        return false;
    }
    const(char)[] token = asThePerson ? session[0 .. sessionLen] : null;
    Http r = post ? httpPostInto(url, body_, token, dest, 60) : httpGet(url, token, dest, 30);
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

// 「[Opus 5.5] What laye answered is answered: laye's answer when it did it, else an Error,」
// 「[Opus 5.5] laye's or mycelia's (refused.d).」
int press(const(char)[] path, const(char)[] body_, ref Reply reply) {
    import probe : host, laye;
    import refused : answer;
    __gshared zbuf.ZBuf url;
    url.reset();
    // "ag's presses go to laye, through a laye door for mycelia."
    if (laye() !is null) {
        __gshared char[512] at = void;
        url.put(at[0 .. layePressUrlInto(laye(), path, at[])]);
    } else {
        url.put(host());
        url.put(path);
    }
    __gshared char[65536] got = void;
    __gshared zbuf.ZBuf doing;
    doing.reset();
    doing.put("carried ");
    doing.put(path);
    doing.put(" to");
    int status;
    const(char)[] answered;
    SacredError failed;
    char[16] st = 0;
    if (atLaye(true, url.slice(), body_, true, doing.slice(), got[], status, answered, failed)) {
        reply.put(statusText(status, st));
        reply.put("\n");
        reply.put(answered);
        return 0;
    }
    answer(reply, statusText(status, st), failed);
    return 1;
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
    import core.stdc.stdio : fprintf, stderr, fopen, fwrite, fclose, rename;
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

    auto said = reply.slice();
    size_t nl = 0;
    while (nl < said.length && said[nl] != '\n') nl++;
    // 「[Opus 5.5] Each ask said in mycelia's log: the session, what is answered first, how long」
    // 「[Opus 5.5] it took, and whether ag had the kept answer while k was asked.」
    fprintf(stderr, "mycelia pulls %.*s: answered %.*s in %ld ms%s\n", cast(int) session.length, session.ptr,
        cast(int) nl, said.ptr, cast(long)(nowMs() - o.fromMs), o.client < 0 ? " (ag had the kept answer)".ptr : "".ptr);
    if (said.length > 4 && said[0 .. 4] == "200\n") {
        char[512] keptAt = 0, writing = 0;
        keptAtInto(session, keptAt, writing);
        auto f = fopen(writing.ptr, "wb");
        if (f !is null) {
            auto put = fwrite(said.ptr, 1, said.length, f);
            fclose(f);
            if (put == said.length) rename(writing.ptr, keptAt.ptr);
        }
    }
    if (o.client >= 0) say(o.client, said);
    free(o.got);
    *o = PullsOut.init;
}

__gshared const(char)[] homeHeld;

// ag asks to press for the person: the person confirms it here, once, with
// a finger, and ag is given a secret it keeps in memory alone (mycelia.d
// keepSecret). What asks and is not confirmed is given nothing.
int pair(ref Reply reply) {
    import mycelia : keepSecret;
    import refused : refusedHere;
    char[256] why = 0;
    auto st = touch_ask("let ag in Claude Code press for you, until mycelia restarts\0".ptr, why.ptr, why.length);
    if (st != 0) {
        size_t w = 0;
        while (why[w] != 0) w++;
        refusedHere(reply, "/pair", "the person did not confirm pairing ag", why[0 .. w]);
        return 1;
    }
    ubyte[32] raw;
    arc4random_buf(raw.ptr, raw.length);
    char[64] secret;
    enum hex = "0123456789abcdef";
    foreach (i, b; raw) { secret[i * 2] = hex[b >> 4]; secret[i * 2 + 1] = hex[b & 15]; }
    keepSecret(secret[]);
    {
        import mycelia : pairedBytes, pairedCount;
        import core.stdc.stdio : fprintf, stderr;
        auto kept = touch_keep_paired(cast(const(ubyte)*) pairedBytes().ptr, cast(int) pairedBytes().length);
        fprintf(stderr, "mycelia: ag was paired with the person's finger; %d paired, kept in the Keychain: OSStatus %d %.*s\n",
            cast(int) pairedCount, kept, cast(int) saidOf(kept).length, saidOf(kept).ptr);
    }
    reply.put("200\n");
    reply.put(secret[]);
    return 0;
}

// "mycelia reads laye's collections, so ag shows them in the session."
// What is collected, asked of laye in the person's session and kept where ag
// reads it. The session is taken out of the Keychain once a run; refused, it
// is asked for again by a press or by mycelia connect, not every pass.
__gshared bool takeRefused;

// The session the watch at laye asks with (pushed.d): none until a press, a
// pass or mycelia connect has taken it out.
const(char)[] heldSession() { return session[0 .. sessionLen]; }

void collects(const(char)[] home, long now) {
    import probe : laye, BODY_BYTES;
    import refused : kept, ownError;
    import core.stdc.stdlib : free;
    import mycelia : keepAt, collectedPathInto, LAYE_COLLECTED;
    import pushed : live;
    // laye says each change as it happens while its watch is held.
    if (live()) return;
    __gshared char[512] path = void;
    auto p = collectedPathInto(home, path[]);
    if (p == 0) return;
    __gshared zbuf.ZBuf url;
    url.reset();
    url.put(laye());
    url.put(LAYE_COLLECTED);
    SacredError failed;
    // 「[Opus 5.5] A session the person did not let out is not asked for again every few」
    // 「[Opus 5.5] minutes; mycelia connect collects one.」
    if (sessionLen == 0 && takeRefused) {
        failed = ownError(url.slice(), "laye was not asked for what is collected",
            "no session of the person's is held; mycelia connect collects one");
    } else {
        __gshared char[BODY_BYTES] got = void;
        int status;
        const(char)[] answered;
        if (atLaye(false, url.slice(), null, true, COLLECTED, got[], status, answered, failed)) {
            keepAt(path[0 .. p], now, answered);
            return;
        }
        if (sessionLen == 0) takeRefused = true;
    }
    // 「[Opus 5.5] What was not collected is kept as its Error, which ag reads as one.」
    auto text = kept(failed);
    keepAt(path[0 .. p], now, text);
    free(text.ptr);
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
int door(const(char)[] url, ref Reply reply) {
    import probe : host, laye;
    import json : jsonString;
    // 「[Opus 5.5] As large as an Error with the node's whole answer in it.」
    __gshared Reply said;
    said.reset();
    scope (exit) {
        sessionSaid(said.slice());
        reply.put(said.slice());
    }
    auto ticket = ticketOf(url);
    if (ticket.length == 0) {
        said.put("0\nthe browser came back to the door with no ticket: ");
        said.put(url);
        return 1;
    }
    __gshared char[1024] at = void;
    auto u = laye() !is null ? resultUrlInto(laye(), ticket, at[], true) : resultUrlInto(host(), ticket, at[]);
    __gshared char[8192] got = void;
    int status;
    const(char)[] body_;
    SacredError failed;
    char[16] statusAt = 0;
    if (!atLaye(false, at[0 .. u], null, false, TICKET, got[], status, body_, failed)) {
        // 「[Opus 5.5] What was not done is said as its Error, which mycelia connect reads as one.」
        import refused : kept;
        import core.stdc.stdlib : free;
        said.put(statusText(status, statusAt));
        said.put("\n");
        auto text = kept(failed);
        said.put(text);
        free(text.ptr);
        return 1;
    }
    auto held = jsonString(body_, "session");
    if (held is null || held.length == 0 || held.length > session.length) {
        said.put(statusText(status, statusAt));
        said.put("\nthe node did not hand over the session: ");
        said.put(body_);
        return 1;
    }
    auto st = touch_keep(cast(const(ubyte)*) held.ptr, cast(int) held.length);
    if (st != 0) {
        said.put("0\nthe session was not kept in the Keychain: OSStatus ");
        putStatus(said, st);
        said.put(" ");
        said.put(saidOf(st));
        return 1;
    }
    foreach (i, c; held) session[i] = c;
    sessionLen = held.length;
    takeRefused = false;
    said.put("200\nkept, signed in as ");
    auto name = jsonString(body_, "name");
    said.put(name !is null && name.length > 0 ? name : "nobody named");
    said.put(" (");
    said.put(jsonString(body_, "admitted_as"));
    said.put("); presses are made in this session");
    return 0;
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

// "mycelia defining itself in pbt"
// 「[Opus 5.5] What the machine's pbt says mycelia follows, said and nothing done with it.」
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
        fprintf(stderr, "mycelia serves: the project %.*s in %s says nothing it follows\n",
            cast(int) ORIGIN.length, ORIGIN.ptr, dir);
        return 1;
    }
    printf("%.*s follows %.*s\n", cast(int) ORIGIN.length, ORIGIN.ptr, cast(int) f.follows.length, f.follows.ptr);
    return 0;
}

extern (C) int main(int argc, char** argv) {
    import core.stdc.stdlib : getenv;
    import core.stdc.stdio : fputs, stderr;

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
        case Verb.unknown:
            fputs(USAGE.ptr, stderr);
            return 2;
        case Verb.ask:
            // One mycelia asks the node. Another started while it runs is the
            // system opening the door's url, and hands it over.
            auto fd = running(h[0 .. hl]);
            if (fd >= 0) return handOver(fd);
            // The seed kept before presses were made in the session goes,
            // said in mycelia's log when it went or could not.
            auto st = touch_forget_seed();
            if (st != -25300) {
                import core.stdc.stdio : fprintf;
                fprintf(stderr, "mycelia: the person's old seed was %s: OSStatus %d %.*s\n",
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
                    fputs("mycelia: the watch at laye did not start; what is collected is asked for every five minutes\n", stderr);
            }
            {
                // What ag was paired with before this mycelia started, held again.
                import mycelia : restoreSecrets, pairedCount;
                import core.stdc.stdio : fprintf;
                __gshared ubyte[64 * 16] kept = void;
                int n = 0;
                auto took = touch_take_paired(kept.ptr, cast(int) kept.length, &n);
                if (took == 0) restoreSecrets((cast(const(char)*) kept.ptr)[0 .. n]);
                fprintf(stderr, "mycelia: %d pairings held again from the Keychain: OSStatus %d %.*s\n",
                    cast(int) pairedCount, took, cast(int) saidOf(took).length, saidOf(took).ptr);
            }
            {
                import mycelia : pullsAsked;
                pullsAsked = &pullsStart;
            }
            return myceliaMain(h[0 .. hl], &press, &door, &pair, &collects);
    }
}

enum USAGE = `usage: mycelia           ask the node, pass after pass
       mycelia connect   sign in at the node with your passkey; the session is kept behind Touch ID
       mycelia serves    what the machine's pbt says mycelia follows (MYCELIA_PBT, else ground's ~/.local/share/ground/sand/local)
` ~ "\0";
