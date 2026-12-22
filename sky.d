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
    enum key = `"minutes":`;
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
}

private void sayOnce(string line) {
    import said : said;
    if (line == unsaid_) return;
    unsaid_ = line;
    if (line.length) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Fable 5.2] On the turn to down, what MYCELIA_SKY_DOWN names is run, and none of it waited for.」
private void runNamed() {
    import said : said;
    import std.process : Config, environment, spawnProcess;
    import std.stdio : File;
    import stills : unitsOf;
    string named;
    try {
        named = environment.get("MYCELIA_SKY_DOWN", "");
    } catch (Exception) {
    }
    auto command = unitsOf(named);
    if (command.length == 0) return;
    try {
        auto devnull = File("/dev/null", "r+");
        spawnProcess(command, devnull, devnull, devnull, null, Config.detached);
    } catch (Exception e) {
        said("mycelia: %.*s did not run on the turn to sky down: %.*s\n",
            cast(int) named.length, named.ptr, cast(int) e.msg.length, e.msg.ptr);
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
    auto minutes = minutesOf(text);
    if (minutes < 0) {
        sayOnce(unsaidOf(asked_, 0, text));
        return;
    }
    sayOnce(null);
    auto says = saysOf(minutes);
    if (says.length && !down_) {
        said("mycelia: %.*s\n", cast(int) says.length, says.ptr);
        runNamed();
    } else if (says.length == 0 && down_)
        said("mycelia: Sky is up: no row of its stream has waited for more than %d minutes\n", DOWN_PAST);
    down_ = says.length > 0;
}

// 「[Fable 5.2] Once a pass. ground is started and the loop goes on; its answer is read on the pass」
// 「[Fable 5.2] that finds it ended.」
void pass(const(char)[] home, long now) {
    import std.process : environment, kill, pipeProcess, Redirect, tryWait, wait;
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
    try {
        asked_ = commandOf(environment.get("MYCELIA_GROUND", ""), home);
        out_ = pipeProcess(asked_, Redirect.stdout | Redirect.stderrToStdout);
        going_ = true;
    } catch (Exception e) {
        answered(home, -1, e.msg);
    }
}
