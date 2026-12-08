module act_test;

// "An act_loop should never wait for a person as it is occurring."
// 「[Opus 5.5] The act as a pass turns it, and a real one started and stopped.」

import act;
import core.stdc.stdio : printf, fopen, fscanf, fclose, FILE;
import core.sys.posix.signal : kill;
import core.sys.posix.unistd : usleep;

__gshared int failed;

void check(bool ok, const(char)* what) {
    printf("%s %s\n", ok ? "ok  ".ptr : "FAIL".ptr, what);
    if (!ok) failed++;
}

static assert(turnOf(true, false, false) == Turn.start, "away, not running: start");
static assert(turnOf(true, true, true) == Turn.none, "away and running: keep");
static assert(turnOf(true, false, true) == Turn.none, "ended by itself this time away: not again");
static assert(turnOf(false, true, true) == Turn.stop, "back while it runs: stop");
static assert(turnOf(false, false, false) == Turn.none, "here, nothing runs: nothing");

bool alive(int pid) { return pid > 0 && kill(pid, 0) == 0; }

extern (C) int main() {
    // 「[Opus 5.5] The act and what it started in the background: both stop when the person is back.」
    enum pidFile = "/tmp/mycelia-act-test.pid";
    actTurn(true, "sleep 31 & echo $! > " ~ pidFile ~ "; wait");
    usleep(300_000);
    auto act = acting.pid;
    int child;
    {
        auto f = fopen(pidFile, "r");
        if (f !is null) { fscanf(f, "%d", &child); fclose(f); }
    }
    check(acting.running && alive(act), "away: the act runs");
    check(alive(child), "away: what the act started runs");
    actTurn(true, "sleep 31");
    check(acting.pid == act, "away still: the same act, not another");
    actTurn(false, "sleep 31");
    usleep(100_000);
    check(!acting.running && !alive(act), "back: the act is stopped");
    check(!alive(child), "back: what the act started is stopped");

    // 「[Opus 5.5] One that ends by itself is not started again until the person was back.」
    actTurn(true, "true");
    usleep(200_000);
    actTurn(true, "true");
    check(!acting.running && acting.ran, "an act that ended is not started again while away");
    actTurn(false, "true");
    check(!acting.ran, "back: the next time away it starts again");

    // 「[Opus 5.5] No act named, nothing is started.」
    actTurn(true, null);
    check(!acting.running, "no act named: nothing runs");
    actTurn(false, null);

    printf("act: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
