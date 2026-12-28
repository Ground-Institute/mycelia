// "and Mycelia simply wont run unobservable things"
// 「[Fable 5.2] puts.d against a folder laid out as GitHub is: the files of the release」
// 「[Fable 5.2] built-main. The project is o/thing, and its builds are scripts」
// 「[Fable 5.2] that say a version as mycelia does. Nothing outside the folder is asked.」

import puts;
import core.thread : Thread;
import core.time : msecs;
import std.file : exists, getAttributes, mkdirRecurse, readText, remove, rmdirRecurse, setAttributes, tempDir, write;
import std.conv : octal, to;
import std.process : execute, thisProcessID;
import std.stdio : writefln;

enum ORIGIN = "o/thing";
enum OLD = "1111111111111111111111111111111111111111";
enum HEAD = "2222222222222222222222222222222222222222";

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

string buildSaying(string says) {
    return "#!/bin/sh\nif [ \"$1\" = version ]; then echo \"" ~ says ~ "\"; exit 0; fi\nls /dev/fd > \"$1\"\n";
}

int main() {
    auto root = tempDir() ~ "/mycelia-puts-" ~ thisProcessID.to!string;
    mkdirRecurse(root);
    scope (exit) rmdirRecurse(root);
    auto where = whereNamed("file://" ~ root ~ "/web");
    auto builds = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-main";
    mkdirRecurse(builds);
    mkdirRecurse(root ~ "/kept");
    auto place = root ~ "/kept/thing";
    write(place, buildSaying("thing " ~ OLD ~ " (test)"));
    setAttributes(place, octal!755);
    string runs() { return execute([place, "version"]).output; }
    void headIs(string commit) {
        write(builds ~ "/head", commit ~ "\n");
    }

    // 「[Fable 5.2] GitHub says nothing.」
    auto o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.unasked && o.why.length > 0, "a GitHub that does not say the newest commit it built is said, with its own words: " ~ o.why);
    check(runs() == "thing " ~ OLD ~ " (test)\n" && !exists(place ~ ".head"), "and what runs stays, with nothing left beside it");
    write(builds ~ "/head", "Not Found");
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.unasked && !exists(place ~ ".head"), "a head that names no commit is said: " ~ lineOf(ORIGIN, OLD, o));

    // 「[Fable 5.2] What runs is main's head.」
    headIs(OLD);
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.same && o.head == OLD, "what runs at that commit is left as it is");
    check(!exists(place ~ ".next") && !exists(place ~ ".head"), "and nothing was fetched for it");

    // "If steal is occurring, Mycelia prefers not to deploy."
    // 「[Opus 5.5] Held, the build is not asked for: there is none here, and that is not what is said.」
    headIs(HEAD);
    o = putHead(where, ORIGIN, OLD, place, 0, "main", stolenOver(0.563, 5));
    check(o.came == Came.held && o.head == HEAD && lineOf(ORIGIN, OLD, o)
        == ORIGIN ~ ": " ~ HEAD ~ " is not put yet: steal over the last minute is 56.3%, over max_steal, 5%; what runs stays",
        "a build is not put while the machine's time is stolen: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ OLD ~ " (test)\n" && !exists(place ~ ".next") && !exists(place ~ ".head"), "and what runs stays, with nothing left beside it");
    headIs(OLD);
    o = putHead(where, ORIGIN, OLD, place, 0, "main", stolenOver(0.563, 5));
    check(o.came == Came.same, "with nothing to put, nothing is held");

    // "It defaults to 5% when not set."
    check(stolenOver(0.002, 5) is null, "0.2% of it, as q has at rest, holds nothing");
    check(stolenOver(0.05, 5) is null && stolenOver(0.0501, 5).length > 0, "5% is the most there may be, and what is over it holds");
    check(stolenOver(0, 0) is null && stolenOver(0.001, 0).length > 0, "at 0% any of it holds");
    check(stolenOver(1, 100) is null, "and at 100% none does");
    check(stolenOver(-1, 0) is null && stolenOver(double.nan, 0) is null, "a kernel that keeps none, and one not read yet, hold nothing");

    // 「[Fable 5.2] main moved, and GitHub has not built it.」
    headIs(HEAD);
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.unbuilt && o.head == HEAD, "a head GitHub holds no build of is said: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ OLD ~ " (test)\n" && !exists(place ~ ".next"), "and what runs stays, with nothing left beside it");

    // 「[Fable 5.2] What is on the release under the head's name is a build of another commit.」
    write(builds ~ "/" ~ buildOf(ORIGIN, HEAD), buildSaying("thing " ~ OLD ~ " (test)"));
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.refused, "a build that does not say the commit it was fetched for is not put: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ OLD ~ " (test)\n" && !exists(place ~ ".next"), "and what runs stays, with nothing left beside it");

    // 「[Fable 5.2] What is there says nothing at all.」
    write(builds ~ "/" ~ buildOf(ORIGIN, HEAD), "not a program\n");
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.refused, "what does not start is not put: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ OLD ~ " (test)\n" && !exists(place ~ ".next"), "and what runs stays, with nothing left beside it");

    // 「[Fable 5.2] The build of the head.」
    write(builds ~ "/" ~ buildOf(ORIGIN, HEAD), buildSaying("thing " ~ HEAD ~ " (test)"));
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.put && o.head == HEAD, "the build that says that commit is put: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ HEAD ~ " (test)\n", "and stands where what ran stood, and starts");
    check((getAttributes(place) & octal!111) == octal!111 && !exists(place ~ ".next"), "as a program, with nothing left beside it");
    o = putHead(where, ORIGIN, HEAD, place);
    check(o.came == Came.same, "asked again, it is that commit and is left");

    // "and then, when Mycelia truly owns it, the stacks can die"
    // 「[Fable 5.2] A pull request: its head's build is put from the release of its own, and」
    // 「[Fable 5.2] once that release is gone the asking says so, which is how it is known to be over.」
    {
        enum PULLED = "3333333333333333333333333333333333333333";
        auto pulls = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-pull-7";
        mkdirRecurse(pulls);
        write(pulls ~ "/head", PULLED ~ "\n");
        write(pulls ~ "/" ~ buildOf(ORIGIN, PULLED), buildSaying("thing " ~ PULLED ~ " (test)"));
        o = putHead(where, ORIGIN, HEAD, place, 7);
        check(o.came == Came.put && o.head == PULLED, "a pull request's head is put from its own release: " ~ lineOf(ORIGIN, HEAD, o, 7));
        check(runs() == "thing " ~ PULLED ~ " (test)\n", "and runs where main's ran");
        o = putHead(where, ORIGIN, PULLED, place, 8);
        check(o.came == Came.unasked && o.gone, "a pull request with no release is said to hold none: " ~ lineOf(ORIGIN, PULLED, o, 8));
        rmdirRecurse(pulls);
        o = putHead(where, ORIGIN, PULLED, place, 7);
        check(o.came == Came.unasked && o.gone && runs() == "thing " ~ PULLED ~ " (test)\n", "closed, its release is gone, and that is said; what runs stays until main is asked");
        o = putHead(where, ORIGIN, PULLED, place);
        check(o.came == Came.put && runs() == "thing " ~ HEAD ~ " (test)\n", "and main, asked again, is put back: " ~ lineOf(ORIGIN, PULLED, o));
    }

    // 「[Fable 5.2] A place that cannot be written beside.」
    import core.sys.posix.unistd : getuid;
    if (getuid() != 0) {
        mkdirRecurse(root ~ "/shut");
        auto shut = root ~ "/shut/thing";
        write(shut, buildSaying("thing " ~ OLD ~ " (test)"));
        setAttributes(root ~ "/shut", octal!555);
        o = putHead(where, ORIGIN, OLD, shut);
        setAttributes(root ~ "/shut", octal!755);
        check(o.came == Came.unwritten, "a place that cannot be written beside is said: " ~ lineOf(ORIGIN, OLD, o));
    }

    // 「[Opus 5.6] What died under the one before is buried, whoever started it, and what lives is left.」
    {
        import core.sys.posix.unistd : fork, _exit;
        import std.process : kill, spawnProcess, tryWait, wait;
        auto lives = spawnProcess(["/bin/sleep", "60"]);
        buryTheDead();
        foreach (i; 0 .. 3) if (fork() == 0) _exit(0);
        int buried;
        foreach (i; 0 .. 200) {
            buried += buryTheDead();
            if (buried == 3) break;
            Thread.sleep(10.msecs);
        }
        check(buried == 3 && buryTheDead() == 0 && !tryWait(lives).terminated, "the dead are buried and the living left");
        kill(lives);
        wait(lives);
    }

    // 「[Fable 5.2] Started again: the new one holds this process's three and nothing else of it.」
    {
        import core.sys.posix.fcntl : open, O_RDONLY;
        import core.sys.posix.sys.wait : waitpid;
        import core.sys.posix.unistd : fork, _exit;
        import std.string : toStringz, splitLines, strip;
        foreach (i; 0 .. 6) open(place.toStringz, O_RDONLY);
        auto marker = root ~ "/started";
        char*[3] argv = [cast(char*) place.toStringz, cast(char*) marker.toStringz, null];
        auto child = fork();
        if (child == 0) {
            startAgain(place, argv.ptr);
            _exit(111);
        }
        int status;
        waitpid(child, &status, 0);
        check(exists(marker), "started again, the process is what stands at the place, with what it was started with");
        int most = -1;
        if (exists(marker))
            foreach (line; readText(marker).splitLines)
                if (line.strip.length) most = line.strip.to!int > most ? line.strip.to!int : most;
        check(most >= 0 && most <= 3, "and holds open none of what the one before held: its highest is " ~ most.to!string);
    }

    writefln("puts: %d failed", failed);
    return failed ? 1 : 0;
}
