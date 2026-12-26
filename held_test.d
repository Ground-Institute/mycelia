module held_test;

// "its loop can stall ?"
// 「[Opus 5.6] What the loop says of a step that held it, read from its own log.」

import core.stdc.stdio : printf;
import held : heldSaid, nowAt;

__gshared int failed;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

// 「[Opus 5.6] What was said on stderr while `does` ran.」
string saidWhile(void delegate() does) {
    import core.stdc.stdio : fflush, stderr;
    import core.sys.posix.unistd : close, dup, dup2;
    import std.file : readText, remove, tempDir;
    import std.conv : to;
    import std.process : thisProcessID;
    import std.stdio : File;
    auto path = tempDir ~ "/mycelia-held-" ~ thisProcessID.to!string;
    auto to_ = File(path, "w");
    auto before = dup(2);
    dup2(to_.fileno, 2);
    does();
    fflush(stderr);
    dup2(before, 2);
    close(before);
    to_.close();
    scope (exit) remove(path);
    return readText(path);
}

void naps(int ms) {
    import core.thread : Thread;
    import core.time : msecs;
    Thread.sleep(ms.msecs);
}

int main() {
    import std.algorithm : canFind, count;
    check(heldSaid("read the machine", 0.9, 0, 0) is null, "a step under a second is not said");
    check(heldSaid("read the machine", 12.34, 0.1, 0)
        == "its loop was held for 12.3 s while it read the machine: 0.1 s of that it worked, the rest it waited",
        "a long one is, with what it was, how long, and what it worked");
    check(heldSaid("waited for a call", 5.2, 0, 5) is null, "a wait is allowed what it was given");
    check(heldSaid("waited for a call", 9, 0, 5) !is null, "and is said past that");

    auto said = saidWhile({
        nowAt("read the machine");
        naps(20);
        nowAt("asked systemd");
        naps(1200);
        nowAt("waited for a call", 2);
        naps(1300);
        nowAt("read the machine");
        naps(20);
        nowAt("waited for a call", 1);
    });
    printf("%.*s", cast(int) said.length, said.ptr);
    check(said.count('\n') == 1 && said.canFind("while it asked systemd: 0.0 s of that it worked"),
        "of five steps the one that held it is said, and that it only waited");
    said = saidWhile({
        import core.time : MonoTime, msecs;
        nowAt("counted");
        auto until = MonoTime.currTime + 1500.msecs;
        while (MonoTime.currTime < until) {}
        nowAt("waited for a call", 1);
    });
    printf("%.*s", cast(int) said.length, said.ptr);
    check(said.canFind("while it counted: ") && !said.canFind(": 0.0 s of that it worked"), "one that worked says that it did");
    printf("held: %d failed\n", failed);
    return failed ? 1 : 0;
}
