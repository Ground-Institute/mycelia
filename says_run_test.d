module says_run_test;

// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
// "its loop can stall ?"
// 「[Opus 5.6] The door that says what the machine says, opened in a folder of the test's own and called」
// 「[Opus 5.6] at as a node calls. The test is mycelia's loop, and does nothing for a caller.」

import core.stdc.stdio : printf;
import says : answerInto, answers, doorOf, keep, OF_SYSTEM, OLD, openAt;
import std.conv : text;

__gshared int failed;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

// 「[Opus 5.6] A caller let in at path; below 0 when it was not.」
int called(string path) {
    import core.sys.posix.sys.socket : AF_UNIX, connect, sockaddr, socket, SOCK_STREAM;
    import core.sys.posix.sys.un : sockaddr_un;
    import core.sys.posix.unistd : close;
    auto fd = socket(AF_UNIX, SOCK_STREAM, 0);
    sockaddr_un at;
    at.sun_family = AF_UNIX;
    foreach (i, c; path) at.sun_path[i] = c;
    if (connect(fd, cast(sockaddr*) &at, cast(uint) sockaddr_un.sizeof) == 0) return fd;
    close(fd);
    return -1;
}

// 「[Opus 5.6] Whether a caller is told something, or let go, within so many milliseconds.」
bool answered(int fd, int ms) {
    import core.sys.posix.poll : poll, pollfd, POLLIN;
    pollfd p;
    p.fd = fd;
    p.events = POLLIN;
    return poll(&p, 1, ms) > 0;
}

// 「[Opus 5.6] Everything a caller is told until it is let go.」
string told(int fd) {
    import core.sys.posix.unistd : close, read;
    char[4096] got = void;
    size_t n;
    while (n < got.length) {
        auto r = read(fd, &got[n], got.length - n);
        if (r <= 0) break;
        n += r;
    }
    close(fd);
    return got[0 .. n].idup;
}

int main() {
    import core.stdc.time : time;
    import core.sys.posix.unistd : close, getpid;
    import held : awake, nowAt;
    import machine : beat;
    import ready : NOT_READY, OVERLOADED, READY, WORKING;
    import std.algorithm : canFind, endsWith, startsWith;
    import std.file : exists, getAttributes, mkdirRecurse, rmdirRecurse, tempDir;
    import std.json : parseJSON;
    import unbroken : unbroken;
    unbroken();

    check(doorOf("/var/lib/mycelia", 0) == OF_SYSTEM, "the system's own mycelia opens where every user comes");
    check(doorOf("/home/k", 1000) == "/home/k/.local/state/ug/says.sock", "a person's opens in that person's home");
    check(doorOf("/home/k/", 1000) == "/home/k/.local/state/ug/says.sock", "written with a slash or without");

    auto home = text("/tmp/mycelia-says-", getpid());
    mkdirRecurse(home);
    scope (exit) rmdirRecurse(home);
    auto path = doorOf(home, 1000);
    string why;
    auto door = openAt(path, why);
    check(door >= 0, "the door opens, its folders made on the way: " ~ why);
    check(path.exists && (getAttributes(path) & 511) == 438, "for every user who can come there");

    check(answers(door), "and has a thread of its own");

    // 「[Opus 5.6] A mycelia that just started has not read the machine: on k on 2026-12-26 at 04:18:24 its」
    // 「[Opus 5.6] node was told so, and took jobs without it, for a reading that came within the second.」
    char[4096] whole = void;
    nowAt("asked systemd");
    check(whole[0 .. answerInto(whole[], awake(), false)]
        == "0\nmycelia has not read the machine yet: its loop is held while it asked systemd\n", "a machine not read yet says that, and why");
    auto early = called(path);
    check(!answered(early, 300), "and a caller waits for the first reading");
    auto was = cast(long) time(null);
    beat(home, was);
    keep();
    auto said = told(early);
    check(said.startsWith("200\n{"), "which says what the machine has");
    if (said.startsWith("200\n{")) {
        auto reading = parseJSON(said[4 .. $]);
        check(reading["at"].integer == was, "with when it was read");
        check([READY, WORKING, NOT_READY, OVERLOADED].canFind(reading["says"].str), "and its sentence: " ~ reading["says"].str);
        check(reading["says"].str == READY || ("why" in reading) !is null, "with why, where it takes no work: "
            ~ ("why" in reading ? reading["why"].str : ""));
    }

    // 「[Opus 5.6] What mycelia puts begins and ends between two readings, and is said at once. A machine that」
    // 「[Opus 5.6] is not ready of itself says that first: a Mac of GitHub's is, and this one while its person is at it.」
    auto still = whole[0 .. answerInto(whole[], awake(), false)].idup;
    auto putting = whole[0 .. answerInto(whole[], awake(), true)].idup;
    check(still == said, "what was kept is said as it was");
    if (still.canFind(`{"says":"` ~ READY ~ `"`))
        check(putting.canFind("mycelia asks what to put, and puts it"), "what it puts is said without a reading after it");
    else check(putting == still, "what it puts gives way to why the machine itself takes no work: " ~ putting);

    // 「[Opus 5.6] The loop is at one step, and gets no further.」
    nowAt("asked systemd");
    auto within = whole[0 .. answerInto(whole[], awake() + OLD - 1, false)].idup;
    check(within == said, "a loop that is held a while is not noticed");
    auto after = whole[0 .. answerInto(whole[], awake() + OLD + 1, false)].idup;
    check(after.startsWith("0\nmycelia has not read the machine for 3") && after.canFind("its loop is held while it asked systemd"),
        "past that it is said, and what holds it: " ~ after);

    // 「[Opus 5.6] One that says nothing and stays is let go like the others, and the next is answered.」
    auto from = awake();
    auto stays = called(path);
    check(told(called(path)).startsWith("200\n"), "a caller that stays holds up no other");
    close(stays);
    close(called(path));
    check(told(called(path)).startsWith("200\n"), "one that left before its answer ends nothing");
    foreach (_; 0 .. 500) if (!told(called(path)).startsWith("200\n")) failed++;
    auto took = awake() - from;
    check(took < 2, text("and five hundred after each other are answered in ", took, " s"));

    // 「[Opus 5.6] Kept over and over while it is handed out: what is handed out is one reading, whole.」
    {
        import core.atomic : atomicLoad, atomicStore;
        import core.thread : Thread;
        shared bool done;
        auto keeps = new Thread({ while (!atomicLoad(done)) keep(); });
        keeps.start();
        int torn, handed;
        auto until = awake() + 1;
        while (awake() < until) {
            auto one = whole[0 .. answerInto(whole[], awake(), (handed & 1) == 1)];
            if (!one.startsWith("200\n{") || !one.endsWith("}\n") || one[4 .. $].canFind("200\n")) torn++;
            handed++;
        }
        atomicStore(done, true);
        keeps.join();
        check(torn == 0 && handed > 1000, text("of ", handed, " handed out while others were kept, ", torn, " were not whole"));
    }

    auto again = openAt(path, why);
    check(again >= 0 && answers(again) && told(called(path)).startsWith("200\n"), "a mycelia started again opens the door again");
    check(!exists(path ~ ".next"), "and leaves nothing beside it");
    auto refused = openAt(text(home, "/", "a-name-that-is-far-longer-than-any-place-a-socket-may-have-on-a-machine-of-any-kind-we-run-mycelia-on", ".sock"), why);
    check(refused < 0 && why.canFind("longer than"), "a place no socket can have is said: " ~ why);

    printf("says: %d failed\n", failed);
    return failed ? 1 : 0;
}
