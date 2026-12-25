module sky;
// "when we lose T ritual observability."
// "for long enough, and we know nothing is getting sent to K"
// "Thats like, 40 minutes of knowing its bad"
// "on piece 2, sky or ground knows this about itself right?"
// "Mycelia should just say this about itself, like"
// ""Sky down for N minutes""
// "where N is more than 40"
// "so Mycelia is the trigger"
// "and ag asks it itself, in every session, every minute"
// "yeah, wrongly owned"
//
// 「[Fable 5.2] How far behind sky is, is ground's to say (Ground-Code source/behind.d), and one」
// 「[Fable 5.2] fact of the machine. mycelia asks ground for it once a minute, keeps the answer」
// 「[Fable 5.2] whole in `behind` beside what else it keeps, and `mycelia behind` says what is kept:」
// 「[Fable 5.2] ag draws that. On the turn to a row of the stream having waited more than 40」
// 「[Fable 5.2] minutes mycelia says so, and runs what MYCELIA_SKY_DOWN names, as it does on the」
// 「[Fable 5.2] turn to overloaded (running.d). Where nothing is named, nothing runs.」
//
// "a live activity starts"
// "and the first ask is "T Sky down, start RCA ritual?""
// "like, maybe Mycelia owns the Starting and Stopping of it"
// "Right, and the way ramen communicates is using sound, its local, so, i say you do hear the Bad Bell when the 40min mark starts,"
// "and another slightly less Bad Bell sound on Approval and a worse Bad Bell on reject"
//
// 「[Fable 5.2] Where MYCELIA_RNS names a service, the same turn asks the person on the phone, through a」
// 「[Fable 5.2] mycelia of its own that the loop does not wait for (activity.d). What was pressed is kept」
// 「[Fable 5.2] (asked.d); on a yes what MYCELIA_SKY_APPROVED names is run, on a no what」
// 「[Fable 5.2] MYCELIA_SKY_REJECTED names, once. Sky up while the ask still waits ends it.」

// 「[Fable 5.2] As often as each ag asked it.」
enum EVERY = 60;
// 「[Fable 5.2] How long ground is given to answer: it reads every transcript there is.」
enum ANSWERS_WITHIN = 45;
enum DOWN_PAST = 40;
enum KEPT = ".local/state/ug/behind";

bool due(long last, long now) {
    return last <= 0 || now - last >= EVERY;
}

string keptPathOf(const(char)[] home) {
    return (home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/" ~ KEPT;
}

// 「[Fable 5.2] The ground asked: the one MYCELIA_GROUND names, else the one ground installs for」
// 「[Fable 5.2] the user mycelia runs as.」
string[] commandOf(const(char)[] named, const(char)[] home) {
    if (named.length) return [named.idup, "behind"];
    return [(home.length && home[$ - 1] == '/' ? home[0 .. $ - 1] : home).idup ~ "/.local/bin/ground", "behind"];
}

// 「[Fable 5.2] The whole minutes ground says the oldest row of its stream has waited; -1 where its」
// 「[Fable 5.2] answer names none, as a ground from before it said them does.」
long minutesOf(const(char)[] answer) {
    return numberOf(answer, `"minutes":`);
}

// 「[Fable 5.2] How many rows ground says wait; -1 where its answer names none.」
long rowsOf(const(char)[] answer) {
    return numberOf(answer, `"rows":`);
}

private long numberOf(const(char)[] answer, string key) {
    if (answer.length < key.length + 1) return -1;
    foreach (i; 0 .. answer.length - key.length) {
        if (answer[i .. i + key.length] != key) continue;
        long v = 0;
        size_t at = i + key.length;
        if (at >= answer.length || answer[at] < '0' || answer[at] > '9') return -1;
        while (at < answer.length && answer[at] >= '0' && answer[at] <= '9') v = v * 10 + (answer[at++] - '0');
        return v;
    }
    return -1;
}

string questionOf(const(char)[] node) {
    return (node.length ? node.idup ~ " " : "") ~ "Sky down, start RCA ritual?";
}

string saysOf(long minutes) {
    import std.conv : to;
    return minutes > DOWN_PAST ? "Sky down for " ~ minutes.to!string ~ " minutes" : null;
}

// 「[Fable 5.2] What is said, and kept in the answer's place, where ground did not say it.」
string unsaidOf(const(string)[] command, int status, const(char)[] answered) {
    import std.array : join;
    import std.conv : to;
    import std.string : strip;
    return command.join(" ") ~ " did not say how far behind sky is: "
        ~ (status != 0 ? "it exited " ~ status.to!string : "it named no minutes") ~ ": " ~ answered.strip.idup;
}

// 「[Fable 5.2] What `mycelia behind` answers from what is kept, and with what it exits. What is kept」
// 「[Fable 5.2] for longer than three askings is nobody's answer: no mycelia asks ground here.」
struct Word {
    int status;
    string says;
}

Word wordOf(long at, const(char)[] kept, long now) {
    import std.conv : to;
    if (at <= 0 || kept.length == 0) return Word(1, "mycelia keeps nothing of how far behind sky is");
    if (now - at > 3 * EVERY)
        return Word(1, "what mycelia keeps of how far behind sky is, is " ~ (now - at).to!string
            ~ " seconds old: no mycelia asks ground here");
    return Word(kept[0] == '{' ? 0 : 1, kept.idup);
}

// 「[Fable 5.2] --- In mycelia's loop ---」

private __gshared {
    import std.process : ProcessPipes;
    ProcessPipes out_;
    string[] asked_;
    bool going_;
    long last_;
    bool down_;
    string unsaid_;
    bool restored_;
    string[] self_;
    string unread_;
}

// 「[Fable 5.2] The mycelia that asks: this one, started again with what it is to ask. A test names another.」
void asksWith(string[] command) {
    self_ = command;
}

// 「[Fable 5.2] As a mycelia started again holds it: nothing of what it knew.」
void anew() {
    going_ = false;
    last_ = 0;
    down_ = false;
    unsaid_ = null;
    restored_ = false;
    unread_ = null;
}

private string named(string name) {
    import std.process : environment;
    try {
        return environment.get(name, "");
    } catch (Exception) {
        return null;
    }
}

private void asks(string[] words) {
    import said : said;
    import std.array : join;
    import std.file : thisExePath;
    import std.process : Config, spawnProcess;
    import std.stdio : File, stderr;
    string[] command;
    try {
        command = (self_.length ? self_ : [thisExePath()]) ~ words;
        // 「[Fable 5.2] What it says is said in this mycelia's log.」
        spawnProcess(command, File("/dev/null", "r"), stderr, stderr, null, Config.detached);
    } catch (Exception e) {
        auto line = command.join(" ");
        said("mycelia: %.*s did not run: %.*s\n", cast(int) line.length, line.ptr, cast(int) e.msg.length, e.msg.ptr);
    }
}

// 「[Fable 5.2] What a mycelia started again knows from what the one before it kept: whether sky was」
// 「[Fable 5.2] down, so that being started is no turn, and an ask that still waits, which is read on.」
private void restore(const(char)[] home, long now) {
    import asked : asking, keptAsk = kept;
    import std.conv : ConvException, to;
    import std.file : exists, readText;
    import std.string : indexOf;
    try {
        auto path = keptPathOf(home);
        if (!path.exists) return;
        auto text = readText(path);
        auto nl = text.indexOf('\n');
        if (nl <= 0) return;
        const at = text[0 .. nl].to!long;
        if (now - at > 3 * EVERY) return;
        down_ = saysOf(minutesOf(text[nl + 1 .. $])).length > 0;
    } catch (Exception) {
        return;
    }
    if (!down_ || named("MYCELIA_RNS").length == 0) return;
    string why;
    auto a = keptAsk(home, why);
    if (asking(a, now)) asks(["activity", "ask", "sky", a.feed, a.proposal]);
}

// 「[Fable 5.2] Once a pass: what was pressed since is acted on, once.」
private void acts(const(char)[] home, long now) {
    import asked : keep, keptAsk = kept;
    import said : said;
    if (named("MYCELIA_RNS").length == 0) return;
    string why;
    auto a = keptAsk(home, why);
    if (why != unread_) {
        unread_ = why;
        if (why.length) said("mycelia: %.*s\n", cast(int) why.length, why.ptr);
    }
    if (a.answer.length == 0 || a.acted) return;
    a.acted = true;
    if (auto unkept = keep(home, now, a)) {
        if (unkept != unread_) said("mycelia: %.*s\n", cast(int) unkept.length, unkept.ptr);
        unread_ = unkept;
        return;
    }
    said("mycelia: %.*s was answered %.*s\n", cast(int) a.proposal.length, a.proposal.ptr, cast(int) a.answer.length, a.answer.ptr);
    if (a.answer == "yes") runNamed("MYCELIA_SKY_APPROVED", "sky's ask was answered yes");
    else if (a.answer == "no") runNamed("MYCELIA_SKY_REJECTED", "sky's ask was answered no");
}

private void sayOnce(string line) {
    import said : said;
    if (line == unsaid_) return;
    unsaid_ = line;
    if (line.length) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Fable 5.2] What the machine names for a moment is run, and none of it waited for.」
private void runNamed(string name, string when) {
    import said : said;
    import std.process : Config, spawnProcess;
    import std.stdio : File;
    import stills : unitsOf;
    auto what = named(name);
    auto command = unitsOf(what);
    if (command.length == 0) return;
    try {
        auto devnull = File("/dev/null", "r+");
        spawnProcess(command, devnull, devnull, devnull, null, Config.detached);
    } catch (Exception e) {
        said("mycelia: %.*s did not run when %.*s: %.*s\n",
            cast(int) what.length, what.ptr, cast(int) when.length, when.ptr, cast(int) e.msg.length, e.msg.ptr);
    }
}

// 「[Fable 5.2] The moment it was asked, a newline, and the text, as mycelia keeps the rest (mycelia.d」
// 「[Fable 5.2] keepAt): written beside and moved over, and its person's alone.」
private void keepAt(string path, long at, const(char)[] text) {
    import said : said;
    import std.conv : octal, to;
    import std.file : mkdirRecurse, rename, setAttributes, write;
    import std.path : dirName;
    try {
        mkdirRecurse(dirName(path));
        write(path ~ ".new", at.to!string ~ "\n" ~ text);
        setAttributes(path ~ ".new", octal!600);
        rename(path ~ ".new", path);
    } catch (Exception e) {
        said("mycelia: how far behind sky is was not kept at %.*s: %.*s\n",
            cast(int) path.length, path.ptr, cast(int) e.msg.length, e.msg.ptr);
    }
}

private void answered(const(char)[] home, int status, const(char)[] text) {
    import said : said;
    import std.string : strip;
    auto path = keptPathOf(home);
    if (status != 0) {
        auto why = unsaidOf(asked_, status, text);
        keepAt(path, last_, why);
        sayOnce(why);
        return;
    }
    // 「[Fable 5.2] What ground answered is kept whole, for the days ag draws. One that names no」
    // 「[Fable 5.2] minutes is said once, and whether sky is down is not known of it.」
    keepAt(path, last_, text.strip);
    // "can you at least make sure we have K side obs into T rituals ?"
    // 「[Fable 5.2] Rows that wait in a ground that reaches no node are carried to the node」
    // 「[Fable 5.2] MYCELIA_CARRIES_TO names, by a mycelia of its own that the loop does not wait for (carries.d).」
    if (rowsOf(text) > 0 && named("MYCELIA_CARRIES_TO").length && asked_.length > 1)
        asks(["carry", named("MYCELIA_CARRIES_TO")] ~ asked_[0 .. $ - 1]);
    auto minutes = minutesOf(text);
    if (minutes < 0) {
        sayOnce(unsaidOf(asked_, 0, text));
        return;
    }
    sayOnce(null);
    auto says = saysOf(minutes);
    if (says.length && !down_) {
        said("mycelia: %.*s\n", cast(int) says.length, says.ptr);
        runNamed("MYCELIA_SKY_DOWN", "sky turned down");
        if (named("MYCELIA_RNS").length) asks(["activity", "ask", "sky", says, questionOf(named("MYCELIA_NODE"))]);
    } else if (says.length == 0 && down_) {
        import asked : asking, keptAsk = kept;
        said("mycelia: Sky is up: no row of its stream has waited for more than %d minutes\n", DOWN_PAST);
        string why;
        if (named("MYCELIA_RNS").length && asking(keptAsk(home, why), last_)) asks(["activity", "end"]);
    }
    down_ = says.length > 0;
}

// "for this i would allow the RCA agent to write into an Incidents folder in the Obsidian"
// 「[Fable 5.2] Each asking, the incident's note MYCELIA_INCIDENT hands out is brought to the node」
// 「[Fable 5.2] MYCELIA_INCIDENT_TO names, the one that keeps the vault, by a mycelia of its own that the loop」
// 「[Fable 5.2] does not wait for (incident.d). Where either is unnamed, nothing is brought.」
private void brings() {
    import stills : unitsOf;
    auto to = named("MYCELIA_INCIDENT_TO");
    auto hands = unitsOf(named("MYCELIA_INCIDENT"));
    if (to.length && hands.length) asks(["incident", to] ~ hands);
}

// 「[Opus 5.6] Why the system would not run the file at path; null where it would. std.process leaves the」
// 「[Opus 5.6] child of a start that fails to nobody, and its process number is never handed back: q, which」
// 「[Opus 5.6] keeps no ground, held 454 dead children on 2026-12-25, one more each minute, of the 2293 it may have.」
private string unrunnable(string path) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.unistd : access, X_OK;
    import std.string : fromStringz, indexOf, toStringz;
    if (path.indexOf('/') < 0 || access(path.toStringz, X_OK) == 0) return null;
    return "Failed to execute '" ~ path ~ "' (" ~ strerror(errno).fromStringz.idup ~ ")";
}

// 「[Fable 5.2] Once a pass. ground is started and the loop goes on; its answer is read on the pass」
// 「[Fable 5.2] that finds it ended.」
void pass(const(char)[] home, long now) {
    import std.process : environment, kill, pipeProcess, Redirect, tryWait, wait;
    if (!restored_) {
        restored_ = true;
        restore(home, now);
    }
    acts(home, now);
    if (going_) {
        try {
            auto ended = tryWait(out_.pid);
            if (!ended.terminated) {
                if (now - last_ < ANSWERS_WITHIN) return;
                kill(out_.pid);
                wait(out_.pid);
                going_ = false;
                answered(home, -1, "it did not answer within 45 seconds");
                return;
            }
            char[] text;
            foreach (chunk; out_.stdout.byChunk(4096)) text ~= chunk;
            going_ = false;
            answered(home, ended.status, text);
        } catch (Exception e) {
            going_ = false;
            answered(home, -1, e.msg);
        }
        return;
    }
    if (!due(last_, now)) return;
    last_ = now;
    brings();
    try {
        asked_ = commandOf(environment.get("MYCELIA_GROUND", ""), home);
        if (auto why = unrunnable(asked_[0])) {
            answered(home, -1, why);
            return;
        }
        out_ = pipeProcess(asked_, Redirect.stdout | Redirect.stderrToStdout);
        going_ = true;
    } catch (Exception e) {
        answered(home, -1, e.msg);
    }
}
