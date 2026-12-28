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
    return Says(READY);
}
