module refused;

// "maybe make mycelia use like sacred error"
// "or both"
// "make it so the system cannot lie"
//
// What mycelia answers ag when something was not done is an Error, and only
// one of three: mycelia's own, made where it broke here; laye's, received as
// laye made it; or, where laye answered with no Error, mycelia's finding with
// laye's answer whole as its raw. Each passes on with mycelia's one line. ag
// reads it whole: a 401 that is laye's is not mycelia's not holding ag's
// secret, which once paired ag again with a finger 47 times in a row
// (2026-11-28, 21:56).

import sacred_error : Code, Origin, SacredError, Severity, What;
import zbuf : ZBufOf;

// mycelia, as the layer that makes and passes Errors.
__gshared Origin here = Origin("mycelia", &clock);

// A secret mycelia does not hold: the one code ag pairs again on.
enum NOT_PAIRED = Code("mycelia", "not-paired");

// What mycelia answers ag: its status, a newline, then what was answered. It
// holds an Error with laye's whole answer in it (bin/mycelia.d keeps 64 KiB of one).
alias Reply = ZBufOf!(256 * 1024);

// The time an Error is made, as sacred-error says one: UTC, to the second.
size_t clock(char[] into) @nogc nothrow {
    import core.stdc.time : time, strftime, time_t, tm;
    import core.sys.posix.time : gmtime_r;
    time_t now = time(null);
    tm t;
    if (into.length == 0 || gmtime_r(&now, &t) is null) return 0;
    return strftime(into.ptr, into.length, "%Y-%m-%dT%H:%M:%SZ", &t);
}

// The Error as mycelia answers it: its status, a newline, the Error whole.
// The Error is given back here.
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

// mycelia's own Error, where it broke here: what was not done and why.
void refusedHere(ref Reply reply, const(char)[] status, const(char)[] path, const(char)[] title,
                 const(char)[] why, Code code = Code.init) {
    What what;
    what.severity = Severity.error;
    what.context.surface = path;
    what.title = title;
    what.why = why;
    what.code = code;
    auto e = here.make(what);
    answer(reply, status, e);
}

// A press whose secret is none mycelia holds: 401, by its code.
void notPaired(ref Reply reply, const(char)[] path, size_t bytes, size_t held) {
    import core.stdc.stdio : snprintf;
    char[128] why = 0;
    auto n = snprintf(why.ptr, why.length, "its secret (%zu bytes) is none of the %zu paired", bytes, held);
    if (n < 0) n = 0;
    if (n >= why.length) n = cast(int) why.length - 1;
    refusedHere(reply, "401", path, "this is no click in ag paired with the person's finger", why[0 .. n], NOT_PAIRED);
}

// laye not reached at all: mycelia's own, status 0.
void notReached(ref Reply reply, const(char)[] path, const(char)[] url, const(char)[] why) {
    import core.stdc.stdlib : free, malloc;
    import core.stdc.string : memcpy;
    enum tail = " was not reached";
    auto title = cast(char*) malloc(url.length + tail.length);
    if (title is null) {
        refusedHere(reply, "0", path, "laye was not reached", why);
        return;
    }
    scope (exit) free(title);
    memcpy(title, url.ptr, url.length);
    memcpy(title + url.length, tail.ptr, tail.length);
    refusedHere(reply, "0", path, title[0 .. url.length + tail.length], why);
}

// What laye answered a press mycelia carried. Done, it is laye's answer as it
// was. Not done, it is laye's Error, or mycelia's finding with laye's answer
// whole, passed on with mycelia's line.
void layeAnswered(ref Reply reply, const(char)[] path, int status, const(char)[] answered) {
    import core.stdc.stdio : snprintf;
    import sacred_error : pass;
    char[16] code = 0;
    auto cn = snprintf(code.ptr, code.length, "%d", status);
    if (cn < 0) cn = 0;
    if (status >= 200 && status < 300) {
        reply.put(code[0 .. cn]);
        reply.put("\n");
        reply.put(answered);
        return;
    }
    char[512] hop = 0;
    auto hn = snprintf(hop.ptr, hop.length, "mycelia carried %.*s to laye, which answered %d",
        cast(int) path.length, path.ptr, status);
    if (hn < 0) hn = 0;
    if (hn >= hop.length) hn = cast(int) hop.length - 1;
    auto received = here.receive("laye", answered);
    scope (exit) received.release();
    auto passed = pass(received, hop[0 .. hn]);
    answer(reply, code[0 .. cn], passed);
}
