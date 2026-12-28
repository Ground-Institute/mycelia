module pushed_run_test;

// "The ERROR is never collapsed, dropped, swallowed, truncated or suppressed;"
// "it lands in front of the user, contextually at the exact point of interaction as it happens."
// 「[Opus 5.6] laye's watch, held open against a laye that is a real listener here: opened, then refused,」
// 「[Opus 5.6] then opened again. What is kept for ground and ag is read after each.」

import core.atomic : atomicLoad, atomicOp;
import core.thread : Thread;
import core.time : msecs, seconds;
import std.conv : to;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, tempDir, write;
import std.path : buildPath;
import std.process : thisProcessID;
import std.socket : InternetAddress, SocketOption, SocketOptionLevel, TcpSocket;
import std.stdio : stderr;
import std.string : indexOf;
import pushed : changedLately, notHeldLately, watchAt;

enum LIST = `{"collected":[{"to":"Mycelia","did":"did:key:z6MkMe","waiting":[]}]}`;
enum LATER = `{"collected":[]}`;
// 「[Opus 5.6] What stands in front of laye answers in lines, with empty ones between.」
enum WORDS = "laye starts again\n\nnothing is served yet\n\n";

shared int answered;

const(char)[] held() { return "a-session"; }

// 「[Opus 5.6] The first opening is held and ends; the next two are refused; the one after is held.」
void laye(TcpSocket listener) {
    foreach (nth; 0 .. 4) {
        auto one = listener.accept();
        char[4096] got;
        one.receive(got[]);
        // 「[Opus 5.6] Later than the list's own second, so a list stamped again is seen to be.」
        if (nth == 1) Thread.sleep(2.seconds);
        const refused = nth == 1 || nth == 2;
        const says = refused ? WORDS : "data: " ~ (nth == 0 ? LIST : LATER) ~ "\n\n";
        one.send("HTTP/1.1 " ~ (refused ? "502 Bad Gateway" : "200 OK") ~ "\r\ncontent-type: "
            ~ (refused ? "text/plain" : "text/event-stream") ~ "\r\nconnection: close\r\n\r\n" ~ says);
        if (nth == 3) {
            atomicOp!"+="(answered, 1);
            Thread.sleep(3.seconds);
        }
        one.close();
        if (nth != 3) atomicOp!"+="(answered, 1);
    }
}

int main() {
    auto dir = buildPath(tempDir(), "mycelia-pushed-test-" ~ thisProcessID.to!string);
    mkdirRecurse(dir);
    auto path = buildPath(dir, "collected");

    auto listener = new TcpSocket;
    listener.setOption(SocketOptionLevel.SOCKET, SocketOption.REUSEADDR, true);
    listener.bind(new InternetAddress("127.0.0.1", InternetAddress.PORT_ANY));
    listener.listen(8);
    auto serving = new Thread(() => laye(listener));
    serving.isDaemon = true;
    serving.start();

    int failed;
    void check(bool so, string what, string kept) {
        if (so) return;
        failed++;
        stderr.writeln("pushed_run_test: ", what, "; kept is: ", kept);
    }
    // 「[Opus 5.6] What is kept once laye has answered this many openings.」
    string keptAfter(int openings) {
        foreach (_; 0 .. 200) {
            if (atomicLoad(answered) >= openings) break;
            Thread.sleep(100.msecs);
        }
        assert(atomicLoad(answered) >= openings, "the watch was not opened again");
        Thread.sleep(500.msecs);
        return exists(path) ? readText(path) : "";
    }
    string textOf(string kept) { return kept[kept.indexOf('\n') + 1 .. $]; }

    const host = "http://127.0.0.1:" ~ (cast(InternetAddress) listener.localAddress).port.to!string;
    assert(watchAt(host, path, &held));

    auto first = keptAfter(1);
    check(textOf(first) == LIST, "what laye said on its watch is not kept", first);
    check(!notHeldLately(), "a watch that was held is said not to be", first);
    // "right now it seems like the way collected messages and release work quite well, like realtime."
    check(changedLately(), "what laye said does not have the row looked at now", first);
    check(!changedLately(), "the row is looked at twice for one change", first);

    auto refused = keptAfter(2);
    check(textOf(refused) != LIST || refused == first, "a refused watch stamped the old list with a new time", refused);
    check(refused.indexOf("502") >= 0, "a refused watch is not said with laye's status", refused);
    check(refused.indexOf("nothing is served yet") >= 0, "a refused watch is not said with laye's words", refused);

    check(!changedLately(), "a refusal is taken for a change", refused);
    check(notHeldLately(), "a refused watch does not have the passes ask at once", refused);
    check(!notHeldLately(), "the passes are told of one refusal twice", refused);

    // 「[Opus 5.6] What the passes bring meanwhile stands: the refusals after the first do not take it away.」
    enum HALF = "1000\n" ~ `{"collected":[],"not_answered":[{"at":"the laye behind it","status":502}]}`;
    write(path, HALF);
    auto still = keptAfter(3);
    check(still == HALF, "a further refusal took away what a pass brought", still);
    check(!notHeldLately(), "every refusal has the passes ask, one every five seconds", still);

    auto again = keptAfter(4);
    check(textOf(again) == LATER, "the watch held again is not kept", again);
    check(changedLately(), "what changed while the watch was shut does not have the row looked at", again);
    // 「[Opus 5.6] The watch's thread has no end, as in mycelia, which has none either: the test leaves with」
    // 「[Opus 5.6] it still in curl, and takes nothing down under it. Ended as a program ends, it crashed」
    // 「[Opus 5.6] after its last check (CI, 2026-12-25 11:20:09 UTC).」
    rmdirRecurse(dir);
    stderr.writeln("pushed_run_test: ", failed, " checks failed");
    import core.sys.posix.unistd : _exit;
    _exit(failed == 0 ? 0 : 1);
    assert(0);
}
