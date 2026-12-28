module held;

// "its loop can stall ?"
//
// 「[Opus 5.6] One loop answers at mycelia's doors, between everything else it does, so a step that takes」
// 「[Opus 5.6] long keeps every caller waiting. On k on 2026-12-26 at 02:32:39 its node had waited ten」
// 「[Opus 5.6] seconds for what the machine says, and nothing said what the loop was at. Now it says so」
// 「[Opus 5.6] itself: which step, how long, and how much of that it worked and did not wait.」

// 「[Opus 5.6] How many seconds a step may take before it is said.」
enum LONG = 1.0;

// 「[Opus 5.6] What is said of a step that took so many seconds and worked so many of them; null where it」
// 「[Opus 5.6] was not long. A wait is allowed what it was given.」
string heldSaid(const(char)[] what, double took, double worked, double allowed) {
    import std.format : format;
    if (what.length == 0 || took - allowed < LONG) return null;
    return format("its loop was held for %.1f s while it %s: %.1f s of that it worked, the rest it waited", took, what, worked);
}

private:

// 「[Opus 5.6] Neither clock counts a machine that sleeps: a lid that was closed held nothing.」
version (OSX) enum { AWAKE = 8, WORKED = 16 } // CLOCK_UPTIME_RAW, CLOCK_THREAD_CPUTIME_ID
else enum { AWAKE = 1, WORKED = 3 } // CLOCK_MONOTONIC, CLOCK_THREAD_CPUTIME_ID

struct Moment {
    import core.stdc.config : c_long;
    c_long seconds, nanoseconds;
}
pragma(mangle, "clock_gettime") extern (C) int clockSays(int clock, Moment* at) nothrow @nogc;

double secondsOf(int clock) nothrow @nogc {
    Moment m;
    if (clockSays(clock, &m) != 0) return 0;
    return m.seconds + m.nanoseconds / 1e9;
}

string what_;
double from_ = 0, worked_ = 0, allowed_ = 0;
shared immutable(char)* step_;

public:

// 「[Opus 5.6] Seconds that count while the machine is awake.」
double awake() nothrow @nogc {
    return secondsOf(AWAKE);
}

// 「[Opus 5.6] What the loop is at, for another thread to say. It ends in a 0: every step is named by a」
// 「[Opus 5.6] literal.」
immutable(char)* stepNow() nothrow @nogc {
    import core.atomic : atomicLoad;
    auto step = atomicLoad(step_);
    return step is null ? "began".ptr : step;
}

// 「[Opus 5.6] The loop is at `what` from here on, for at most `allowed` seconds where that is a wait: what」
// 「[Opus 5.6] it was at before ended here, and is said where it took long.」
void nowAt(string what, double allowed = 0) {
    import core.atomic : atomicStore;
    import said : said;
    auto now = secondsOf(AWAKE), worked = secondsOf(WORKED);
    if (what_.length) {
        auto line = heldSaid(what_, now - from_, worked - worked_, allowed_);
        if (line.length) said("mycelia: %.*s\n", cast(int) line.length, line.ptr);
    }
    what_ = what;
    atomicStore(step_, what.ptr);
    from_ = now;
    worked_ = worked;
    allowed_ = allowed;
}
