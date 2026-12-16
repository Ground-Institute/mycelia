module refused_test;

// "maybe make mycelia use like sacred error"
// "why isnt it one?"
//
// 「[Opus 5.5] When something mycelia was asked to do was not done, what it says is an」
// 「[Opus 5.5] Error: laye's received and passed on, or its own. A press answers ag with」
// 「[Opus 5.5] it, a collect keeps it, and both are the same Error. Built and run:」
// 「[Opus 5.5] Built as mycelia is.」

import refused;
import sacred_error : Origin, SacredError, What, Severity;
import core.stdc.stdlib : free, malloc;

private size_t noClock(char[] into) @nogc nothrow { return 0; }

// 「[Opus 5.5] Read back as ag reads it: an Error comes back as it was made, and anything」
// 「[Opus 5.5] else is the test's own finding, which the asserts on source see.」
private SacredError readBack(const(char)[] text) {
    Origin test = Origin("test", &noClock);
    auto e = test.receive("mycelia", text);
    assert(e.made);
    assert(e.source != "test", e.why);
    return e;
}

// 「[Opus 5.5] The Error in a reply to ag, after its status line.」
private SacredError errorIn(ref Reply reply, const(char)[] status) {
    auto text = reply.slice();
    assert(text.length > status.length + 1 && text[0 .. status.length] == status && text[status.length] == '\n');
    return readBack(text[status.length + 1 .. $]);
}

private SacredError layes(const(char)[] title) {
    Origin laye = Origin("laye", &noClock);
    What what;
    what.severity = Severity.error;
    what.context.surface = "laye";
    what.title = title;
    return laye.make(what);
}

extern (C) int main() {
    __gshared Reply reply;
    int passed;

    // 「[Opus 5.5] A secret mycelia does not hold: 401, and an Error ag knows by its code.」
    reply.reset();
    notPaired(reply, "/api/collected/release", 64, 16);
    {
        auto e = errorIn(reply, "401");
        assert(e.source == "mycelia");
        assert(e.code.domain == "mycelia" && e.code.reason == "not-paired");
        e.release();
    }
    passed++;

    // 「[Opus 5.5] laye said no with an Error of its own: that Error, and mycelia's one line.」
    {
        auto made = layes("no person is signed in at this laye");
        auto j = made.json();
        auto e = fromLaye("carried /api/collected/release to", 401, j);
        assert(e.source == "laye", e.source);
        assert(e.id == made.id);
        assert(e.trace.length == 1 && e.trace[0] == "mycelia carried /api/collected/release to laye, which answered 401", e.trace[0]);
        assert(e.code.reason.length == 0, "laye's 401 is not mycelia's not-paired");
        e.release();
        free(j.ptr);
        made.release();
    }
    passed++;

    // 「[Opus 5.5] laye answered with no Error, a page in its place: mycelia's finding, the page whole.」
    {
        enum page = "<!DOCTYPE html><title>ground.institute | 502: Bad gateway</title>";
        auto e = fromLaye("collected for the person from", 502, page);
        assert(e.source == "mycelia", e.source);
        assert(e.raw == page, e.raw);
        assert(e.trace[0] == "mycelia collected for the person from laye, which answered 502", e.trace[0]);
        e.release();
    }
    passed++;

    // 「[Opus 5.5] A press answers ag with the Error, and a collect keeps the same Error.」
    {
        auto made = layes("no person is signed in at this laye");
        auto j = made.json();
        auto forPress = fromLaye("collected for the person from", 401, j);
        auto forCollect = fromLaye("collected for the person from", 401, j);
        reply.reset();
        answer(reply, "401", forPress);
        auto keptText = kept(forCollect);
        auto answered = errorIn(reply, "401");
        auto keptBack = readBack(keptText);
        assert(answered.id == keptBack.id && answered.title == keptBack.title && answered.trace[0] == keptBack.trace[0]);
        answered.release();
        keptBack.release();
        free(keptText.ptr);
        free(j.ptr);
        made.release();
    }
    passed++;

    // 「[Opus 5.5] mycelia refusing ag before laye was asked: its own Error, status 0.」
    reply.reset();
    refusedHere(reply, "/api/collected/release", "this mycelia holds no person's session", "it was started without one");
    {
        auto e = errorIn(reply, "0");
        assert(e.source == "mycelia");
        assert(e.why == "it was started without one", e.why);
        e.release();
    }
    passed++;

    // "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
    // 「[Opus 5.5] A session that is over: mycelia's own, by its code, saying until when and what to run.」
    {
        auto e = sessionOver("https://laye.ground.institute/laye/collected", 1_795_892_831);
        assert(e.source == "mycelia");
        assert(e.code.domain == "mycelia" && e.code.reason == "session-over");
        assert(e.title == "the session mycelia holds for you is over", e.title);
        assert(e.why == "it lasted until 2026-11-28T19:07:11Z; run mycelia connect to sign in again", e.why);
        auto keptText = kept(e);
        auto back = readBack(keptText);
        assert(back.code.reason == "session-over");
        back.release();
        free(keptText.ptr);
    }
    passed++;

    // 「[Opus 5.5] An answer of 64 KiB is held whole in a reply.」
    {
        import core.stdc.string : memset;
        enum big = 65_536;
        auto raw = (cast(char*) malloc(big))[0 .. big];
        memset(raw.ptr, 'x', raw.length);
        auto e = fromLaye("carried /api/collected/release to", 502, raw);
        reply.reset();
        answer(reply, "502", e);
        assert(!reply.over, "the reply did not hold the Error whole");
        auto back = errorIn(reply, "502");
        assert(back.raw.length == big);
        back.release();
        free(raw.ptr);
    }
    passed++;

    import core.stdc.stdio : printf;
    printf("refused: %d passed\n", passed);
    return 0;
}
