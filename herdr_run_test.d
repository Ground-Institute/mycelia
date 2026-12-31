module herdr_run_test;

// "something i want Mycelia to deploy on every machine as well"
// 「[Opus 5.6] herdr.d against a folder laid out as herdr's releases are. The core is this test itself, which waits」
// 「[Opus 5.6] when told to: one that really serves from the tree. tar packs the archive, as herdr's is.」

import claude : sha256Of;
import herdr;
import puts : Came, whereNamed;
import stands : isNamed, standing;
import std.algorithm : canFind;
import std.conv : octal, to;
import std.file : copy, exists, getAttributes, mkdirRecurse, readText, rmdirRecurse, tempDir, thisExePath, write;
import std.process : execute, kill, spawnProcess, thisProcessID, tryWait, wait;
import std.stdio : writefln;
import std.string : strip;

static import puts;

static assert(coresAt(puts.Where.init) == "https://releases.herdr.dev/core");

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main(string[] args) {
    if (args.length > 1 && args[1] == "serve") {
        import core.thread : Thread;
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
    auto web = "file://" ~ root ~ "/web";
    auto where = whereNamed(web);
    auto at = root ~ "/web/herdr-core";
    auto path = root ~ "/srv/herdr-core";

    void released(string ver, string sha = null, string member = "herdr-core", string from = null) {
        auto held = root ~ "/held";
        if (exists(held)) rmdirRecurse(held);
        mkdirRecurse(held);
        copy(thisExePath(), held ~ "/" ~ member);
        execute(["chmod", "755", held ~ "/" ~ member]);
        write(held ~ "/LICENSE", "a licence\n");
        mkdirRecurse(at ~ "/" ~ ver);
        auto archive = at ~ "/" ~ ver ~ "/core.tar.gz";
        auto packed = execute(["tar", "--format=ustar", "-czf", archive, "-C", held, member, "LICENSE"]);
        if (packed.status) check(false, "tar packed it: " ~ packed.output);
        if (sha.length == 0) sha = sha256Of(archive);
        if (from.length == 0) from = web ~ "/herdr-core/" ~ ver ~ "/core.tar.gz";
        write(at ~ "/latest.json", `{"version":"` ~ ver ~ `","targets":{"` ~ TARGET ~ `":{"url":"` ~ from ~ `","sha256":"` ~ sha ~ `"}}}`);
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
    check(putHerdr(where, path).came == Came.refused && standing(path) == "0.1.2", "an archive that is not the one herdr says is not put");
    released("0.1.3", null, "herdr");
    check(putHerdr(where, path).came == Came.refused && standing(path) == "0.1.2", "nor one that holds no herdr-core");
    released("0.1.3", null, "herdr-core", "https://elsewhere.example/core.tar.gz");
    check(putHerdr(where, path).came == Came.refused && standing(path) == "0.1.2", "nor one that is not at herdr's");
    check(!exists(path ~ "/0.1.3") && !exists(path ~ "/.next") && !exists(path ~ "/.asked"), "nothing of them is left");

    released("0.1.3");
    check(putHerdr(where, path).came == Came.put && standing(path) == "0.1.3", "the right one is");
    check(!tryWait(core).terminated && exists(path ~ "/0.1.1/herdr-core"), "the core that serves from an older one runs on, and it is kept");
    kill(core);
    wait(core);

    released("0.1.4");
    check(putHerdr(where, path, "steal is over max_steal").came == Came.held && standing(path) == "0.1.3", "while the machine's time is stolen none is put");
    check(putHerdr(where, path).came == Came.put && !exists(path ~ "/0.1.1") && exists(path ~ "/0.1.3"), "what no core runs from goes, but for the one before");

    write(at ~ "/latest.json", "<html>no</html>");
    check(putHerdr(where, path).came == Came.unasked && standing(path) == "0.1.4", "an answer that is no JSON is not gone by");
    if (failed) writefln("%s failed", failed);
    return failed ? 1 : 0;
}
