module asks;

// "Today each mycelia pulls and mycelia pass is its own process and opens its own connection"
// "but this just sounds stupid."
// "fix it please?"
//
// 「[Fable 5.2] What mycelia asks of a node is asked from the one mycelia, in its own loop.」
// 「[Fable 5.2] libcurl's multi handle keeps the connection to each node it has reached and」
// 「[Fable 5.2] sends the next ask over it, so a connection is opened when none is kept and」
// 「[Fable 5.2] not once an ask. On l, 2026-12-03, the line lost packets: opening took 1.5 to」
// 「[Fable 5.2] 4.7 s, one in ten never opened, and 422 asks ended with no answer.」

import http : Http, Held, ToNode, Abort, dress, settle, WEB;

extern (C) {
    void* curl_easy_init();
    int curl_easy_setopt(void* handle, int option, ...);
    int curl_easy_getinfo(void* handle, int info, ...);
    void curl_easy_cleanup(void* handle);
    void* curl_multi_init();
    int curl_multi_add_handle(void* multi, void* easy);
    int curl_multi_remove_handle(void* multi, void* easy);
    int curl_multi_perform(void* multi, int* running);
    int curl_multi_poll(void* multi, WaitFd* extra, uint extras, int timeoutMs, int* fds);
    Msg* curl_multi_info_read(void* multi, int* left);
}

// 「[Fable 5.2] libcurl 8.22.0's, read off its multi.h: curl_waitfd and CURLMsg.」
struct WaitFd {
    int fd;
    short events;
    short revents;
}

private struct Msg {
    int msg;
    void* easy;
    union {
        void* whatever;
        int result;
    }
}

private enum {
    CURLOPT_TCP_KEEPALIVE  = 213,
    CURLOPT_PIPEWAIT       = 237,
    CURLINFO_EFFECTIVE_URL = 0x100000 + 1,
    CURLINFO_NUM_CONNECTS  = 0x200000 + 26,
    CURL_WAIT_POLLIN       = 1,
    CURLMSG_DONE           = 1,
}

// 「[Fable 5.2] What an ask came to, handed to the one that asked, from turn().」
alias Done = void function(ref const Http r, void* who);

private struct Out {
    void* easy;
    Held held;
    Done done;
    void* who;
}

// 「[Fable 5.2] How many asks are out at once: a pass's one, and each session's pull requests.」
enum OUT_AT_ONCE = 32;

private __gshared Out[OUT_AT_ONCE] out_;
private __gshared void* multi;
private __gshared ulong asked_, opened_;

// 「[Fable 5.2] How many asks were started, and how many connections were opened for them.」
ulong asked() { return asked_; }
ulong opened() { return opened_; }

// 「[Fable 5.2] A GET of a node, started. False when it was not: `done` is then never called.」
// 「[Fable 5.2] The answer goes into dest, which stays the caller's to leave alone until」
// 「[Fable 5.2] `done` is called.」
bool ask(const(char)[] url, ToNode node, char[] dest, int timeoutSec, Done done, void* who = null) {
    if (multi is null) multi = curl_multi_init();
    if (multi is null) return false;
    foreach (ref o; out_) {
        if (o.easy !is null) continue;
        auto h = curl_easy_init();
        if (h is null) return false;
        Http r;
        o.held = Held.init;
        if (!dress(h, o.held, r, url, null, false, null, true, null, dest, timeoutSec, WEB,
                   Abort.init, node.key, node.audience)) {
            // 「[Fable 5.2] Frees what dress had made of it.」
            settle(h, r.code, o.held, r);
            curl_easy_cleanup(h);
            return false;
        }
        // 「[Fable 5.2] An ask made while another is out to the same node waits to share its」
        // 「[Fable 5.2] connection, where the node speaks HTTP/2, before it opens one more.」
        curl_easy_setopt(h, CURLOPT_PIPEWAIT, 1L);
        // 「[Fable 5.2] A kept connection the far end has dropped is found by the kernel.」
        curl_easy_setopt(h, CURLOPT_TCP_KEEPALIVE, 1L);
        if (curl_multi_add_handle(multi, h) != 0) {
            settle(h, -1, o.held, r);
            curl_easy_cleanup(h);
            return false;
        }
        o.easy = h;
        o.done = done;
        o.who = who;
        asked_++;
        return true;
    }
    return false;
}

// 「[Fable 5.2] The scheme and host an ask went to, for mycelia's log: no path, which names a session.」
private const(char)[] originOf(const(char)* url) {
    if (url is null) return "a node";
    size_t n = 0, slashes = 0;
    while (url[n] != 0) {
        if (url[n] == '/' && ++slashes == 3) break;
        n++;
    }
    return url[0 .. n];
}

// 「[Fable 5.2] Moves every ask along, and hands each that ended to the one that asked.」
void turn() {
    if (multi is null) return;
    int running;
    curl_multi_perform(multi, &running);
    while (true) {
        int left;
        auto m = curl_multi_info_read(multi, &left);
        if (m is null) return;
        if (m.msg != CURLMSG_DONE) continue;
        // 「[Fable 5.2] The message is libcurl's until the handle is removed.」
        auto easy = m.easy;
        auto code = m.result;
        foreach (ref o; out_) {
            if (o.easy !is easy) continue;
            long made = 0;
            curl_easy_getinfo(easy, CURLINFO_NUM_CONNECTS, &made);
            if (made > 0) {
                // 「[Fable 5.2] Said each time, so how often the connection is lost is on record.」
                import core.stdc.stdio : fprintf, stderr;
                opened_ += made;
                const(char)* url = null;
                curl_easy_getinfo(easy, CURLINFO_EFFECTIVE_URL, &url);
                auto at = originOf(url);
                fprintf(stderr, "mycelia: opened a connection to %.*s: %llu opened for %llu asks\n",
                    cast(int) at.length, at.ptr, opened_, asked_);
            }
            Http r;
            settle(easy, code, o.held, r);
            curl_multi_remove_handle(multi, easy);
            // 「[Fable 5.2] The connection stays with the multi handle, kept for the next ask.」
            curl_easy_cleanup(easy);
            auto done = o.done;
            auto who = o.who;
            // 「[Fable 5.2] Free before `done`, which may ask again.」
            o.easy = null;
            o.done = null;
            o.who = null;
            if (done !is null) done(r, who);
            break;
        }
    }
}

// 「[Fable 5.2] Waits up to ms for bytes on any ask, or for fd to have a caller; fd below 0」
// 「[Fable 5.2] is no fd. True when fd has one.」
bool waitAsks(int fd, int ms) {
    if (multi is null) multi = curl_multi_init();
    if (multi is null) {
        // 「[Fable 5.2] Nothing can be out without it, so this is a wait on fd alone.」
        import core.sys.posix.poll : poll, pollfd, POLLIN;
        import core.sys.posix.unistd : usleep;
        if (fd < 0) { usleep(ms * 1000); return false; }
        pollfd p;
        p.fd = fd;
        p.events = POLLIN;
        return poll(&p, 1, ms) > 0 && (p.revents & POLLIN) != 0;
    }
    WaitFd w;
    w.fd = fd;
    w.events = CURL_WAIT_POLLIN;
    int n;
    curl_multi_poll(multi, fd >= 0 ? &w : null, fd >= 0 ? 1 : 0, ms, &n);
    return fd >= 0 && (w.revents & CURL_WAIT_POLLIN) != 0;
}
