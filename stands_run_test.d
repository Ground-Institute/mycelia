// "Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"
// 「[Fable 5.2] stands.d against a folder laid out as GitHub is: the release built-main of」
// 「[Fable 5.2] o/other, whose builds are trees. The program in a tree is this test itself,」
// 「[Fable 5.2] which waits when told to: a process that really runs from the tree.」

import puts : Came, whereNamed;
import stands;
import std.conv : octal, to;
import std.file : copy, exists, isDir, mkdirRecurse, readLink, rmdirRecurse, setAttributes, tempDir, thisExePath, write;
import std.process : execute, kill, spawnProcess, thisProcessID, tryWait, wait;
import std.stdio : writefln;

enum ORIGIN = "o/other";
enum OLD = "1111111111111111111111111111111111111111";
enum HEAD = "2222222222222222222222222222222222222222";
enum NEXT = "3333333333333333333333333333333333333333";

static assert(treeOf(ORIGIN, HEAD) == "other-" ~ puts.ARCH ~ "-" ~ puts.OS ~ "-" ~ HEAD ~ ".tar.gz");
static assert(commitUnder("/srv/other/", "/srv/other/" ~ HEAD ~ "/bin/other") == HEAD);
static assert(commitUnder("/srv/other/", "/srv/other/current/bin/other") is null);
static assert(commitUnder("/srv/other/", "/srv/elsewhere/" ~ HEAD ~ "/x") is null);
static assert(commitUnder("/srv/other/", "/srv/other/" ~ HEAD) is null);

static import puts;

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main(string[] args) {
    if (args.length > 1 && args[1] == "wait") {
        import core.thread : Thread;
        import core.time : seconds;
        Thread.sleep(120.seconds);
        return 0;
    }
    auto root = tempDir() ~ "/mycelia-stands-" ~ thisProcessID.to!string;
    mkdirRecurse(root);
    scope (exit) rmdirRecurse(root);
    auto where = whereNamed("file://" ~ root ~ "/web");
    auto builds = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-main";
    mkdirRecurse(builds);
    auto path = root ~ "/srv/other";

    // 「[Fable 5.2] A tree for `commit` on the release, whose file `commit` says `says` (none where empty).」
    void treeFor(string commit, string says) {
        auto from = root ~ "/from-" ~ commit;
        if (exists(from)) rmdirRecurse(from);
        mkdirRecurse(from ~ "/bin");
        copy(thisExePath(), from ~ "/bin/other");
        setAttributes(from ~ "/bin/other", octal!755);
        if (says.length) write(from ~ "/commit", says ~ "\n");
        auto r = execute(["tar", "-czf", builds ~ "/" ~ treeOf(ORIGIN, commit), "-C", from, "."]);
        if (r.status != 0) writefln("tar: %s", r.output);
    }
    void headIs(string commit) {
        write(builds ~ "/head", commit ~ "\n");
    }

    // 「[Fable 5.2] GitHub says nothing, and nothing stands.」
    auto o = putTree(where, ORIGIN, path);
    check(o.came == Came.unasked && standing(path) is null, "a GitHub that does not say the newest commit it built is said: " ~ treeLine(ORIGIN, path, o));

    // 「[Fable 5.2] The first tree, where nothing stood.」
    headIs(OLD);
    treeFor(OLD, OLD);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.put && o.head == OLD && o.why.length == 0, "a tree is put where nothing stood: " ~ treeLine(ORIGIN, path, o));
    check(standing(path) == OLD && readLink(path ~ "/current") == OLD && exists(path ~ "/current/bin/other"),
        "and the link names it, whole");
    check(!exists(path ~ "/.next") && !exists(path ~ "/.next.tar.gz") && !exists(path ~ "/.head"), "with nothing left beside it");
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.same, "what stands at that commit is left as it is: " ~ treeLine(ORIGIN, path, o));

    // 「[Fable 5.2] Something runs from it, started from the link as a service manager starts it.」
    auto running = spawnProcess([path ~ "/current/bin/other", "wait"]);
    scope (exit) {
        if (!tryWait(running).terminated) {
            kill(running);
            wait(running);
        }
    }
    {
        import core.thread : Thread;
        import core.time : msecs;
        Thread.sleep(300.msecs);
    }
    auto seen = runningUnder(path);
    bool ours;
    foreach (r; seen) if (r.pid == running.processID && commitUnder(rootOf(path), r.exe) == OLD) ours = true;
    check(ours, "what runs from the tree is seen, with the commit whose tree it runs from");

    // 「[Fable 5.2] main moved, and GitHub has not built it.」
    headIs(HEAD);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.unbuilt && standing(path) == OLD, "a head GitHub holds no tree of is said, and what stands stays: " ~ treeLine(ORIGIN, path, o));

    // 「[Fable 5.2] The tree under the head's name is another commit's, then says no commit, then is no tree.」
    treeFor(HEAD, OLD);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.refused && standing(path) == OLD && !exists(path ~ "/.next") && !exists(path ~ "/" ~ HEAD),
        "a tree that says another commit is not put: " ~ treeLine(ORIGIN, path, o));
    treeFor(HEAD, "");
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.refused && standing(path) == OLD, "a tree that says no commit is not put: " ~ treeLine(ORIGIN, path, o));
    write(builds ~ "/" ~ treeOf(ORIGIN, HEAD), "Not Found");
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.refused && standing(path) == OLD && !exists(path ~ "/.next.tar.gz"),
        "what is no tree is not put: " ~ treeLine(ORIGIN, path, o));
    check(!tryWait(running).terminated, "and through all of it what runs kept running");

    // 「[Fable 5.2] The tree of the head.」
    treeFor(HEAD, HEAD);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.put && o.why == OLD && standing(path) == HEAD, "the head's tree is put: " ~ treeLine(ORIGIN, path, o));
    check(exists(path ~ "/" ~ OLD) && isDir(path ~ "/" ~ OLD), "and the tree that stood before is kept beside it");
    check(!tryWait(running).terminated, "what ran from the tree before still runs, from its whole tree");
    auto e = endBefore(path, HEAD);
    check(e.ended == 1 && e.kept == 0, "it is asked to end: " ~ e.ended.to!string ~ " ended");
    bool over;
    foreach (i; 0 .. 50) {
        import core.thread : Thread;
        import core.time : msecs;
        if (tryWait(running).terminated) {
            over = true;
            break;
        }
        Thread.sleep(100.msecs);
    }
    check(over, "and it ended");
    auto again = spawnProcess([path ~ "/current/bin/other", "wait"]);
    scope (exit) {
        if (!tryWait(again).terminated) {
            kill(again);
            wait(again);
        }
    }
    {
        import core.thread : Thread;
        import core.time : msecs;
        Thread.sleep(300.msecs);
    }
    bool fromHead;
    foreach (r; runningUnder(path)) if (r.pid == again.processID && commitUnder(rootOf(path), r.exe) == HEAD) fromHead = true;
    check(fromHead, "started again from the link, it runs from the head's tree");
    e = endBefore(path, HEAD);
    check(e.ended == 0 && !tryWait(again).terminated, "and what runs from the tree that stands is not ended");

    // 「[Fable 5.2] Once more: only the tree before is kept.」
    headIs(NEXT);
    treeFor(NEXT, NEXT);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.put && o.why == HEAD && standing(path) == NEXT, "the next head's tree is put: " ~ treeLine(ORIGIN, path, o));
    check(!exists(path ~ "/" ~ OLD) && exists(path ~ "/" ~ HEAD), "and of the trees before only the last is kept");

    // 「[Fable 5.2] A path mycelia may not write at.」
    o = putTree(where, ORIGIN, "/proc/mycelia-stands-nowhere/other");
    check(o.came == Came.unwritten, "a path that cannot be written at is said: " ~ treeLine(ORIGIN, "/proc/mycelia-stands-nowhere/other", o));

    writefln("stands: %d failed", failed);
    return failed ? 1 : 0;
}
