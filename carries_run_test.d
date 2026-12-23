module carries_run_test;

// 「[Fable 5.2] mycelia carries what waits in a ground to a node that is a real listener here: each list」
// 「[Fable 5.2] posted signed as ground wrote it, and the node's answer given back to that ground whole.」

import carries;
import core.thread : Thread;
import core.time : msecs, seconds;
import std.algorithm.searching : canFind, startsWith;
import std.conv : octal, to;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, setAttributes, tempDir, write;
import std.path : buildPath;
import std.process : environment;
import std.socket : InternetAddress, Socket, SocketOption, SocketOptionLevel, SocketSet, TcpSocket;
import std.string : indexOf, splitLines, strip, toLower;

struct Heard {
    string path;
    string[] headers;
    string said;
}

// 「[Fable 5.2] A node that answers each list with the next status and answer it was given.」
final class Node {
    TcpSocket listener;
    ushort port;
    Heard[] heard;
    // 「[Fable 5.2] The origin this node holds itself at, as it says it where a node says what it is. Empty: it says none.」
    string origin;
    int askedWhatItIs;
    int[] statuses;
    string[] answers;
    Thread serving;
    bool over;

    this() {
        listener = new TcpSocket;
        listener.setOption(SocketOptionLevel.SOCKET, SocketOption.REUSEADDR, true);
        listener.bind(new InternetAddress("127.0.0.1", InternetAddress.PORT_ANY));
        listener.listen(8);
        port = (cast(InternetAddress) listener.localAddress).port;
        serving = new Thread(&serve);
        serving.start();
    }

    void serve() {
        while (!over) {
            auto waiting = new SocketSet;
            waiting.add(listener);
            if (Socket.select(waiting, null, null, 100.msecs) <= 0) continue;
            auto one = listener.accept();
            one.setOption(SocketOptionLevel.SOCKET, SocketOption.RCVTIMEO, 5.seconds);
            string got;
            char[8192] buf;
            ptrdiff_t head = -1;
            size_t length = 0;
            while (true) {
                const n = one.receive(buf[]);
                if (n <= 0) break;
                got ~= buf[0 .. n].idup;
                if (head < 0) {
                    head = got.indexOf("\r\n\r\n");
                    if (head >= 0)
                        foreach (line; got[0 .. head].splitLines)
                            if (line.toLower.startsWith("content-length:")) length = line[15 .. $].strip.to!size_t;
                }
                if (head >= 0 && got.length >= head + 4 + length) break;
            }
            Heard h;
            auto lines = got[0 .. head].splitLines;
            h.path = lines[0][lines[0].indexOf(" ") + 1 .. lines[0].indexOf(" HTTP")];
            if (lines[0].startsWith("GET ")) {
                askedWhatItIs++;
                const says = h.path == "/.well-known/oauth-authorization-server" && origin.length
                    ? `{"issuer":"` ~ origin ~ `","did":"did:key:z6Mknode"}` : `{"error":"not found"}`;
                one.send("HTTP/1.1 " ~ (origin.length ? "200" : "404") ~ " X\r\ncontent-type: application/json\r\ncontent-length: "
                    ~ says.length.to!string ~ "\r\nconnection: close\r\n\r\n" ~ says);
                one.close();
                continue;
            }
            h.headers = lines[1 .. $].dup;
            h.said = got[head + 4 .. head + 4 + length];
            const at = heard.length;
            heard ~= h;
            const status = at < statuses.length ? statuses[at] : 200;
            const answer = at < answers.length ? answers[at] : "{}";
            one.send("HTTP/1.1 " ~ status.to!string ~ " X\r\ncontent-type: application/json\r\ncontent-length: "
                ~ answer.length.to!string ~ "\r\nconnection: close\r\n\r\n" ~ answer);
            one.close();
        }
    }

    void stop() {
        over = true;
        serving.join();
        listener.close();
    }
}

// 「[Fable 5.2] A ground that hands out the lists it was given, one a pass, and keeps what it was answered.」
// 「[Fable 5.2] Its output stays open while it reads, as it does through ssh: on t, 2026-12-23, a far side」
// 「[Fable 5.2] that closed its output was not seen to have, so a list ends at its line and not at the end of output.」
string groundAt(string dir, string[] lists) {
    if (exists(dir)) rmdirRecurse(dir);
    mkdirRecurse(dir);
    foreach (i, l; lists) write(buildPath(dir, "list." ~ (i + 1).to!string), l);
    auto path = buildPath(dir, "ground");
    write(path, "#!/bin/sh\nD='" ~ dir ~ "'\nn=$(cat \"$D/n\" 2>/dev/null || echo 0); n=$((n+1)); echo $n > \"$D/n\"\n"
        ~ "echo \"$*\" > \"$D/asked.$n\"\n"
        ~ "if [ -f \"$D/list.$n\" ]; then cat \"$D/list.$n\"; echo; else echo '[]'; fi\ncat > \"$D/answer.$n\"\n"
        ~ "[ -f \"$D/list.$n\" ] && [ ! -s \"$D/answer.$n\" ] && exit 1\nexit 0\n");
    setAttributes(path, octal!700);
    return path;
}

// 「[Fable 5.2] Who the signature a request went with is for, as its claims say it.」
string[] signedFor(Heard h) {
    import std.algorithm.iteration : map;
    import std.array : array, split;
    import std.base64 : Base64URLNoPadding;
    import std.json : parseJSON;
    foreach (l; h.headers)
        if (l.toLower.startsWith("authorization: signed ")) {
            auto claims = parseJSON(cast(string) Base64URLNoPadding.decode(l[22 .. $].strip.split(".")[1]));
            return claims["aud"].array.map!(a => a.str).array;
        }
    return null;
}

void main() {
    import sacred_error : SacredError;
    static import dq.sign;

    auto dir = buildPath(tempDir(), "mycelia-carries-test");
    if (exists(dir)) rmdirRecurse(dir);
    mkdirRecurse(dir);
    scope (exit) rmdirRecurse(dir);
    auto home = buildPath(dir, "home");
    mkdirRecurse(home);
    environment["HOME"] = home;
    {
        dq.sign.Key key;
        SacredError why;
        scope (exit) why.release();
        assert(dq.sign.keepKey((home ~ "/.qntx/key\0").ptr, key, why), "a key for the test was made");
    }

    enum one = `[{"id":"a","predicates":["ritual:rite"]},{"id":"b","predicates":["Stop"]}]`;
    enum two = `[{"id":"c","predicates":["hook:cost"]}]`;
    enum stored2 = `{"results":[{"status":201,"answer":{"id":"a","status":"created"}},{"status":201,"answer":{"id":"b","status":"created"}}]}`;
    enum stored1 = `{"results":[{"status":201,"answer":{"id":"c","status":"created"}}]}`;

    // 「[Fable 5.2] Two lists wait: each is posted as it was handed out, and its answer goes back whole.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        // 「[Fable 5.2] On t, 2026-12-23, k answered a list that came through q: 401, "the signature was not」
        // 「[Fable 5.2] admitted: the signature is for [did:key:z6Mkh24w...], and this node is did:key:z6MkqdYX...".」
        // 「[Fable 5.2] A node admits a key's own signature only for the origin it holds itself at, and k is」
        // 「[Fable 5.2] reached at another: the node is asked that origin once, and each list is signed for it.」
        node.origin = "http://k.localhost:8770";
        node.answers = [stored2, stored1];
        auto g = buildPath(dir, "g1");
        auto ground = groundAt(g, [one, two]);
        auto c = carry([ground], "http://127.0.0.1:" ~ node.port.to!string, 64);
        assert(c.why is null, c.why);
        assert(c.rows == 3 && c.stored == 3 && c.passes == 2, c.to!string);
        assert(node.heard.length == 2);
        assert(node.heard[0].said == one && node.heard[1].said == two, "as ground wrote them");
        foreach (h; node.heard) {
            assert(h.path == "/api/attestations", h.path);
            assert(h.headers.canFind!(l => l.toLower.startsWith("authorization: signed ")), "it goes signed by mycelia's key");
            assert(signedFor(h) == ["http://k.localhost:8770"], signedFor(h).to!string);
        }
        assert(node.askedWhatItIs == 1, "asked once for both lists");
        assert(readText(buildPath(g, "asked.1")).strip == "handed 64");
        assert(readText(buildPath(g, "answer.1")) == stored2 && readText(buildPath(g, "answer.2")) == stored1);
        assert(readText(buildPath(g, "answer.3")) == "", "a ground with nothing waiting is answered nothing");
    }

    // "Keep every row until K has answered it was stored."
    // 「[Fable 5.2] A node that does not serve the list: ground is answered nothing, so its rows wait, and」
    // 「[Fable 5.2] what the node said is said whole. No further list is asked for.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        node.statuses = [503];
        node.answers = [`{"error":"busy"}`];
        auto g = buildPath(dir, "g2");
        auto ground = groundAt(g, [one, two]);
        auto c = carry([ground], "http://127.0.0.1:" ~ node.port.to!string, 64);
        assert(c.why.canFind("503") && c.why.canFind(`{"error":"busy"}`), c.why);
        assert(c.stored == 0 && c.passes == 1);
        assert(readText(buildPath(g, "answer.1")) == "");
        assert(!exists(buildPath(g, "asked.2")));
    }

    // "If K refuses one, tell me the literal answer."
    // 「[Fable 5.2] A row the node refuses: the answer still goes back whole, and the refusal is told as the node said it.」
    {
        enum mixed = `{"results":[{"status":201,"answer":{"id":"a","status":"created"}},{"status":403,"answer":{"error":"this key does not write Stop in ground"}}]}`;
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        node.answers = [mixed];
        auto g = buildPath(dir, "g3");
        auto ground = groundAt(g, [one]);
        auto c = carry([ground], "http://127.0.0.1:" ~ node.port.to!string, 64);
        assert(c.why is null, c.why);
        assert(c.rows == 2 && c.stored == 1);
        assert(c.refused == [`b: 403 {"error":"this key does not write Stop in ground"}`], c.refused.to!string);
        assert(readText(buildPath(g, "answer.1")) == mixed);
    }

    // 「[Fable 5.2] A node that does not say the origin it holds itself at is sent no list: a signature for」
    // 「[Fable 5.2] the wrong origin is one it refuses. Ground is answered nothing, and what the node said is told.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        auto g = buildPath(dir, "g5");
        auto ground = groundAt(g, [one]);
        auto c = carry([ground], "http://127.0.0.1:" ~ node.port.to!string, 64);
        assert(c.why.canFind("404") && c.why.canFind(`{"error":"not found"}`), c.why);
        assert(node.heard.length == 0 && c.stored == 0);
        assert(readText(buildPath(g, "answer.1")) == "");
    }

    // 「[Fable 5.2] No node reached: said as curl said it, and ground is answered nothing.」
    {
        auto g = buildPath(dir, "g4");
        auto ground = groundAt(g, [one]);
        auto c = carry([ground], "http://127.0.0.1:1", 64);
        assert(c.why.length && c.stored == 0, c.why);
        assert(readText(buildPath(g, "answer.1")) == "");
    }
}
