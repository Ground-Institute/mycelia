module ready_test;

// 「[Opus 5.5] CTFE tests: a failure shows as a compile error.」

import machine : Machine, Unread;
import ready;

private Machine a(uint unread, bool connected, bool locked) {
    Machine m;
    m.at = 7;
    m.unread = unread;
    m.connected = connected;
    m.locked = locked;
    return m;
}

// 「[Opus 5.5] k: a machine nobody sits at, with no battery.」
private enum SERVER = Unread.idle | Unread.battery | Unread.charger;

private Says says(Machine m, string held = null, string work = null, string stolen = null) { return saysOf(m, held, work, stolen); }

static assert(says(a(SERVER, true, false)) == Says("I am ready for work"));
static assert(says(a(SERVER, true, false), null, "mycelia puts K") == Says("i am working", "mycelia puts K"));
static assert(says(a(SERVER, true, false), "K does not answer healthy") == Says("i am not ready for work", "K does not answer healthy"));
// 「[Opus 5.5] A machine whose service is not well takes no work, whatever else it does.」
static assert(says(a(SERVER, true, false), "K does not answer healthy", "mycelia puts K").says == "i am not ready for work");
static assert(says(a(SERVER, false, false)) == Says("i am not ready for work", "i am disconnected"));
// 「[Opus 5.5] l on its battery, its person away.」
private Machine low() {
    Machine m = a(0, true, true);
    m.battery = 12;
    return m;
}
static assert(says(low()) == Says("i am not ready for work", "i am low on battery"));
// 「[Opus 5.5] l, with its person at it, and away from it.」
static assert(says(a(Unread.battery | Unread.charger, true, false)) == Says("i am not ready for work", "its person is using it"));
static assert(says(a(Unread.battery | Unread.charger, true, true)) == Says("I am ready for work"));
// 「[Opus 5.5] Not read yet, it says nothing.」
static assert(says(Machine()) == Says());
// "i am overloaded"
private Machine tight(bool connected) {
    Machine m = a(SERVER, connected, false);
    m.tight.overloaded = true;
    return m;
}
static assert(says(tight(true)) == Says("i am overloaded", "work stands still for memory"));
static assert(says(tight(true), null, "mycelia puts K").says == "i am overloaded");
static assert(says(tight(false)) == Says("i am overloaded", "work stands still for memory; i am disconnected"));
// "If steal is occurring, Mycelia prefers not to deploy."
// 「[Opus 5.5] Nor does it take any other work, and it says so by the same word.」
private enum STOLEN = "steal over the last minute is 56.3%, over max_steal, 5%";
static assert(says(a(SERVER, true, false), null, null, STOLEN) == Says("i am overloaded", STOLEN));
static assert(says(tight(true), null, null, STOLEN) == Says("i am overloaded", "work stands still for memory; " ~ STOLEN));
static assert(says(a(SERVER, true, false), "K does not answer healthy", null, STOLEN) == Says("i am overloaded", STOLEN ~ "; K does not answer healthy"));

// "idle, which is no activity pretty much"
// "calm,"
// "I could pick up work,"
// "I'm almost overloaded,"
private Machine at(double busy, double cpu, double memory) {
    Machine m = a(SERVER, true, false);
    m.busy = busy;
    m.waitingCpu = cpu;
    m.waitingMemory = memory;
    m.tight.ten = memory;
    return m;
}
// 「[Opus 5.5] t, at 2% busy.」
static assert(says(at(0.02, 0.001, 0)) == Says("idle"));
// 「[Opus 5.5] k at its median: 23% busy, the CPU waited 4%.」
static assert(says(at(0.23, 0.037, 0.002)) == Says("calm"));
static assert(says(at(0.31, 0.053, 0.006)) == Says("I could pick up work"));
static assert(says(at(0.20, 0.03, 0.012)) == Says("I could pick up work"));
static assert(says(at(0.40, 0.09, 0.06)) == Says("I'm almost overloaded", "memory waited 6% of the last ten seconds"));
static assert(says(at(0.78, 0.31, 0.01)) == Says("I'm almost overloaded", "work waited for the CPU 31% of the time"));
// 「[Opus 5.5] Overloaded, working and not ready are said over it.」
static assert(says(at(0.78, 0.31, 0.01), null, "mycelia puts K").says == "i am working");
