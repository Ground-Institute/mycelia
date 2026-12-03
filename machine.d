module machine;

// "maybe that should just be the thing that owns this actually,"
// "QNTX should not be the one to record, but can be affected by mycelia readings"
// "Sure we keep that beat"
// "but the (right now) truth is still kept in mem"
// "Net also means throughput"
//
// 「[Fable 5.2] mycelia reads the machine it runs on, once each pass, from the kernel」
// 「[Fable 5.2] (machine_mac.c; machine_none.c where it reads none yet), and holds the last」
// 「[Fable 5.2] reading here. Nothing else is written: not a file, not the node, not etcd.」

// 「[Fable 5.2] What the kernel said in one reading, as the C side fills it: levels as they」
// 「[Fable 5.2] are now, and counters that only go up: since boot, and the net's since this」
// 「[Fable 5.2] process first read (machine_mac.c). The same fields in the same order there.」
extern (C) struct MachineRead {
    double load = 0;
    ulong memFree;
    long memPressure;
    ulong swapUsed;
    ulong swapOuts;
    ulong diskRead;
    ulong diskWritten;
    ulong netIn;
    ulong netOut;
}

extern (C) @nogc nothrow {
    int machine_read(MachineRead* into);
    int machine_disk_free(const(char)* path, ulong* freeBytes);
    double machine_seconds();
}

// 「[Fable 5.2] The parts of a reading, a bit each: set in `unread`, that part was not given」
// 「[Fable 5.2] by the kernel and its number is no reading.」
enum Unread : uint {
    load = 1,
    memory = 2,
    pressure = 4,
    swap = 8,
    diskRate = 16,
    net = 32,
    diskFree = 64,
}

// "right, so disk we can lock on on 5m, somehow on this machine i dont expect it to change drastically within 5m, but i could be wrong about it."
enum DISK_EVERY = 300;

// 「[Fable 5.2] A rate that cannot be said: no reading before this one to count from.」
enum double NO_RATE = -1;

// 「[Fable 5.2] What the machine has now. A rate is over the time since the reading before.」
struct Machine {
    // 「[Fable 5.2] When it was read, seconds since the epoch. 0: never.」
    long at;
    uint unread = uint.max;
    // 「[Fable 5.2] The kernel's load, its average over about the last minute.」
    double load = 0;
    // 「[Fable 5.2] Bytes of memory the kernel counts free, and its own word on how tight」
    // 「[Fable 5.2] memory is, as it says it.」
    ulong memFree;
    long memPressure;
    // 「[Fable 5.2] Bytes of swap in use, and pages swapped out a second.」
    ulong swapUsed;
    double swapOutRate = NO_RATE;
    // 「[Fable 5.2] Bytes free on the volume of the home, and when that was read.」
    ulong diskFree;
    long diskAt;
    // 「[Fable 5.2] Bytes a second, every disk; and every interface but the loopback.」
    double diskReadRate = NO_RATE;
    double diskWriteRate = NO_RATE;
    double netInRate = NO_RATE;
    double netOutRate = NO_RATE;
}

// 「[Fable 5.2] How much a second a counter moved. No rate when no time passed, or the counter」
// 「[Fable 5.2] stands lower than it did: it started over, and what it counted is not known.」
double rateOf(ulong before, ulong after, double seconds) {
    if (seconds <= 0 || after < before) return NO_RATE;
    return cast(double)(after - before) / seconds;
}

bool diskDue(long last, long now) {
    return last <= 0 || now - last >= DISK_EVERY;
}

// 「[Fable 5.2] The reading `got`, taken `seconds` after `before`, as what the machine has now.」
// 「[Fable 5.2] `was` is what was held: the disk's free bytes are its own to read (beat), and」
// 「[Fable 5.2] stay as they were. With no reading before, no rate is said.」
Machine readingOf(ref const Machine was, bool hadBefore, ref const MachineRead before, uint beforeUnread,
                  ref const MachineRead got, uint unread, double seconds, long at) {
    Machine m;
    m.at = at;
    m.unread = (unread & ~Unread.diskFree) | (was.unread & Unread.diskFree);
    m.diskFree = was.diskFree;
    m.diskAt = was.diskAt;
    m.load = got.load;
    m.memFree = got.memFree;
    m.memPressure = got.memPressure;
    m.swapUsed = got.swapUsed;
    if (!hadBefore) return m;
    bool both(uint part) { return !(unread & part) && !(beforeUnread & part); }
    if (both(Unread.memory)) m.swapOutRate = rateOf(before.swapOuts, got.swapOuts, seconds);
    if (both(Unread.diskRate)) {
        m.diskReadRate = rateOf(before.diskRead, got.diskRead, seconds);
        m.diskWriteRate = rateOf(before.diskWritten, got.diskWritten, seconds);
    }
    if (both(Unread.net)) {
        m.netInRate = rateOf(before.netIn, got.netIn, seconds);
        m.netOutRate = rateOf(before.netOut, got.netOut, seconds);
    }
    return m;
}

private __gshared Machine held;
private __gshared MachineRead last;
private __gshared uint lastUnread;
private __gshared double lastSeconds;
private __gshared bool hadLast;

// 「[Fable 5.2] What the machine had at the last beat. `at` is 0 before the first.」
Machine machineNow() {
    return held;
}

// 「[Fable 5.2] One reading, held in place of the one before. The disk's free bytes are read」
// 「[Fable 5.2] when DISK_EVERY has passed since they last were, on the volume of home.」
void beat(const(char)[] home, long now) {
    MachineRead got;
    auto unread = cast(uint) machine_read(&got);
    auto seconds = machine_seconds();
    auto next = readingOf(held, hadLast, last, lastUnread, got, unread, hadLast ? seconds - lastSeconds : 0, now);
    if (diskDue(held.diskAt, now)) {
        char[1024] path = 0;
        ulong free;
        if (home.length > 0 && home.length < path.length) {
            foreach (i, c; home) path[i] = c;
            if (machine_disk_free(path.ptr, &free) == 0) {
                next.diskFree = free;
                next.diskAt = now;
                next.unread &= ~Unread.diskFree;
            } else {
                next.unread |= Unread.diskFree;
            }
        } else {
            next.unread |= Unread.diskFree;
        }
    }
    held = next;
    last = got;
    lastUnread = unread;
    lastSeconds = seconds;
    hadLast = true;
}
