// "and Mycelia simply wont run unobservable things"
// 「[Fable 5.2] puts.d against a folder laid out as GitHub is: a ref's answer under api/, a」
// 「[Fable 5.2] release's files under web/. The project is o/thing, and its builds are scripts」
// 「[Fable 5.2] that say a version as mycelia does. Nothing outside the folder is asked.」

import puts;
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
    auto where = Where("file://" ~ root ~ "/api", "file://" ~ root ~ "/web", "file");
    auto refs = root ~ "/api/repos/" ~ ORIGIN ~ "/git/ref/heads";
    auto builds = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-main";
    mkdirRecurse(refs);
    mkdirRecurse(builds);
    mkdirRecurse(root ~ "/kept");
    auto place = root ~ "/kept/thing";
    write(place, buildSaying("thing " ~ OLD ~ " (test)"));
    setAttributes(place, octal!755);
    string runs() { return execute([place, "version"]).output; }
    void headIs(string commit) {
        write(refs ~ "/main", `{"ref":"refs/heads/main","object":{"sha":"` ~ commit ~ `","type":"commit"}}`);
    }

    // 「[Fable 5.2] GitHub says nothing.」
    auto o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.unasked && o.why.length > 0, "a GitHub that does not say main's head is said, with its own words: " ~ o.why);
    check(runs() == "thing " ~ OLD ~ " (test)\n", "and what runs stays");

    // 「[Fable 5.2] What runs is main's head.」
    headIs(OLD);
    o = putHead(where, ORIGIN, OLD, place);
    check(o.came == Came.same && o.head == OLD, "what runs at main's head is left as it is");
    check(!exists(place ~ ".next"), "and nothing was fetched for it");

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
    check(o.came == Came.put && o.head == HEAD, "the build that says main's head is put: " ~ lineOf(ORIGIN, OLD, o));
    check(runs() == "thing " ~ HEAD ~ " (test)\n", "and stands where what ran stood, and starts");
    check((getAttributes(place) & octal!111) == octal!111 && !exists(place ~ ".next"), "as a program, with nothing left beside it");
    o = putHead(where, ORIGIN, HEAD, place);
    check(o.came == Came.same, "asked again, it is main's head and is left");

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
