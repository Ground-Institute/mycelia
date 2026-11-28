module refused_test;

// "maybe make mycelia use like sacred error"
// "or both"
//
// What mycelia answers ag when something was not done is an Error: its own,
// or laye's received and passed on. Built and run: ldc2 -betterC, as mycelia is.

import refused;
import sacred_error : Origin, SacredError, What, Severity;

private size_t noClock(char[] into) @nogc nothrow { return 0; }

// The Error in a reply, after its status line.
private SacredError errorIn(ref Reply reply, const(char)[] status) {
    auto text = reply.slice();
    assert(text.length > status.length + 1 && text[0 .. status.length] == status && text[status.length] == '\n');
    // Received as ag receives it: an Error comes back as it was made, and
    // anything else is the test's own finding, which the asserts on source see.
    Origin test = Origin("test", &noClock);
    auto e = test.receive("mycelia", text[status.length + 1 .. $]);
    assert(e.made);
    assert(e.source != "test", e.why);
    return e;
}

extern (C) int main() {
    __gshared Reply reply;

    // A secret mycelia does not hold: 401, and an Error ag knows by its code.
    reply.reset();
    notPaired(reply, "/api/collected/release", 64, 16);
    {
        auto e = errorIn(reply, "401");
        assert(e.source == "mycelia");
        assert(e.code.domain == "mycelia" && e.code.reason == "not-paired");
        e.release();
    }

    // laye said no with an Error of its own: that Error, and mycelia's one line.
    {
        Origin laye = Origin("laye", &noClock);
        What what;
        what.severity = Severity.error;
        what.context.surface = "laye";
        what.title = "no person is signed in at this laye";
        auto made = laye.make(what);
        auto j = made.json();
        reply.reset();
        layeAnswered(reply, "/api/collected/release", 401, j);
        auto e = errorIn(reply, "401");
        assert(e.source == "laye", e.source);
        assert(e.id == made.id);
        assert(e.trace.length == 1 && e.trace[0] == "mycelia carried /api/collected/release to laye, which answered 401", e.trace[0]);
        assert(e.code.reason.length == 0, "laye's 401 is not mycelia's not-paired");
        import core.stdc.stdlib : free;
        free(j.ptr);
        made.release();
        e.release();
    }

    // laye answered with no Error, a page in its place: mycelia's finding, the page whole.
    {
        enum page = "<!DOCTYPE html><title>ground.institute | 502: Bad gateway</title>";
        reply.reset();
        layeAnswered(reply, "/api/collected/release", 502, page);
        auto e = errorIn(reply, "502");
        assert(e.source == "mycelia", e.source);
        assert(e.raw == page, e.raw);
        e.release();
    }

    // What laye did is laye's answer, as it was.
    reply.reset();
    layeAnswered(reply, "/api/collected/release", 200, `{"released":1}`);
    assert(reply.slice() == "200\n{\"released\":1}", reply.slice());

    // laye not reached: mycelia's own Error, status 0.
    reply.reset();
    notReached(reply, "/api/collected/release", "https://laye.ground.institute/laye/collected/release", "Could not resolve host");
    {
        auto e = errorIn(reply, "0");
        assert(e.source == "mycelia");
        assert(e.why == "Could not resolve host", e.why);
        e.release();
    }

    // An answer of 64 KiB and more is held whole.
    {
        import core.stdc.stdlib : malloc, free;
        import core.stdc.string : memset;
        enum big = 65_536;
        auto raw = (cast(char*) malloc(big))[0 .. big];
        memset(raw.ptr, 'x', raw.length);
        reply.reset();
        layeAnswered(reply, "/api/collected/release", 502, raw);
        assert(!reply.over, "the reply did not hold the Error whole");
        auto e = errorIn(reply, "502");
        assert(e.raw.length == big);
        e.release();
        free(raw.ptr);
    }

    import core.stdc.stdio : printf;
    printf("refused: 6 passed\n");
    return 0;
}
