module machine;

// "maybe that should just be the thing that owns this actually,"
// "QNTX should not be the one to record, but can be affected by mycelia readings"
// "Sure we keep that beat"
// "but the (right now) truth is still kept in mem"
// "Net also means throughput"
//
// 「[Fable 5.2] mycelia reads the machine it runs on, once each pass, from the kernel」
// 「[Fable 5.2] (machine_mac.c on a Mac, machine_linux.c on Linux), and holds the last」
// 「[Opus 5.5] reading here.」
//
// "Mycelia owns readings / it puts them in etcd"
// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
// 「[Opus 5.6] says.d says it to whoever on the machine asks.」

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
    ulong cpuBusy;
    ulong cpuIdle;
    ulong waitedCpu;
    ulong waitedMemory;
    ulong waitedMemoryAll;
    ulong waitedDisk;
    ulong waitedDiskAll;
    ulong memAvailable;
    ulong cpuStolen;
}

extern (C) @nogc nothrow {
    int machine_read(MachineRead* into);
    int machine_disk_free(const(char)* path, ulong* freeBytes);
    int machine_away(long* idleSeconds, int* locked);
    int machine_connected(int* connected);
    int machine_power(int* charger, int* battery);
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
    cpu = 128,
    away = 256,
    connected = 512,
    charger = 1024,
    battery = 2048,
    waited = 4096,
    available = 8192,
    steal = 16384,
    idle = 32768,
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
    // "2 isn’t based on anything when we upgrade the node"
    // 「[Opus 5.5] Bytes the kernel can give without swapping: what is free and the cache it can」
    // 「[Opus 5.5] take back. What fits on the machine is said by this, as free counts the cache used.」
    ulong memAvailable;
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
    // "i see, but then we can add busy to it"
    // 「[Opus 5.5] How much of every core's time went to work since the reading before, 0 to 1.」
    double busy = NO_RATE;
    // "the reason why, is because this would be a special Mycelia just for interopping with how AWS thinks of resource utl"
    // "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
    // 「[Opus 5.5] How much of every core's time the hypervisor gave to no one of this machine since」
    // 「[Opus 5.5] the reading before, 0 to 1. Busy counts it as worked. On q on 2026-12-14 at 11:13,」
    // 「[Opus 5.5] out of its CPU credits, the kernel counted 56.3% of it stolen; at 11:50, 0.2%.」
    double steal = NO_RATE;
    // "something where i dont need to be perfectly right each time guessing parameters."
    // "something where the systems knows about itself and adaps and distributes load correctly"
    // 「[Fable 5.2] The part of the time since the reading before in which work waited, 0 to 1,」
    // 「[Fable 5.2] as the kernel counted it: for a core, on memory, on a disk. Waiting is some」
    // 「[Fable 5.2] task that had work standing still for it; `All` is every such task at once, so」
    // 「[Fable 5.2] nothing was done. It says what used does not: on k on 2026-12-12 09:56, with」
    // 「[Fable 5.2] 1.3 GiB free, work waited on memory none of the time, for a core 2%, on a disk 72%.」
    double waitingCpu = NO_RATE;
    double waitingMemory = NO_RATE;
    double waitingMemoryAll = NO_RATE;
    double waitingDisk = NO_RATE;
    double waitingDiskAll = NO_RATE;
    // "i am overloaded"
    // 「[Opus 5.5] Whether work stands still for memory, held over the readings (tightOf).」
    Tight tight;
    // "Why wouldn't we be able to use L ? When I am not using it myself."
    // 「[Opus 5.5] Seconds since the person last touched keyboard, mouse or trackpad, and」
    // 「[Opus 5.5] whether their screen is locked: away is locked.」
    // 「[Fable 5.2] Each is a part of its own: Linux says the lock (logind) and keeps no seconds.」
    long idle;
    bool locked;
    // "well, it depends, if there's no network connectivity it would not be usefull"
    // 「[Opus 5.5] Whether the machine has a way out: a default route the kernel holds.」
    bool connected;
    // "make Mycelia Battery and Charger aware."
    // 「[Opus 5.5] Whether the machine runs on its charger, and how full its battery is, 0 to 100.」
    bool charger;
    long battery;
}

// 「[Fable 5.2] How much a second a counter moved. No rate when no time passed, or the counter」
// 「[Fable 5.2] stands lower than it did: it started over, and what it counted is not known.」
double rateOf(ulong before, ulong after, double seconds) {
    if (seconds <= 0 || after < before) return NO_RATE;
    return cast(double)(after - before) / seconds;
}

// 「[Opus 5.5] The part of the ticks between two readings that went to work. No part when no」
// 「[Opus 5.5] tick passed, or the ticks stand lower than they did.」
double busyOf(ulong busyBefore, ulong idleBefore, ulong busyAfter, ulong idleAfter) {
    if (busyAfter < busyBefore || idleAfter < idleBefore) return NO_RATE;
    auto worked = busyAfter - busyBefore, ticks = worked + (idleAfter - idleBefore);
    if (ticks == 0) return NO_RATE;
    return cast(double) worked / ticks;
}

// 「[Opus 5.5] The part of the ticks between two readings that were stolen. No part when no」
// 「[Opus 5.5] tick passed, or the ticks stand lower than they did.」
double stolenOf(ulong stolenBefore, ulong ticksBefore, ulong stolenAfter, ulong ticksAfter) {
    if (stolenAfter < stolenBefore || ticksAfter <= ticksBefore) return NO_RATE;
    return cast(double)(stolenAfter - stolenBefore) / (ticksAfter - ticksBefore);
}

// "If steal is occurring, Mycelia prefers not to deploy."
// 「[Opus 5.5] Whether it is occurring is said over the last STEAL_OVER seconds: one reading is over」
// 「[Opus 5.5] the few since the one before, and over less after a press.」
enum STEAL_OVER = 60;

// 「[Opus 5.5] The ticks as they were read over those seconds, oldest first, STEAL_APART apart at least.」
struct StealReads {
    enum STEAL_APART = 4;
    private static struct Read {
        double at = 0;
        ulong stolen, ticks;
    }
    private Read[STEAL_OVER / STEAL_APART + 2] reads;
    private size_t count;

    // 「[Opus 5.5] The part stolen since the oldest of them, with what was read at `at`. No part」
    // 「[Opus 5.5] from the first, or from ticks that stand lower than they did: they are read anew.」
    double read(double at, ulong stolen, ulong ticks) {
        if (count > 0 && (stolen < reads[count - 1].stolen || ticks < reads[count - 1].ticks)) count = 0;
        while (count > 1 && (count == reads.length || at - reads[1].at >= STEAL_OVER)) {
            foreach (i; 1 .. count) reads[i - 1] = reads[i];
            count--;
        }
        auto part = count > 0 ? stolenOf(reads[0].stolen, reads[0].ticks, stolen, ticks) : NO_RATE;
        if (count == 0 || at - reads[count - 1].at >= STEAL_APART) reads[count++] = Read(at, stolen, ticks);
        return part;
    }
}

// 「[Fable 5.2] The part of `seconds` a counter of microseconds waited moved over. No part when」
// 「[Fable 5.2] no time passed, or the counter stands lower than it did.」
double waitingOf(ulong before, ulong after, double seconds) {
    auto moved = rateOf(before, after, seconds);
    return moved == NO_RATE ? NO_RATE : moved / 1e6;
}

// "i am overloaded"
// "right, so it should jus tbe one loop. and Pulse as the resource aware owner right?"
//
// "but two minutes is probably too long though."
// "but calm, is like / silent sea calm"
// "you would say there has to be somethine between calm and / I am overloaded"
// 「[Opus 5.5] How tight memory is over more than one reading. `ten` is how much of about the last ten」
// 「[Opus 5.5] seconds work waited on memory, 0 to 1, weighed as the kernel weighs its own avg10.」
// 「[Opus 5.5] Overloaded once it was pressed for PRESSED_FOR, and no longer once it was under the same」
// 「[Opus 5.5] line for EASED_FOR: a machine that is busy and not pressed is not held.」
struct Tight {
    double ten = 0;
    // 「[Opus 5.5] Since when it has been pressed, and since when not; 0 where it is not.」
    long pressedSince;
    long easedSince;
    bool overloaded;
}

enum PRESSED = 0.10;
enum PRESSED_FOR = 5;
enum EASED_FOR = 30;

// 「[Opus 5.5] `was`, after `seconds` in which work waited on memory `waited` of the time. Where the」
// 「[Opus 5.5] kernel did not say it, what was held stays.」
Tight tightOf(Tight was, double waited, double seconds, long now) {
    import std.math : exp;
    if (waited == NO_RATE || seconds <= 0) return was;
    if (waited > 1) waited = 1;
    double over(double before, double window) {
        auto kept = exp(-seconds / window);
        return before * kept + waited * (1 - kept);
    }
    Tight t = was;
    t.ten = over(was.ten, 10);
    t.pressedSince = t.ten < PRESSED ? 0 : was.pressedSince ? was.pressedSince : now;
    t.easedSince = t.ten >= PRESSED ? 0 : was.easedSince ? was.easedSince : now;
    if (t.pressedSince && now - t.pressedSince >= PRESSED_FOR) t.overloaded = true;
    else if (t.easedSince && now - t.easedSince >= EASED_FOR) t.overloaded = false;
    return t;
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
    m.memAvailable = got.memAvailable;
    m.swapUsed = got.swapUsed;
    m.tight = was.tight;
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
    if (both(Unread.cpu)) m.busy = busyOf(before.cpuBusy, before.cpuIdle, got.cpuBusy, got.cpuIdle);
    if (both(Unread.cpu) && both(Unread.steal))
        m.steal = stolenOf(before.cpuStolen, before.cpuBusy + before.cpuIdle, got.cpuStolen, got.cpuBusy + got.cpuIdle);
    if (both(Unread.waited)) {
        m.waitingCpu = waitingOf(before.waitedCpu, got.waitedCpu, seconds);
        m.waitingMemory = waitingOf(before.waitedMemory, got.waitedMemory, seconds);
        m.waitingMemoryAll = waitingOf(before.waitedMemoryAll, got.waitedMemoryAll, seconds);
        m.waitingDisk = waitingOf(before.waitedDisk, got.waitedDisk, seconds);
        m.waitingDiskAll = waitingOf(before.waitedDiskAll, got.waitedDiskAll, seconds);
        m.tight = tightOf(was.tight, m.waitingMemory, seconds, at);
    }
    return m;
}

// "This needs to be Mycelia"
// 「[Opus 5.5] What the machine has, as mycelia's socket answers `machine`: "200", then a line」
// 「[Opus 5.5] each, a name and its number. A part the kernel did not give, and a rate with no」
// 「[Opus 5.5] reading before it, is not said. Nothing is said before the first reading.」
size_t saidInto(ref const Machine m, char[] dest) @nogc nothrow {
    import core.stdc.stdio : snprintf;
    size_t o = 0;
    void put(const(char)* format, double v) {
        if (o >= dest.length) return;
        auto n = snprintf(dest.ptr + o, dest.length - o, format, v);
        if (n > 0) o = o + n < dest.length ? o + n : dest.length;
    }
    void putLong(const(char)* format, long v) {
        if (o >= dest.length) return;
        auto n = snprintf(dest.ptr + o, dest.length - o, format, v);
        if (n > 0) o = o + n < dest.length ? o + n : dest.length;
    }
    if (m.at == 0) {
        foreach (c; "0\nmycelia has not read the machine yet") if (o < dest.length) dest[o++] = c;
        return o;
    }
    foreach (c; "200\n") if (o < dest.length) dest[o++] = c;
    putLong("at %lld\n", m.at);
    bool given(uint part) { return !(m.unread & part); }
    if (given(Unread.load)) put("load %.2f\n", m.load);
    if (m.busy != NO_RATE) put("busy %.4f\n", m.busy);
    if (m.steal != NO_RATE) put("steal %.4f\n", m.steal);
    if (m.waitingCpu != NO_RATE) put("waiting_cpu %.4f\n", m.waitingCpu);
    if (m.waitingMemory != NO_RATE) put("waiting_memory %.4f\n", m.waitingMemory);
    if (m.waitingMemoryAll != NO_RATE) put("waiting_memory_all %.4f\n", m.waitingMemoryAll);
    if (m.waitingDisk != NO_RATE) put("waiting_disk %.4f\n", m.waitingDisk);
    if (m.waitingDiskAll != NO_RATE) put("waiting_disk_all %.4f\n", m.waitingDiskAll);
    if (given(Unread.memory)) putLong("mem_free %lld\n", m.memFree);
    if (given(Unread.available)) putLong("mem_available %lld\n", m.memAvailable);
    if (given(Unread.pressure)) putLong("mem_pressure %lld\n", m.memPressure);
    if (given(Unread.swap)) putLong("swap_used %lld\n", m.swapUsed);
    if (m.swapOutRate != NO_RATE) put("swap_out_rate %.1f\n", m.swapOutRate);
    if (given(Unread.diskFree)) {
        putLong("disk_free %lld\n", m.diskFree);
        putLong("disk_at %lld\n", m.diskAt);
    }
    if (m.diskReadRate != NO_RATE) put("disk_read_rate %.0f\n", m.diskReadRate);
    if (m.diskWriteRate != NO_RATE) put("disk_write_rate %.0f\n", m.diskWriteRate);
    if (m.netInRate != NO_RATE) put("net_in_rate %.0f\n", m.netInRate);
    if (m.netOutRate != NO_RATE) put("net_out_rate %.0f\n", m.netOutRate);
    if (given(Unread.idle)) putLong("idle %lld\n", m.idle);
    if (given(Unread.away)) putLong("locked %lld\n", m.locked ? 1 : 0);
    if (given(Unread.connected)) putLong("connected %lld\n", m.connected ? 1 : 0);
    if (given(Unread.charger)) putLong("charger %lld\n", m.charger ? 1 : 0);
    if (given(Unread.battery)) putLong("battery %lld\n", m.battery);
    return o;
}

private __gshared Machine held;
private __gshared MachineRead last;
private __gshared uint lastUnread;
private __gshared double lastSeconds;
private __gshared bool hadLast;
private __gshared StealReads stealReads;
private __gshared double stealLast = double.nan;

// 「[Opus 5.5] The part of the machine's time stolen lately, 0 to 1. NO_RATE where its kernel keeps」
// 「[Opus 5.5] none, and no number before there are two readings to say it from.」
double stealLately() {
    return stealLast;
}

// 「[Opus 5.5] Steal lately after one reading, from what it was. A kernel that keeps no steal says」
// 「[Opus 5.5] NO_RATE. A reading in which the kernel's ticks were not read leaves the readings」
// 「[Opus 5.5] before it, and what they said, as they were: the counters count on since boot, so」
// 「[Opus 5.5] the next reading says the minute it missed with them.」
double stealAfter(ref StealReads reads, double was, uint unread, double at, ulong stolen, ulong ticks) {
    if (unread & Unread.cpu) return was;
    if (unread & Unread.steal) {
        reads = StealReads.init;
        return NO_RATE;
    }
    auto part = reads.read(at, stolen, ticks);
    return part == NO_RATE ? double.nan : part;
}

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
    {
        long idle;
        int locked;
        if (machine_away(&idle, &locked) == 0) {
            next.locked = locked != 0;
            // 「[Fable 5.2] Seconds under 0 are none said (machine_linux.c).」
            if (idle >= 0) next.idle = idle;
            else next.unread |= Unread.idle;
        } else next.unread |= Unread.away | Unread.idle;
    }
    {
        int connected;
        if (machine_connected(&connected) == 0) next.connected = connected != 0;
        else next.unread |= Unread.connected;
    }
    {
        // 「[Opus 5.5] A machine with no battery says none: its battery is unread, not 0.」
        int charger, battery;
        if (machine_power(&charger, &battery) == 0) {
            next.charger = charger != 0;
            if (battery >= 0) next.battery = battery;
            else next.unread |= Unread.battery;
        } else next.unread |= Unread.charger | Unread.battery;
    }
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
    stealLast = stealAfter(stealReads, stealLast, unread, seconds, got.cpuStolen, got.cpuBusy + got.cpuIdle);
    processesBeat(now);
    held = next;
    last = got;
    lastUnread = unread;
    lastSeconds = seconds;
    hadLast = true;
}

// "make per-process memory observable on q"
// "this should be Mycelia owned"
// "i thought Mycelia keeps some information in mem"
//
// 「[Opus 5.5] Every process the kernel lets mycelia read, once PROCESSES_EVERY: what it holds」
// 「[Opus 5.5] resident and swapped out, the systemd unit it runs in, and what started it. The」
// 「[Opus 5.5] largest PROCESSES_HELD are held here, in place of the ones before.」
extern (C) struct Process {
    long pid;
    ulong resident;
    ulong swapped;
    char[96] unit = 0;
    char[128] name = 0;
    // 「[Opus 5.5] The microseconds it worked since it started, or NO_PROCESS_CPU; and when it」
    // 「[Opus 5.5] started, as its kernel counts it, so a pid used again is not taken for the one before.」
    ulong cpu;
    ulong started;
}

enum ulong NO_PROCESS_CPU = ulong.max;

extern (C) @nogc nothrow int machine_processes(Process* into, int room, int* count);
extern (C) @nogc nothrow int machine_unit_cpu(const(char)* unit, ulong* usec);

enum PROCESSES_EVERY = 15;
enum PROCESSES_HELD = 12;
enum PROCESSES_READ = 2048;

bool processesDue(long last, long now) {
    return last <= 0 || now - last >= PROCESSES_EVERY;
}

// 「[Opus 5.5] The largest of `all` into `into`, largest first, by resident and swapped together.」
// 「[Opus 5.5] How many were put.」
size_t largestInto(const(Process)[] all, Process[] into) {
    size_t held = 0;
    foreach (ref p; all) {
        auto size = p.resident + p.swapped;
        size_t at = held;
        while (at > 0 && into[at - 1].resident + into[at - 1].swapped < size) at--;
        if (at >= into.length) continue;
        auto last = held < into.length ? held : into.length - 1;
        for (size_t i = last; i > at; i--) into[i] = into[i - 1];
        into[at] = p;
        if (held < into.length) held++;
    }
    return held;
}

private const(char)[] zString(const(char)[] z) {
    size_t n = 0;
    while (n < z.length && z[n] != 0) n++;
    return z[0 .. n];
}

// 「[Opus 5.5] As mycelia's socket answers `processes`: "200", when they were read, then a line」
// 「[Opus 5.5] each, largest first. A unit the kernel did not say is "-"; swapped, where the」
// 「[Opus 5.5] kernel gives none, is not said. Nothing is said before the first reading.」
size_t processesSaidInto(long at, const(Process)[] held, uint unread, char[] dest) {
    size_t o = 0;
    void put(const(char)[] s) {
        foreach (c; s) if (o < dest.length) dest[o++] = c;
    }
    void putNumber(ulong v) {
        char[24] digits;
        size_t n = 0;
        do {
            digits[n++] = cast(char)('0' + v % 10);
            v /= 10;
        } while (v > 0);
        while (n > 0) put(digits[--n .. n + 1]);
    }
    if (at == 0) {
        put("0\nmycelia has not read the processes yet");
        return o;
    }
    put("200\nat ");
    putNumber(at);
    put("\n");
    foreach (ref p; held) {
        put("process ");
        putNumber(p.pid);
        put(" resident ");
        putNumber(p.resident);
        if (!(unread & Unread.swap)) {
            put(" swapped ");
            putNumber(p.swapped);
        }
        put(" unit ");
        auto unit = zString(p.unit[]);
        put(unit.length ? unit : "-");
        put(" ");
        put(zString(p.name[]));
        put("\n");
    }
    return o;
}

private __gshared Process[PROCESSES_READ] processesRead;
private __gshared Process[PROCESSES_HELD] processesHeld;
private __gshared size_t processesCount;
private __gshared long processesAt;
private __gshared uint processesUnread;
private __gshared double processesSeconds = 0;

// 「[Opus 5.5] What the socket answers for `processes`, from what is held.」
size_t processesNowInto(char[] dest) {
    return processesSaidInto(processesAt, processesHeld[0 .. processesCount], processesUnread, dest);
}

// 「[Opus 5.5] One reading of the processes, when PROCESSES_EVERY has passed since the last.」
void processesBeat(long now) {
    if (!processesDue(processesAt, now)) return;
    int count = 0;
    auto unread = cast(uint) machine_processes(processesRead.ptr, cast(int) processesRead.length, &count);
    if (count < 0) count = 0;
    if (count > processesRead.length) count = cast(int) processesRead.length;
    processesCount = largestInto(processesRead[0 .. count], processesHeld[]);
    processesUnread = unread;
    auto seconds = machine_seconds();
    workedBeat(processesRead[0 .. count], processesAt > 0 ? seconds - processesSeconds : 0, now);
    processesSeconds = seconds;
    processesAt = now;
}

// "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
//
// 「[Opus 5.5] What worked on the machine between the last two readings of the processes, as」
// 「[Opus 5.5] mycelia's socket answers `cpu`: each unit, from the time its cgroup counts for all」
// 「[Opus 5.5] its processes, the ones that ended included; and each process, from the time its」
// 「[Opus 5.5] kernel counts for it. A part is of every core's time over those seconds, as busy」
// 「[Opus 5.5] is, 0 to 1. A process or a unit read once only has no part. The largest」
// 「[Opus 5.5] WORKED_HELD of each are held, largest first.」
enum WORKED_HELD = 12;
enum UNITS_READ = 256;

// 「[Opus 5.5] A process as it was read, to find it by at the next reading.」
struct Ran {
    long pid;
    ulong started;
    ulong cpu;
}

// 「[Opus 5.5] A unit as it was read.」
struct UnitRan {
    char[96] unit = 0;
    ulong cpu;
}

// 「[Opus 5.5] What one unit or process worked: its part, and what it is.」
struct Worked {
    double part = 0;
    long pid;
    char[96] unit = 0;
    char[128] name = 0;
}

// 「[Opus 5.5] The part of every core's time `cores` had over `seconds` that the microseconds a」
// 「[Opus 5.5] counter moved are. No part when no time passed, or the counter stands lower.」
double workedOf(ulong before, ulong after, double seconds, long cores) {
    if (seconds <= 0 || cores <= 0 || after < before) return NO_RATE;
    return cast(double)(after - before) / (seconds * 1e6 * cores);
}

// 「[Opus 5.5] The processes of `read` whose cpu was read, into `into` ordered by pid. How many.」
size_t ranInto(const(Process)[] read, Ran[] into) {
    size_t n = 0;
    foreach (ref p; read) {
        if (p.cpu == NO_PROCESS_CPU || n >= into.length) continue;
        into[n++] = Ran(p.pid, p.started, p.cpu);
    }
    // 「[Opus 5.5] A heap by pid, then taken apart largest last.」
    void sift(size_t at, size_t end) {
        while (2 * at + 1 < end) {
            auto child = 2 * at + 1;
            if (child + 1 < end && into[child].pid < into[child + 1].pid) child++;
            if (into[at].pid >= into[child].pid) return;
            auto swap = into[at];
            into[at] = into[child];
            into[child] = swap;
            at = child;
        }
    }
    for (size_t at = n / 2; at-- > 0;) sift(at, n);
    for (size_t end = n; end-- > 1;) {
        auto swap = into[0];
        into[0] = into[end];
        into[end] = swap;
        sift(0, end);
    }
    return n;
}

// 「[Opus 5.5] The process of `ran` with that pid that started when it did, or null.」
const(Ran)* ranOf(const(Ran)[] ran, long pid, ulong started) {
    size_t low = 0, high = ran.length;
    while (low < high) {
        auto mid = (low + high) / 2;
        if (ran[mid].pid < pid) low = mid + 1;
        else high = mid;
    }
    if (low < ran.length && ran[low].pid == pid && ran[low].started == started) return &ran[low];
    return null;
}

// 「[Opus 5.5] `w` into `into`, largest first, held to its length. How many are held after.」
size_t keepLargest(ref const Worked w, Worked[] into, size_t held) {
    size_t at = held;
    while (at > 0 && into[at - 1].part < w.part) at--;
    if (at >= into.length) return held;
    auto last = held < into.length ? held : into.length - 1;
    for (size_t i = last; i > at; i--) into[i] = into[i - 1];
    into[at] = w;
    return held < into.length ? held + 1 : held;
}

// 「[Opus 5.5] As the socket answers `cpu`: "200", when, over how many seconds, then a line a」
// 「[Opus 5.5] unit and a line a process, largest first. Nothing is said before two readings.」
size_t workedSaidInto(long at, double seconds, const(Worked)[] units, const(Worked)[] processes, char[] dest) {
    size_t o = 0;
    void put(const(char)[] s) {
        foreach (c; s) if (o < dest.length) dest[o++] = c;
    }
    void putNumber(ulong v) {
        char[24] digits;
        size_t n = 0;
        do {
            digits[n++] = cast(char)('0' + v % 10);
            v /= 10;
        } while (v > 0);
        while (n > 0) put(digits[--n .. n + 1]);
    }
    // 「[Opus 5.5] To four places, as busy is said.」
    void putPart(double part) {
        auto tenThousandths = cast(ulong)(part * 10_000 + 0.5);
        putNumber(tenThousandths / 10_000);
        put(".");
        auto rest = tenThousandths % 10_000;
        static immutable ulong[4] places = [1000, 100, 10, 1];
        foreach (place; places) {
            char[1] digit = [cast(char)('0' + rest / place % 10)];
            put(digit[]);
        }
    }
    if (at == 0 || seconds <= 0) {
        put("0\nmycelia has not read the processes twice yet");
        return o;
    }
    put("200\nat ");
    putNumber(at);
    put("\nover ");
    putPart(seconds);
    put("\n");
    foreach (ref u; units) {
        put("unit ");
        put(zString(u.unit[]));
        put(" cpu ");
        putPart(u.part);
        put("\n");
    }
    foreach (ref p; processes) {
        put("process ");
        putNumber(p.pid);
        put(" cpu ");
        putPart(p.part);
        put(" unit ");
        auto unit = zString(p.unit[]);
        put(unit.length ? unit : "-");
        put(" ");
        put(zString(p.name[]));
        put("\n");
    }
    return o;
}

private __gshared Ran[PROCESSES_READ] ranBefore, ranNow;
private __gshared size_t ranBeforeCount;
private __gshared UnitRan[UNITS_READ] unitsBefore, unitsNow;
private __gshared size_t unitsBeforeCount;
private __gshared Worked[WORKED_HELD] unitsWorked, processesWorked;
private __gshared size_t unitsWorkedCount, processesWorkedCount;
private __gshared long workedAt;
private __gshared double workedSeconds = 0;

// 「[Opus 5.5] What the socket answers for `cpu`, from what is held.」
size_t workedNowInto(char[] dest) {
    return workedSaidInto(workedAt, workedSeconds, unitsWorked[0 .. unitsWorkedCount], processesWorked[0 .. processesWorkedCount], dest);
}

// 「[Opus 5.5] The parts of what worked since the processes were read before, `seconds` ago,」
// 「[Opus 5.5] held in place of the ones before. What was read is kept for the next reading.」
void workedBeat(const(Process)[] read, double seconds, long now) {
    import core.sys.posix.unistd : sysconf, _SC_NPROCESSORS_ONLN;
    auto cores = sysconf(_SC_NPROCESSORS_ONLN);
    auto ran = ranInto(read, ranNow[]);
    size_t units = 0;
    foreach (ref p; read) {
        auto unit = zString(p.unit[]);
        if (unit.length == 0) continue;
        bool seen = false;
        foreach (ref u; unitsNow[0 .. units]) if (zString(u.unit[]) == unit) { seen = true; break; }
        if (seen || units >= unitsNow.length) continue;
        UnitRan u;
        u.unit[0 .. unit.length] = unit[];
        if (machine_unit_cpu(u.unit.ptr, &u.cpu) != 0) continue;
        unitsNow[units++] = u;
    }
    size_t heldProcesses = 0, heldUnits = 0;
    if (seconds > 0) {
        foreach (ref p; read) {
            if (p.cpu == NO_PROCESS_CPU) continue;
            auto before = ranOf(ranBefore[0 .. ranBeforeCount], p.pid, p.started);
            if (before is null) continue;
            auto part = workedOf(before.cpu, p.cpu, seconds, cores);
            if (part == NO_RATE) continue;
            Worked w;
            w.part = part;
            w.pid = p.pid;
            w.unit = p.unit;
            w.name = p.name;
            heldProcesses = keepLargest(w, processesWorked[], heldProcesses);
        }
        foreach (ref u; unitsNow[0 .. units]) {
            foreach (ref b; unitsBefore[0 .. unitsBeforeCount]) {
                if (zString(b.unit[]) != zString(u.unit[])) continue;
                auto part = workedOf(b.cpu, u.cpu, seconds, cores);
                if (part != NO_RATE) {
                    Worked w;
                    w.part = part;
                    w.unit = u.unit;
                    heldUnits = keepLargest(w, unitsWorked[], heldUnits);
                }
                break;
            }
        }
    }
    processesWorkedCount = heldProcesses;
    unitsWorkedCount = heldUnits;
    workedSeconds = seconds;
    workedAt = now;
    ranBefore[0 .. ran] = ranNow[0 .. ran];
    ranBeforeCount = ran;
    unitsBefore[0 .. units] = unitsNow[0 .. units];
    unitsBeforeCount = units;
}
