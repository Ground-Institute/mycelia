module asks_test;

// "Your output, the work you produce must be proven."
//
// 「[Fable 5.2] A far end of this test's own counts the connections it accepts, and answers」
// 「[Fable 5.2] each request with the number of the connection it came in on. Twenty asks one」
// 「[Fable 5.2] after another come in on its first; five requests made the way each was made」
// 「[Fable 5.2] before, a handle each, come in on five more, which is what the count can tell.」

import asks : ask, turn, waitAsks, asked, opened;
import http : Http, ToNode, httpGet;

import core.stdc.stdio : printf, snprintf;
import core.sys.posix.sys.socket : socket, bind, listen, accept, getsockname, AF_INET, SOCK_STREAM, sockaddr, socklen_t;
import core.sys.posix.netinet.in_ : sockaddr_in;
import core.sys.posix.unistd : fork, read, write, close, _exit;
import core.sys.posix.signal : kill, SIGKILL;
import core.sys.posix.sys.wait : waitpid;

// 「[Fable 5.2] The far end: each connection served apart, every request on it answered with」
// 「[Fable 5.2] the connection's number until its asker closes it.」
private void serve(int listener) {
    import core.sys.posix.signal : signal, SIGCHLD, SIG_IGN;
    signal(SIGCHLD, SIG_IGN);
    int connection = 0;
    while (true) {
        auto c = accept(listener, null, null);
        if (c < 0) continue;
        connection++;
        if (fork() != 0) {
            close(c);
            continue;
        }
        char[4096] asked_ = 0;
        size_t n = 0;
        while (true) {
            auto got = read(c, &asked_[n], asked_.length - n);
            if (got <= 0) break;
            n += got;
            // 「[Fable 5.2] A GET is whole at its empty line.」
            if (n < 4 || asked_[n - 4 .. n] != "\r\n\r\n") {
                if (n == asked_.length) break;
                continue;
            }
            n = 0;
            char[16] number = 0;
            auto nl = snprintf(number.ptr, number.length, "%d", connection);
            char[128] answer = 0;
            auto al = snprintf(answer.ptr, answer.length, "HTTP/1.1 200 OK\r\nContent-Length: %d\r\n\r\n%s", nl, number.ptr);
            write(c, answer.ptr, al);
        }
        _exit(0);
    }
}

private __gshared int ended, status;
private __gshared size_t len, whyLen;

private void done(ref const Http r, void*) {
    ended++;
    status = r.status;
    len = r.len;
    whyLen = r.whyLen;
}

private __gshared int failed;

private void check(bool ok, const(char)* what, long got, long wanted) {
    printf("%s %s: %ld, wanted %ld\n", ok ? "ok  ".ptr : "FAIL".ptr, what, got, wanted);
    if (!ok) failed++;
}

private long numberOf(const(char)[] text) {
    long v = 0;
    foreach (c; text) {
        if (c < '0' || c > '9') return -1;
        v = v * 10 + (c - '0');
    }
    return text.length ? v : -1;
}

extern (C) int main() {
    auto listener = socket(AF_INET, SOCK_STREAM, 0);
    sockaddr_in at;
    at.sin_family = AF_INET;
    // 「[Fable 5.2] 127.0.0.1, as the wire carries it; the port is the kernel's to pick.」
    auto address = cast(ubyte*) &at.sin_addr;
    address[0] = 127;
    address[1] = 0;
    address[2] = 0;
    address[3] = 1;
    at.sin_port = 0;
    socklen_t size = sockaddr_in.sizeof;
    if (listener < 0 || bind(listener, cast(sockaddr*) &at, size) != 0 || listen(listener, 16) != 0
        || getsockname(listener, cast(sockaddr*) &at, &size) != 0) {
        printf("FAIL the test's own far end did not start\n");
        return 1;
    }
    auto wire = cast(ubyte*) &at.sin_port;
    int port = (wire[0] << 8) | wire[1];

    auto child = fork();
    if (child == 0) {
        serve(listener);
        _exit(0);
    }
    close(listener);
    scope (exit) {
        int st;
        kill(child, SIGKILL);
        waitpid(child, &st, 0);
    }

    char[64] url = 0;
    auto ul = snprintf(url.ptr, url.length, "http://127.0.0.1:%d/", port);
    char[64] got = 0;

    enum ASKS = 20;
    foreach (i; 0 .. ASKS) {
        if (!ask(url[0 .. ul], ToNode(), got[], 5, &done)) {
            printf("FAIL ask %d was not started\n", i);
            return 1;
        }
        // 「[Fable 5.2] Each waited for before the next, as a pass asks.」
        foreach (_; 0 .. 100) {
            turn();
            if (ended > i) break;
            waitAsks(-1, 100);
        }
        if (ended <= i) {
            printf("FAIL ask %d did not end within ten seconds\n", i);
            return 1;
        }
        if (status != 200) {
            printf("FAIL ask %d was answered %d\n", i, status);
            return 1;
        }
    }
    check(asked() == ASKS, "asks started", cast(long) asked(), ASKS);
    check(opened() == 1, "connections libcurl says it opened for them", cast(long) opened(), 1);
    check(numberOf(got[0 .. len]) == 1, "the connection the far end says the last ask came in on", numberOf(got[0 .. len]), 1);

    // 「[Fable 5.2] An ask with no key to sign with goes unsigned, and what it comes to says why.」
    {
        auto before = ended;
        if (!ask(url[0 .. ul], ToNode("/nowhere/a-key-that-is-not-there".ptr), got[], 5, &done)) {
            printf("FAIL the ask with no key was not started\n");
            return 1;
        }
        foreach (_; 0 .. 100) {
            turn();
            if (ended > before) break;
            waitAsks(-1, 100);
        }
        check(ended > before && status == 200, "the ask with no key was answered", status, 200);
        check(whyLen > 0, "bytes of why it went unsigned, handed to what asked", cast(long) whyLen, 1);
    }

    // 「[Fable 5.2] The way each ask was made before: a handle of its own, and a connection with it.」
    enum BEFORE = 5;
    long last = 0;
    foreach (i; 0 .. BEFORE) {
        auto r = httpGet(url[0 .. ul], ToNode(), got[], 5);
        last = numberOf(got[0 .. r.len]);
    }
    check(last == 1 + BEFORE, "the connection the far end says the last of five handles came in on", last, 1 + BEFORE);

    printf("asks: %d failed\n", failed);
    return failed ? 1 : 0;
}
