module machine_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Net also means throughput"
import machine : rateOf, busyOf, diskDue, readingOf, Machine, MachineRead, Unread, NO_RATE, DISK_EVERY;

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
