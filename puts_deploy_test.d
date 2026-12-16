// "and why not have something like dq {node} {project} {PR} in order to have it talk to Mycelia or etcd or however we want to make the deployment available universally across the cluster"
// "so, think about how it can fail as well"
// 「[Opus 5.5] What puts is asked for a deploy (deployNow), and the pull requests it keeps, with」
// 「[Opus 5.5] what a round would hold given it (holdAsRound, holdOther) and nothing asked of GitHub.」

import puts;
import std.algorithm : canFind, startsWith;
import std.conv : to;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, setTimes, tempDir, write;
import std.process : thisProcessID;
import std.stdio : writefln;

__gshared int failed;

void check(bool held, string what) {
    writefln("%s %s", held ? "ok" : "NOT OK", what);
    if (!held) failed++;
}

int main() {
    import core.stdc.time : time;
    import std.datetime.systime : SysTime, unixTimeToStdTime;
    auto root = tempDir() ~ "/mycelia-deploy-" ~ thisProcessID.to!string;
    mkdirRecurse(root);
    scope (exit) rmdirRecurse(root);

    check(!ready(), "before a round, puts is not ready");
    check(deployNow("7", "teranos/QNTX", "T", "T").startsWith("0\n"), "and a deploy asked of it is refused, not kept");

    auto self = root ~ "/mycelia";
    holdAsRound(self, true, "main, dev");
    holdOther("teranos/QNTX", "T", root ~ "/qntx", "main, tq-stack");
    holdOther("Ground-Institute/laye", "layedev", root ~ "/layedev", "testdev");
    holdOther("Ground-Institute/laye", "T", root ~ "/laye", "test-delme");
    holdOther("teranos/QNTX-Web", "", root ~ "/web", "main");
    holdOther("o/nowhere", "", "", "main");
    check(ready(), "after one, it is");
    check(placesNamed() == ["T", "layedev"], "the names the pbt gives services here, each once: " ~ placesNamed().to!string);

    // 「[Opus 5.5] A project is named as GitHub names it, whatever its case.」
    auto said = deployNow("2064", "Teranos/qntx", "T", "T");
    check(said.startsWith("200\n") && said.canFind("teranos/QNTX as T follows pull request 2064"), "QNTX 2064 asked of T is kept: " ~ said);
    check(readText(root ~ "/qntx/.pull") == "2064\n" && !exists(root ~ "/qntx/.pull.asking"), "where it stands, with nothing left beside it");

    // 「[Opus 5.5] A project with two services here is asked by the name of the one meant.」
    said = deployNow("5", "Ground-Institute/laye", "layedev", "T");
    check(said.startsWith("200\n") && readText(root ~ "/layedev/.pull") == "5\n" && !exists(root ~ "/laye/.pull"),
        "laye 5 asked of layedev is kept for layedev alone: " ~ said);
    said = deployNow("6", "Ground-Institute/laye", "T", "T");
    check(said.startsWith("200\n") && readText(root ~ "/laye/.pull") == "6\n" && readText(root ~ "/layedev/.pull") == "5\n",
        "and laye 6 asked of T for T alone: " ~ said);
    said = deployNow("6", "Ground-Institute/laye", "K", "T");
    check(said == "0\nGround-Institute/laye runs on this machine as layedev, T, and none of them is K",
        "asked of a name it runs as none of, it is refused: " ~ said);

    // 「[Opus 5.5] A project that stands here once, with no name, is asked of the machine.」
    said = deployNow("3", "teranos/QNTX-Web", "T", "T");
    check(said.startsWith("200\n") && readText(root ~ "/web/.pull") == "3\n", "QNTX-Web 3 asked of T is kept: " ~ said);
    said = deployNow("3", "teranos/QNTX-Web", "layedev", "T");
    check(said.startsWith("0\n"), "asked of a service's name that is not its own, it is refused: " ~ said);

    // 「[Opus 5.5] main is what its pbt follows.」
    said = deployNow("main", "teranos/QNTX", "T", "T");
    check(said.canFind("follows what its pbt follows again (main, tq-stack)") && !exists(root ~ "/qntx/.pull"),
        "main asked of QNTX takes the pull request away, and says what it follows: " ~ said);

    check(deployNow("7", "o/missing", "T", "T")
        == "0\nthe machine's pbt does not say this machine serves o/missing, so mycelia runs no pull request of it",
        "a project this machine does not serve is refused");
    check(deployNow("7", "o/nowhere", "T", "T").canFind("names no path"), "and one its pbt names no path for");
    check(deployNow("seven", "teranos/QNTX", "T", "T") == "0\na pull request is asked by its number, and main by its name",
        "what is neither a number nor main is refused");

    // 「[Opus 5.5] mycelia itself is asked of the machine's own name.」
    said = deployNow("91", "Ground-Institute/mycelia", "T", "T");
    check(said.startsWith("200\n") && readText(self ~ ".pull") == "91\n", "mycelia 91 asked of T is kept beside it: " ~ said);
    check(deployNow("91", "Ground-Institute/mycelia", "layedev", "T").startsWith("0\n"), "and refused when asked of a service's name");
    said = deployNow("main", "Ground-Institute/mycelia", "T", "T");
    check(said.canFind("follows what its pbt follows again (main, dev)") && !exists(self ~ ".pull"),
        "main asked of it takes the pull request away: " ~ said);

    // 「[Opus 5.5] The socket's pull asks as it did.」
    said = pullNow("8 Ground-Institute/layedev");
    check(said.startsWith("0\n"), "a project by a name it has no service of is refused: " ~ said);
    said = pullNow("8 Ground-Institute/laye");
    check(said.canFind("more than one service on this machine: layedev, T"), "a project of two services is asked by the name of the one meant: " ~ said);
    said = pullNow("8 layedev");
    check(said.startsWith("200\n") && readText(root ~ "/layedev/.pull") == "8\n", "and by that name it is kept: " ~ said);

    // 「[Opus 5.5] A pull request is waited for an hour after it was asked, and no longer.」
    auto now = cast(long) time(null);
    auto until = waitedUntil(root ~ "/layedev/.pull");
    check(until >= now + 3590 && until <= now + 3610, "just asked, it is waited for until an hour on: " ~ clockOf(until));
    auto longAgo = SysTime(unixTimeToStdTime(now - 7200));
    setTimes(root ~ "/layedev/.pull", longAgo, longAgo);
    check(waitedUntil(root ~ "/layedev/.pull") == 0, "asked two hours ago, it is not waited for");
    check(waitedUntil(root ~ "/none/.pull") == 0, "and what was never asked is not");
    check(clockOf(0) == "1970-01-01 00:00Z", "a time is said in UTC, to the minute");
    said = pullNow("9 layedev");
    check(waitedUntil(root ~ "/layedev/.pull") > now, "asked again, it is waited for again");
    builtHere(root ~ "/layedev/.pull");
    check(waitedUntil(root ~ "/layedev/.pull") == 0 && readText(root ~ "/layedev/.pull") == "9\n",
        "once a build of it was put, it is not waited for, and is still what is asked");
    said = pullNow("9 layedev");
    check(waitedUntil(root ~ "/layedev/.pull") == 0, "asked again for what was put, it is still not waited for: as a closed one's release is gone, main is followed again");
    said = pullNow("10 layedev");
    check(waitedUntil(root ~ "/layedev/.pull") > now && readText(root ~ "/layedev/.pull") == "10\n", "another pull request asked is waited for");
    builtHere(root ~ "/none/.pull");
    check(!exists(root ~ "/none/.pull"), "and what was never asked is left unasked");

    writefln("puts deploy: %d failed", failed);
    return failed ? 1 : 0;
}
