module asked;
// "a live activity starts"
// "and the first ask is "T Sky down, start RCA ritual?""
// "like, maybe Mycelia owns the Starting and Stopping of it"
// "Mycelia would be able to say multiple things about this, including that the ritual is approved"
//
// 「[Fable 5.2] What mycelia asked the person on the phone, kept in `asked` beside what else it keeps:」
// 「[Fable 5.2] the start the service gave, what was fed and proposed, when it ends, and what was pressed.」
// 「[Fable 5.2] The mycelia that speaks to the service (activity.d) writes it, and the one in the loop」
// 「[Fable 5.2] (sky.d) reads it, so a mycelia started again knows what was asked before it.」

enum KEPT = ".local/state/ug/asked";

struct Asked {
    // 「[Fable 5.2] The service's name of the start (rns.proto StartResponse).」
    string start;
    string feed;
    string proposal;
    long ends;
    // 「[Fable 5.2] The option pressed; empty while nothing was.」
    string answer;
    // 「[Fable 5.2] What the service refused or did not answer, whole; empty where it did what was asked.」
    string refused;
    // 「[Fable 5.2] The loop did what the answer names, once.」
    bool acted;
}

string keptPathOf(const(char)[] home) {
    return (home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/" ~ KEPT;
}

// 「[Fable 5.2] Asked and waiting for a press: started, unanswered, not refused, and not past its time.」
bool asking(const Asked a, long now) {
    return a.start.length > 0 && a.answer.length == 0 && a.refused.length == 0 && now < a.ends;
}

string textOf(const Asked a) {
    import std.json : JSONValue;
    JSONValue j = ["start": a.start, "feed": a.feed, "proposal": a.proposal, "answer": a.answer, "refused": a.refused];
    j["ends"] = a.ends;
    j["acted"] = a.acted;
    return j.toString;
}

// 「[Fable 5.2] What a kept line says was asked. One that is no such line says nothing was.」
Asked askedOf(const(char)[] text) {
    import std.json : JSONException, JSONType, parseJSON;
    Asked a;
    if (text.length == 0) return a;
    try {
        auto j = parseJSON(text);
        if (j.type != JSONType.object) return a;
        string str(string key) {
            auto v = key in j;
            return v !is null && v.type == JSONType.string ? v.str : null;
        }
        a.start = str("start");
        a.feed = str("feed");
        a.proposal = str("proposal");
        a.answer = str("answer");
        a.refused = str("refused");
        if (auto v = "ends" in j) if (v.type == JSONType.integer) a.ends = v.integer;
        if (auto v = "acted" in j) a.acted = v.type == JSONType.true_;
    } catch (JSONException) {
        return Asked.init;
    }
    return a;
}

// 「[Fable 5.2] What is kept under home. Nothing kept, or nothing read, is nothing asked, and why says so.」
Asked kept(const(char)[] home, out string why) {
    import std.file : exists, readText;
    import std.string : indexOf;
    auto path = keptPathOf(home);
    try {
        if (!path.exists) return Asked.init;
        auto text = readText(path);
        auto nl = text.indexOf('\n');
        return askedOf(nl < 0 ? text : text[nl + 1 .. $]);
    } catch (Exception e) {
        why = path ~ " was not read: " ~ e.msg;
        return Asked.init;
    }
}

// 「[Fable 5.2] The moment, a newline, and the line, as mycelia keeps the rest: written beside and moved」
// 「[Fable 5.2] over, and its person's alone. Null where it was kept, else why it was not.」
string keep(const(char)[] home, long at, const Asked a) {
    import std.conv : octal, to;
    import std.file : mkdirRecurse, rename, setAttributes, write;
    import std.path : dirName;
    auto path = keptPathOf(home);
    try {
        mkdirRecurse(dirName(path));
        write(path ~ ".new", at.to!string ~ "\n" ~ textOf(a));
        setAttributes(path ~ ".new", octal!600);
        rename(path ~ ".new", path);
    } catch (Exception e) {
        return path ~ " was not written: " ~ e.msg;
    }
    return null;
}
