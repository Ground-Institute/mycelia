module refused;

// "maybe make mycelia use like sacred error"
// "or both"
// "why isnt it one?"
// "make it so the system cannot lie"
//
// 「[Opus 5.5] When something mycelia was asked to do was not done, what it says is an」
// 「[Opus 5.5] Error, and only one of two: laye's, received as laye made it, or, where」
// 「[Opus 5.5] laye answered with no Error, mycelia's finding with laye's answer whole as」
// 「[Opus 5.5] its raw, passed on with what mycelia was doing; or mycelia's own, made where」
// 「[Opus 5.5] it broke here. A press answers ag with it, and a collect keeps it for ag:」
// 「[Opus 5.5] the same Error either way. ag reads it whole, so a 401 that is laye's is not」
// 「[Opus 5.5] mycelia's not holding ag's secret, which once paired ag again with a finger」
// 「[Opus 5.5] 47 times in a row (2026-11-28, 21:56).」

import sacred_error : Code, Origin, SacredError, Severity, What;
import zbuf : ZBufOf;

// 「[Opus 5.5] mycelia, as the layer that makes and passes Errors.」
__gshared Origin here = Origin("mycelia", &clock);

// 「[Opus 5.5] A secret mycelia does not hold: the one code ag pairs again on.」
enum NOT_PAIRED = Code("mycelia", "not-paired");

// "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
// 「[Opus 5.5] The person's session is over: the code ag draws loudest, with what to run.」
enum SESSION_OVER = Code("mycelia", "session-over");

// 「[Opus 5.5] What collects the person a new session, said in the Error as it is run.」
enum CONNECT = "mycelia connect";

// 「[Opus 5.5] What mycelia was to ask as the person was not asked: the session it holds」
// 「[Opus 5.5] lasted until `ends` (lasts.d), and laye takes it no longer.」
SacredError sessionOver(const(char)[] where, long ends) {
    import core.stdc.stdio : snprintf;
    import core.stdc.time : strftime, time_t, tm;
    import core.sys.posix.time : gmtime_r;
    char[32] at = 0;
    time_t t = cast(time_t) ends;
    tm g;
    size_t a = gmtime_r(&t, &g) is null ? 0 : strftime(at.ptr, at.length, "%Y-%m-%dT%H:%M:%SZ", &g);
    char[256] why = 0;
    auto n = snprintf(why.ptr, why.length, "it lasted until %.*s; run %.*s to sign in again",
        cast(int) a, at.ptr, cast(int) CONNECT.length, CONNECT.ptr);
    if (n < 0) n = 0;
    if (n >= why.length) n = cast(int) why.length - 1;
    return ownError(where, "the session mycelia holds for you is over", why[0 .. n], SESSION_OVER);
}

// 「[Opus 5.5] What mycelia answers ag: its status, a newline, then what was answered. It」
// 「[Opus 5.5] holds an Error with laye's whole answer in it (bin/mycelia.d keeps 64 KiB of one).」
alias Reply = ZBufOf!(256 * 1024);

// 「[Opus 5.5] The time an Error is made, as sacred-error says one: UTC, to the second.」
size_t clock(char[] into) @nogc nothrow {
    import core.stdc.time : time, strftime, time_t, tm;
    import core.sys.posix.time : gmtime_r;
    time_t now = time(null);
    tm t;
    if (into.length == 0 || gmtime_r(&now, &t) is null) return 0;
    return strftime(into.ptr, into.length, "%Y-%m-%dT%H:%M:%SZ", &t);
}

// 「[Opus 5.5] mycelia's own Error, where it broke here: where, what was not done, and why.」
SacredError ownError(const(char)[] where, const(char)[] title, const(char)[] why, Code code = Code.init) {
    What what;
    what.severity = Severity.error;
    what.context.surface = where;
    what.title = title;
    what.why = why;
    what.code = code;
    return here.make(what);
}

// 「[Opus 5.5] What laye answered when it did not do it: laye's Error, or mycelia's finding」
// 「[Opus 5.5] with laye's answer whole, passed on with what mycelia was doing, one of」
// 「[Opus 5.5] bin/mycelia.d's CARRIED and COLLECTED.」
SacredError fromLaye(const(char)[] doing, int status, const(char)[] answered) {
    return fromPeer("laye", doing, status, answered);
}

// 「[Opus 5.5] The same, of any layer mycelia asked: laye, Provenance.」
SacredError fromPeer(const(char)[] peer, const(char)[] doing, int status, const(char)[] answered) {
    import core.stdc.stdio : snprintf;
    import sacred_error : pass;
    char[512] hop = 0;
    auto n = snprintf(hop.ptr, hop.length, "mycelia %.*s %.*s, which answered %d",
        cast(int) doing.length, doing.ptr, cast(int) peer.length, peer.ptr, status);
    if (n < 0) n = 0;
    if (n >= hop.length) n = cast(int) hop.length - 1;
    auto received = here.receive(peer, answered);
    scope (exit) received.release();
    return pass(received, hop[0 .. n]);
}

// 「[Opus 5.5] The Error as mycelia answers ag: its status, a newline, the Error whole.」
// 「[Opus 5.5] The Error is given back here.」
void answer(ref Reply reply, const(char)[] status, ref SacredError e) {
    import core.stdc.stdlib : free;
    reply.put(status);
    reply.put("\n");
    auto j = e.json();
    if (j !is null) {
        reply.put(j);
        free(j.ptr);
    }
    e.release();
}

// 「[Opus 5.5] The Error as it is kept: its JSON, which the caller frees. The Error is」
// 「[Opus 5.5] given back here.」
char[] kept(ref SacredError e) {
    auto j = e.json();
    e.release();
    return j;
}

// 「[Opus 5.5] A press whose secret is none mycelia holds: 401, by its code.」
void notPaired(ref Reply reply, const(char)[] path, size_t bytes, size_t held) {
    import core.stdc.stdio : snprintf;
    char[128] why = 0;
    auto n = snprintf(why.ptr, why.length, "its secret (%zu bytes) is none of the %zu paired", bytes, held);
    if (n < 0) n = 0;
    if (n >= why.length) n = cast(int) why.length - 1;
    auto e = ownError(path, "this is no click in ag paired with the person's finger", why[0 .. n], NOT_PAIRED);
    answer(reply, "401", e);
}

// 「[Opus 5.5] mycelia refusing ag here, before anything was asked of laye: status 0.」
void refusedHere(ref Reply reply, const(char)[] path, const(char)[] title, const(char)[] why) {
    auto e = ownError(path, title, why);
    answer(reply, "0", e);
}
