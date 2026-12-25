module collected_run_test;

// "regardless of policy, we are being terribly inefficient"
//
// 「[Opus 5.6] What is collected, read from the etcd QNTX_ETCD_ENDPOINT names, which lets in its users only」
// 「[Opus 5.6] (backlog_run_test.sh). mycelia's thread has no end, so each case is this program once more,」
// 「[Opus 5.6] in a home of its own and as a user of its own: nobody, one whose role does not reach」
// 「[Opus 5.6] /collected/, one with another password, and one that may read it.」

import core.thread : Thread;
import core.time : MonoTime, msecs, seconds;
import std.algorithm : canFind, count;
import std.conv : to;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, tempDir, thisExePath, write;
import std.process : environment, execute, spawnProcess, thisProcessID, wait;
import std.stdio : File, stdin, stdout;
import std.string : indexOf, splitLines, startsWith, strip;

__gshared int failed;

void check(bool ok, string what, string beside = null) {
    stdout.writeln(ok ? "ok   " : "FAIL ", what, ok || beside is null ? "" : ": " ~ beside);
    if (!ok) failed++;
}

// 「[Opus 5.6] How many readings etcd refused, by its own count, whatever it refused them for.」
long refusals() {
    auto metrics = new char[4 << 20];
    auto n = metricsInto(metrics);
    long all;
    foreach (line; metrics[0 .. n].splitLines) {
        if (!line.startsWith("grpc_server_handled_total{") || !line.canFind(`grpc_method="Range"`) || line.canFind(`grpc_code="OK"`)) continue;
        all += line[line.indexOf("} ") + 2 .. $].strip.to!double.to!long;
    }
    return all;
}

// 「[Opus 5.6] etcd's counts, over a plain socket: they are asked for with GET, as nobody.」
size_t metricsInto(char[] into) {
    import std.socket : InternetAddress, TcpSocket;
    auto at = environment["QNTX_ETCD_ENDPOINT"]["http://".length .. $];
    auto colon = at.indexOf(":");
    auto s = new TcpSocket(new InternetAddress(at[0 .. colon], at[colon + 1 .. $].to!ushort));
    scope (exit) s.close();
    s.send("GET /metrics HTTP/1.0\r\nHost: " ~ at ~ "\r\n\r\n");
    size_t n;
    while (n < into.length) {
        auto got = s.receive(into[n .. $]);
        if (got <= 0) break;
        n += got;
    }
    return n;
}

void put(string key, string value) {
    auto word = readText(environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"]).strip;
    auto done = execute(["etcdctl", "--endpoints", environment["QNTX_ETCD_ENDPOINT"], "--user", "root", "--password", word, "put", key, value]);
    assert(done.status == 0, done.output);
}

// 「[Opus 5.6] mycelia's thread, for as long as the test holds this program's stdin.」
int reads() {
    import etcd : watchFrom;
    assert(watchFrom(environment["QNTX_ETCD_ENDPOINT"], environment["COLLECTED_AT"]));
    foreach (_; stdin.byLine) {}
    return 0;
}

int main() {
    if ("COLLECTED_AT" in environment) return reads();
    auto dir = tempDir ~ "/mycelia-collected-" ~ thisProcessID.to!string;
    mkdirRecurse(dir);
    scope (exit) rmdirRecurse(dir);
    write(dir ~ "/another-password", "not the one\n");

    struct Kept { string text, log; long refused; }
    // 「[Opus 5.6] What is kept and logged as `user`, once `enough` says so and `more` passed after it.」
    Kept as(string name, string user, string password, bool delegate(string) enough, int more, void delegate() then = null) {
        import std.process : pipe;
        auto kept = dir ~ "/" ~ name, log = dir ~ "/" ~ name ~ ".log";
        auto before = refusals();
        auto hold = pipe();
        auto one = spawnProcess([thisExePath], hold.readEnd, stdout, File(log, "w"),
            ["COLLECTED_AT": kept, "QNTX_ETCD_USER": user, "QNTX_ETCD_PASSWORD_FILE": password]);
        string text() { return exists(kept) ? readText(kept) : ""; }
        auto by = MonoTime.currTime + 15.seconds;
        while (!enough(text()) && MonoTime.currTime < by) Thread.sleep(50.msecs);
        check(enough(text()), name ~ ": what was to be kept is kept", text());
        if (then !is null) then();
        Thread.sleep(more.seconds);
        auto k = Kept(text(), readText(log), refusals() - before);
        hold.writeEnd.close();
        wait(one);
        return k;
    }
    enum NOT_READ = "what is collected was not read from etcd";

    put("/collected/did:key:a", `{"to":"A"}`);

    // 「[Opus 5.6] Twelve seconds is two askings more, where one that is refused is asked again after five.」
    auto nobody = as("nobody", "", "", t => t.canFind("user name is empty"), 12);
    check(nobody.text.canFind(`"title":"etcd did not give what is collected"`) && nobody.text.canFind(`"why":"etcdserver: user name is empty"`),
        "nobody: the Error says what was not done, and why in etcd's words", nobody.text);
    // 「[Opus 5.6] etcd's builds differ in whether a space stands between the two.」
    check(nobody.text.canFind(`"raw":"{\"code\":3,`) && nobody.text.canFind(`\"message\":\"etcdserver: user name is empty\"}"`), "nobody: and holds etcd's answer whole", nobody.text);
    check(nobody.text.canFind("400"), "nobody: with etcd's status beside its words", nobody.text);
    check(nobody.log.count(NOT_READ) == 1 && nobody.log.canFind("user name is empty"), "nobody: the refusal is in the log, once, with etcd's words", nobody.log);
    check(nobody.refused == 1, "nobody: what etcd refuses is not asked again five seconds later", nobody.refused.to!string);

    auto picks = as("picks", "picks", environment["QNTX_ETCD_PASSWORD_FILE"], t => t.canFind("permission denied"), 7);
    check(picks.text.canFind(`"why":"etcdserver: permission denied"`) && picks.text.canFind("403"), "picks: the Error says that it may not", picks.text);
    check(picks.log.count(NOT_READ) == 1, "picks: a role that does not reach it is said once", picks.log);
    check(picks.refused == 1, "picks: and is asked for once", picks.refused.to!string);

    auto another = as("another", "picks", dir ~ "/another-password", t => t.canFind("authentication failed"), 7);
    check(another.log.count(NOT_READ) == 1, "another password: its user is not let in, said once", another.log);
    check(another.refused == 0, "another password: and nothing is read as nobody", another.refused.to!string);

    // 「[Opus 5.6] What etcd lets a user in with lasts a second here: after three it is let in anew, and the」
    // 「[Opus 5.6] change is kept with nothing said of a refusal.」
    auto root = as("root", "root", environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"],
        t => t.canFind(`{"collected":[{"to":"A"}]}`), 4, {
            Thread.sleep(3.seconds);
            put("/collected/did:key:b", `{"to":"B"}`);
        });
    check(root.text.canFind(`{"collected":[{"to":"A"},{"to":"B"}]}`), "root: what changed is kept", root.text);
    check(!root.log.canFind(NOT_READ), "root: and nothing is said of a refusal", root.log);
    check(root.log.canFind(" as root"), "root: it says as whom it asks", root.log);

    // 「[Opus 5.6] What an earlier mycelia kept is not left to be read as of now, where nobody reads.」
    {
        import etcd : forget;
        auto old = dir ~ "/old";
        write(old, "1798199000\nanswered 400");
        forget(old);
        check(!exists(old), "what is not read any more is not kept");
        forget(old);
    }

    stdout.writeln("collected: ", failed, " failed");
    return failed == 0 ? 0 : 1;
}
