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
