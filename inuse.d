module inuse;

// "but only one user is allowed to be truly active at a time"
// "mycelia should know about this, if a user is actually active, it should not let another user start services. so mycelia get's a marker meaning, 'in use' and another marker 'use requested'"
// "a simple signal could be that the screen is unlocked"
// 「[Opus 5.5] /tmp is the machine's for every user, and no user may replace a file another」
// 「[Opus 5.5] user made there. So each user has a marker of its own: /tmp/mycelia/in-use/<user>」
// 「[Opus 5.5] stands while that user's screen is unlocked, and /tmp/mycelia/use-requested/<user>」
// 「[Opus 5.5] while another user holds the machine.」

enum DIR = "/tmp/mycelia";
enum IN_USE = DIR ~ "/in-use";
enum USE_REQUESTED = DIR ~ "/use-requested";

// 「[Opus 5.5] Whether `me`'s services may run, the machine held by `holders`.」
bool mayRun(const(char)[] me, const(char[])[] holders) {
    foreach (h; holders)
        if (h != me) return false;
    return true;
}

extern (C) @nogc nothrow int machine_unlocked();

private __gshared bool stopped;

// "no but, this is what i wanted to prevent"
// 「[Opus 5.5] One pass: this user's marker stands as its screen is, and its services stop」
// 「[Opus 5.5] while another user holds the machine, and start again once it is free.」
// 「[Opus 5.5] MYCELIA_SERVICES names them, separated by spaces: units of the user's systemd」
// 「[Opus 5.5] on Linux, labels of the user's launchd agents on a Mac. Unnamed, none are.」
void pass() {
    import std.file : exists, mkdirRecurse, write, remove, dirEntries, SpanMode, setAttributes;
    import std.path : baseName;
    import std.process : environment;
    import std.array : split;

    auto me = userName();
    if (me is null) return;
    try {
        foreach (d; [DIR, IN_USE, USE_REQUESTED]) {
            if (!exists(d)) {
                mkdirRecurse(d);
                setAttributes(d, octal!1777);
            }
        }
    } catch (Exception) {
        return;
    }
    auto unlocked = machine_unlocked();
    version (linux) if (unlocked == 1 && lockedHint()) unlocked = 0;
    auto mine = IN_USE ~ "/" ~ me;
    try {
        if (unlocked == 1 && !exists(mine)) write(mine, "");
        else if (unlocked == 0 && exists(mine)) remove(mine);
    } catch (Exception) {
    }
    string[] holders;
    try {
        foreach (e; dirEntries(IN_USE, SpanMode.shallow)) holders ~= baseName(e.name);
    } catch (Exception) {
        return;
    }
    auto requested = USE_REQUESTED ~ "/" ~ me;
    auto services = environment.get("MYCELIA_SERVICES", "").split;
    if (!mayRun(me, holders)) {
        try {
            if (!exists(requested)) write(requested, "");
        } catch (Exception) {
        }
        if (!stopped && services.length) control(false, services);
        stopped = true;
    } else {
        try {
            if (exists(requested)) remove(requested);
        } catch (Exception) {
        }
        if (stopped && services.length) control(true, services);
        stopped = false;
    }
}

private import std.conv : octal;

private string userName() {
    import core.sys.posix.pwd : getpwuid;
    import core.sys.posix.unistd : getuid;
    import std.string : fromStringz;
    auto pw = getpwuid(getuid());
    if (pw is null || pw.pw_name is null) return null;
    return pw.pw_name.fromStringz.idup;
}

// "you know, K should get the same treatment with regards to locked screen"
// 「[Opus 5.5] logind's lock hint is said over D-Bus alone: on k on 2026-12-07 SetLockedHint」
// 「[Opus 5.5] made LockedHint yes, and /run/systemd/sessions/132 had no line of it. From the」
// 「[Opus 5.5] user's systemd, session/auto is the user's display session (k: 132).」
private bool lockedHint() {
    import std.process : execute;
    import std.string : strip;
    try {
        auto r = execute(["busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                          "org.freedesktop.login1.Session", "LockedHint"]);
        return r.status == 0 && r.output.strip == "b true";
    } catch (Exception) {
        return false;
    }
}

private void control(bool start, string[] services) {
    import std.process : execute;
    import std.conv : to;
    import core.sys.posix.unistd : getuid;
    import said : said;
    version (OSX) {
        import std.process : environment;
        auto domain = "gui/" ~ getuid().to!string;
        foreach (s; services) {
            auto r = start
                ? execute(["launchctl", "bootstrap", domain, environment.get("HOME", "") ~ "/Library/LaunchAgents/" ~ s ~ ".plist"])
                : execute(["launchctl", "bootout", domain ~ "/" ~ s]);
            said("%s %.*s: %d\n", start ? "started".ptr : "stopped".ptr, cast(int) s.length, s.ptr, r.status);
        }
    } else {
        auto r = execute(["systemctl", "--user", start ? "start" : "stop"] ~ services);
        said("%s %d services: %d\n", start ? "started".ptr : "stopped".ptr, cast(int) services.length, r.status);
    }
}
