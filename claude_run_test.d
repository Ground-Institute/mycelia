module claude_run_test;

// "if anything Claude needs to be managed by Mycelia"
// 「[Opus 5.6] claude.d against a folder laid out as Anthropic's releases are: `latest` names a version, and a」
// 「[Opus 5.6] version's manifest its commit and the sha256 of each platform's binary. The binary is this test」
// 「[Opus 5.6] itself, which waits when told to: a session that really runs from the tree.」

import claude;
import puts : Came, whereNamed;
import stands : standing;
import std.conv : octal, to;
import std.digest.sha : sha256Of;
import std.digest : LetterCase, toHexString;
import std.file : append, copy, exists, getAttributes, mkdirRecurse, read, readText, rmdirRecurse, tempDir, thisExePath, write;
import std.process : kill, spawnProcess, thisProcessID, tryWait, wait;
import std.stdio : writefln;
import std.string : indexOf, strip;

enum ONE = "1111111111111111111111111111111111111111";
enum TWO = "2222222222222222222222222222222222222222";
enum THREE = "3333333333333333333333333333333333333333";

static assert(releasesAt(puts.Where.init) == "https://downloads.claude.ai/claude-code-releases");
static assert(isVersion("2.1.358") && isVersion("2.1.358-beta.1"));
static assert(!isVersion("") && !isVersion("../2") && !isVersion("<html>") && !isVersion("latest"));

static import puts;

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main(string[] args) {
    if (args.length > 1 && args[1] == "wait") {
        import core.thread : Thread;
        import core.time : seconds;
        Thread.sleep(120.seconds);
        return 0;
    }
    auto root = tempDir() ~ "/mycelia-claude-" ~ thisProcessID.to!string;
    mkdirRecurse(root);
    scope (exit) rmdirRecurse(root);
    auto where = whereNamed("file://" ~ root ~ "/web");
    auto releases = root ~ "/web/claude-code-releases";
    auto path = root ~ "/srv/claude-code";

    void released(string ver, string commit, string sha = null) {
        auto at = releases ~ "/" ~ ver ~ "/" ~ PLATFORM;
        mkdirRecurse(at);
        copy(thisExePath(), at ~ "/claude");
        if (sha.length == 0) sha = sha256Of(read(at ~ "/claude")).toHexString!(LetterCase.lower).idup;
        write(releases ~ "/" ~ ver ~ "/manifest.json", `{"version":"` ~ ver ~ `","commit":"` ~ commit
            ~ `","platforms":{"other-x64":{"checksum":"00"},"` ~ PLATFORM ~ `":{"binary":"claude","checksum":"` ~ sha ~ `"}}}`);
    }
    void latest(string ver) { write(releases ~ "/latest", ver); }

    auto none = putClaude(where, path, "latest");
    check(none.came == Came.unasked && standing(path).length == 0, "where nobody says a version nothing is put");

    released("2.1.1", ONE);
    latest("2.1.1\n");
    auto first = putClaude(where, path, "latest");
    check(first.came == Came.put && standing(path) == ONE, "the version latest names stands, by its commit: " ~ first.why);
    check(readText(path ~ "/current/version").strip == "2.1.1", "the tree says its version");
    check((getAttributes(path ~ "/current/bin/claude") & octal!111) == octal!111, "claude may be run");
    check(putClaude(where, path, "latest").came == Came.same, "asked again, nothing is fetched");

    // 「[Opus 5.6] A session is a person's or an agent's work: another version is not a reason to end it.」
    auto session = spawnProcess([path ~ "/" ~ ONE ~ "/bin/claude", "wait"]);
    scope (exit) if (!tryWait(session).terminated) {
        kill(session);
        wait(session);
    }
    released("2.1.2", TWO);
    latest("2.1.2");
    auto second = putClaude(where, path, "latest");
    check(second.came == Came.put && second.why == ONE && standing(path) == TWO, "a newer version stands in its place: " ~ second.why);
    check(second.version_ == "2.1.2" && claudeLine(path, second, "latest").indexOf("2.1.2") >= 0, "what came of it says the version");

    released("2.1.3", THREE, "badc0de");
    latest("2.1.3");
    auto wrong = putClaude(where, path, "latest");
    check(wrong.came == Came.refused && standing(path) == TWO, "a binary that is not the manifest's is not put: " ~ wrong.why);
    check(!exists(path ~ "/" ~ THREE) && !exists(path ~ "/.next"), "nothing of it is left");

    released("2.1.3", THREE);
    check(putClaude(where, path, "latest").came == Came.put && standing(path) == THREE, "the right one is");
    check(!tryWait(session).terminated, "the session that runs from an older version runs on");
    check(exists(path ~ "/" ~ ONE ~ "/bin/claude"), "and what it runs from is kept");
    kill(session);
    wait(session);

    released("2.1.4", "4444444444444444444444444444444444444444");
    latest("2.1.4");
    check(putClaude(where, path, "latest", "steal is over max_steal").came == Came.held && standing(path) == THREE,
        "while the machine's time is stolen none is put");
    check(putClaude(where, path, "latest").came == Came.put, "and after it is");
    check(!exists(path ~ "/" ~ ONE) && !exists(path ~ "/" ~ TWO) && exists(path ~ "/" ~ THREE),
        "what nothing runs from goes, but for the one before");

    latest("<html>no</html>");
    check(putClaude(where, path, "latest").came == Came.unasked, "an answer that is no version is not asked for");

    if (failed) writefln("%s failed", failed);
    return failed ? 1 : 0;
}
