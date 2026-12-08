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
