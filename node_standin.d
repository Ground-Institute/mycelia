module node_standin;

// 「[Fable 5.2] A node that is a real listener on this machine, for the tests of what mycelia posts to one:」
// 「[Fable 5.2] it says the origin it holds itself at where a node says what it is, and answers each post」
// 「[Fable 5.2] with the next status and answer it was given.」

import core.thread : Thread;
import core.time : msecs, seconds;
import std.algorithm.searching : startsWith;
import std.conv : to;
import std.socket : InternetAddress, Socket, SocketOption, SocketOptionLevel, SocketSet, TcpSocket;
import std.string : indexOf, splitLines, strip, toLower;

struct Heard {
    string path;
    string[] headers;
    string said;
}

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
