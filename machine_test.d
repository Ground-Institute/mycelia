module machine_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Net also means throughput"
import machine : rateOf, diskDue, readingOf, Machine, MachineRead, Unread, NO_RATE, DISK_EVERY;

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

// 「[Fable 5.2] �」