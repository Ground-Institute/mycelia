module incident_run_test;

// 「[Fable 5.2] mycelia brings an incident's note to a node that is a real listener here: posted signed as it」
// 「[Fable 5.2] was handed out, and the node's answer given back, whole, to what handed it out.」

import incident;
import node_standin;
import std.algorithm.searching : canFind, startsWith;
import std.conv : octal, to;
import std.file : exists, mkdirRecurse, readText, rmdirRecurse, setAttributes, tempDir, write;
import std.path : buildPath;
import std.process : environment;
import std.string : strip, toLower;

// 「[Fable 5.2] What hands a note out: the line it was given, then it keeps what it is answered. Its output」
// 「[Fable 5.2] stays open while it reads, as it does through ssh (carries_run_test.d).」
string handsAt(string dir, string line, int exits = 0) {
    if (!exists(dir)) mkdirRecurse(dir);
    write(buildPath(dir, "line"), line);
    auto path = buildPath(dir, "hands");
    write(path, "#!/bin/sh\nD='" ~ dir ~ "'\nn=$(cat \"$D/n\" 2>/dev/null || echo 0); n=$((n+1)); echo $n > \"$D/n\"\n"
        ~ "cat \"$D/line\"; echo\ncat > \"$D/answer.$n\"\nexit " ~ exits.to!string ~ "\n");
    setAttributes(path, octal!700);
    return path;
}

void main() {
    import sacred_error : SacredError;
    static import dq.sign;
    import std.stdio : writeln;

    auto dir = buildPath(tempDir(), "mycelia-incident-test");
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

    enum note = `{"note":"t-sky-down-h1","text":"# t-sky-down-h1\n\n![[t-sky-down-h1.png]]\n","picture":"iVBORw0KGgo="}`;
    enum caused = `{"note":"t-sky-down-h1","text":"# t-sky-down-h1\n\nCause: named.\n","picture":"iVBORw0KGgo="}`;
    enum written = `{"open":"obsidian://open?vault=syncbvh&file=Incidents%2Ft-sky-down-h1","path":"Incidents/t-sky-down-h1.md","picture":"Incidents/t-sky-down-h1.png"}`;

    // "for this i would allow the RCA agent to write into an Incidents folder in the Obsidian"
    // 「[Fable 5.2] A note stands: it is posted as it was handed out, signed for the origin the node holds」
    // 「[Fable 5.2] itself at, and what the node answered goes back whole.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        node.answers = [written, written];
        auto g = buildPath(dir, "h1");
        auto hands = handsAt(g, note);
        auto b = bring([hands], "http://127.0.0.1:" ~ node.port.to!string, home);
        assert(b.why is null, b.why);
        assert(b.posted && b.note == "t-sky-down-h1");
        assert(b.path == "Incidents/t-sky-down-h1.md" && b.open == "obsidian://open?vault=syncbvh&file=Incidents%2Ft-sky-down-h1", b.to!string);
        assert(node.heard.length == 1);
        assert(node.heard[0].path == "/api/vault/incident", node.heard[0].path);
        assert(node.heard[0].said == note, "as it was handed out");
        assert(node.heard[0].headers.canFind!(l => l.toLower.startsWith("authorization: signed ")), "it goes signed by mycelia's key");
        assert(signedFor(node.heard[0]) == ["http://k.localhost:8770"], signedFor(node.heard[0]).to!string);
        assert(readText(buildPath(g, "answer.1")) == written);

        // 「[Fable 5.2] Handed out again as it was brought: nothing is posted, and the answer kept goes back.」
        b = bring([hands], "http://127.0.0.1:" ~ node.port.to!string, home);
        assert(b.why is null, b.why);
        assert(!b.posted && b.path == "Incidents/t-sky-down-h1.md");
        assert(node.heard.length == 1, "a note that says what was brought last is not posted again");
        assert(readText(buildPath(g, "answer.2")) == written);

        // 「[Fable 5.2] The note says more: it is posted again.」
        handsAt(g, caused);
        b = bring([hands], "http://127.0.0.1:" ~ node.port.to!string, home);
        assert(b.why is null, b.why);
        assert(b.posted && node.heard.length == 2 && node.heard[1].said == caused);
    }

    // 「[Fable 5.2] No note stands yet: nothing is posted, no node is asked anything, and nothing is wrong.」
    foreach (i, none; ["", "{}"]) {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        auto g = buildPath(dir, "none" ~ i.to!string);
        auto b = bring([handsAt(g, none)], "http://127.0.0.1:" ~ node.port.to!string, buildPath(dir, "home-none"));
        assert(b.why is null && !b.posted, b.why);
        assert(node.heard.length == 0 && node.askedWhatItIs == 0);
        assert(readText(buildPath(g, "answer.1")) == "");
    }

    // 「[Fable 5.2] A node that refuses the note: what handed it out is answered nothing, what the node said is」
    // 「[Fable 5.2] said whole, and the note is posted again at the next bringing.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        node.statuses = [403, 200];
        node.answers = [`{"error":"this key does not reach vault:incident"}`, written];
        auto g = buildPath(dir, "h2");
        auto hands = handsAt(g, note);
        auto kept = buildPath(dir, "home-refused");
        auto b = bring([hands], "http://127.0.0.1:" ~ node.port.to!string, kept);
        assert(!b.posted && b.why.canFind("403") && b.why.canFind(`{"error":"this key does not reach vault:incident"}`) && b.why.canFind("t-sky-down-h1"), b.why);
        assert(readText(buildPath(g, "answer.1")) == "");
        b = bring([hands], "http://127.0.0.1:" ~ node.port.to!string, kept);
        assert(b.why is null && b.posted && node.heard.length == 2, b.why);
    }

    // 「[Fable 5.2] What was handed out is no note: said as it is, and no node is asked anything.」
    foreach (i, bad; [`[1,2]`, `{"note":"h","text":7}`, `not json`]) {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        auto g = buildPath(dir, "bad" ~ i.to!string);
        auto b = bring([handsAt(g, bad)], "http://127.0.0.1:" ~ node.port.to!string, buildPath(dir, "home-bad"));
        assert(!b.posted && b.why.canFind("handed out what is no note") && b.why.canFind(bad), b.why);
        assert(node.heard.length == 0);
    }

    // 「[Fable 5.2] What hands out exits other than 0 on the node's answer: said, with the answer it was given.」
    {
        auto node = new Node;
        scope (exit) node.stop();
        node.origin = "http://k.localhost:8770";
        node.answers = [written];
        auto g = buildPath(dir, "h3");
        auto b = bring([handsAt(g, note, 3)], "http://127.0.0.1:" ~ node.port.to!string, buildPath(dir, "home-exits"));
        assert(b.posted && b.why.canFind("exited 3") && b.why.canFind(written), b.why);
    }

    // 「[Fable 5.2] No node reached: said as curl said it, and what handed the note out is answered nothing.」
    {
        auto g = buildPath(dir, "h4");
        auto b = bring([handsAt(g, note)], "http://127.0.0.1:1", buildPath(dir, "home-unreached"));
        assert(!b.posted && b.why.length, b.why);
        assert(readText(buildPath(g, "answer.1")) == "");
    }

    writeln("incident: 0 failed");
}
