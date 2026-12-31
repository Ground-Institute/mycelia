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
enum LAST = "4444444444444444444444444444444444444444";

static assert(treeOf(ORIGIN, HEAD) == "other-" ~ puts.ARCH ~ "-" ~ puts.OS ~ "-" ~ HEAD ~ ".tar.gz");
static assert(commitUnder("/srv/other/", "/srv/other/" ~ HEAD ~ "/bin/other") == HEAD);
// 「[Opus 5.5] A private project's tree stands sealed beside it, on main's release or a pull request's.」
static assert(sealedOf(ORIGIN) == "o/other-sealed");
static assert(sealedTreeUrl(puts.Where.init, ORIGIN, HEAD)
    == "https://github.com/o/other-sealed/releases/download/built-main/" ~ treeOf(ORIGIN, HEAD) ~ ".sealed");
static assert(sealedTreeUrl(puts.Where.init, ORIGIN, HEAD, 7)
    == "https://github.com/o/other-sealed/releases/download/built-pull-7/" ~ treeOf(ORIGIN, HEAD) ~ ".sealed");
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
    // 「[Opus 5.5] Told to serve, the program in a tree answers 200 to whatever it is asked, as a node's」
    // 「[Opus 5.5] /health does, on a port of its own choosing.」
    if (args.length > 1 && args[1] == "serve") {
        import std.socket : InternetAddress, Socket, TcpSocket;
        auto server = new TcpSocket();
        server.bind(new InternetAddress("127.0.0.1", InternetAddress.PORT_ANY));
        server.listen(8);
        foreach (i; 0 .. 1000) {
            Socket c;
            try c = server.accept(); catch (Exception) return 0;
            char[1024] buf;
            c.receive(buf[]);
            c.send("HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nok");
            c.close();
        }
        return 0;
    }
    // 「[Fable 5.2] Told to hold, it does not end when asked to: as k's node, closing, did not.」
    if (args.length > 1 && args[1] == "hold") {
        import core.stdc.signal : signal, SIG_IGN;
        import core.sys.posix.signal : SIGTERM;
        import core.thread : Thread;
        import core.time : seconds;
        signal(SIGTERM, SIG_IGN);
        Thread.sleep(120.seconds);
        return 0;
    }
    if (args.length > 1 && args[1] == "wait") {
        import core.thread : Thread;
        import core.time : seconds;
        Thread.sleep(120.seconds);
        return 0;
    }
    // "so, think about how it can fail as well"
    // 「[Opus 5.5] A port this process listens on is one listening names, on every machine mycelia」
    // 「[Opus 5.5] runs on: a health a service is required to give is asked on it. On a Mac it named」
    // 「[Opus 5.5] none, and a health required there was never given.」
    {
        import std.algorithm : canFind;
        import std.socket : InternetAddress, Socket, TcpSocket;
        auto open = new TcpSocket();
        scope (exit) open.close();
        open.bind(new InternetAddress("127.0.0.1", InternetAddress.PORT_ANY));
        open.listen(1);
        auto port = (cast(InternetAddress) open.localAddress).port;
        auto heard = listening(thisProcessID);
        assert(heard.canFind(port), "listening names " ~ heard.to!string ~ ", not " ~ port.to!string);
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

    // "you dont kill a node within letting it be for at least 10 minutes, so a session has at least that 10m window to do what it needs to do with its live version with their code."
    // 「[Fable 5.2] What runs from the tree that stands is let be while it is young.」
    auto young = spawnProcess([path ~ "/current/bin/other", "wait"]);
    scope (exit) {
        if (!tryWait(young).terminated) {
            kill(young);
            wait(young);
        }
    }
    {
        import core.thread : Thread;
        import core.time : msecs;
        Thread.sleep(300.msecs);
    }
    auto ran = ranFor(young.processID);
    check(ran >= 0 && ran < 30, "how long a process has run is read: " ~ ran.to!string ~ " s");
    check(youngest(path, NEXT) == ran || youngest(path, NEXT) == ran + 1, "and the youngest of a tree's is found");
    check(youngest(path, OLD) == -1, "a tree nothing runs from has no youngest");
    headIs(LAST);
    treeFor(LAST, LAST);
    o = putTree(where, ORIGIN, path, 0, 600);
    check(o.came == Came.held && standing(path) == NEXT && !exists(path ~ "/" ~ LAST),
        "a head is not put while what runs from the tree that stands is young: " ~ treeLine(ORIGIN, path, o));
    check(!tryWait(young).terminated, "and what runs kept running");

    // "MAKE SURE THE CRASH CANT HAPPEN AGAIN"
    // 「[Fable 5.2] Asked for, it is put; nothing starts from it here, so it does not stay.」
    o = putTree(where, ORIGIN, path, 0, 0);
    check(o.came == Came.put && o.why == NEXT && standing(path) == LAST, "let be no longer, it is put: " ~ treeLine(ORIGIN, path, o));
    e = endBefore(path, LAST);
    bool youngOver;
    foreach (i; 0 .. 50) {
        import core.thread : Thread;
        import core.time : msecs;
        if (tryWait(young).terminated) {
            youngOver = true;
            break;
        }
        Thread.sleep(100.msecs);
    }
    check(e.ended >= 1 && youngOver, "what ran from the tree before is asked to end, and ended");
    auto st = stays(path, LAST, 1, 2);
    check(!st.stayed && st.started == 0, "a tree nothing is started from did not stay: " ~ st.why);
    auto back = putBack(path, NEXT, LAST, st.why);
    check(back is null && standing(path) == NEXT && readLink(path ~ "/current") == NEXT, "the tree before stands again");
    check(unstayed(path, LAST).length > 0 && unstayed(path, NEXT) is null, "and what did not stay is written down: " ~ unstayed(path, LAST));
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.unstayed && standing(path) == NEXT, "it is not put again: " ~ treeLine(ORIGIN, path, o));
    check(putBack(path, OLD, NEXT, "x") !is null && standing(path) == NEXT, "a tree that is not kept is not put back to");

    // 「[Fable 5.2] Asked for by a person, it is tried again; started from, it stays.」
    forgetUnstayed(path);
    o = putTree(where, ORIGIN, path);
    check(o.came == Came.put && standing(path) == LAST, "asked for, it is put again: " ~ treeLine(ORIGIN, path, o));
    auto stayer = spawnProcess([path ~ "/current/bin/other", "wait"]);
    scope (exit) {
        if (!tryWait(stayer).terminated) {
            kill(stayer);
            wait(stayer);
        }
    }
    st = stays(path, LAST, 1, 10);
    check(st.stayed && st.pid == stayer.processID && st.started == 1, "what is started from it and runs on stayed: pid " ~ st.pid.to!string);

    // "why not follow up on it and make Mycelia work for us"
    // 「[Fable 5.2] k, 2026-12-18: the node asked to end ran on, closing, and what keeps it running」
    // 「[Fable 5.2] starts the next only once it is gone. One asked to end that runs on is ended for」
    // 「[Fable 5.2] sure, and what is started then has the whole watch to stay.」
    {
        import core.thread : Thread;
        import core.time : msecs;
        import std.process : Pid;
        kill(stayer);
        wait(stayer);
        auto held = spawnProcess([path ~ "/" ~ NEXT ~ "/bin/other", "hold"]);
        Thread.sleep(500.msecs);
        auto asked = endBefore(path, LAST);
        Thread.sleep(500.msecs);
        check(asked.asked == [held.processID] && !tryWait(held).terminated, "one asked to end that does not end runs on");
        __gshared Pid next;
        auto keeps = new Thread({
            wait(held);
            next = spawnProcess([path ~ "/current/bin/other", "wait"]);
        });
        keeps.start();
        st = stays(path, LAST, 1, 3, asked.asked);
        keeps.join();
        scope (exit) {
            if (next !is null && !tryWait(next).terminated) {
                kill(next);
                wait(next);
            }
        }
        check(st.forced == 1 && st.stayed && next !is null && st.pid == next.processID,
            "it is ended for sure, and what is started once it is gone stayed: " ~ st.why);

        // 「[Fable 5.2] Beside one that stays, one asked to end has the same time, and no more.」
        auto beside = spawnProcess([path ~ "/" ~ NEXT ~ "/bin/other", "hold"]);
        Thread.sleep(500.msecs);
        asked = endBefore(path, LAST);
        st = stays(path, LAST, 1, 3, asked.asked);
        check(st.stayed && st.forced == 1 && wait(beside) != 0, "beside one that stays, it is ended for sure too");

        // 「[Fable 5.2] One that ends as asked is ended by nobody.」
        auto ends = spawnProcess([path ~ "/" ~ NEXT ~ "/bin/other", "wait"]);
        Thread.sleep(500.msecs);
        asked = endBefore(path, LAST);
        st = stays(path, LAST, 1, 3, asked.asked);
        wait(ends);
        check(st.stayed && st.forced == 0 && asked.asked.length == 1, "one that ends as asked is ended by nobody");
    }

    // "but Mycelia could own this"
    // 「[Opus 5.6] A tree whose programs a person starts says so with a file runs-on, as ground's: on l a hook runs」
    // 「[Opus 5.6] from it every few seconds, and a session's ground_sky for as long as the session. The next is put」
    // 「[Opus 5.6] whatever runs from it, and nothing that runs is ended.」
    {
        import core.thread : Thread;
        import core.time : msecs;
        auto tools = root ~ "/srv/tools";
        void runsOnTree(string commit) {
            treeFor(commit, commit);
            write(root ~ "/from-" ~ commit ~ "/runs-on", "");
            auto r = execute(["tar", "-czf", builds ~ "/" ~ treeOf(ORIGIN, commit), "-C", root ~ "/from-" ~ commit, "."]);
            check(r.status == 0, "a tree with runs-on is made: " ~ r.output);
        }
        headIs(OLD);
        runsOnTree(OLD);
        o = putTree(where, ORIGIN, tools);
        check(o.came == Came.put && runsOn(tools, OLD) && !runsOn(path, standing(path)), "a tree says that what runs from it runs on, or does not");
        auto sky = spawnProcess([tools ~ "/current/bin/other", "wait"]);
        scope (exit) {
            if (!tryWait(sky).terminated) kill(sky);
            wait(sky);
        }
        Thread.sleep(300.msecs);
        headIs(HEAD);
        runsOnTree(HEAD);
        o = putTree(where, ORIGIN, tools, 0, 600);
        check(o.came == Came.put && standing(tools) == HEAD, "the next is put while it runs for less than ten minutes: " ~ treeLine(ORIGIN, tools, o));
        auto left = endBefore(tools, HEAD);
        Thread.sleep(300.msecs);
        check(left.ended == 0 && left.kept == 0 && !tryWait(sky).terminated, "and it is not ended");
        // 「[Opus 5.6] The tree put is the one that says it: l's first, seeded before ground said it, does not.」
        treeFor(NEXT, NEXT);
        headIs(NEXT);
        o = putTree(where, ORIGIN, tools);
        left = endBefore(tools, NEXT);
        check(o.came == Came.put && left.ended == 1, "a tree that does not say it has what ran before ended");
    }

    // "and for Mycelia to be able to target a secondary branch for following besides main"
    // 「[Opus 5.5] A branch is asked on its own release; of two, the head written last wins.」
    {
        import std.datetime.systime : SysTime;
        import std.file : setTimes;
        auto stack = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-k-stack";
        auto dev = root ~ "/web/" ~ ORIGIN ~ "/releases/download/built-dev";
        mkdirRecurse(stack);
        mkdirRecurse(dev);
        auto branchPath = root ~ "/srv/branch";
        auto r = execute(["cp", builds ~ "/" ~ treeOf(ORIGIN, HEAD), stack ~ "/"]);
        r = execute(["cp", builds ~ "/" ~ treeOf(ORIGIN, NEXT), dev ~ "/"]);
        write(stack ~ "/head", HEAD ~ "\n");
        write(dev ~ "/head", NEXT ~ "\n");
        setTimes(stack ~ "/head", SysTime.fromUnixTime(1_700_000_000), SysTime.fromUnixTime(1_700_000_000));
        setTimes(dev ~ "/head", SysTime.fromUnixTime(1_700_000_100), SysTime.fromUnixTime(1_700_000_100));

        check(newestOf(where, ORIGIN, ["k-stack"], branchPath) == "k-stack", "one branch is that one, asked nothing");
        check(newestOf(where, ORIGIN, ["k-stack", "dev"], branchPath) == "dev", "of two, the one whose head was written last");
        setTimes(stack ~ "/head", SysTime.fromUnixTime(1_700_000_200), SysTime.fromUnixTime(1_700_000_200));
        check(newestOf(where, ORIGIN, ["k-stack", "dev"], branchPath) == "k-stack", "and when the other builds, it");
        check(newestOf(where, ORIGIN, ["gone", "dev"], branchPath) == "dev", "a branch with no release is passed over");
        // "Mycelia just needs to be honest about why its not doing something (yet) and how long it takes and what is still in progrss"
        // 「[Opus 5.5] A branch followed and never built is said, not passed over in silence.」
        {
            import std.string : indexOf;
            string passed;
            check(newestOf(where, ORIGIN, ["gone", "dev"], branchPath, passed) == "dev", "a branch with no release is passed over, and said");
            check(passed.length > "gone ".length && passed[0 .. "gone ".length] == "gone " && passed.indexOf("dev") < 0,
                "what was passed over names gone and why, and not dev: " ~ passed);
            newestOf(where, ORIGIN, ["k-stack", "dev"], branchPath, passed);
            check(passed.length == 0, "two that both build pass none over: " ~ passed);
            newestOf(where, ORIGIN, ["gone"], branchPath, passed);
            check(passed.length == 0, "one branch is asked nothing, so none is passed over: " ~ passed);
        }

        o = putTree(where, ORIGIN, branchPath, 0, 0, "k-stack");
        check(o.came == Came.put && standing(branchPath) == HEAD, "a branch's tree is put from its release: " ~ treeLine(ORIGIN, branchPath, o, 0, "k-stack"));

        // "this solves K"
        // 「[Opus 5.5] A service that requires another's run of a commit waits until that one ran it.」
        auto devkq = root ~ "/srv/devkq";
        mkdirRecurse(devkq);
        string delegate(string) allowed = (string commit) {
            return stands.ran(devkq, commit).length ? null : "devkq has not run it as K requires";
        };
        o = putTree(where, ORIGIN, branchPath, 0, 0, "dev", allowed);
        check(o.came == Came.waits && standing(branchPath) == HEAD,
            "what devkq did not run waits: " ~ treeLine(ORIGIN, branchPath, o, 0, "dev"));
        noteRan(devkq, NEXT, "/health gave 200 for 30 s");
        check(stands.ran(devkq, NEXT).length > 0 && stands.ran(devkq, HEAD) is null, "what ran is written down: " ~ stands.ran(devkq, NEXT));
        o = putTree(where, ORIGIN, branchPath, 0, 0, "dev", allowed);
        check(o.came == Came.put && standing(branchPath) == NEXT, "once devkq ran it, it is put: " ~ treeLine(ORIGIN, branchPath, o, 0, "dev"));
    }

    // 「[Opus 5.5] Health: what is asked answers the status for as long as is asked, or it is said」
    // 「[Opus 5.5] what it answered and when. A server here answers 200 three times, then nothing.」
    {
        import core.thread : Thread;
        import std.socket : InternetAddress, Socket, TcpSocket;
        auto server = new TcpSocket();
        server.bind(new InternetAddress("127.0.0.1", InternetAddress.PORT_ANY));
        server.listen(4);
        auto port = (cast(InternetAddress) server.localAddress).port;
        shared int answers = 0;
        auto t = new Thread({
            foreach (i; 0 .. 3) {
                Socket c;
                try c = server.accept(); catch (Exception) return;
                char[1024] buf;
                c.receive(buf[]);
                c.send("HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nok");
                c.close();
                import core.atomic : atomicOp;
                atomicOp!"+="(answers, 1);
            }
            server.close();
        });
        t.start();
        auto url = "http://127.0.0.1:" ~ port.to!string ~ "/health";
        auto said_ = healthy(path, LAST, url, 200, 1);
        check(said_ is null, "answered 200 for 1 s, it is healthy");
        said_ = healthy(path, LAST, url, 200, 30);
        check(said_ !is null && answers == 3, "answering nothing before 30 s, it is not: " ~ said_);
        t.join();
    }

    // "so, think about how it can fail as well"
    // 「[Opus 5.5] A health that is a path, as K requires of devkq: asked of the ports a process of the」
    // 「[Opus 5.5] tree that stands listens on, found through the tree and not told.」
    {
        import core.thread : Thread;
        import core.time : msecs;
        auto server = spawnProcess([path ~ "/current/bin/other", "serve"]);
        scope (exit) {
            kill(server);
            wait(server);
        }
        foreach (i; 0 .. 100) {
            if (listening(server.processID).length) break;
            Thread.sleep(100.msecs);
        }
        auto said_ = healthy(path, LAST, "/health", 200, 2);
        check(said_ is null, "a health that is a path is asked of the port the tree's process listens on: " ~ said_);
    }

    // "we always want to let a healthy server run for 5m before it next decides to switch again"
    // "It means i want both, the 10m from start and the 5m since healthy, so QNTX is given 5m at least to do things before it get's killed again."
    // 「[Opus 5.5] Since when what stands answers /health is written as it is watched; a head is not put」
    // 「[Opus 5.5] while that is shorter than the service's healthy_for, and is once it does not answer.」
    {
        import core.thread : Thread;
        import core.time : msecs;
        check(healthyRan(path, LAST) == -1, "what was never watched has not been healthy");
        auto server = spawnProcess([path ~ "/current/bin/other", "serve"]);
        scope (exit) {
            if (!tryWait(server).terminated) {
                kill(server);
                wait(server);
            }
        }
        foreach (i; 0 .. 100) {
            if (listening(server.processID).length) break;
            Thread.sleep(100.msecs);
        }
        noteHealth(path);
        auto ran_ = healthyRan(path, LAST);
        check(ran_ >= 0 && ran_ < 30, "answering /health, since when is written: " ~ ran_.to!string ~ " s");
        noteHealth(path);
        check(healthyRan(path, LAST) >= ran_, "and watched again, it is not written anew");
        // 「[Opus 5.5] On k, 2026-12-19, K had answered since 09:40:46, and a command run from its tree made」
        // 「[Opus 5.5] mycelia say at 10:19:54 and 10:39:56 that it had for 6 s and for 0 s.」
        Thread.sleep(3000.msecs);
        auto command = spawnProcess([path ~ "/current/bin/other", "wait"]);
        Thread.sleep(300.msecs);
        ran_ = healthyRan(path, LAST);
        kill(command);
        wait(command);
        check(ran_ >= 2, "a command run from its tree does not make it young: " ~ ran_.to!string ~ " s");
        kill(server);
        wait(server);
        server = spawnProcess([path ~ "/current/bin/other", "serve"]);
        foreach (i; 0 .. 100) {
            if (listening(server.processID).length) break;
            Thread.sleep(100.msecs);
        }
        ran_ = healthyRan(path, LAST);
        check(ran_ >= 0 && ran_ < 2, "started again, it begins anew: " ~ ran_.to!string ~ " s");
        headIs(NEXT);
        treeFor(NEXT, NEXT);
        o = putTree(where, ORIGIN, path, 0, 0, "main", null, 300);
        check(o.came == Came.held && standing(path) == LAST && !tryWait(server).terminated,
            "a head is not put while what stands has been healthy for less than its healthy_for: " ~ treeLine(ORIGIN, path, o));
        kill(server);
        wait(server);
        noteHealth(path);
        check(healthyRan(path, LAST) == -1, "what no longer answers is not healthy, and its since is gone");
        o = putTree(where, ORIGIN, path, 0, 0, "main", null, 300);
        check(o.came == Came.put && standing(path) == NEXT, "and what is not healthy holds nothing: " ~ treeLine(ORIGIN, path, o));
    }

    // "If steal is occurring, Mycelia prefers not to deploy."
    // 「[Opus 5.5] A tree is not fetched while the machine's time is stolen, and is put once it is not.」
    // 「[Opus 5.5] Where nothing stands, nothing is spared by waiting, and it is put.」
    {
        import puts : stolenOver;
        headIs(LAST);
        treeFor(LAST, LAST);
        o = putTree(where, ORIGIN, path, 0, 0, "main", null, 0, stolenOver(0.563, 5));
        check(o.came == Came.held && o.why == "steal over the last minute is 56.3%, over max_steal, 5%" && standing(path) == NEXT && !exists(path ~ "/.next.tar.gz"),
            "a head is not put while the machine's time is stolen: " ~ treeLine(ORIGIN, path, o));
        o = putTree(where, ORIGIN, root ~ "/fresh", 0, 0, "main", null, 0, stolenOver(0.563, 5));
        check(o.came == Came.put && standing(root ~ "/fresh") == LAST, "where nothing stands it is put: " ~ treeLine(ORIGIN, root ~ "/fresh", o));
        o = putTree(where, ORIGIN, path, 0, 0, "main", null, 0, stolenOver(0.002, 5));
        check(o.came == Came.put && standing(path) == LAST, "and once it is not stolen, the head is put: " ~ treeLine(ORIGIN, path, o));
    }

    // 「[Fable 5.2] A path mycelia may not write at.」
    o = putTree(where, ORIGIN, "/proc/mycelia-stands-nowhere/other");
    check(o.came == Came.unwritten, "a path that cannot be written at is said: " ~ treeLine(ORIGIN, "/proc/mycelia-stands-nowhere/other", o));

    writefln("stands: %d failed", failed);
    return failed ? 1 : 0;
}
