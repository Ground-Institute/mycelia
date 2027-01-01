module leaves;

// "so R's nodes come and go down with it's session, and randomly i want to see T participate similarily."
// "random in the sense, that Noah is just like there and not there at times, like most of the time, when i am asleep Noah would be more likely awake"
// "so it should own it"
//
// 「[Opus 5.6] What MYCELIA_LEAVES names, units of the user's systemd, leaves now and then while the person is」
// 「[Opus 5.6] away from the machine MYCELIA_LEAVES_WHILE_AWAY names, so that another user of this machine has it.」
// 「[Opus 5.6] That machine's mycelia says in etcd that its person is away (running.d). A draw every two minutes」
// 「[Opus 5.6] says whether they leave and for how long: after half an hour at night, counted over many draws, and」
// 「[Opus 5.6] after two hours by day. They are back at that time, or once the person is.」

// "like, a save signal that i am not here is if my laptop is on screensaver."
// 「[Opus 5.6] Away is a locked screen, or nobody at it for `after` seconds.」
bool awayBy(bool locked, long idle, bool idleRead, long after) {
    return locked || (idleRead && after > 0 && idle >= after);
}

enum DRAWN_EVERY = 120;

// 「[Opus 5.6] One in how many draws leaves, by the hour of the day here.」
int oneIn(int hour) { return hour >= 23 || hour < 8 ? 15 : 60; }

// 「[Opus 5.6] The minutes of one draw, 20 to 119, or 0 for none.」
int drawn(int hour, uint first, uint second) {
    return first % oneIn(hour) ? 0 : 20 + cast(int) (second % 100);
}

// "my agent's could still be there though"
// 「[Opus 5.6] Whether a process of the user's is at work, by its name and the cgroup it stands in: claude, wherever」
// 「[Opus 5.6] it runs, and what a unit that would leave runs beside itself, or an agent's terminal does.」
bool atWork(const(char)[] name, const(char)[] cgroup, const(string)[] units) {
    if (name == "claude") return true;
    if (name.length == 0 || name == "qntx" || name == "herdr-core") return false;
    foreach (part; parts(cgroup)) {
        foreach (u; units) if (part == u) return true;
        enum TERMINAL = "hc-serve-";
        if (part.length > TERMINAL.length && part[0 .. TERMINAL.length] == TERMINAL) return true;
    }
    return false;
}

private const(char)[][] parts(const(char)[] path) {
    const(char)[][] all;
    size_t from = 0;
    foreach (i, c; path)
        if (c == '/' || c == '\n') {
            if (i > from) all ~= path[from .. i];
            from = i + 1;
        }
    if (from < path.length) all ~= path[from .. $];
    return all;
}

// 「[Opus 5.6] Until when they are gone, kept in the user's state: a mycelia that started again brings them back.」
enum KEPT = ".local/state/ug/leaves";

private __gshared {
    string home_;
    string[] units_;
    string[] notWhile_;
    long until_, drawnAt_, triedAt_;
    string line_;
}

// 「[Opus 5.6] Names what leaves, once. MYCELIA_LEAVES_NOT_WHILE names units of the system that hold it while」
// 「[Opus 5.6] they are active: a job, on a machine that runs jobs.」
void leavesFrom(const(char)[] home) {
    import said : said;
    import std.array : join;
    import std.file : exists, readText;
    import std.conv : to;
    import std.process : environment;
    import std.string : strip;
    import stills : unitsOf;
    units_ = unitsOf(environment.get("MYCELIA_LEAVES", ""));
    if (units_.length == 0) return;
    notWhile_ = unitsOf(environment.get("MYCELIA_LEAVES_NOT_WHILE", ""));
    home_ = home.idup;
    until_ = 0;
    try {
        auto kept = home_ ~ "/" ~ KEPT;
        if (exists(kept)) until_ = readText(kept).strip.to!long;
    } catch (Exception e) {
        // 「[Opus 5.6] Gone since when is not known, so they are brought back.」
        until_ = 1;
        sayOnce("until when they are gone was not read: " ~ e.msg);
    }
    auto named = units_.join(", ");
    said("mycelia: %.*s leaves now and then while its person is away\n", cast(int) named.length, named.ptr);
}

private void sayOnce(string line) {
    import said : said;
    if (line == line_) return;
    line_ = line;
    if (line.length) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
}

// 「[Opus 5.6] Why they do not leave now, or null: what is at work here, or why that is not known.」
string held() {
    import std.conv : to;
    import std.process : execute;
    import std.string : strip;
    foreach (u; notWhile_) {
        auto r = execute(["systemctl", "show", "-P", "ActiveState", u]);
        if (r.status != 0) return "whether " ~ u ~ " is at work was not said: " ~ r.output.strip.idup;
        if (r.output.strip != "inactive") return u ~ " is " ~ r.output.strip.idup;
    }
    version (linux) {
        import core.sys.posix.unistd : getuid;
        import std.file : dirEntries, DirEntry, readText, SpanMode;
        import std.path : baseName;
        foreach (e; dirEntries("/proc", SpanMode.shallow)) {
            auto pid = baseName(e.name);
            if (pid[0] < '0' || pid[0] > '9') continue;
            // 「[Opus 5.6] A process that ended while it was looked at is not at work.」
            try {
                if (e.statBuf.st_uid != getuid()) continue;
                auto name = readText(e.name ~ "/comm").strip;
                if (atWork(name, readText(e.name ~ "/cgroup"), units_)) return name.idup ~ " is at work, pid " ~ pid;
            } catch (Exception) {
            }
        }
        return null;
    } else return "what is at work is read on Linux alone";
}

private bool did(bool start) {
    import std.array : join;
    import std.process : execute;
    import std.string : strip;
    string why;
    try {
        auto r = execute(["systemctl", "--user", start ? "start" : "stop"] ~ units_);
        if (r.status == 0) return true;
        why = r.output.strip.idup;
    } catch (Exception e) {
        why = e.msg;
    }
    sayOnce(units_.join(", ") ~ (start ? " did not come back: " : " did not leave: ") ~ why);
    return false;
}

private bool back(string why) {
    import std.array : join;
    import std.file : exists, remove;
    if (!did(true)) return false;
    try {
        if (exists(home_ ~ "/" ~ KEPT)) remove(home_ ~ "/" ~ KEPT);
    } catch (Exception e) {
        sayOnce("that they are back was not kept: " ~ e.msg);
        return false;
    }
    until_ = 0;
    sayOnce(units_.join(", ") ~ " is back: " ~ why);
    return true;
}

// 「[Opus 5.6] They leave for `minutes`. When they are back is written down before they go.」
bool leave(int minutes, long now) {
    import std.array : join;
    import std.conv : to;
    import std.file : mkdirRecurse, write;
    import std.path : dirName;
    string why;
    try why = held();
    catch (Exception e) why = "what is at work was not read: " ~ e.msg;
    if (why.length) {
        sayOnce(units_.join(", ") ~ " does not leave: " ~ why);
        return false;
    }
    auto until = now + minutes * 60;
    try {
        mkdirRecurse(dirName(home_ ~ "/" ~ KEPT));
        write(home_ ~ "/" ~ KEPT, until.to!string ~ "\n");
    } catch (Exception e) {
        sayOnce(units_.join(", ") ~ " does not leave: until when could not be kept: " ~ e.msg);
        return false;
    }
    until_ = until;
    if (!did(false)) {
        // 「[Opus 5.6] Some of them may have left: they are brought back, now or as soon as they can be.」
        until_ = 1;
        back("it did not leave");
        return false;
    }
    sayOnce(units_.join(", ") ~ " left for " ~ minutes.to!string ~ " minutes: its person is away");
    return true;
}

// 「[Opus 5.6] Once a pass. `known` is whether etcd said it lately: without that nothing leaves, and what」
// 「[Opus 5.6] left is back at its time.」
void pass(bool known, bool away, long now) {
    if (units_.length == 0) return;
    if (until_) {
        if (now - triedAt_ < 10) return;
        string why = now >= until_ ? "its time is over" : known && !away ? "its person is" : null;
        if (why.length == 0) return;
        triedAt_ = now;
        back(why);
        return;
    }
    if (!known || !away || now - drawnAt_ < DRAWN_EVERY) return;
    drawnAt_ = now;
    import std.datetime.systime : Clock;
    import std.random : unpredictableSeed;
    auto minutes = drawn(Clock.currTime.hour, unpredictableSeed, unpredictableSeed);
    if (minutes) leave(minutes, now);
}
