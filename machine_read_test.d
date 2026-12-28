module machine_read_test;

// "Net also means throughput"
//
// 「[Fable 5.2] Each part of a reading, held against what the system's own tools say of the」
// 「[Fable 5.2] same thing at the same moment, and what a reading costs. Built and run: ldc2」
// 「[Fable 5.2] The machine is read before and after each tool is」
// 「[Fable 5.2] asked: a counter the tool says must stand between the two, and a level near them.」

import machine;
import core.stdc.stdio : printf, FILE, fread;
import core.stdc.stdlib : strtod, strtoull, getenv;
import core.stdc.string : strstr, strlen, strncmp;
import core.sys.posix.unistd : sysconf, _SC_NPROCESSORS_ONLN;

extern (C) FILE* popen(const(char)* command, const(char)* mode);
extern (C) int pclose(FILE* f);

__gshared int failed;

void check(bool ok, const(char)* what, double low, double high, double system) {
    printf("%s %-22s mycelia %.2f to %.2f, the system %.2f\n", ok ? "ok  ".ptr : "FAIL".ptr, what, low, high, system);
    if (!ok) failed++;
}

// 「[Fable 5.2] What a tool printed, zero-terminated; empty when it did not run.」
char[] printed(const(char)* command, char[] into) {
    into[0] = 0;
    auto f = popen(command, "r");
    if (f is null) return into[0 .. 0];
    auto n = fread(into.ptr, 1, into.length - 1, f);
    pclose(f);
    into[n] = 0;
    return into[0 .. n];
}

// 「[Fable 5.2] The number after `after` in text; -1 when it is not there.」
double numberAfter(const(char)* text, const(char)* after) {
    auto at = strstr(text, after);
    if (at is null) return -1;
    return strtod(at + strlen(after), null);
}

double least(double a, double b) { return a < b ? a : b; }
double most(double a, double b) { return a > b ? a : b; }
double apart(double a, double b) { return a > b ? a - b : b - a; }

// 「[Fable 5.2] A counter the system said must stand between the readings before and after.」
void between(const(char)* what, double before, double after, double system, double slack = 0) {
    check(before - slack <= system && system <= after + slack, what, before, after, system);
}

// 「[Fable 5.2] A level the system said must be within `slack` of the readings around it.」
void near(const(char)* what, double before, double after, double system, double slack) {
    check(least(before, after) - slack <= system && system <= most(before, after) + slack, what, least(before, after), most(before, after), system);
}

version (OSX) {
    // 「[Fable 5.2] The words of a line, from its end: the nth, 1 the last. Empty when there are fewer.」
    const(char)[] wordFromEnd(const(char)[] line, int n) {
        size_t end = line.length;
        while (true) {
            while (end > 0 && (line[end - 1] == ' ' || line[end - 1] == '\t')) end--;
            if (end == 0) return null;
            size_t start = end;
            while (start > 0 && line[start - 1] != ' ' && line[start - 1] != '\t') start--;
            if (--n == 0) return line[start .. end];
            end = start;
        }
    }

    double numberOf(const(char)[] word) {
        char[64] z = 0;
        if (word.length == 0 || word.length >= z.length) return -1;
        foreach (i, c; word) z[i] = c;
        return strtod(z.ptr, null);
    }

    // 「[Fable 5.2] netstat -ibn: the bytes in and out of every interface but lo0, from its」
    // 「[Fable 5.2] <Link#> row. Ibytes is the fifth word from the end, Obytes the second.」
    void netstatSaid(const(char)[] text, out double bytesIn, out double bytesOut) {
        bytesIn = 0;
        bytesOut = 0;
        size_t at = 0;
        while (at < text.length) {
            size_t eol = at;
            while (eol < text.length && text[eol] != '\n') eol++;
            auto line = text[at .. eol];
            at = eol + 1;
            bool link = false;
            foreach (i; 0 .. line.length) if (i + 6 <= line.length && line[i .. i + 6] == "<Link#") link = true;
            if (!link || (line.length >= 3 && line[0 .. 3] == "lo0")) continue;
            bytesIn += numberOf(wordFromEnd(line, 5));
            bytesOut += numberOf(wordFromEnd(line, 2));
        }
    }

    void against(const(char)* home) {
        __gshared char[65536] out_ = void;
        MachineRead before, after;

        // 「[Fable 5.2] How long work waited is Linux's kernel's to say; the Mac's gives none for the machine.」
        // 「[Opus 5.5] Nor what memory it could give without swapping, which Linux's MemAvailable says.」
        // 「[Opus 5.5] Nor steal, which a hypervisor's guest kernel counts.」
        check(machine_read(&before) == (Unread.waited | Unread.available | Unread.steal), "every part but how long work waited, the memory available and steal was read", 0, 0, 0);

        printed("/usr/sbin/sysctl -n vm.loadavg", out_[]);
        machine_read(&after);
        near("load", before.load, after.load, numberAfter(out_.ptr, "{ "), 0.01);

        machine_read(&before);
        printed("/usr/sbin/sysctl -n kern.memorystatus_vm_pressure_level", out_[]);
        machine_read(&after);
        near("memory pressure level", before.memPressure, after.memPressure, strtod(out_.ptr, null), 0);

        machine_read(&before);
        printed("/usr/sbin/sysctl -n vm.swapusage", out_[]);
        machine_read(&after);
        // 「[Fable 5.2] sysctl prints megabytes to two places.」
        near("swap in use, MiB", before.swapUsed / 1048576.0, after.swapUsed / 1048576.0, numberAfter(out_.ptr, "used = "), 0.01);

        machine_read(&before);
        printed("/usr/bin/vm_stat", out_[]);
        // 「[Fable 5.2] Asked again within the same moment, the kernel gave this process the」
        // 「[Fable 5.2] memory it had given it just before: on l on 2026-12-03 the reading after」
        // 「[Fable 5.2] vm_stat said 180 fewer pages swapped out than vm_stat had. A second on,」
        // 「[Fable 5.2] it is a reading of its own.」
        {
            import core.sys.posix.unistd : usleep;
            usleep(1_200_000);
        }
        machine_read(&after);
        auto page = numberAfter(out_.ptr, "page size of ");
        // 「[Fable 5.2] The kernel counts speculative pages among the free; vm_stat prints them apart.」
        auto freeSaid = (numberAfter(out_.ptr, "Pages free:") + numberAfter(out_.ptr, "Pages speculative:")) * page / 1048576.0;
        // 「[Fable 5.2] Free memory moves by the millisecond: within what it moved between the」
        // 「[Fable 5.2] two readings and 32 MiB, which a wrong unit or a wrong field is far outside.」
        near("memory free, MiB", before.memFree / 1048576.0, after.memFree / 1048576.0, freeSaid,
            most(32, 2 * apart(before.memFree / 1048576.0, after.memFree / 1048576.0)));
        between("pages swapped out", before.swapOuts, after.swapOuts, numberAfter(out_.ptr, "Swapouts:"));

        // 「[Fable 5.2] The net is counted by what moved between two readings, so what moved」
        // 「[Fable 5.2] is what is held against netstat: at least what netstat saw move inside」
        // 「[Fable 5.2] the two readings, and at most what it saw move around them. The kernel」
        // 「[Fable 5.2] gives this process each interface's counter to the kibibyte.」
        {
            import core.sys.posix.unistd : usleep;
            double[4] sawIn = 0, sawOut = 0;
            netstatSaid(printed("/usr/sbin/netstat -ibn", out_[]), sawIn[0], sawOut[0]);
            machine_read(&before);
            netstatSaid(printed("/usr/sbin/netstat -ibn", out_[]), sawIn[1], sawOut[1]);
            usleep(1_000_000);
            netstatSaid(printed("/usr/sbin/netstat -ibn", out_[]), sawIn[2], sawOut[2]);
            check(machine_read(&after) == (Unread.waited | Unread.available | Unread.steal), "the net was read", 0, 0, 0);
            netstatSaid(printed("/usr/sbin/netstat -ibn", out_[]), sawIn[3], sawOut[3]);
            enum rounding = 64 * 1024.0;
            check(sawIn[2] - sawIn[1] - rounding <= after.netIn - before.netIn && after.netIn - before.netIn <= sawIn[3] - sawIn[0] + rounding,
                "net bytes in, moved", sawIn[2] - sawIn[1], sawIn[3] - sawIn[0], cast(double)(after.netIn - before.netIn));
            check(sawOut[2] - sawOut[1] - rounding <= after.netOut - before.netOut && after.netOut - before.netOut <= sawOut[3] - sawOut[0] + rounding,
                "net bytes out, moved", sawOut[2] - sawOut[1], sawOut[3] - sawOut[0], cast(double)(after.netOut - before.netOut));
        }

        machine_read(&before);
        printed("/usr/sbin/iostat -Id -n 64", out_[]);
        machine_read(&after);
        // 「[Fable 5.2] iostat -I, every disk: for each, on the third line, KB a transfer, transfers,」
        // 「[Fable 5.2] and mebibytes moved since boot, read and written together.」
        double moved = 0;
        {
            auto line = out_.ptr;
            foreach (_; 0 .. 2) { line = strstr(line, "\n"); if (line is null) break; line++; }
            if (line !is null) {
                char* rest = cast(char*) line;
                int n = 0;
                while (true) {
                    char* end;
                    auto v = strtod(rest, &end);
                    if (end is rest) break;
                    if (n % 3 == 2) moved += v;
                    n++;
                    rest = end;
                }
            }
        }
        between("disk MiB moved", (before.diskRead + before.diskWritten) / 1048576.0, (after.diskRead + after.diskWritten) / 1048576.0, moved, 0.01);

        ulong freeBefore, freeAfter;
        check(machine_disk_free(home, &freeBefore) == 0, "the disk's free was read", 0, 0, 0);
        __gshared char[1200] df = 0;
        import core.stdc.stdio : snprintf;
        snprintf(df.ptr, df.length, "/bin/df -k '%s'", home);
        printed(df.ptr, out_[]);
        machine_disk_free(home, &freeAfter);
        // 「[Fable 5.2] df -k: the second line's fourth word is the kibibytes available.」
        double available = -1;
        {
            auto line = strstr(out_.ptr, "\n");
            if (line !is null) {
                char* rest = cast(char*) line + 1;
                while (*rest != 0 && *rest != ' ') rest++;
                foreach (_; 0 .. 3) available = strtod(rest, &rest);
            }
        }
        near("disk free, MiB", freeBefore / 1048576.0, freeAfter / 1048576.0, available / 1024.0, 16);
    }
} else {
    // "the linux reading is actually important"
    // 「[Fable 5.2] Linux: each part held against a tool that gets it another way than mycelia」
    // 「[Fable 5.2] does: uptime, free and vmstat (procps), the interfaces' own counters under」
    // 「[Fable 5.2] /sys where mycelia reads /proc/net/dev, /proc/diskstats where mycelia reads」
    // 「[Fable 5.2] /sys/block, and df. A tool that is not there prints nothing, and that fails.」

    // 「[Fable 5.2] The nth number after `after` in text, 1 the first; -1 when it is not there.」
    double nthAfter(const(char)* text, const(char)* after, int n) {
        auto at = strstr(text, after);
        if (at is null) return -1;
        char* rest = cast(char*) at + strlen(after);
        double v = -1;
        foreach (_; 0 .. n) {
            char* end;
            v = strtod(rest, &end);
            if (end is rest) return -1;
            rest = end;
        }
        return v;
    }

    // 「[Fable 5.2] The number that starts the line `ending` is on; -1 when no line holds it.」
    double numberBefore(const(char)* text, const(char)* ending) {
        auto at = strstr(text, ending);
        if (at is null) return -1;
        auto line = at;
        while (line > text && *(line - 1) != '\n') line--;
        return strtod(line, null);
    }

    // 「[Fable 5.2] Numbers as a tool printed them, in pairs: the first of each summed into a,」
    // 「[Fable 5.2] the second into b. How many pairs.」
    int pairs(const(char)* text, out double a, out double b) {
        a = 0;
        b = 0;
        char* rest = cast(char*) text;
        int n = 0;
        while (true) {
            char* end;
            auto first = strtod(rest, &end);
            if (end is rest) break;
            rest = end;
            auto second = strtod(rest, &end);
            if (end is rest) break;
            rest = end;
            a += first;
            b += second;
            n++;
        }
        return n;
    }

    // 「[Fable 5.2] Bytes in and out of every interface but lo, as each interface's own files say.」
    enum NET = "for i in /sys/class/net/*; do [ \"${i##*/}\" = lo ] || echo $(cat $i/statistics/rx_bytes) $(cat $i/statistics/tx_bytes); done";
    // 「[Fable 5.2] Sectors read and written by every disk that stands on a device, as /proc/diskstats says.」
    enum DISKS = "while read a b name r1 r2 rs r4 w1 w2 ws rest; do [ -e /sys/block/$name/device ] && echo $rs $ws; done < /proc/diskstats";

    void against(const(char)* home) {
        __gshared char[65536] out_ = void;
        MachineRead before, after;

        // 「[Fable 5.2] Linux's kernel gives no level of memory pressure as the Mac's does.」
        auto first = cast(uint) machine_read(&before);
        // 「[Fable 5.2] How long work waited is read where the kernel keeps it (/proc/pressure), as k's does.」
        auto unkept = waitedKept() ? 0 : cast(uint) Unread.waited;
        check(first == (Unread.pressure | unkept), "every part but the pressure was read", Unread.pressure | unkept, Unread.pressure | unkept, first);
        if (!unkept) {
            // 「[Fable 5.2] A counter since boot: what the kernel's file says must stand between two readings.」
            enum SOME = "sed -n 's/^some .* total=//p' /proc/pressure/";
            enum FULL = "sed -n 's/^full .* total=//p' /proc/pressure/";
            machine_read(&before);
            auto cpu = strtod(printed(SOME ~ "cpu", out_[]).ptr, null);
            auto memory = strtod(printed(SOME ~ "memory", out_[]).ptr, null);
            auto memoryAll = strtod(printed(FULL ~ "memory", out_[]).ptr, null);
            auto disk = strtod(printed(SOME ~ "io", out_[]).ptr, null);
            auto diskAll = strtod(printed(FULL ~ "io", out_[]).ptr, null);
            machine_read(&after);
            between("waited for a core, us", before.waitedCpu, after.waitedCpu, cpu);
            between("waited on memory, us", before.waitedMemory, after.waitedMemory, memory);
            between("all waited on memory, us", before.waitedMemoryAll, after.waitedMemoryAll, memoryAll);
            between("waited on a disk, us", before.waitedDisk, after.waitedDisk, disk);
            between("all waited on a disk, us", before.waitedDiskAll, after.waitedDiskAll, diskAll);
        }

        printed("LC_ALL=C uptime", out_[]);
        machine_read(&after);
        // 「[Fable 5.2] uptime prints the load to two places.」
        near("load", before.load, after.load, numberAfter(out_.ptr, "load average: "), 0.02);

        machine_read(&before);
        printed("LC_ALL=C free -b", out_[]);
        machine_read(&after);
        // 「[Fable 5.2] free -b: on Mem:, total, used, free; on Swap:, total, used.」
        near("memory free, MiB", before.memFree / 1048576.0, after.memFree / 1048576.0, nthAfter(out_.ptr, "Mem:", 3) / 1048576.0,
            most(32, 2 * apart(before.memFree / 1048576.0, after.memFree / 1048576.0)));
        // 「[Opus 5.5] On Mem:, after shared and buff/cache, available: MemAvailable, as free reads it.」
        near("memory available, MiB", before.memAvailable / 1048576.0, after.memAvailable / 1048576.0, nthAfter(out_.ptr, "Mem:", 6) / 1048576.0,
            most(32, 2 * apart(before.memAvailable / 1048576.0, after.memAvailable / 1048576.0)));
        near("swap in use, MiB", before.swapUsed / 1048576.0, after.swapUsed / 1048576.0, nthAfter(out_.ptr, "Swap:", 2) / 1048576.0,
            most(1, 2 * apart(before.swapUsed / 1048576.0, after.swapUsed / 1048576.0)));

        machine_read(&before);
        printed("LC_ALL=C vmstat -s", out_[]);
        machine_read(&after);
        between("pages swapped out", before.swapOuts, after.swapOuts, numberBefore(out_.ptr, " pages swapped out"));
        // "i see, but then we can add busy to it"
        // 「[Opus 5.5] vmstat -s: the ticks of each kind; working is all but idle and IO-wait.」
        {
            auto worked = numberBefore(out_.ptr, " non-nice user cpu ticks") + numberBefore(out_.ptr, " nice user cpu ticks")
                + numberBefore(out_.ptr, " system cpu ticks") + numberBefore(out_.ptr, " IRQ cpu ticks")
                + numberBefore(out_.ptr, " softirq cpu ticks") + numberBefore(out_.ptr, " stolen cpu ticks");
            auto idled = numberBefore(out_.ptr, " idle cpu ticks") + numberBefore(out_.ptr, " IO-wait cpu ticks");
            between("cpu ticks working", before.cpuBusy, after.cpuBusy, worked);
            between("cpu ticks idle", before.cpuIdle, after.cpuIdle, idled);
        }

        // 「[Fable 5.2] The net is counted by what moved between two readings, so what moved is」
        // 「[Fable 5.2] what is held against the interfaces' own counters: at least what they」
        // 「[Fable 5.2] moved inside the two readings, and at most what they moved around them.」
        {
            import core.sys.posix.unistd : usleep;
            double[4] sawIn = 0, sawOut = 0;
            auto interfaces = pairs(printed(NET, out_[]).ptr, sawIn[0], sawOut[0]);
            check(interfaces > 0, "the interfaces said their bytes", 1, 1, interfaces);
            machine_read(&before);
            pairs(printed(NET, out_[]).ptr, sawIn[1], sawOut[1]);
            usleep(1_000_000);
            pairs(printed(NET, out_[]).ptr, sawIn[2], sawOut[2]);
            check(machine_read(&after) == (Unread.pressure | unkept), "the net was read", 0, 0, 0);
            pairs(printed(NET, out_[]).ptr, sawIn[3], sawOut[3]);
            check(sawIn[2] - sawIn[1] <= after.netIn - before.netIn && after.netIn - before.netIn <= sawIn[3] - sawIn[0],
                "net bytes in, moved", sawIn[2] - sawIn[1], sawIn[3] - sawIn[0], cast(double)(after.netIn - before.netIn));
            check(sawOut[2] - sawOut[1] <= after.netOut - before.netOut && after.netOut - before.netOut <= sawOut[3] - sawOut[0],
                "net bytes out, moved", sawOut[2] - sawOut[1], sawOut[3] - sawOut[0], cast(double)(after.netOut - before.netOut));
        }

        double sectorsRead, sectorsWritten;
        machine_read(&before);
        auto disks = pairs(printed(DISKS, out_[]).ptr, sectorsRead, sectorsWritten);
        machine_read(&after);
        check(disks > 0, "the disks said their sectors", 1, 1, disks);
        between("disk bytes read", before.diskRead, after.diskRead, sectorsRead * 512);
        between("disk bytes written", before.diskWritten, after.diskWritten, sectorsWritten * 512);

        ulong freeBefore, freeAfter;
        check(machine_disk_free(home, &freeBefore) == 0, "the disk's free was read", 0, 0, 0);
        __gshared char[1200] df = 0;
        import core.stdc.stdio : snprintf;
        snprintf(df.ptr, df.length, "LC_ALL=C df -k '%s'", home);
        printed(df.ptr, out_[]);
        machine_disk_free(home, &freeAfter);
        // 「[Fable 5.2] df -k: the second line's fourth word is the kibibytes available.」
        double available = -1;
        {
            auto line = strstr(out_.ptr, "\n");
            if (line !is null) {
                char* rest = cast(char*) line + 1;
                while (*rest != 0 && *rest != ' ') rest++;
                foreach (_; 0 .. 3) available = strtod(rest, &rest);
            }
        }
        near("disk free, MiB", freeBefore / 1048576.0, freeAfter / 1048576.0, available / 1024.0, 16);
    }
}


// "make per-process memory observable on q"
// 「[Opus 5.5] The processes mycelia reads, held against ps at the same moment: this process's」
// 「[Opus 5.5] resident size near what ps says of it, and the largest mycelia reads near the」
// 「[Opus 5.5] largest ps says of the processes mycelia may read (on a Mac, this user's).」
void processesAgainstPs() {
    import core.sys.posix.unistd : getpid;
    import core.stdc.stdio : snprintf;
    __gshared Process[PROCESSES_READ] all = void;
    __gshared char[262144] out_ = void;
    int count;
    auto unread = cast(uint) machine_processes(all.ptr, cast(int) all.length, &count);
    check(count > 1, "processes were read", count, count, count);
    version (OSX) check(unread == Unread.swap, "every part but swap, which the Mac gives none of", unread, unread, Unread.swap);
    else check(unread == 0, "every part of a process was read", unread, unread, 0);
    auto self = getpid();
    double mine = -1, largest = 0;
    foreach (ref p; all[0 .. count]) {
        if (p.pid == self) mine = p.resident / 1048576.0;
        if (p.resident / 1048576.0 > largest) largest = p.resident / 1048576.0;
    }
    char[64] cmd = 0;
    snprintf(cmd.ptr, cmd.length, "ps -o rss= -p %d", cast(int) self);
    auto psMine = strtod(printed(cmd.ptr, out_[]).ptr, null) / 1024.0;
    near("this process, MiB", mine, mine, psMine, 8);
    version (OSX) auto text = printed("ps -o rss= -U $(id -u)", out_[]);
    else auto text = printed("ps -e -o rss=", out_[]);
    double psLargest = 0;
    char* at = text.ptr;
    while (*at) {
        char* end;
        auto v = strtod(at, &end) / 1024.0;
        if (end == at) break;
        if (v > psLargest) psLargest = v;
        at = end;
    }
    near("the largest process, MiB", largest, largest, psLargest, 32);
    version (linux) {
        bool unitSaid = false;
        foreach (ref p; all[0 .. count]) if (p.pid == self && p.unit[0] != 0) unitSaid = true;
        check(unitSaid, "this process's unit was said", 0, 0, 0);
    }
}

// "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
// 「[Opus 5.5] What worked, against what this process did: a second of it working one core is」
// 「[Opus 5.5] at least most of one core's share of the machine, and never more than all of it,」
// 「[Opus 5.5] said for it, and on Linux for its unit. Steal, where the kernel keeps it, is a part.」
// 「[Opus 5.5] Its beats come after weighed's, so they do not change what a reading there costs.」
void workedAgainstWork(const(char)[] h) {
    import core.sys.posix.unistd : getpid;
    import core.stdc.stdio : snprintf;
    __gshared char[8192] said = 0;
    auto cores = sysconf(_SC_NPROCESSORS_ONLN);
    auto share = 1.0 / cores;
    beat(h, 1_800_001_000);
    auto until = machine_seconds() + 1;
    ulong spun = 0;
    while (machine_seconds() < until) spun++;
    beat(h, 1_800_001_000 + PROCESSES_EVERY);
    auto n = workedNowInto(said[]);
    said[n < said.length ? n : said.length - 1] = 0;
    check(n > 4 && said[0 .. 4] == "200\n", "what worked is said", 0, 0, n);
    printf("%s", said.ptr);
    char[48] mine = 0;
    snprintf(mine.ptr, mine.length, "\nprocess %d cpu ", cast(int) getpid());
    auto part = numberAfter(said.ptr, mine.ptr);
    check(part >= 0.8 * share && part <= 1, "this process worked", 0.8 * share, 1, part);
    printf("     this process %.4f over a second of one of %ld cores working (%llu turns)\n", part, cast(long) cores, spun);
    auto m = machineNow();
    version (linux) {
        check(!(m.unread & Unread.steal) && m.steal >= 0 && m.steal <= 1, "steal is a part", 0, 1, m.steal);
        char[1024] text = 0;
        auto told = saidInto(m, text[]);
        check(strstr(text.ptr, "\nsteal ") !is null, "steal is said", 0, 0, told);
        __gshared char[4096] cgroup = 0;
        printed("cat /proc/self/cgroup", cgroup[]);
        auto v2 = strstr(cgroup.ptr, "0::/");
        if (v2 !is null && v2[4] != '\n') {
            char[160] unit = 0;
            size_t u = 0;
            foreach (c; "\nunit ") unit[u++] = c;
            for (auto q = v2 + 4; *q && *q != '\n' && u < unit.length - 6; q++) unit[u++] = *q;
            foreach (c; " cpu ") unit[u++] = c;
            auto unitPart = numberAfter(said.ptr, unit.ptr);
            check(unitPart >= 0.8 * share && unitPart <= 1, "this process's unit worked", 0.8 * share, 1, unitPart);
        }
    } else check(cast(bool)(m.unread & Unread.steal) && m.steal == NO_RATE, "a Mac keeps no steal", 0, 0, m.steal);
}

// "is it possible to having something that is just ike minimal, doesnt really affect the system in a negative way"
// 「[Fable 5.2] What a reading costs this process: its processor time, and the memory it holds」
// 「[Fable 5.2] after many. Said, and held to a ceiling.」
extern (C) int machine_weight(double* microseconds, double* mebibytes);

void weighed(const(char)[] home) {
    enum READINGS = 500;
    double usedBefore = 0, usedAfter = 0, heldBefore = 0, held = 0;
    check(machine_weight(&usedBefore, &heldBefore) == 0, "this process was weighed", 0, 0, 0);
    auto began = machine_seconds();
    foreach (i; 0 .. READINGS) beat(home, 1_800_000_000 + i);
    auto took = machine_seconds() - began;
    machine_weight(&usedAfter, &held);
    auto each = (usedAfter - usedBefore) / READINGS;
    printf("     a reading costs %.1f microseconds of processor, %.1f of the clock; the process holds %.2f MiB, %.2f more than before %d readings\n",
        each, took * 1e6 / READINGS, held, held - heldBefore, READINGS);
    check(each <= MICROSECONDS_A_READING, "processor a reading", each, each, MICROSECONDS_A_READING);
    check(held <= MEBIBYTES_HELD, "memory held", held, held, MEBIBYTES_HELD);
}

// 「[Fable 5.2] The ceilings. On l (M1, 8 GB) on 2026-12-03 a reading took the processor」
// 「[Fable 5.2] time and the process held the memory said in the pull request that added this.」
enum MICROSECONDS_A_READING = 1000.0;
enum MEBIBYTES_HELD = 16.0;

// 「[Fable 5.2] Whether this kernel keeps how long work waited: its file is there to read.」
bool waitedKept() {
    import core.sys.posix.unistd : access, R_OK;
    return access("/proc/pressure/cpu", R_OK) == 0;
}

// "something where the systems knows about itself and adaps and distributes load correctly"
// 「[Fable 5.2] As the socket answers `machine`: a line each, after busy; none where none was read.」
void waitingSaid() {
    char[1024] dest = 0;
    Machine m;
    m.at = 1_800_000_000;
    m.unread = Unread.waited;
    auto n = saidInto(m, dest[]);
    dest[n < dest.length ? n : dest.length - 1] = 0;
    check(strstr(dest.ptr, "waiting_") is null, "no waiting is said where none was read", 0, 0, 0);
    m.unread = 0;
    m.busy = 0.25;
    m.waitingCpu = 0.0625; m.waitingMemory = 0.5; m.waitingMemoryAll = 0.25; m.waitingDisk = 0.75; m.waitingDiskAll = 0.125;
    n = saidInto(m, dest[]);
    dest[n < dest.length ? n : dest.length - 1] = 0;
    check(strstr(dest.ptr, "busy 0.2500\nwaiting_cpu 0.0625\nwaiting_memory 0.5000\nwaiting_memory_all 0.2500\nwaiting_disk 0.7500\nwaiting_disk_all 0.1250\nmem_free ") !is null,
        "how long work waited is said", 0, 0, 0);
}

// 「[Fable 5.2] What logind says of this user's lock when busctl is asked here: 1 locked, 0 not,」
// 「[Fable 5.2] -1 when it said neither.」
version (linux) int lockSaid() {
    char[256] out_ = 0;
    printed("busctl --timeout=2 get-property org.freedesktop.login1 /org/freedesktop/login1/session/auto org.freedesktop.login1.Session LockedHint 2>/dev/null", out_[]);
    if (strncmp(out_.ptr, "b true", 6) == 0) return 1;
    if (strncmp(out_.ptr, "b false", 7) == 0) return 0;
    return -1;
}

// "2 isn’t based on anything when we upgrade the node"
// 「[Opus 5.5] As the socket answers `machine`: the memory available after the memory free, and」
// 「[Opus 5.5] nothing where the kernel gave none, as on a Mac.」
void availableSaid() {
    char[1024] dest = 0;
    Machine m;
    m.at = 1_800_000_000;
    m.unread = Unread.available;
    m.memFree = 105 << 20;
    m.memAvailable = 521 << 20;
    auto n = saidInto(m, dest[]);
    dest[n < dest.length ? n : dest.length - 1] = 0;
    check(strstr(dest.ptr, "mem_available") is null, "no memory available is said where none was read", 0, 0, 0);
    m.unread = 0;
    n = saidInto(m, dest[]);
    dest[n < dest.length ? n : dest.length - 1] = 0;
    check(strstr(dest.ptr, "mem_free 110100480\nmem_available 546308096\n") !is null, "the memory available is said after the memory free", 0, 0, 0);
}

extern (C) int main() {
    auto home = getenv("HOME");
    if (home is null) { printf("FAIL no HOME\n"); return 1; }
    against(home);
    waitingSaid();
    availableSaid();

    // 「[Fable 5.2] Two beats: the second holds the rates.」
    import core.sys.posix.unistd : usleep;
    auto h = home[0 .. strlen(home)];
    beat(h, 1_800_000_000);
    auto one = machineNow();
    check(one.at == 1_800_000_000 && one.netInRate == NO_RATE, "the first beat says no rate", 0, 0, one.netInRate);
    usleep(200_000);
    beat(h, 1_800_000_001);
    auto two = machineNow();
    {
        // 「[Fable 5.2] Every part on a Mac; on Linux every part but the pressure, which its kernel gives no level of.」
        // 「[Fable 5.2] and the seconds since a person's last input, which Linux keeps none of. Their」
        // 「[Fable 5.2] lock is read where logind says it, which it does not where no one is logged in」
        // 「[Fable 5.2] at a screen, as on CI's runners.」
        version (OSX) uint expected = Unread.waited | Unread.available | Unread.steal;
        else uint expected = Unread.pressure | Unread.idle | (lockSaid() < 0 ? Unread.away : 0) | (waitedKept() ? 0 : Unread.waited);
        // 「[Opus 5.5] A machine with no battery and no charger to name, as CI's runners, has none」
        // 「[Opus 5.5] to read: that is the machine's, not a part its kernel did not give.」
        auto parts = two.unread & ~(Unread.charger | Unread.battery);
        check(parts == expected, "the second beat read every part", expected, expected, parts);
        check(two.netInRate >= 0 && two.netOutRate >= 0 && two.diskReadRate >= 0 && two.diskWriteRate >= 0 && two.swapOutRate >= 0,
            "the second beat says each rate", 0, 0, two.netInRate);
        check(two.diskAt == 1_800_000_000 && two.diskFree > 0, "the disk's free is held from the first", 0, 0, two.diskFree / 1048576.0);
        printf("     load %.2f, memory free %.0f MiB, pressure %ld, swap %.0f MiB, swapping %.0f pages/s, disk free %.0f MiB, disk %.0f read %.0f written B/s, net %.0f in %.0f out B/s\n",
            two.load, two.memFree / 1048576.0, cast(long) two.memPressure, two.swapUsed / 1048576.0, two.swapOutRate,
            two.diskFree / 1048576.0, two.diskReadRate, two.diskWriteRate, two.netInRate, two.netOutRate);
    }
    // "i see, but then we can add busy to it"
    // 「[Opus 5.5] Busy follows work: a second of this process working one core at most is at」
    // 「[Opus 5.5] least most of one core's share of the machine, and never more than all of it.」
    {
        import core.stdc.time : time;
        auto cores = sysconf(_SC_NPROCESSORS_ONLN);
        beat(h, 1_800_000_002);
        auto until = machine_seconds() + 1;
        ulong spun = 0;
        while (machine_seconds() < until) spun++;
        beat(h, 1_800_000_003);
        auto worked = machineNow();
        auto share = 1.0 / cores;
        check(worked.busy >= 0.8 * share && worked.busy <= 1, "busy, one core working", 0.8 * share, 1, worked.busy);
        printf("     busy %.4f over a second of one of %ld cores working (%llu turns)\n", worked.busy, cast(long) cores, spun);

        // 「[Opus 5.5] What the socket answers `machine`: \"200\", then the busy said above, to four places.」
        char[1024] said = 0;
        auto n = saidInto(worked, said[]);
        check(n > 4 && said[0 .. 4] == "200\n", "the machine is said", 0, 0, n);
        check(strstr(said.ptr, "\nbusy ") !is null && apart(numberAfter(said.ptr, "\nbusy "), worked.busy) < 0.0001,
            "busy is said", worked.busy, worked.busy, numberAfter(said.ptr, "\nbusy "));
        Machine never;
        n = saidInto(never, said[]);
        check(n > 2 && said[0 .. 2] == "0\n", "nothing is said before a reading", 0, 0, n);
    }
    // "Why wouldn't we be able to use L ? When I am not using it myself."
    // 「[Opus 5.5] On a Mac: the seconds since the last input, against ioreg, which asks the same」
    // 「[Opus 5.5] HID system another way; and the screen, which a running test is not locked behind.」
    version (OSX) {
        __gshared char[65536] hid = void;
        beat(h, 1_800_000_004);
        auto before = machineNow();
        printed("/usr/sbin/ioreg -c IOHIDSystem -d 4 -r -k HIDIdleTime", hid[]);
        beat(h, 1_800_000_005);
        auto after = machineNow();
        auto said = numberAfter(hid.ptr, "\"HIDIdleTime\" = ") / 1e9;
        check(!(after.unread & Unread.away), "whether the person is there was read", 0, 0, after.unread);
        near("seconds since the last input", before.idle, after.idle, said, 1);
        check(!after.locked, "the screen is not locked", 0, 0, after.locked);
        char[1024] text = 0;
        auto n = saidInto(after, text[]);
        check(strstr(text.ptr, "\nidle ") !is null && strstr(text.ptr, "\nlocked 0\n") !is null, "idle and locked are said", 0, 0, n);
    }
    // "That is a limitation that is blocking for K, R, Q, T"
    // 「[Fable 5.2] On Linux: the lock, against what logind says when busctl is asked the same here;」
    // 「[Fable 5.2] and then with a busctl of the test's own first on PATH, that says each thing」
    // 「[Fable 5.2] logind can: locked, not locked, and nothing.」
    version (linux) {
        import core.stdc.stdio : fopen, fputs, fclose, snprintf;
        import core.sys.posix.stdlib : setenv, mkdtemp;
        import core.sys.posix.sys.stat : chmod;
        beat(h, 1_800_000_004);
        auto real_ = machineNow();
        auto system = lockSaid();
        check((system < 0) == ((real_.unread & Unread.away) != 0), "the lock is read where logind says it", system, system, real_.unread & Unread.away);
        if (system >= 0) check(real_.locked == (system == 1), "the lock, as logind says it", system, system, real_.locked);
        check((real_.unread & Unread.idle) != 0, "no seconds since the last input are said", 0, 0, real_.unread & Unread.idle);

        char[64] dir = "/tmp/mycelia-lock-XXXXXX\0";
        char[2048] path = 0;
        char[128] tool = 0;
        auto was = getenv("PATH");
        if (mkdtemp(dir.ptr) is null) { printf("FAIL no folder for a busctl of the test's own\n"); return 1; }
        snprintf(tool.ptr, tool.length, "%s/busctl", dir.ptr);
        snprintf(path.ptr, path.length, "%s:%s", dir.ptr, was is null ? "".ptr : was);
        Machine saysThat(const(char)* script, long at) {
            auto f = fopen(tool.ptr, "w");
            fputs(script, f);
            fclose(f);
            chmod(tool.ptr, 0x1ed);
            setenv("PATH", path.ptr, 1);
            beat(h, at);
            if (was !is null) setenv("PATH", was, 1);
            return machineNow();
        }
        char[1024] text = 0;
        auto yes = saysThat("#!/bin/sh\necho 'b true'\n", 1_800_000_010);
        check(!(yes.unread & Unread.away) && yes.locked, "logind says locked: locked", 1, 1, yes.locked);
        auto n = saidInto(yes, text[]);
        text[n < text.length ? n : text.length - 1] = 0;
        check(strstr(text.ptr, "\nlocked 1\n") !is null && strstr(text.ptr, "\nidle ") is null, "locked is said, and no idle", 0, 0, n);
        auto no = saysThat("#!/bin/sh\necho 'b false'\n", 1_800_000_011);
        check(!(no.unread & Unread.away) && !no.locked, "logind says not locked: not locked", 0, 0, no.locked);
        auto none = saysThat("#!/bin/sh\necho 'Failed to get property LockedHint' >&2\nexit 1\n", 1_800_000_012);
        check((none.unread & Unread.away) != 0, "logind says nothing: the lock is unread", 0, 0, none.unread & Unread.away);
        n = saidInto(none, text[]);
        text[n < text.length ? n : text.length - 1] = 0;
        check(strstr(text.ptr, "\nlocked ") is null, "an unread lock is not said", 0, 0, n);
    }
    // "well, it depends, if there's no network connectivity it would not be usefull"
    // 「[Opus 5.5] A way out or none, against the routing table as the system's own tool reads」
    // 「[Opus 5.5] it: a default route `route` finds on a Mac, one `ip` lists first on a line on Linux.」
    {
        __gshared char[16384] routes = 0;
        beat(h, 1_800_000_006);
        auto c = machineNow();
        check(!(c.unread & Unread.connected), "whether there is a way out was read", 0, 0, c.unread);
        version (OSX) {
            printed("/sbin/route -n get default 2>&1; /sbin/route -n get -inet6 default 2>&1", routes[]);
            bool way = strstr(routes.ptr, "interface: ") !is null;
        } else {
            printed("/sbin/ip route show default 2>&1; /sbin/ip -6 route show default 2>&1", routes[]);
            bool way = strncmp(routes.ptr, "default", 7) == 0 || strstr(routes.ptr, "\ndefault") !is null;
        }
        check(c.connected == way, "a way out, as the routing table says", way, way, c.connected);
        char[1024] out_ = 0;
        auto told = saidInto(c, out_[]);
        check(strstr(out_.ptr, c.connected ? "\nconnected 1\n".ptr : "\nconnected 0\n".ptr) !is null, "connected is said", 0, 0, told);
    }
    // "make Mycelia Battery and Charger aware."
    // 「[Opus 5.5] The charger and the battery, against what the system's own tool says: pmset on」
    // 「[Opus 5.5] a Mac; on Linux, that what was read is said.」
    {
        beat(h, 1_800_000_007);
        auto c = machineNow();
        char[1024] out_ = 0;
        auto told = saidInto(c, out_[]);
        version (OSX) {
            __gshared char[4096] batt = 0;
            printed("/usr/bin/pmset -g batt 2>&1", batt[]);
            if (strstr(batt.ptr, "Now drawing from") !is null) {
                check(!(c.unread & Unread.charger), "whether the charger is in was read", 0, 0, c.unread);
                bool onAC = strstr(batt.ptr, "'AC Power'") !is null;
                check(c.charger == onAC, "the charger, as pmset says", onAC, onAC, c.charger);
            }
            auto pct = strstr(batt.ptr, "%;");
            if (pct !is null) {
                auto at = pct;
                while (at > batt.ptr && at[-1] >= '0' && at[-1] <= '9') at--;
                long percent = 0;
                for (auto q = at; q < pct; q++) percent = percent * 10 + (*q - '0');
                check(c.battery >= percent - 1 && c.battery <= percent + 1, "the battery, as pmset says", percent - 1, percent + 1, c.battery);
            } else check(cast(bool)(c.unread & Unread.battery), "no battery is said none", 0, 0, c.battery);
        }
        if (!(c.unread & Unread.charger))
            check(strstr(out_.ptr, c.charger ? "\ncharger 1\n".ptr : "\ncharger 0\n".ptr) !is null, "the charger is said", 0, 0, told);
        if (!(c.unread & Unread.battery))
            check(strstr(out_.ptr, "\nbattery ".ptr) !is null, "the battery is said", 0, 0, told);
    }
    processesAgainstPs();
    weighed(h);
    workedAgainstWork(h);
    printf("machine: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
