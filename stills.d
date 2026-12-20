module stills;
// "right, but. then you would say, why not make Mycelia mem pressure aware"
//
// 「[Opus 5.5] While its machine says it is overloaded (ready.d), what MYCELIA_STILLS names stands」
// 「[Opus 5.5] still: systemd freezes those units, and thaws them once memory is calm again. On k it」
// 「[Opus 5.5] is nix-daemon, under which every build runs: one started while k was calm (2026-12-20」
// 「[Opus 5.5] 22:55) took k to a load of 57, and went on while k said it was overloaded. A frozen」
// 「[Opus 5.5] build keeps the memory it holds; it stops asking for more. Where the machine names」
// 「[Opus 5.5] nothing, nothing is frozen.」

// 「[Opus 5.5] The units `named` names, one to a word.」
string[] unitsOf(const(char)[] named) {
    string[] units;
    size_t from = 0;
    foreach (i, c; named)
        if (c == ' ' || c == '\t') {
            if (i > from) units ~= named[from .. i].idup;
            from = i + 1;
        }
    if (from < named.length) units ~= named[from .. $].idup;
    return units;
}

// 「[Opus 5.5] What freezes `units`, or thaws them. They are the system's and mycelia runs as its」
// 「[Opus 5.5] machine's user, so through sudo, which asks nothing of a user the machine lets.」
// 「[Opus 5.5] Either, done twice, is done once: systemd answers 0 to both.」
string[] commandOf(bool still, const(string)[] units) {
    return ["sudo", "-n", "systemctl", still ? "freeze" : "thaw"] ~ units.dup;
}

// 「[Opus 5.5] What is said once it was done.」
string lineOf(bool still, const(string)[] units) {
    import std.array : join;
    return still
        ? units.join(", ") ~ " stands still: work stands still for memory"
        : units.join(", ") ~ " goes on: memory is calm again";
}

// 「[Opus 5.5] What is said where it was not done, with what was answered.」
string refusedOf(bool still, const(string)[] units, const(char)[] answered) {
    import std.array : join;
    import std.string : strip;
    return (units.join(", ") ~ (still ? " was not frozen" : " was not thawed")
        ~ " while " ~ (still ? "work stands still for memory" : "memory is calm again") ~ ": "
        ~ answered.strip).idup;
}

// 「[Opus 5.5] How long a refusal is let be before it is asked again.」
enum AGAIN = 60;

private bool still_;
private bool done_;
private long triedAt_;
private string refused_;

// 「[Opus 5.5] Once a pass. The first pass does what the machine is in, so a mycelia that ended while」
// 「[Opus 5.5] they stood still thaws them; after that, only when overloaded changes.」
void pass(bool overloaded, long now) {
    import said : said;
    import std.process : environment, execute;
    auto units = unitsOf(environment.get("MYCELIA_STILLS", ""));
    if (units.length == 0) return;
    if (done_ && overloaded == still_) {
        refused_ = null;
        return;
    }
    if (refused_.length && now - triedAt_ < AGAIN) return;
    triedAt_ = now;
    string answered;
    int status;
    try {
        auto r = execute(commandOf(overloaded, units));
        status = r.status;
        answered = r.output;
    } catch (Exception e) {
        status = -1;
        answered = e.msg;
    }
    if (status != 0) {
        auto line = refusedOf(overloaded, units, answered);
        if (line != refused_) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
        refused_ = line;
        return;
    }
    refused_ = null;
    still_ = overloaded;
    done_ = true;
    auto line = lineOf(overloaded, units);
    said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
}
