module incident;

// "Create Obsidian vault note using teranos/chronograph"
// "and when the Document is created, any tap on this activity would bring you to that doc via a deeplink, so i can get to it on my phone on the Obsidian App."
// "for this i would allow the RCA agent to write into an Incidents folder in the Obsidian"
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
//
// 「[Fable 5.2] A ritual performed where no key is leaves its note there: on t, 2026-12-24, the ritual box」
// 「[Fable 5.2] held t-sky-down-h1 and its picture, and nothing brought them to where a person reads.」
// 「[Fable 5.2] mycelia has a key the node that keeps the vault lets in, so it runs what hands the note out,」
// 「[Fable 5.2] posts it as it was handed, signed by its own key (QNTX-Provenance vault `incident`), and gives」
// 「[Fable 5.2] the node's answer back whole to what handed it out: the note's place in the vault, and the」
// 「[Fable 5.2] link that opens it in Obsidian. A note that says what was brought last is not posted again.」
//
// 「[Fable 5.2] What hands out writes one line, a JSON object naming `note` and `text`, and `picture` as」
// 「[Fable 5.2] base64 where one is drawn; an empty line or {} where no note stands. It then reads the」
// 「[Fable 5.2] node's answer on its input until that ends: nothing, where the node took nothing.」

// 「[Fable 5.2] How long the node is given to answer.」
enum ANSWERS_WITHIN = 60;
// 「[Fable 5.2] The sigil of the vault that takes it.」
enum TAKES = "/api/vault/incident";
// 「[Fable 5.2] What was brought last and what the node answered, beside what else mycelia keeps.」
enum KEPT = ".local/state/ug/incident";

struct Brought {
    string note;
    // 「[Fable 5.2] The note's place in the vault and the link that opens it, as the node answered.」
    string path;
    string open;
    bool posted;
    string why;
}

string keptPathOf(const(char)[] home) {
    return (home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/" ~ KEPT;
}

private string markOf(const(char)[] line) {
    import std.digest : toHexString;
    import std.digest.sha : sha256Of;
    return sha256Of(line).toHexString.idup;
}

private string strOf(const(char)[] object, string key) {
    import std.json : JSONType, parseJSON;
    try {
        auto j = parseJSON(object);
        if (j.type != JSONType.object) return null;
        auto v = key in j;
        return v !is null && v.type == JSONType.string ? v.str : null;
    } catch (Exception) {
        return null;
    }
}

// 「[Fable 5.2] The mark of what was brought last, a newline, and the node's answer: written beside and」
// 「[Fable 5.2] moved over, and its person's alone. What was not kept is said: the note is then posted again.」
private string keep(string path, string mark, const(char)[] answer) {
    import std.conv : octal;
    import std.file : mkdirRecurse, rename, setAttributes, write;
    import std.path : dirName;
    try {
        mkdirRecurse(dirName(path));
        write(path ~ ".new", mark ~ "\n" ~ answer);
        setAttributes(path ~ ".new", octal!600);
        rename(path ~ ".new", path);
        return null;
    } catch (Exception e) {
        return "what was brought was not kept at " ~ path ~ ": " ~ e.msg;
    }
}

// 「[Fable 5.2] Runs what hands the note out and brings what it handed to node. Where the node did not」
// 「[Fable 5.2] take it, why holds what it said, whole, and what handed out was answered nothing.」
Brought bring(const(string)[] hands, string node, const(char)[] home) {
    import carries : heldAt;
    import http : httpPostInto, ToNode;
    import std.array : join;
    import std.conv : to;
    import std.file : exists, readText;
    import std.json : JSONType, parseJSON;
    import std.process : pipeProcess, Redirect, wait;
    import std.string : indexOf, strip;

    Brought b;
    const command = hands.join(" ");
    try {
        auto p = pipeProcess(hands, Redirect.stdin | Redirect.stdout);
        // 「[Fable 5.2] One line: through ssh the far side's output is not seen to end while it reads (carries.d).」
        char[] line = p.stdout.readln().dup;
        while (line.length && (line[$ - 1] == '\n' || line[$ - 1] == '\r')) line = line[0 .. $ - 1];
        // 「[Fable 5.2] What handed out is answered what it is given here, and how it ended is read.」
        int answeredWith(const(char)[] answer) {
            if (answer.length) p.stdin.rawWrite(answer);
            p.stdin.close();
            return wait(p.pid);
        }

        bool isNote = false, stands = false;
        string unread;
        try {
            if (line.strip.length) {
                auto j = parseJSON(line);
                if (j.type == JSONType.object && j.object.length == 0) {
                } else if (j.type == JSONType.object && "note" in j && j["note"].type == JSONType.string
                    && "text" in j && j["text"].type == JSONType.string) {
                    isNote = stands = true;
                    b.note = j["note"].str;
                } else {
                    stands = true;
                }
            }
        } catch (Exception e) {
            stands = true;
            unread = e.msg;
        }
        if (!stands) {
            const status = answeredWith(null);
            if (status != 0) b.why = command ~ " handed out no note and exited " ~ status.to!string;
            return b;
        }
        if (!isNote) {
            answeredWith(null);
            b.why = command ~ " handed out what is no note" ~ (unread.length ? " (" ~ unread ~ ")" : "")
                ~ ", an object naming note and text: " ~ line.idup;
            return b;
        }

        const mark = markOf(line);
        const keptAt = keptPathOf(home);
        try {
            if (keptAt.exists) {
                auto kept = readText(keptAt);
                const nl = kept.indexOf('\n');
                if (nl > 0 && kept[0 .. nl] == mark) {
                    auto answer = kept[nl + 1 .. $];
                    b.path = strOf(answer, "path");
                    b.open = strOf(answer, "open");
                    const status = answeredWith(answer);
                    if (status != 0)
                        b.why = command ~ " exited " ~ status.to!string ~ " on the node's answer: " ~ answer;
                    return b;
                }
            }
        } catch (Exception) {
            // 「[Fable 5.2] What is kept does not read: the note is posted, and what is kept written anew.」
        }

        auto signedFor = heldAt(node, b.why);
        if (signedFor is null) {
            answeredWith(null);
            return b;
        }
        auto dest = new char[256 * 1024];
        auto r = httpPostInto(node ~ TAKES, line, ToNode(null, signedFor), dest, ANSWERS_WITHIN);
        if (r.code != 0 || r.overran || r.status != 200) {
            answeredWith(null);
            b.why = node ~ " did not take the note " ~ b.note ~ ": "
                ~ (r.code != 0 ? "curl " ~ r.code.to!string ~ ": " ~ r.why().idup
                    : r.overran ? "its answer was larger than mycelia reads"
                    : r.status.to!string ~ ": " ~ dest[0 .. r.len].idup);
            return b;
        }
        auto answer = dest[0 .. r.len].idup;
        b.posted = true;
        b.path = strOf(answer, "path");
        b.open = strOf(answer, "open");
        b.why = keep(keptAt, mark, answer);
        const status = answeredWith(answer);
        if (status != 0)
            b.why = (b.why.length ? b.why ~ "; " : "") ~ command ~ " exited " ~ status.to!string ~ " on the node's answer: " ~ answer;
    } catch (Exception e) {
        b.why = command ~ " did not run: " ~ e.msg;
    }
    return b;
}

// 「[Fable 5.2] mycelia incident <node> <what hands the note out>: what was brought is said, and a refusal whole.」
int incidentMain(string[] args, const(char)[] home) {
    import said : said;
    import std.file : exists, mkdirRecurse, readText, remove, write;
    import std.path : dirName;
    import std.stdio : stderr;
    if (args.length < 2) {
        said("mycelia incident <node> <command>: the node that keeps the vault, and what hands the incident's note out\n");
        return 2;
    }
    auto b = bring(args[1 .. $], args[0], home);
    // 「[Fable 5.2] The moment as said writes it, and the line whole after it: said cuts a line at 2048 (activity.d).」
    void say(string line) {
        said("mycelia: ");
        stderr.writeln(line);
        stderr.flush();
    }
    if (b.posted)
        say(b.note ~ " is in the vault " ~ args[0] ~ " keeps, at " ~ b.path ~ ": " ~ b.open);
    // 「[Fable 5.2] It is brought every minute: what went wrong the same way as the last time is not said again.」
    const saidAt = keptPathOf(home) ~ ".why";
    string before;
    try {
        if (saidAt.exists) before = readText(saidAt);
    } catch (Exception) {
    }
    if (b.why != before) {
        try {
            if (b.why.length) {
                mkdirRecurse(dirName(saidAt));
                write(saidAt, b.why);
            } else if (saidAt.exists)
                remove(saidAt);
        } catch (Exception e) {
            say("what went wrong was not kept at " ~ saidAt ~ ", so it is said again each time: " ~ e.msg);
        }
        if (b.why.length) say(b.why);
        else say("an incident's note is brought to " ~ args[0] ~ " again");
    }
    return b.why.length ? 1 : 0;
}
