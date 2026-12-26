module says_run_test;

// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
// 「[Opus 5.6] The door that says what the machine says, opened in a folder of the test's own and called」
// 「[Opus 5.6] at as a node calls.」

import core.stdc.stdio : printf;
import says : answer, doorOf, OF_SYSTEM, openAt;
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
    import asks : firstAsking, waitAsks;
    import core.stdc.time : time;
    import core.sys.posix.unistd : close, getpid;
    import machine : beat;
    import ready : NOT_READY, OVERLOADED, READY, WORKING;
    import std.algorithm : canFind, startsWith;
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

    check(firstAsking([-1, door], 50) == -1, "nobody has called");
    auto early = called(path);
    check(early >= 0 && firstAsking([-1, door], 1000) == 1, "a caller is seen, and at which door");
    answer(door);
    check(told(early) == "0\nmycelia has not read the machine yet\n", "a machine not read yet says that");

    auto was = cast(long) time(null);
    beat(home, was);
    auto one = called(path);
    answer(door);
    auto said = told(one);
    check(said.startsWith("200\n{"), "one that is read says what it has");
    if (said.startsWith("200\n{")) {
        auto reading = parseJSON(said[4 .. $]);
        check(reading["at"].integer == was, "with when it was read");
        check([READY, WORKING, NOT_READY, OVERLOADED].canFind(reading["says"].str), "and its sentence: " ~ reading["says"].str);
        check(reading["says"].str == READY || ("why" in reading) !is null, "with why, where it takes no work");
    }

    // 「[Opus 5.6] One that says nothing and stays is let go like the others, and the next is answered.」
    auto stays = called(path), next = called(path);
    auto from = time(null);
    answer(door);
    answer(door);
    check(told(next).startsWith("200\n") && time(null) - from < 2, "a caller that stays holds up no other");
    close(stays);

    auto left = called(path);
    close(left);
    answer(door);
    auto after = called(path);
    answer(door);
    check(told(after).startsWith("200\n"), "one that left before its answer ends nothing");
    answer(door);
    check(true, "and a door nobody stands at is not waited on");

    auto again = openAt(path, why);
    auto back = called(path);
    answer(again);
    check(again >= 0 && told(back).startsWith("200\n"), "a mycelia started again opens the door again");
    check(!exists(path ~ ".next"), "and leaves nothing beside it");
    auto refused = openAt(text(home, "/", "a-name-that-is-far-longer-than-any-place-a-socket-may-have-on-a-machine-of-any-kind-we-run-mycelia-on", ".sock"), why);
    check(refused < 0 && why.canFind("longer than"), "a place no socket can have is said: " ~ why);

    printf("says: %d failed\n", failed);
    return failed ? 1 : 0;
}
