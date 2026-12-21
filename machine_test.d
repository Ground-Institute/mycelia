module machine_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Net also means throughput"
import machine : rateOf, busyOf, diskDue, readingOf, tightOf, Tight, Machine, MachineRead, Unread, NO_RATE, DISK_EVERY;

// 「[Fable 5.2] A rate is what a counter moved, by the seconds it took.」
static assert(rateOf(1000, 6000, 5) == 1000);
static assert(rateOf(1000, 1000, 5) == 0, "a counter that stood still is a rate of none, and is one");
static assert(rateOf(1000, 6000, 0) == NO_RATE, "no time passed is no rate");
static assert(rateOf(6000, 1000, 5) == NO_RATE, "a counter that started over says nothing of what it counted");

// "right, so disk we can lock on on 5m, somehow on this machine i dont expect it to change drastically within 5m, but i could be wrong about it."
static assert(DISK_EVERY == 300);
static assert(diskDue(0, 1000), "never read is due");
static assert(!diskDue(1000, 1000 + DISK_EVERY - 1));
static assert(diskDue(1000, 1000 + DISK_EVERY));

private MachineRead read(ulong swapOuts, ulong diskRead, ulong diskWritten, ulong netIn, ulong netOut) {
    MachineRead r;
    r.load = 3.5;
    r.memFree = 64 << 20;
    r.memAvailable = 300 << 20;
    r.memPressure = 2;
    r.swapUsed = 9UL << 30;
    r.swapOuts = swapOuts;
    r.diskRead = diskRead;
    r.diskWritten = diskWritten;
    r.netIn = netIn;
    r.netOut = netOut;
    return r;
}

// 「[Fable 5.2] The first reading holds the levels and says no rate: nothing stands before it.」
enum first = () {
    Machine none;
    MachineRead before;
    auto got = read(100, 1000, 2000, 3000, 4000);
    return readingOf(none, false, before, 0, got, 0, 0, 1_800_000_000);
}();
static assert(first.at == 1_800_000_000);
static assert(first.load == 3.5 && first.memFree == 64 << 20 && first.memPressure == 2 && first.swapUsed == 9UL << 30);
static assert(first.memAvailable == 300 << 20, "the memory available is held as it was read");
static assert(first.swapOutRate == NO_RATE && first.diskReadRate == NO_RATE && first.netInRate == NO_RATE);

// 「[Fable 5.2] The second, five seconds on, says each rate from the two.」
enum second = () {
    auto before = read(100, 1000, 2000, 3000, 4000);
    auto got = read(150, 6000, 2000, 3000 + 5 * 1_048_576, 4500);
    Machine was = first;
    return readingOf(was, true, before, 0, got, 0, 5, 1_800_000_005);
}();
static assert(second.swapOutRate == 10);
static assert(second.diskReadRate == 1000 && second.diskWriteRate == 0);
static assert(second.netInRate == 1_048_576 && second.netOutRate == 100);

// 「[Fable 5.2] A part the kernel did not give, now or before, has no rate; the rest have theirs.」
enum netUnread = () {
    auto before = read(100, 1000, 2000, 3000, 4000);
    auto got = read(150, 6000, 2000, 0, 0);
    Machine was = first;
    return readingOf(was, true, before, 0, got, Unread.net, 5, 1_800_000_005);
}();
static assert(netUnread.unread & Unread.net);
static assert(netUnread.netInRate == NO_RATE && netUnread.netOutRate == NO_RATE);
static assert(netUnread.diskReadRate == 1000);

enum netUnreadBefore = () {
    auto before = read(100, 1000, 2000, 0, 0);
    auto got = read(150, 6000, 2000, 3000, 4000);
    Machine was = first;
    return readingOf(was, true, before, Unread.net, got, 0, 5, 1_800_000_005);
}();
static assert(netUnreadBefore.netInRate == NO_RATE, "a rate is not counted from a reading that was none");

// 「[Fable 5.2] The disk's free bytes are not this reading's: what was held of them stays.」
enum kept = () {
    Machine was;
    was.diskFree = 26UL << 30;
    was.diskAt = 1_800_000_000;
    was.unread = 0;
    MachineRead before;
    auto got = read(1, 1, 1, 1, 1);
    return readingOf(was, false, before, 0, got, 0, 0, 1_800_000_005);
}();
static assert(kept.diskFree == 26UL << 30 && kept.diskAt == 1_800_000_000);
static assert(!(kept.unread & Unread.diskFree));

// 「[Fable 5.2] Before any reading, nothing is said to have been read.」
static assert(Machine.init.at == 0 && Machine.init.unread == uint.max);

// "i see, but then we can add busy to it"
// 「[Opus 5.5] Busy is the part of the ticks between two readings that went to work.」
static assert(busyOf(1000, 3000, 1300, 3100) == 0.75);
static assert(busyOf(1000, 3000, 1000, 3400) == 0, "all idle is busy none, and is said");
static assert(busyOf(1000, 3000, 1000, 3000) == NO_RATE, "no tick passed is no part");
static assert(busyOf(1000, 3000, 10, 20) == NO_RATE, "ticks that started over say nothing of what they counted");

// 「[Opus 5.5] A reading says busy only from two that both gave the ticks.」
enum busyRead = () {
    MachineRead before, got;
    before.cpuBusy = 1000; before.cpuIdle = 3000;
    got.cpuBusy = 1300; got.cpuIdle = 3100;
    Machine was = first;
    return readingOf(was, true, before, 0, got, 0, 5, 1_800_000_005);
}();
static assert(busyRead.busy == 0.75);
static assert(first.busy == NO_RATE, "the first reading has none before it");
enum busyUnread = () {
    MachineRead before, got;
    before.cpuBusy = 1000; before.cpuIdle = 3000;
    got.cpuBusy = 1300; got.cpuIdle = 3100;
    Machine was = first;
    return readingOf(was, true, before, Unread.cpu, got, 0, 5, 1_800_000_005);
}();
static assert(busyUnread.busy == NO_RATE, "busy is not counted from a reading that gave no ticks");

// "make per-process memory observable on q"
// "this should be Mycelia owned"
// "i thought Mycelia keeps some information in mem"
import machine : Process, largestInto, processesSaidInto, PROCESSES_HELD, PROCESSES_EVERY, processesDue;

static assert(PROCESSES_EVERY == 15);
static assert(processesDue(0, 1000), "never read is due");
static assert(!processesDue(1000, 1000 + PROCESSES_EVERY - 1));
static assert(processesDue(1000, 1000 + PROCESSES_EVERY));

private Process process(long pid, ulong resident, ulong swapped, string unit, string name) {
    Process p;
    p.pid = pid;
    p.resident = resident;
    p.swapped = swapped;
    foreach (i, c; unit) p.unit[i] = c;
    foreach (i, c; name) p.name[i] = c;
    return p;
}

// 「[Opus 5.5] The largest are what a process holds, resident and swapped together: one swapped」
// 「[Opus 5.5] out whole is as large as one that is not.」
enum chosen = () {
    Process[4] all = [
        process(1, 100, 0, "system.slice/etcd.service", "etcd"),
        process(2, 300, 900, "system.slice/qntx.service", "qntx serve"),
        process(3, 1000, 0, "system.slice/ground-pull.service", "ldc2"),
        process(4, 50, 50, "user.slice", "bash"),
    ];
    Process[2] into;
    auto n = largestInto(all[], into[]);
    return [cast(long) n, into[0].pid, into[1].pid];
}();
static assert(chosen == [2, 2, 3], "qntx with 1200 before ldc2 with 1000; no room for a third");

enum fewer = () {
    Process[1] all = [process(7, 10, 0, "", "init")];
    Process[3] into;
    return largestInto(all[], into[]);
}();
static assert(fewer == 1, "no more are held than there are");

// 「[Opus 5.5] As the socket answers `processes`: "200", when, then a line a process.」
enum said = () {
    Process[1] held = [process(965, 344_012_800, 1_048_576, "system.slice/qntx.service", "/usr/local/bin/qntx serve")];
    char[512] dest = 0;
    auto n = processesSaidInto(1_800_000_000, held[], 0, dest[]);
    return dest[0 .. n].idup;
}();
static assert(said == "200\nat 1800000000\nprocess 965 resident 344012800 swapped 1048576 unit system.slice/qntx.service /usr/local/bin/qntx serve\n", said);

enum notYet = () {
    char[128] dest = 0;
    auto n = processesSaidInto(0, null, 0, dest[]);
    return dest[0 .. n].idup;
}();
static assert(notYet == "0\nmycelia has not read the processes yet");

// 「[Opus 5.5] Where the kernel gives no swap a process holds, as the Mac's, swapped is not said.」
enum noSwap = () {
    Process[1] held = [process(42, 1000, 0, "", "claude")];
    char[256] dest = 0;
    auto n = processesSaidInto(1_800_000_000, held[], Unread.swap, dest[]);
    return dest[0 .. n].idup;
}();
static assert(noSwap == "200\nat 1800000000\nprocess 42 resident 1000 unit - claude\n", noSwap);

// "something where i dont need to be perfectly right each time guessing parameters."
// "something where the systems knows about itself and adaps and distributes load correctly"
import machine : waitingOf;

// 「[Fable 5.2] Waiting is the part of the time a counter of microseconds moved over.」
static assert(waitingOf(1_000_000, 4_750_000, 5) == 0.75);
static assert(waitingOf(1_000_000, 1_000_000, 5) == 0, "no work waited is waiting none, and is said");
static assert(waitingOf(1_000_000, 4_750_000, 0) == NO_RATE, "no time passed is no part");
static assert(waitingOf(4_750_000, 1_000_000, 5) == NO_RATE, "a counter that started over says nothing of what it counted");

// 「[Fable 5.2] A reading says how long work waited only from two that both gave it.」
private MachineRead waitedRead(ulong cpu, ulong memory, ulong memoryAll, ulong disk, ulong diskAll) {
    MachineRead r;
    r.waitedCpu = cpu;
    r.waitedMemory = memory;
    r.waitedMemoryAll = memoryAll;
    r.waitedDisk = disk;
    r.waitedDiskAll = diskAll;
    return r;
}
enum waitedBoth = () {
    auto before = waitedRead(0, 0, 0, 0, 0);
    auto got = waitedRead(312_500, 2_500_000, 1_250_000, 3_750_000, 625_000);
    Machine was = first;
    return readingOf(was, true, before, 0, got, 0, 5, 1_800_000_005);
}();
static assert(waitedBoth.waitingCpu == 0.0625 && waitedBoth.waitingMemory == 0.5 && waitedBoth.waitingMemoryAll == 0.25);
static assert(waitedBoth.waitingDisk == 0.75 && waitedBoth.waitingDiskAll == 0.125);
static assert(first.waitingCpu == NO_RATE && first.waitingDisk == NO_RATE, "the first reading has none before it");
enum waitedUnread = () {
    auto before = waitedRead(0, 0, 0, 0, 0);
    auto got = waitedRead(0, 0, 0, 0, 0);
    Machine was = first;
    return readingOf(was, true, before, 0, got, Unread.waited, 5, 1_800_000_005);
}();
static assert(waitedUnread.waitingMemory == NO_RATE, "a kernel that keeps none is not said to have waited none");

// "the reason why, is because this would be a special Mycelia just for interopping with how AWS thinks of resource utl"
// "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
import machine : stolenOf;

// 「[Opus 5.5] Steal is the part of the ticks between two readings the hypervisor kept: q's」
// 「[Opus 5.5] 56.3% at 11:13 on 2026-12-14 is 563 of a thousand.」
static assert(stolenOf(100, 10_000, 663, 11_000) == 0.563);
static assert(stolenOf(100, 10_000, 100, 11_000) == 0, "none stolen is said, and is none");
static assert(stolenOf(100, 10_000, 663, 10_000) == NO_RATE, "no tick passed is no part");
static assert(stolenOf(663, 10_000, 100, 11_000) == NO_RATE, "ticks that started over say nothing of what they counted");

// 「[Opus 5.5] A reading says steal only from two that both gave the ticks and the steal.」
enum stealRead = (uint beforeUnread) {
    MachineRead before, got;
    before.cpuBusy = 2000; before.cpuIdle = 8000; before.cpuStolen = 100;
    got.cpuBusy = 2800; got.cpuIdle = 8200; got.cpuStolen = 663;
    Machine was = first;
    return readingOf(was, true, before, beforeUnread, got, 0, 5, 1_800_000_005).steal;
};
static assert(stealRead(0) == 0.563);
static assert(stealRead(Unread.steal) == NO_RATE, "a kernel that keeps no steal, as a Mac's, says none");
static assert(stealRead(Unread.cpu) == NO_RATE, "no ticks is no steal");
static assert(first.steal == NO_RATE, "the first reading has none before it");

// "If steal is occurring, Mycelia prefers not to deploy."
// 「[Opus 5.5] Steal lately is over the last STEAL_OVER seconds, as one reading is over a few and a」
// 「[Opus 5.5] press makes it shorter still. Each case: seconds, and the part stolen in them.」
import machine : StealReads, STEAL_OVER;

static assert(STEAL_OVER == 60);

enum lately = (double[2][] parts) {
    StealReads r;
    double at = 100;
    ulong stolen = 1000, ticks = 100_000;
    auto said = r.read(at, stolen, ticks);
    assert(said == NO_RATE, "one reading says none");
    foreach (p; parts) {
        // 「[Opus 5.5] Read every five seconds, two cores of a hundred ticks a second.」
        for (double left = p[0]; left > 0; left -= 5) {
            at += left < 5 ? left : 5;
            auto t = cast(ulong)((left < 5 ? left : 5) * 200);
            ticks += t;
            stolen += cast(ulong)(t * p[1]);
            said = r.read(at, stolen, ticks);
        }
    }
    return said;
};
static assert(lately([[5, 0.5]]) == 0.5, "what has been read is enough to say it");
static assert(lately([[600.0, 0.0], [60, 0.5]]) == 0.5, "stolen for a minute, it is that whole");
static assert(lately([[600.0, 0.0], [0.1, 1.0]]) < 0.01, "a moment of it is not");
static assert(lately([[600, 0.5], [5.0, 0.0]]) > 0.4, "nor does a quiet moment end it");
static assert(lately([[600, 0.5], [65.0, 0.0]]) == 0, "a quiet minute does");
static assert(lately([[86_400, 0.25]]) == 0.25, "after a day it says the same");

// 「[Opus 5.5] Ticks that started over are read from there.」
static assert(() {
    StealReads r;
    r.read(100, 1000, 100_000);
    r.read(105, 1500, 101_000);
    auto over = r.read(110, 10, 500);
    auto after = r.read(115, 20, 1500);
    return over == NO_RATE && after == 0.01;
}());

// 「[Opus 5.5] A reading whose ticks were not read throws away none of the minute: what was」
// 「[Opus 5.5] said stays said, and the next reading says the minute with the one it missed.」
import machine : stealAfter;

static assert(() {
    StealReads r;
    double said = double.nan;
    ulong stolen = 1000, ticks = 100_000;
    foreach (i; 0 .. 13) {
        said = stealAfter(r, said, 0, 100 + 5 * i, stolen, ticks);
        stolen += 500;
        ticks += 1000;
    }
    auto missed = stealAfter(r, said, Unread.cpu | Unread.steal, 165, 0, 0);
    auto after = stealAfter(r, missed, 0, 170, stolen + 500, ticks + 1000);
    return said == 0.5 && missed == 0.5 && after == 0.5;
}(), "a reading the kernel did not give keeps what was said");
static assert(stealAfter(*new StealReads, 0.5, Unread.steal, 100, 0, 0) == NO_RATE, "a kernel that keeps no steal, as a Mac's, says none");

import machine : workedOf, Ran, ranInto, ranOf, Worked, keepLargest, workedSaidInto, NO_PROCESS_CPU, WORKED_HELD;

// 「[Opus 5.5] A part is the microseconds worked of every core's time: 30 s of work over 15 s」
// 「[Opus 5.5] on q's 2 cores is all of it; 3 s of it a tenth.」
static assert(workedOf(1_000_000, 31_000_000, 15, 2) == 1);
static assert(workedOf(1_000_000, 4_000_000, 15, 2) == 0.1);
static assert(workedOf(5, 4, 15, 2) == NO_RATE, "a counter that stands lower says nothing");
static assert(workedOf(5, 9, 0, 2) == NO_RATE, "no time passed is no part");

// 「[Opus 5.5] What was read, by pid; a process whose cpu did not read is not kept to count from.」
enum ran = () {
    Process[4] read;
    read[0].pid = 901_543; read[0].started = 70; read[0].cpu = 730_000_000;
    read[1].pid = 2760; read[1].started = 9; read[1].cpu = 322_000_000;
    read[2].pid = 12; read[2].started = 1; read[2].cpu = NO_PROCESS_CPU;
    read[3].pid = 928_205; read[3].started = 80; read[3].cpu = 5_000_000;
    Ran[8] into;
    auto n = ranInto(read[], into[]);
    return into[0 .. n].dup;
}();
static assert(ran.length == 3);
static assert(ran[0].pid == 2760 && ran[1].pid == 901_543 && ran[2].pid == 928_205, "ordered by pid");
static assert(ranOf(ran, 901_543, 70) !is null && ranOf(ran, 901_543, 70).cpu == 730_000_000);
static assert(ranOf(ran, 901_543, 71) is null, "a pid used again, started later, is not the process before");
static assert(ranOf(ran, 12, 1) is null, "one whose cpu did not read is not there to count from");
static assert(ranOf(ran, 5, 1) is null && ranOf(ran, 999_999, 1) is null);

// 「[Opus 5.5] The largest are held, largest first, to the room there is.」
enum largest = () {
    Worked[2] into;
    size_t held = 0;
    foreach (i, part; [0.1, 0.4, 0.2]) {
        Worked w;
        w.part = part;
        w.pid = cast(long) i;
        held = keepLargest(w, into[], held);
    }
    return [cast(double) held, into[0].part, into[1].part];
}();
static assert(largest == [2, 0.4, 0.2], "0.4 before 0.2; no room for 0.1");

// 「[Opus 5.5] As the socket answers `cpu`: "200", when, over how many seconds, the units, then」
// 「[Opus 5.5] the processes, each to four places.」
private Worked worked(double part, long pid, string unit, string name) {
    Worked w;
    w.part = part;
    w.pid = pid;
    foreach (i, c; unit) w.unit[i] = c;
    foreach (i, c; name) w.name[i] = c;
    return w;
}
enum cpuSaid = () {
    Worked[1] units = [worked(0.41205, 0, "system.slice/qntx-herdr-core.service", "")];
    Worked[2] processes = [
        worked(0.3, 901_543, "system.slice/qntx-herdr-core.service", "claude --model claude-opus-5-5"),
        worked(0.00004, 7, "", "init"),
    ];
    char[512] dest = 0;
    auto n = workedSaidInto(1_800_000_015, 15.004, units[], processes[], dest[]);
    return dest[0 .. n].idup;
}();
static assert(cpuSaid == "200\nat 1800000015\nover 15.0040\n"
    ~ "unit system.slice/qntx-herdr-core.service cpu 0.4121\n"
    ~ "process 901543 cpu 0.3000 unit system.slice/qntx-herdr-core.service claude --model claude-opus-5-5\n"
    ~ "process 7 cpu 0.0000 unit - init\n", cpuSaid);

enum cpuNotYet = () {
    char[128] dest = 0;
    auto n = workedSaidInto(1_800_000_000, 0, null, null, dest[]);
    return dest[0 .. n].idup;
}();
static assert(cpuNotYet == "0\nmycelia has not read the processes twice yet");
static assert(WORKED_HELD == 12);

// "i am overloaded"
// 「[Opus 5.5] Readings five seconds apart, each with how much of its time work waited on memory.」
private Tight after(const double[] waited) {
    Tight t;
    long now = 1000;
    foreach (w; waited) t = tightOf(t, w, 5, now += 5);
    return t;
}
private double[] times(double w, int n) {
    double[] all;
    foreach (i; 0 .. n) all ~= w;
    return all;
}
static assert(!after(times(0, 10)).overloaded);
// 「[Opus 5.5] One tight reading is not yet it, a second is.」
static assert(!after([0.5]).overloaded);
static assert(after([0.5, 0.5]).overloaded);
// 「[Opus 5.5] A little waiting, however long, is not it.」
static assert(!after(times(0.05, 100)).overloaded);
// "but two minutes is probably too long though."
// 「[Opus 5.5] It stays said until the last ten seconds were under the line for thirty.」
static assert(after([0.5, 0.5] ~ times(0, 8)).overloaded);
static assert(!after([0.5, 0.5] ~ times(0, 9)).overloaded);
// "you would say there has to be somethine between calm and / I am overloaded"
// 「[Opus 5.5] Busy and not pressed, as k through a sky send, is not held.」
static assert(after([0.5, 0.5] ~ times(0.05, 9)).overloaded);
static assert(!after([0.5, 0.5] ~ times(0.05, 10)).overloaded);
// 「[Opus 5.5] A reading without it changes nothing.」
static assert(after([0.5, 0.5, NO_RATE]).overloaded);
