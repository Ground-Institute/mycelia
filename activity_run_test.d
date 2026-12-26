module activity_run_test;

// 「[Fable 5.2] mycelia speaks the contract to a far end that is a real listener here: each call signed,」
// 「[Fable 5.2] in the contract's order, and what was pressed kept where the loop reads it.」

import activity;
import asked;
import core.thread : Thread;
import core.time : msecs, seconds;
import std.algorithm.searching : canFind, startsWith;
import std.conv : to;
import std.file : exists, mkdirRecurse, remove, rmdirRecurse, tempDir;
import std.json : JSONValue, parseJSON;
import std.path : buildPath;
import std.process : environment;
import std.socket : InternetAddress, Socket, SocketOption, SocketOptionLevel, SocketSet, TcpSocket;
import std.stdio : writeln;
import std.string : indexOf, splitLines, toLower;

struct Heard {
    string rpc;
    string[] headers;
    JSONValue said;
}

// 「[Fable 5.2] A far end that answers each call it is asked with the next answer it was given for it.」
final class Far {
    TcpSocket listener;
    ushort port;
    Heard[] heard;
    string[][string] answers;
    int[string] statuses;
    // 「[Opus 5.6] A call is answered this often, and from then on refused.」
    int[string] refusesAfter;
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
                            if (line.toLower.startsWith("content-length:")) length = line[15 .. $].to!string.strip_.to!size_t;
                }
                if (head >= 0 && got.length >= head + 4 + length) break;
            }
            Heard h;
            auto lines = got[0 .. head].splitLines;
            // 「[Fable 5.2] POST /rns.v1.ActivityService/Start HTTP/1.1」
            auto path = lines[0][5 .. lines[0].indexOf(" HTTP")];
            h.rpc = path[path.indexOf("ActivityService/") + 16 .. $];
            h.headers = lines[1 .. $].dup;
            h.said = parseJSON(got[head + 4 .. head + 4 + length]);
            heard ~= h;
            auto status = h.rpc in statuses ? statuses[h.rpc] : 200;
            if (auto left = h.rpc in refusesAfter)
                if ((*left)-- <= 0) status = 400;
            string answer = "{}";
            if (auto next = h.rpc in answers) {
                answer = (*next)[0];
                if ((*next).length > 1) *next = (*next)[1 .. $];
            }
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

string strip_(string s) {
    import std.string : strip;
    return s.strip;
}

void main() {
    import sacred_error : SacredError;
    static import dq.sign;

    auto dir = buildPath(tempDir(), "mycelia-activity-test");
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

    enum feed = "Sky down for 41 minutes";
    enum question = "T Sky down, start RCA ritual?";
    enum started = "did:key:z6Mk/T#0";
    auto far = new Far;
    scope (exit) far.stop();
    auto to = To("http://127.0.0.1:" ~ far.port.to!string, "operator", "T");
    auto quick = Pace(0.msecs, 10.msecs, 50.msecs, LASTS);

    // 「[Fable 5.2] Asked and answered yes: a start, a feed, the ask of that feed, and the answer read until it holds a press.」
    far.answers["Start"] = [`{"start":"` ~ started ~ `","at":"2026-12-22T16:00:00Z"}`];
    far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `"}`,
        `{"start":"` ~ started ~ `","proposal":"` ~ question ~ `","answer":{"option":"yes","closes":"2026-12-22T16:05:00Z"}}`];
    assert(ask(to, home, "sky", feed, question, 1000, quick) == 0);
    string why;
    auto a = kept(home, why);
    assert(a.start == started && a.feed == feed && a.proposal == question && a.answer == "yes" && !a.acted, textOf(a));
    assert(a.ends == 1000 + LASTS);
    string[] rpcs;
    foreach (h; far.heard) rpcs ~= h.rpc;
    assert(rpcs == ["Start", "Feed", "Ask", "Answer", "Answer"], rpcs.to!string);
    foreach (h; far.heard) {
        assert(h.headers.canFind!(l => l.toLower.startsWith("authorization: signed ")), h.rpc ~ " goes signed");
        assert(h.headers.canFind!(l => l.toLower == "content-type: application/json"), h.rpc ~ " goes as Connect's JSON");
        assert(h.said["activity"].str == "T", h.rpc ~ " names the activity as the machine");
    }
    auto start = far.heard[0].said;
    assert(start["phone"].str == "operator" && start["word"].str == "sky" && start["title"].str == "T" && start["body"].str == feed);
    assert(start["ends"].str == "1970-01-01T00:41:40Z", start["ends"].str);
    assert(start["a2ui"][0]["createSurface"]["surfaceId"].str == "activity/T");
    assert(far.heard[1].said["name"].str == feed);
    assert(far.heard[1].said["a2ui"][0]["createSurface"]["dataModel"]["title"].str == feed);
    auto asks = far.heard[2].said;
    assert(asks["proposal"].str == question && asks["of"].str == feed);
    auto approval = asks["a2ui"][0]["createSurface"]["components"][1];
    assert(approval["title"].str == question && approval["says"].str == "T asks");
    assert(approval["options"][0]["label"].str == "yes" && approval["options"][1]["label"].str == "no");
    assert(approval["action"]["event"]["context"]["proposal"].str == question, "a press says the proposal it was made on");

    // "Mycelia would be able to say multiple things about this, including that the ritual is approved"
    // "so, will it also 'feed' ?"
    // 「[Opus 5.6] On a yes, what the work says of itself is fed until the service ends the activity: approved」
    // 「[Opus 5.6] first, then each line that is not the one fed before it. The work is asked since the press.」
    {
        import core.stdc.time : time;
        import std.file : readText, write;
        far.heard = null;
        remove(keptPathOf(home));
        auto works = buildPath(dir, "works");
        write(works, "echo \"$1\" > " ~ dir ~ "/since\necho x >> " ~ dir ~ "/asked\n"
            ~ "case $(wc -l < " ~ dir ~ "/asked | tr -d ' ') in 1) ;; 2|3) echo 'NOTE, 1 of 7' ;; 4) exit 1 ;; *) echo 'Done: it is in the vault' ;; esac\n");
        const before = time(null);
        far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `","answer":{"option":"yes","closes":"`
            ~ stampOf(before + 2) ~ `"}}`];
        assert(ask(to, home, "sky", feed, question, 1500, quick, ["/bin/sh", works]) == 0);
        string[] fed;
        foreach (h; far.heard) if (h.rpc == "Feed") fed ~= h.said["name"].str;
        assert(fed == [feed, "Approved", "NOTE, 1 of 7", "Done: it is in the vault"], fed.to!string);
        assert(far.heard[$ - 1].said["a2ui"][0]["createSurface"]["dataModel"]["title"].str == "Done: it is in the vault");
        assert(readText(dir ~ "/since").strip_.to!long >= before, "the work is asked since the press");
        assert(kept(home, why).answer == "yes", "the press is kept before anything is fed");

        // 「[Opus 5.6] Answered no, nothing works and nothing is fed after it.」
        far.heard = null;
        remove(keptPathOf(home));
        far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `","answer":{"option":"no","closes":"`
            ~ stampOf(time(null) + 2) ~ `"}}`];
        assert(ask(to, home, "sky", feed, question, 1500, quick, ["/bin/sh", works]) == 0);
        assert(far.heard[$ - 1].rpc == "Answer");
    }

    // "it's just feed and ask."
    // 「[Opus 5.6] What the work asks after a yes is asked on the same activity, of the line fed last, and what was」
    // 「[Opus 5.6] pressed is handed back to it. The answer gives the activity its time anew.」
    {
        import core.stdc.time : time;
        import std.array : replace;
        import std.file : readText, write;
        enum asked = "Did you pull the cable?";
        auto handed = buildPath(dir, "handed");
        auto works = buildPath(dir, "asking");
        // 「[Opus 5.6] says is what the work prints until it was handed an answer, after is what it prints from then on.」
        string[] fedWhile(string says, string after, string[] answers, long stays = 2) {
            far.heard = null;
            if (exists(handed)) remove(handed);
            remove(keptPathOf(home));
            write(works, "if [ $# -eq 3 ]; then echo \"$2 $3\" >> " ~ handed ~ "; exit; fi\n"
                ~ "if [ -e " ~ handed ~ " ]; then " ~ after ~ "; else " ~ says ~ "; fi\n");
            const closes = stampOf(time(null) + stays);
            far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `","answer":{"option":"yes","closes":"` ~ closes ~ `"}}`];
            foreach (one; answers) far.answers["Answer"] ~= one.replace("CLOSES", stampOf(time(null) + stays + 1));
            assert(ask(to, home, "sky", feed, question, 1500, quick, ["/bin/sh", works]) == 0);
            string[] went;
            foreach (h; far.heard[4 .. $])
                if (h.rpc == "Feed") went ~= h.said["name"].str;
                else if (h.rpc == "Ask") went ~= h.said["proposal"].str ~ " of " ~ h.said["of"].str;
            return went;
        }
        enum waits = `{"start":"` ~ started ~ `","proposal":"` ~ asked ~ `"}`;
        enum pressedNo = `{"start":"` ~ started ~ `","proposal":"` ~ asked ~ `","answer":{"option":"no","closes":"CLOSES"}}`;
        enum says = "echo 'Reading the journal'; echo '17 " ~ asked ~ "'";

        auto went = fedWhile(says, "echo 'It was not the cable'", [waits, waits, pressedNo]);
        assert(went == ["Approved", "Reading the journal", asked ~ " of Reading the journal", "It was not the cable"], went.to!string);
        assert(readText(handed) == "17 no\n", readText(handed));

        // "same rule for approval, but for an approval a feed needs to have been displayed first."
        // 「[Opus 5.6] A question after a question, with no line between: what was pressed is fed, and it is asked of that.」
        went = fedWhile(says, "echo 'Reading the journal'; if [ $(wc -l < " ~ handed ~ ") -eq 1 ]; then echo '18 " ~ asked ~ "'; fi", [pressedNo]);
        assert(went == ["Approved", "Reading the journal", asked ~ " of Reading the journal", "You said no", asked ~ " of You said no"], went.to!string);
        assert(readText(handed) == "17 no\n18 no\n", readText(handed));

        // 「[Opus 5.6] Nobody pressed while the activity stood: the work is told, and waits for nobody.」
        fedWhile(says, "echo x", [waits], 1);
        assert(readText(handed).startsWith("17 ! " ~ asked ~ " was not answered"), readText(handed));

        // 「[Opus 5.6] What the service refuses is handed to the one who asked, whole, and the feeding goes on.」
        far.refusesAfter["Ask"] = 1;
        went = fedWhile(says, "echo 'Going on without'", [waits]);
        far.refusesAfter = null;
        assert(readText(handed).startsWith("17 ! Ask: ") && readText(handed).canFind("400"), readText(handed));
        assert(went[$ - 1] == "Going on without", went.to!string);
    }

    // 「[Fable 5.2] Asked again while it waits, as a mycelia started again does: nothing is started, the answer is read.」
    far.heard = null;
    a.answer = null;
    a.ends = 2000 + LASTS;
    assert(keep(home, 2000, a) is null);
    far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `","answer":{"option":"no"}}`];
    assert(ask(to, home, "sky", feed, question, 2000, quick) == 0);
    assert(far.heard.length == 1 && far.heard[0].rpc == "Answer");
    assert(kept(home, why).answer == "no");

    // 「[Fable 5.2] Ended while it waits: the end names the start and the proposal still unanswered.」
    far.heard = null;
    a.answer = null;
    assert(keep(home, 2000, a) is null);
    assert(end(to, home, 2000) == 0);
    assert(far.heard.length == 1 && far.heard[0].rpc == "End");
    assert(far.heard[0].said["start"].str == started && far.heard[0].said["unanswered"].str == question);

    // 「[Fable 5.2] Nothing pressed in its time is kept as that, and is no answer.」
    far.heard = null;
    remove(keptPathOf(home));
    far.answers["Answer"] = [`{"start":"` ~ started ~ `","proposal":"` ~ question ~ `"}`];
    assert(ask(to, home, "sky", feed, question, 3000, Pace(0.msecs, 10.msecs, 50.msecs, 0)) == 1);
    a = kept(home, why);
    assert(a.answer.length == 0 && a.refused.canFind("nothing was pressed"), textOf(a));

    // 「[Fable 5.2] What the service refuses is kept whole, and nothing after it is asked.」
    far.heard = null;
    remove(keptPathOf(home));
    far.statuses["Start"] = 401;
    far.answers["Start"] = [`{"code":"unauthenticated","message":"the caller is not known"}`];
    assert(ask(to, home, "sky", feed, question, 4000, quick) == 1);
    assert(far.heard.length == 1);
    a = kept(home, why);
    assert(a.refused.canFind("Start") && a.refused.canFind("401") && a.refused.canFind(`"message":"the caller is not known"`), textOf(a));
    assert(a.refused.canFind("did:key:"), "and says as whom mycelia asked: " ~ a.refused);

    // 「[Fable 5.2] A line that is no such line says nothing was asked.」
    assert(askedOf("not json") == Asked.init);
    assert(asking(Asked("s", "f", "p", 10), 9) && !asking(Asked("s", "f", "p", 10), 10));
    assert(!asking(Asked("s", "f", "p", 10, "yes"), 9) && !asking(Asked(null, "f", "p", 10), 9));

    writeln("activity: 0 failed");
}
