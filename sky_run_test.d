module sky_run_test;

// 「[Fable 5.2] mycelia asks a ground that is a real process, keeps what it said, and on the turn to」
// 「[Fable 5.2] down, and only on the turn, runs what the machine names.」

import sky;
import core.thread : Thread;
import core.time : msecs;
import std.conv : octal, to;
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
    environment["HOME"] = home;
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

    // "a live activity starts"
    // "and the first ask is "T Sky down, start RCA ritual?""
    // 「[Fable 5.2] Where a service is named, the turn to down also asks, through a mycelia of its own that」
    // 「[Fable 5.2] is not waited for; here a script stands in for it, and keeps what a press would.」
    auto asker = buildPath(dir, "asker");
    auto args = buildPath(dir, "asked-args");
    auto press = buildPath(dir, "press");
    auto askedAt = buildPath(home, ".local/state/ug/asked");
    write(asker, "#!/bin/sh\nIFS='|'; echo \"$*\" >> " ~ args ~ "\n[ \"$2\" = ask ] || exit 0\n"
        ~ "printf '1\\n{\"start\":\"s1\",\"feed\":\"%s\",\"proposal\":\"%s\",\"ends\":9999999999,\"answer\":\"%s\",\"refused\":\"\",\"acted\":false}' "
        ~ "\"$4\" \"$5\" \"$(cat " ~ press ~ ")\" > " ~ askedAt ~ "\n");
    setAttributes(asker, octal!755);
    asksWith(["/bin/sh", asker]);
    auto did = buildPath(dir, "did");
    foreach (which; ["approved", "rejected"]) {
        write(buildPath(dir, which), "#!/bin/sh\necho " ~ which ~ " >> " ~ did ~ "\n");
        setAttributes(buildPath(dir, which), octal!755);
    }
    string[] linesOf(string path) {
        foreach (i; 0 .. 40) Thread.sleep(25.msecs);
        return exists(path) ? readText(path).splitLines : null;
    }
    // 「[Fable 5.2] Passes within the minute, as the loop makes them: what was pressed is acted on in one of them.」
    void passes(long now) {
        foreach (i; 0 .. 20) {
            pass(home, now);
            Thread.sleep(25.msecs);
        }
    }

    asked(1420, answerOf(0), 0);
    environment["MYCELIA_RNS"] = "https://rns.example";
    environment["MYCELIA_NODE"] = "T";
    environment["MYCELIA_SKY_APPROVED"] = "/bin/sh " ~ buildPath(dir, "approved");
    environment["MYCELIA_SKY_REJECTED"] = "/bin/sh " ~ buildPath(dir, "rejected");

    write(press, "yes");
    asked(1480, answerOf(50), 0);
    assert(rings() == 3);
    assert(linesOf(args) == ["activity|ask|sky|Sky down for 50 minutes|T Sky down, start RCA ritual?"], linesOf(args).to!string);
    passes(1485);
    assert(linesOf(did) == ["approved"], "a yes runs what the machine names for it, once: " ~ linesOf(did).to!string);
    import asked : keptAsk = kept;
    string why;
    assert(keptAsk(home, why).acted);

    // 「[Fable 5.2] A mycelia started again while sky is down: it is no turn, and what was answered is not asked again.」
    anew();
    asked(1540, answerOf(51), 0);
    passes(1545);
    assert(rings() == 3, "started again while down is no turn");
    assert(linesOf(args).length == 1 && linesOf(did) == ["approved"]);

    // 「[Fable 5.2] Started again while the ask still waits: the answer is read on, by a mycelia asked the same.」
    asked(1600, answerOf(0), 0);
    write(press, "");
    asked(1660, answerOf(60), 0);
    assert(rings() == 4 && linesOf(args).length == 2);
    write(press, "no");
    anew();
    asked(1720, answerOf(61), 0);
    assert(linesOf(args) == ["activity|ask|sky|Sky down for 50 minutes|T Sky down, start RCA ritual?",
        "activity|ask|sky|Sky down for 60 minutes|T Sky down, start RCA ritual?",
        "activity|ask|sky|Sky down for 60 minutes|T Sky down, start RCA ritual?"], linesOf(args).to!string);
    passes(1725);
    assert(rings() == 4);
    assert(linesOf(did) == ["approved", "rejected"], linesOf(did).to!string);

    // 「[Fable 5.2] Sky up while the ask waits: the ask is ended.」
    asked(1780, answerOf(0), 0);
    assert(linesOf(args).length == 3, "what was answered is not ended");
    write(press, "");
    asked(1840, answerOf(70), 0);
    assert(linesOf(args).length == 4);
    asked(1900, answerOf(0), 0);
    assert(linesOf(args)[$ - 1] == "activity|end", linesOf(args).to!string);

    // "can you at least make sure we have K side obs into T rituals ?"
    // 「[Fable 5.2] Where MYCELIA_CARRIES_TO names a node and ground says rows wait, each asking starts a」
    // 「[Fable 5.2] carry of that ground to that node (carries.d). Where no row waits, none is started.」
    const before = linesOf(args).length;
    environment["MYCELIA_CARRIES_TO"] = "https://node.example/n/K";
    asked(1960, answerOf(0), 0);
    assert(linesOf(args).length == before + 1, linesOf(args).to!string);
    assert(linesOf(args)[$ - 1] == "carry|https://node.example/n/K|" ~ ground, linesOf(args)[$ - 1]);
    asked(2020, `{"days":0,"files":0,"bytes":0,"oldest":0,"minutes":0,"rows":0,"since":0}`, 0);
    assert(linesOf(args).length == before + 1, "no row waits, nothing is carried");

    // "for this i would allow the RCA agent to write into an Incidents folder in the Obsidian"
    // 「[Fable 5.2] Where MYCELIA_INCIDENT names what hands an incident's note out and MYCELIA_INCIDENT_TO the」
    // 「[Fable 5.2] node that keeps the vault, each asking starts a bringing of it (incident.d), whatever」
    // 「[Fable 5.2] ground answered. Where either is unnamed, nothing is brought.」
    enum none = `{"days":0,"files":0,"bytes":0,"oldest":0,"minutes":0,"rows":0,"since":0}`;
    environment["MYCELIA_INCIDENT_TO"] = "https://node.example/n/K";
    asked(2080, none, 0);
    assert(linesOf(args).length == before + 1, "nothing hands a note out, nothing is brought");
    environment["MYCELIA_INCIDENT"] = "/run/hands the-box";
    asked(2140, none, 0);
    assert(linesOf(args).length == before + 2, linesOf(args).to!string);
    assert(linesOf(args)[$ - 1] == "incident|https://node.example/n/K|/run/hands|the-box", linesOf(args)[$ - 1]);
    asked(2200, "ground is gone", 1);
    assert(linesOf(args).length == before + 3, "a ground that did not answer does not keep a note from being brought");

    // 「[Opus 5.6] A machine without ground: it is said, once a minute it is asked, and no child is left dead.」
    environment["MYCELIA_GROUND"] = "/nowhere/ground";
    foreach (minute; 0 .. 5) asked(2300 + 60 * minute, none, 0);
    assert(readText(kept) == "2540\n/nowhere/ground behind did not say how far behind sky is: it exited -1: Failed to execute '/nowhere/ground' (No such file or directory)",
        readText(kept));
    {
        import core.sys.posix.sys.wait : waitpid, WNOHANG;
        assert(waitpid(-1, null, WNOHANG) <= 0, "a ground that is not there left a dead child");
    }

    writeln("sky: 0 failed");
}
