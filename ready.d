module ready;

// "why cant there be a simple"
// "I am ready for work"
// "i am working"
// "i am not ready for work"
// "i am disconnected"
// "i am low on battery"
// "i am overloaded"
//
// 「[Opus 5.5] mycelia knows what its machine has and what it does, and says one of the four. Who」
// 「[Opus 5.5] hands out work reads that, and works nothing out from the numbers itself.」

import machine : Machine, Unread;

enum READY = "I am ready for work";
enum WORKING = "i am working";
enum NOT_READY = "i am not ready for work";
enum OVERLOADED = "i am overloaded";

// "idle, which is no activity pretty much"
enum IDLE = "idle";
// "calm,"
enum CALM = "calm";
// "I could pick up work,"
enum COULD_PICK_UP = "I could pick up work";
// "I'm almost overloaded,"
// "and a deploy of QNTX would still get through"
enum ALMOST_OVERLOADED = "I'm almost overloaded";

// "and where we ideally want to be is at I'm almost overloaded for all machines most of the time"
// 「[Opus 5.5] The lines, on how much of the time work stood still, as `i am overloaded` is read (machine.d」
// 「[Opus 5.5] PRESSED): memory over the last ten seconds, the CPU over the last reading. Busy is how much」
// 「[Opus 5.5] of every core's time was worked.」
enum IDLE_UNDER = 0.05;      // busy
enum CALM_UNDER = 0.25;      // busy
enum MEMORY_PICKS_UP = 0.01; // memory waited
enum CPU_PICKS_UP = 0.05;    // the CPU waited
enum MEMORY_ALMOST = 0.05;   // memory waited: half of PRESSED
enum CPU_ALMOST = 0.25;      // the CPU waited

struct Says {
    string says;
    // 「[Opus 5.5] Why it is not ready, or what it works on. Null where it is ready.」
    string why;
}

// 「[Opus 5.5] What machine `m` says. `held` is why its services hold work back (room.d heldBy), null」
// 「[Opus 5.5] where they do not; `work` is what mycelia does on it now, null where nothing. Nothing is」
// 「[Opus 5.5] said of a machine not read yet. `stolen` is why its hypervisor keeps too much of its time」
// 「[Opus 5.5] from it (puts.d timeStolen), null where it does not.」
Says saysOf(ref const Machine m, string held, string work, string stolen = null) {
    import backlog : lowWithoutCharger;
    if (m.at == 0) return Says();
    string why = held;
    void add(string w) { why = why.length ? why ~ "; " ~ w : w; }
    if (!(m.unread & Unread.connected) && !m.connected) add("i am disconnected");
    if (lowWithoutCharger(m)) add("i am low on battery");
    // "Why wouldn't we be able to use L ? When I am not using it myself."
    // 「[Opus 5.5] Where the kernel says when the person last touched it, as a Mac's does. k's and t's」
    // 「[Opus 5.5] say none: nobody sits at them to be in the way of.」
    if (!(m.unread & (Unread.away | Unread.idle)) && !m.locked) add("its person is using it");
    // "i am overloaded"
    // 「[Opus 5.5] Said before anything else: it asks for less, where the others ask to wait.」
    string over = m.tight.overloaded ? "work stands still for memory" : null;
    if (stolen.length) over = over.length ? over ~ "; " ~ stolen : stolen;
    if (over.length) return Says(OVERLOADED, over ~ (why.length ? "; " ~ why : ""));
    if (why.length) return Says(NOT_READY, why);
    if (work.length) return Says(WORKING, work);
    return howMuch(m);
}

// 「[Opus 5.5] How much more machine `m` could take. Where the kernel says neither how busy it is nor」
// 「[Opus 5.5] how much waited, it is ready for work, as it said before it could tell.」
Says howMuch(ref const Machine m) {
    import machine : NO_RATE;
    import std.format : format;
    auto memory = m.waitingMemory == NO_RATE ? 0 : m.tight.ten;
    auto cpu = m.waitingCpu == NO_RATE ? 0 : m.waitingCpu;
    if (memory >= MEMORY_ALMOST)
        return Says(ALMOST_OVERLOADED, format("memory waited %.0f%% of the last ten seconds", memory * 100));
    if (cpu >= CPU_ALMOST)
        return Says(ALMOST_OVERLOADED, format("work waited for the CPU %.0f%% of the time", cpu * 100));
    if (m.busy == NO_RATE && m.waitingMemory == NO_RATE && m.waitingCpu == NO_RATE) return Says(READY);
    if (memory >= MEMORY_PICKS_UP || cpu >= CPU_PICKS_UP || m.busy >= CALM_UNDER) return Says(COULD_PICK_UP);
    if (m.busy >= IDLE_UNDER) return Says(CALM);
    return Says(IDLE);
}
