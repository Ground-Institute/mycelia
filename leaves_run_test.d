module leaves_run_test;

// "random in the sense, that Noah is just like there and not there at times"
// 「[Opus 5.6] leaves.d with a home of its own and a systemctl that writes down what it was told. What is at work」
// 「[Opus 5.6] is read from the real /proc, so that part is asked on Linux alone.」

import leaves;
import std.algorithm : canFind, count;
import std.conv : to;
import std.file : append, copy, exists, mkdirRecurse, readText, remove, rmdirRecurse, tempDir, thisExePath, write;
import std.process : environment, execute, kill, spawnProcess, thisProcessID, wait;
import std.stdio : writefln;
import std.string : strip;

static assert(!awayBy(false, 0, true, 1200) && awayBy(true, 0, true, 1200) && awayBy(false, 1200, true, 1200));
static assert(!awayBy(false, 9999, false, 1200) && !awayBy(false, 1199, true, 1200));
static assert(oneIn(23) == 15 && oneIn(0) == 15 && oneIn(7) == 15 && oneIn(8) == 60 && oneIn(22) == 60);
static assert(drawn(3, 1, 0) == 0 && drawn(3, 30, 0) == 20 && drawn(3, 30, 199) == 119 && drawn(12, 30, 0) == 0);

private enum NODE = "0::/user.slice/user-1001.slice/user@1001.service/app.slice/qntx.service\n";
private enum OTHER = "0::/user.slice/user-1001.slice/user@1001.service/app.slice/mycelia.service\n";
private enum TERMINAL = "0::/user.slice/user-1001.slice/user@1001.service/app.slice/hc-serve-7.scope\n";
static assert(atWork("claude", OTHER, ["qntx.service"]) && atWork("bash", NODE, ["qntx.service"]) && atWork("nvim", TERMINAL, ["qntx.service"]));
static assert(!atWork("qntx", NODE, ["qntx.service"]) && !atWork("herdr-core", NODE, ["qntx.service"]) && !atWork("mycelia", OTHER, ["qntx.service"]));

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main(string[] args) {
    if (args.length > 1 && args[1] == "wait") {
        import core.thread : Thread;
        import core.time : seconds;
        Thread.sleep(60.seconds);
        return 0;
    }
    auto root = tempDir() ~ "/mycelia-leaves-" ~ thisProcessID.to!string;
    mkdirRecurse(root ~ "/bin");
    scope (exit) rmdirRecurse(root);
    auto told = root ~ "/told", job = root ~ "/job", refuses = root ~ "/refuses", kept = root ~ "/" ~ KEPT;
    write(told, "");
    write(job, "inactive\n");
    write(root ~ "/bin/systemctl", "#!/bin/sh\nif [ \"$1\" = show ]; then cat " ~ job ~ "; exit; fi\n"
        ~ "if [ -e " ~ refuses ~ " ]; then echo refused; exit 1; fi\necho \"$@\" >> " ~ told ~ "\n");
    execute(["chmod", "755", root ~ "/bin/systemctl"]);
    environment["PATH"] = root ~ "/bin:" ~ environment["PATH"];

    leavesFrom(root);
    foreach (i; 0 .. 5000) pass(true, true, 1000 + i * 120);
    check(readText(told).length == 0, "where the machine names nothing, nothing leaves");

    environment["MYCELIA_LEAVES"] = "node.service page.service";
    environment["MYCELIA_LEAVES_NOT_WHILE"] = "runner.service";
    leavesFrom(root);
    foreach (i; 0 .. 5000) pass(true, false, 1000 + i * 120);
    foreach (i; 0 .. 5000) pass(false, true, 1_000_000 + i * 120);
    check(readText(told).length == 0, "nothing leaves while its person is there, nor while that is not known");

    version (linux) {
        enum GONE = "--user stop node.service page.service", BACK = "--user start node.service page.service";
        size_t gone() { return readText(told).count(GONE); }
        size_t back() { return readText(told).count(BACK); }

        write(job, "active\n");
        check(!leave(20, 2_000_000) && gone() == 0 && !exists(kept), "nothing leaves while a job is at work");
        write(job, "inactive\n");

        copy(thisExePath(), root ~ "/bin/claude");
        execute(["chmod", "755", root ~ "/bin/claude"]);
        auto agent = spawnProcess([root ~ "/bin/claude", "wait"]);
        check(held().canFind("claude is at work"), "an agent is seen: " ~ held());
        check(!leave(20, 2_000_000) && gone() == 0, "and nothing leaves while it is there");
        kill(agent);
        wait(agent);

        check(leave(20, 2_000_000) && gone() == 1, "with nobody at work it leaves");
        check(readText(kept).strip == (2_000_000 + 1200).to!string, "until when is written down");
        pass(true, true, 2_000_600);
        pass(false, false, 2_000_700);
        check(back() == 0, "it stays away while its person does, and while that is not known");
        pass(true, true, 2_001_200);
        check(back() == 1 && !exists(kept), "it is back at its time");
        pass(true, true, 2_001_210);
        check(back() == 1, "and once");

        leave(20, 3_000_000);
        pass(true, false, 3_000_060);
        check(back() == 2 && !exists(kept), "it is back once its person is");

        leave(20, 4_000_000);
        leavesFrom(root);
        write(refuses, "");
        pass(true, true, 4_001_200);
        check(back() == 2 && exists(kept), "one that did not come back is not said to be back");
        remove(refuses);
        pass(true, true, 4_001_205);
        check(back() == 2, "it is not asked again at once");
        pass(true, true, 4_001_210);
        check(back() == 3 && !exists(kept), "a mycelia that started again in between brings it back");

        write(refuses, "");
        check(!leave(20, 5_000_000), "one that did not leave is not said to have left");
        remove(refuses);
        pass(true, true, 5_000_010);
        check(back() == 4 && !exists(kept), "and is started as soon as it can be");

        write(kept, "not a number\n");
        leavesFrom(root);
        pass(true, true, 6_000_000);
        check(!exists(kept), "where until when is not read it is brought back");

        auto before = gone();
        foreach (i; 0 .. 3000) pass(true, true, 7_000_000 + i * 120);
        check(gone() > before && back() >= gone(), "while its person is away it comes and goes: " ~ (gone() - before).to!string ~ " times in 100 hours");
    }
    if (failed) writefln("%s failed", failed);
    return failed ? 1 : 0;
}
