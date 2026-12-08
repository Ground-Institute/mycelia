module act;

// "Why wouldn't we be able to use L ? When I am not using it myself."
// "Like during Lunchbreak or when I am at a conference and the laptop is just in my bag."
// "An act_loop should never wait for a person as it is occurring."
//
// 「[Opus 5.5] The act this machine does while its person is away: started when their screen」
// 「[Opus 5.5] locks, stopped when it unlocks, once each time they are away. What the act is」
// 「[Opus 5.5] is named to mycelia (MYCELIA_ACT, a command), not known to it; with none」
// 「[Opus 5.5] named, nothing is started.」

// 「[Opus 5.5] What a pass does with the act.」
enum Turn { none, start, stop }

// 「[Opus 5.5] Started when the person is away and it is not running and has not yet run this」
// 「[Opus 5.5] time away; stopped when they are back and it runs. One that ended by itself is」
// 「[Opus 5.5] not started again until they have been back and gone again.」
Turn turnOf(bool away, bool running, bool ranThisTimeAway) pure nothrow @nogc {
    if (away && !running && !ranThisTimeAway) return Turn.start;
    if (!away && running) return Turn.stop;
    return Turn.none;
}

struct Acting {
    int pid;
    bool running;
    bool ran;
}

__gshared Acting acting;

extern (C) __gshared char** environ;

// 「[Opus 5.5] The act, started as a group of its own, so stopping it stops all it started.」
private int started(const(char)* command) {
    import core.sys.posix.spawn : posix_spawn, posix_spawnattr_t, posix_spawnattr_init,
        posix_spawnattr_destroy, posix_spawnattr_setflags, posix_spawnattr_setpgroup, POSIX_SPAWN_SETPGROUP;
    import core.sys.posix.sys.types : pid_t;
    posix_spawnattr_t attr;
    if (posix_spawnattr_init(&attr) != 0) return -1;
    scope (exit) posix_spawnattr_destroy(&attr);
    posix_spawnattr_setflags(&attr, cast(short) POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);
    const(char)*[4] argv = ["/bin/sh".ptr, "-c".ptr, command, null];
    pid_t pid;
    if (posix_spawn(&pid, argv[0], null, &attr, cast(char**) argv.ptr, environ) != 0) return -1;
    return pid;
}

// 「[Opus 5.5] One pass: what ended is taken back, then the act is started or stopped as」
// 「[Opus 5.5] turnOf says. Each start, stop and end is said in mycelia's log.」
void actTurn(bool away, const(char)* command) {
    import core.stdc.string : strlen;
    import core.sys.posix.signal : kill, SIGTERM;
    import core.sys.posix.sys.wait : waitpid, WNOHANG, WIFEXITED, WEXITSTATUS;
    import said : said;

    if (acting.running) {
        int status;
        if (waitpid(acting.pid, &status, WNOHANG) == acting.pid) {
            acting.running = false;
            said("mycelia: the act ended by itself, %s %d\n", WIFEXITED(status) ? "exit".ptr : "status".ptr,
                WIFEXITED(status) ? WEXITSTATUS(status) : status);
        }
    }
    if (!away) acting.ran = false;
    final switch (turnOf(away, acting.running, acting.ran)) {
    case Turn.none:
        return;
    case Turn.start:
        acting.ran = true;
        if (command is null || strlen(command) == 0) return;
        auto pid = started(command);
        if (pid < 0) {
            said("mycelia: the person is away, and the act did not start: %s\n", command);
            return;
        }
        acting.pid = pid;
        acting.running = true;
        said("mycelia: the person is away; the act started, pid %d: %s\n", pid, command);
        return;
    case Turn.stop:
        kill(-acting.pid, SIGTERM);
        int status;
        waitpid(acting.pid, &status, 0);
        acting.running = false;
        said("mycelia: the person is back; the act was stopped, pid %d\n", acting.pid);
        return;
    }
}
