module sky_run_test;

// 「[Fable 5.2] mycelia asks a ground that is a real process, keeps what it said, and on the turn to」
// 「[Fable 5.2] down, and only on the turn, runs what the machine names.」

import sky;
import core.thread : Thread;
import core.time : msecs;
import std.conv : octal;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, setAttributes, tempDir, write;
import std.path : buildPath;
import std.process : environment;
import std.stdio : writeln;
import std.string : splitLines;

void main() {
    auto dir = buildPath(tempDir(), "mycelia-sky-test");
    if (exists(dir)) rmdirRecurse(dir);
    mkdirRecurse(dir);
    scope (exit) rmdirRecurse(dir);
    auto home = buildPath(dir, "home");
    auto ground = buildPath(dir, "ground");
    auto bell = buildPath(dir, "bell");
    auto rang = buildPath(dir, "rang");
    auto kept = keptPathOf(home);
    write(ground, "#!/bin/sh\ncat " ~ dir ~ "/answer\nexit $(cat " ~ dir ~ "/status)\n");
    setAttributes(ground, octal!755);
    write(bell, "#!/bin/sh\necho rang >> " ~ rang ~ "\n");
    setAttributes(bell, octal!755);
    environment["MYCELIA_GROUND"] = ground;
    environment["MYCELIA_SKY_DOWN"] = "/bin/sh " ~ bell;

    string answerOf(long minutes) {
        import std.conv : to;
        return `{"days":0,"files":0,"bytes":0,"oldest":0,"minutes":` ~ minutes.to!string ~ `,"rows":774,"since":1797941336}`;
    }
    // 「[Fable 5.2] One asking at `now`: passes until what is kept is from it.」
    void asked(long now, string answer, int status) {
        import std.algorithm : startsWith;
        import std.conv : to;
        write(buildPath(dir, "answer"), answer ~ "\n");
        write(buildPath(dir, "status"), status.to!string);
        foreach (i; 0 .. 200) {
            pass(home, now);
            if (exists(kept) && readText(kept).startsWith(now.to!string ~ "\n")) return;
            Thread.sleep(25.msecs);
        }
        assert(false, "nothing was kept of the asking at " ~ now.to!string);
    }
    size_t rings() {
        foreach (i; 0 .. 40) Thread.sleep(25.msecs);
        return exists(rang) ? readText(rang).splitLines.length : 0;
    }

    asked(1000, answerOf(12), 0);
    assert(readText(kept) == "1000\n" ~ answerOf(12), readText(kept));
    assert(rings() == 0, "a stream that has waited 12 minutes is not down");

    // 「[Fable 5.2] Asked again within the minute, ground is not started.」
    pass(home, 1030);
    assert(readText(kept) == "1000\n" ~ answerOf(12));

    asked(1060, answerOf(41), 0);
    assert(readText(kept) == "1060\n" ~ answerOf(41));
    assert(rings() == 1, "on the turn to down what the machine names is run");

    asked(1120, answerOf(42), 0);
    assert(rings() == 1, "still down is no turn");

    // 「[Fable 5.2] What ground did not say is kept in its answer's place, and is no turn.」
    asked(1180, "ground behind: the store would not open", 1);
    assert(readText(kept) == "1180\n" ~ ground ~ " behind did not say how far behind sky is: it exited 1: ground behind: the store would not open",
        readText(kept));
    assert(rings() == 1);

    // 「[Fable 5.2] A ground from before it said minutes: its answer is kept whole, and is no turn.」
    asked(1240, `{"days":3,"files":2,"bytes":74,"oldest":1796428800}`, 0);
    assert(readText(kept) == "1240\n" ~ `{"days":3,"files":2,"bytes":74,"oldest":1796428800}`, readText(kept));
    assert(rings() == 1);

    asked(1300, answerOf(0), 0);
    asked(1360, answerOf(85), 0);
    assert(rings() == 2, "down again after it was up is a turn");

    writeln("sky: 0 failed");
}
