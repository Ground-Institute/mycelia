module herdr_run_test;

// "something i want Mycelia to deploy on every machine as well"
// 「[Opus 5.6] herdr.d against a server that answers as GitHub does for our releases: the newest is where it sends its」
// 「[Opus 5.6] caller on to, and the rest are files of a folder. The core is this test itself, which waits」
// 「[Opus 5.6] when told to: one that really serves from the tree. tar packs the archive, as the release's is.」

import claude : sha256Of;
import herdr;
import puts : Came, whereNamed;
import stands : isNamed, standing;
import std.algorithm : canFind;
import std.conv : octal, to;
import std.file : copy, exists, getAttributes, mkdirRecurse, read, readText, rmdirRecurse, tempDir, thisExePath, write;
import std.process : execute, kill, spawnProcess, thisProcessID, tryWait, wait;
import core.thread : Thread;
import std.stdio : writefln;
import std.socket : InternetAddress, Socket, TcpSocket;
import std.string : split, strip;

static import puts;

static assert(coresAt(puts.Where.init) == "https://github.com/teranos/herdr-core/releases");

enum RELEASES = "/teranos/herdr-core/releases";
__gshared string root_, newest_;

void serve(Socket on) {
    while (true) {
        auto c = on.accept();
        scope (exit) c.close();
        char[4096] buf;
        size_t n;
        while (n < buf.length && !buf[0 .. n].canFind("\r\n\r\n")) {
            auto got = c.receive(buf[n .. $]);
            if (got <= 0) break;
            n += got;
        }
        auto words = buf[0 .. n].split(" ");
        if (words.length < 2) continue;
        auto at = words[1].idup;
        auto head = words[0] == "HEAD";
        void answer(string status, string more, const(void)[] body_) {
            c.send("HTTP/1.1 " ~ status ~ "\r\nConnection: close\r\n" ~ more ~ "Content-Length: " ~ body_.length.to!string ~ "\r\n\r\n");
            size_t sent;
            while (!head && sent < body_.length) {
                auto went = c.send(body_[sent .. $]);
                if (went <= 0) break;
                sent += went;
            }
        }
        if (at == RELEASES ~ "/latest" && newest_.length) answer("302 Found", "Location: " ~ newest_ ~ "\r\n", null);
        else if (at.canFind("/tag/")) answer("200 OK", "", "a page");
        else if (exists(root_ ~ "/web" ~ at)) answer("200 OK", "", read(root_ ~ "/web" ~ at));
        else answer("404 Not Found", "", "none");
    }
}

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main(string[] args) {
    if (args.length > 1 && args[1] == "serve") {
        import core.time : seconds;
        Thread.sleep(120.seconds);
        return 0;
    }
    check(isNamed("0.1.23") && isNamed("0.1.23-teranos.1") && isNamed("1111111111111111111111111111111111111111"),
        "a tree stands by a version or a commit");
    check(!isNamed("123") && !isNamed("..") && !isNamed(".next") && !isNamed("0.1/2") && !isNamed(""), "and by nothing else");

    auto root = tempDir() ~ "/mycelia-herdr-" ~ thisProcessID.to!string;
    mkdirRecurse(root);
    scope (exit) rmdirRecurse(root);
    root_ = root;
    auto on = new TcpSocket();
    on.bind(new InternetAddress("127.0.0.1", 0));
    on.listen(8);
    auto server = new Thread(() => serve(on));
    server.isDaemon = true;
    server.start();
    auto web = "http://127.0.0.1:" ~ (cast(InternetAddress) on.localAddress).port.to!string;
    auto where = whereNamed(web);
    auto path = root ~ "/srv/herdr-core";

    void released(string ver, string sha = null, string member = "herdr-core", string archive = ARCHIVE) {
        auto held = root ~ "/held";
        if (exists(held)) rmdirRecurse(held);
        mkdirRecurse(held);
        copy(thisExePath(), held ~ "/" ~ member);
        execute(["chmod", "755", held ~ "/" ~ member]);
        write(held ~ "/LICENSE", "a licence\n");
        auto at = root ~ "/web" ~ RELEASES ~ "/download/v" ~ ver;
        mkdirRecurse(at);
        auto packed = execute(["tar", "--format=ustar", "-czf", at ~ "/" ~ archive, "-C", held, member, "LICENSE"]);
        if (packed.status) check(false, "tar packed it: " ~ packed.output);
        if (sha.length == 0) sha = sha256Of(at ~ "/" ~ archive);
        write(at ~ "/SHA256SUMS", "00  herdr-core-elsewhere.tar.gz\n" ~ sha ~ "  " ~ archive ~ "\n");
        newest_ = web ~ RELEASES ~ "/tag/v" ~ ver;
    }

    check(putHerdr(where, path).came == Came.unasked && standing(path).length == 0, "where nobody says a version nothing is put");

    released("0.1.1");
    auto first = putHerdr(where, path);
    check(first.came == Came.put && standing(path) == "0.1.1", "the newest stands, by its version: " ~ first.why);
    check((getAttributes(path ~ "/current/herdr-core") & octal!111) == octal!111, "herdr-core may be run");
    check(exists(path ~ "/current/LICENSE") && readText(path ~ "/current/version").strip == "0.1.1", "with what came beside it");
    check(putHerdr(where, path).came == Came.same, "asked again, nothing is fetched");

    auto core = spawnProcess([path ~ "/0.1.1/herdr-core", "serve"]);
    scope (exit) if (!tryWait(core).terminated) {
        kill(core);
        wait(core);
    }
    released("0.1.2");
    auto second = putHerdr(where, path);
    check(second.came == Came.put && second.why == "0.1.1" && standing(path) == "0.1.2", "a newer one stands in its place: " ~ second.why);
    check(herdrLine(path, second).canFind("0.1.2") && herdrLine(path, second).canFind("runs on"), "what came of it says so");

    released("0.1.3", "badc0de");
    check(putHerdr(where, path).came == Came.refused && standing(path) == "0.1.2", "an archive that is not the one its release says is not put");
    released("0.1.3", null, "herdr");
    check(putHerdr(where, path).came == Came.refused && standing(path) == "0.1.2", "nor one that holds no herdr-core");
    released("0.1.5", null, "herdr-core", "herdr-core-elsewhere.tar.gz");
    check(putHerdr(where, path).came == Came.unbuilt && standing(path) == "0.1.2", "nor is one for another platform");
    check(!exists(path ~ "/0.1.3") && !exists(path ~ "/.next") && !exists(path ~ "/.asked"), "nothing of them is left");

    released("0.1.3");
    check(putHerdr(where, path).came == Came.put && standing(path) == "0.1.3", "the right one is");
    check(!tryWait(core).terminated && exists(path ~ "/0.1.1/herdr-core"), "the core that serves from an older one runs on, and it is kept");
    kill(core);
    wait(core);

    released("0.1.4");
    check(putHerdr(where, path, "steal is over max_steal").came == Came.held && standing(path) == "0.1.3", "while the machine's time is stolen none is put");
    check(putHerdr(where, path).came == Came.put && !exists(path ~ "/0.1.1") && exists(path ~ "/0.1.3"), "what no core runs from goes, but for the one before");

    newest_ = web ~ RELEASES ~ "/tag/nightly";
    check(putHerdr(where, path).came == Came.unasked && standing(path) == "0.1.4", "a release that names no version is not gone by");
    newest_ = web ~ "/elsewhere/tag/v9.9.9";
    check(putHerdr(where, path).came == Came.unasked && standing(path) == "0.1.4", "nor one that is not ours");
    released("0.1.6-teranos.1");
    check(putHerdr(where, path).came == Came.put && standing(path) == "0.1.6-teranos.1", "one of our own stands by its whole version");
    if (failed) writefln("%s failed", failed);
    return failed ? 1 : 0;
}
