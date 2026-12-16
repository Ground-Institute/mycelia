// "the linux reading is actually important"
// "maybe that should just be the thing that owns this actually,"
//
// 「[Fable 5.2] What Linux's kernel says of the machine, read from the kernel's own files」
// 「[Fable 5.2] under /proc and /sys: no other program is started. The same struct and the」
// 「[Fable 5.2] same meanings as the Mac's (machine_mac.c), so k and q say what l says.」
// 「[Fable 5.2] One part has no like here: the Mac's kernel gives its own level of how tight」
// 「[Fable 5.2] memory is, and Linux gives none, so that part is said unread, not made up.」

#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <net/if.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

// 「[Fable 5.2] The same fields in the same order as machine.d's MachineRead, each 64 bits.」
struct machine_read {
    double load;
    unsigned long long mem_free;
    long long mem_pressure;
    unsigned long long swap_used;
    unsigned long long swap_outs;
    unsigned long long disk_read;
    unsigned long long disk_written;
    unsigned long long net_in;
    unsigned long long net_out;
    unsigned long long cpu_busy;
    unsigned long long cpu_idle;
    unsigned long long waited_cpu;
    unsigned long long waited_memory;
    unsigned long long waited_memory_all;
    unsigned long long waited_disk;
    unsigned long long waited_disk_all;
    unsigned long long mem_available;
    unsigned long long cpu_stolen;
};

// 「[Fable 5.2] Which part the kernel did not give, a bit each, as machine.d names them.」
enum { NO_LOAD = 1, NO_MEMORY = 2, NO_PRESSURE = 4, NO_SWAP = 8, NO_DISK_RATE = 16, NO_NET = 32, NO_CPU = 128, NO_WAITED = 4096, NO_AVAILABLE = 8192, NO_STEAL = 16384 };

// 「[Fable 5.2] A file of the kernel's, whole, zero-terminated. Its length; -1 when it did not」
// 「[Fable 5.2] open, did not read, or is longer than `into`: a part of it is no reading.」
static long whole(const char *path, char *into, size_t room) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    size_t n = 0;
    while (n + 1 < room) {
        ssize_t got = read(fd, into + n, room - 1 - n);
        if (got < 0) { close(fd); return -1; }
        if (got == 0) break;
        n += (size_t) got;
    }
    close(fd);
    if (n + 1 >= room) return -1;
    into[n] = 0;
    return (long) n;
}

// 「[Fable 5.2] The number on the line that starts with `name`. 0, or -1 when no line does.」
static int named(const char *text, const char *name, unsigned long long *value) {
    size_t len = strlen(name);
    for (const char *line = text; line != NULL && *line != 0; line = strchr(line, '\n'), line = line ? line + 1 : NULL) {
        if (strncmp(line, name, len) != 0) continue;
        char *end;
        *value = strtoull(line + len, &end, 10);
        return end == line + len ? -1 : 0;
    }
    return -1;
}

// 「[Fable 5.2] The bytes every disk read and wrote since boot: /sys/block/<disk>/stat, whose」
// 「[Fable 5.2] third and seventh numbers are sectors of 512 bytes read and written. A disk is」
// 「[Fable 5.2] what stands on a device; a loop, a ram disk or a mapping over other disks does」
// 「[Fable 5.2] not, and would count the same bytes again.」
static int disks(unsigned long long *read_, unsigned long long *written) {
    DIR *blocks = opendir("/sys/block");
    if (blocks == NULL) return -1;
    int found = 0;
    struct dirent *one;
    while ((one = readdir(blocks)) != NULL) {
        if (one->d_name[0] == '.') continue;
        char path[384];
        snprintf(path, sizeof path, "/sys/block/%s/device", one->d_name);
        if (access(path, F_OK) != 0) continue;
        snprintf(path, sizeof path, "/sys/block/%s/stat", one->d_name);
        char text[512];
        if (whole(path, text, sizeof text) < 0) continue;
        unsigned long long n[7];
        char *at = text;
        int got = 0;
        while (got < 7) {
            char *end;
            n[got] = strtoull(at, &end, 10);
            if (end == at) break;
            at = end;
            got++;
        }
        if (got < 7) continue;
        *read_ += n[2] * 512;
        *written += n[6] * 512;
        found++;
    }
    closedir(blocks);
    return found > 0 ? 0 : -1;
}

// 「[Fable 5.2] Whether the kernel flags an interface as the loopback (IFF_LOOPBACK, 0x8).」
static int loopback(const char *name) {
    char path[384], text[32];
    snprintf(path, sizeof path, "/sys/class/net/%s/flags", name);
    if (whole(path, text, sizeof text) < 0) return 0;
    return (strtoul(text, NULL, 16) & 0x8) != 0;
}

// 「[Fable 5.2] The bytes in and out of every interface but the loopback, counted from this」
// 「[Fable 5.2] process's first reading: /proc/net/dev, where after an interface's name the」
// 「[Fable 5.2] first number is bytes received and the ninth bytes sent, each in 64 bits.」
// 「[Fable 5.2] Interfaces come and go here (a VPN, a container's), so their counters are not」
// 「[Fable 5.2] summed: each is counted by what it moved since the reading before, under the」
// 「[Fable 5.2] number the kernel gave it, which a new interface does not get again. One that」
// 「[Fable 5.2] went takes nothing away, and one that came brings none of what it counted」
// 「[Fable 5.2] before it was seen. One that stands lower than it did started over: that」
// 「[Fable 5.2] reading says no net, and the counting goes on from where it stands now.」
enum { INTERFACES = 4096 };
static unsigned long long was_in[INTERFACES], was_out[INTERFACES];
static unsigned char was_seen[INTERFACES];
static unsigned long long counted_in, counted_out;

static int interfaces(unsigned long long *in, unsigned long long *out) {
    static char text[65536];
    if (whole("/proc/net/dev", text, sizeof text) < 0) return -1;
    int found = 0, known = 0;
    for (char *line = text; line != NULL && *line != 0;) {
        char *next = strchr(line, '\n');
        char *colon = strchr(line, ':');
        if (colon != NULL && (next == NULL || colon < next)) {
            char *name = line;
            while (*name == ' ') name++;
            char held[64];
            size_t len = (size_t) (colon - name);
            if (len > 0 && len < sizeof held) {
                memcpy(held, name, len);
                held[len] = 0;
                unsigned long long n[9];
                char *at = colon + 1;
                int got = 0;
                while (got < 9) {
                    char *end;
                    n[got] = strtoull(at, &end, 10);
                    if (end == at) break;
                    at = end;
                    got++;
                }
                if (got == 9 && !loopback(held)) {
                    unsigned int index = if_nametoindex(held);
                    // 「[Fable 5.2] No number: it went between the kernel's file and this ask.」
                    if (index >= INTERFACES) known = -1;
                    else if (index != 0) {
                        if (was_seen[index]) {
                            if (n[0] < was_in[index] || n[8] < was_out[index]) known = -1;
                            else {
                                counted_in += n[0] - was_in[index];
                                counted_out += n[8] - was_out[index];
                            }
                        }
                        was_seen[index] = 1;
                        was_in[index] = n[0];
                        was_out[index] = n[8];
                        found++;
                    }
                }
            }
        }
        line = next ? next + 1 : NULL;
    }
    *in = counted_in;
    *out = counted_out;
    return found > 0 ? known : -1;
}

// "i see, but then we can add busy to it"
// 「[Opus 5.5] The ticks every core spent working and idle since boot: /proc/stat's line `cpu`,」
// 「[Opus 5.5] whose numbers are user, nice, system, idle, iowait, irq, softirq and steal, then」
// 「[Opus 5.5] guest and guest_nice, which the kernel already counts in user and nice. Idle and」
// 「[Opus 5.5] iowait are not working; the other six are.」
// "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
// 「[Opus 5.5] Steal is the ticks the hypervisor gave the machine's cores to no one of the」
// 「[Opus 5.5] machine: on q on 2026-12-14 at 11:13, out of its CPU credits, 56.3% of them.」
static int cpu(unsigned long long *busy, unsigned long long *idle, unsigned long long *stolen) {
    static char text[65536];
    if (whole("/proc/stat", text, sizeof text) < 0 || strncmp(text, "cpu ", 4) != 0) return -1;
    char *at = text + 4;
    unsigned long long n[8];
    for (int i = 0; i < 8; i++) {
        char *end;
        n[i] = strtoull(at, &end, 10);
        if (end == at) return -1;
        at = end;
    }
    *busy = n[0] + n[1] + n[2] + n[5] + n[6] + n[7];
    *idle = n[3] + n[4];
    *stolen = n[7];
    return 0;
}

// "something where the systems knows about itself and adaps and distributes load correctly"
// 「[Fable 5.2] The microseconds since boot in which work waited: /proc/pressure/<what>, whose」
// 「[Fable 5.2] line `some` counts the time some task that had work stood still for <what>, and」
// 「[Fable 5.2] whose line `full` the time every such task did at once, each as `total=`. The」
// 「[Fable 5.2] kernel counts a task waiting for a core, one waiting on memory to be freed or」
// 「[Fable 5.2] brought back, and one waiting on a disk. 0, or -1 for a kernel that keeps none.」
static int waited(const char *path, unsigned long long *some, unsigned long long *all) {
    char text[512];
    if (whole(path, text, sizeof text) < 0) return -1;
    int found = 0;
    for (char *line = text; line != NULL && *line != 0;) {
        char *next = strchr(line, '\n');
        if (next != NULL) *next = 0;
        unsigned long long *into = strncmp(line, "some ", 5) == 0 ? some : strncmp(line, "full ", 5) == 0 ? all : NULL;
        char *total = strstr(line, " total=");
        if (into != NULL && total != NULL) {
            char *end;
            unsigned long long n = strtoull(total + 7, &end, 10);
            if (end != total + 7) {
                *into = n;
                if (into == some) found = 1;
            }
        }
        line = next ? next + 1 : NULL;
    }
    return found ? 0 : -1;
}

// 「[Fable 5.2] One reading. What comes back names each part the kernel did not give; that part」
// 「[Fable 5.2] of `into` is then 0 and is not a reading.」
int machine_read(struct machine_read *into) {
    int unread = NO_PRESSURE;
    *into = (struct machine_read) { 0 };

    double loads[3];
    if (getloadavg(loads, 3) >= 1) into->load = loads[0];
    else unread |= NO_LOAD;

    static char text[32768];
    unsigned long long free_kib = 0, available_kib = 0, swap_kib = 0, swap_free_kib = 0;
    if (whole("/proc/meminfo", text, sizeof text) >= 0) {
        if (named(text, "MemFree:", &free_kib) == 0) into->mem_free = free_kib * 1024;
        else unread |= NO_MEMORY;
        // 「[Opus 5.5] What the kernel can give without swapping: free, and the cache it can take back.」
        // 「[Opus 5.5] On q on 2026-12-13 04:30, MemFree said 105 MB and MemAvailable 521 MB.」
        if (named(text, "MemAvailable:", &available_kib) == 0) into->mem_available = available_kib * 1024;
        else unread |= NO_AVAILABLE;
        if (named(text, "SwapTotal:", &swap_kib) == 0 && named(text, "SwapFree:", &swap_free_kib) == 0 && swap_kib >= swap_free_kib)
            into->swap_used = (swap_kib - swap_free_kib) * 1024;
        else unread |= NO_SWAP;
    } else unread |= NO_MEMORY | NO_SWAP | NO_AVAILABLE;

    // 「[Fable 5.2] Pages swapped out since boot. They are read with the memory on the Mac, so」
    // 「[Fable 5.2] without them the memory is said unread here too.」
    if (whole("/proc/vmstat", text, sizeof text) < 0 || named(text, "pswpout ", &into->swap_outs) != 0) {
        into->swap_outs = 0;
        into->mem_free = 0;
        unread |= NO_MEMORY;
    }

    if (disks(&into->disk_read, &into->disk_written) != 0) unread |= NO_DISK_RATE;
    if (interfaces(&into->net_in, &into->net_out) != 0) unread |= NO_NET;
    if (cpu(&into->cpu_busy, &into->cpu_idle, &into->cpu_stolen) != 0) unread |= NO_CPU | NO_STEAL;

    // 「[Fable 5.2] Every task waiting for a core at once is no task running, which the kernel」
    // 「[Fable 5.2] counts for a group of tasks and not for the machine: that line is not kept.」
    unsigned long long none = 0;
    if (waited("/proc/pressure/cpu", &into->waited_cpu, &none) != 0
        || waited("/proc/pressure/memory", &into->waited_memory, &into->waited_memory_all) != 0
        || waited("/proc/pressure/io", &into->waited_disk, &into->waited_disk_all) != 0) {
        into->waited_cpu = into->waited_memory = into->waited_memory_all = into->waited_disk = into->waited_disk_all = 0;
        unread |= NO_WAITED;
    }
    return unread;
}

// 「[Fable 5.2] The bytes free to this user on the volume that holds path. 0, or -1 when the」
// 「[Fable 5.2] kernel did not say.」
int machine_disk_free(const char *path, unsigned long long *free_bytes) {
    struct statvfs fs;
    if (statvfs(path, &fs) != 0) return -1;
    *free_bytes = (unsigned long long) fs.f_bavail * fs.f_frsize;
    return 0;
}

// 「[Fable 5.2] Seconds on a clock that only goes forward, for what happened between two readings.」
double machine_seconds(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return 0;
    return (double) t.tv_sec + (double) t.tv_nsec / 1e9;
}

// "Why wouldn't we be able to use L ? When I am not using it myself."
// "That is a limitation that is blocking for K, R, Q, T"
// 「[Fable 5.2] Whether the person's screen is locked, as logind says it of this user's display」
// 「[Fable 5.2] session: its LockedHint, which what locks the screen sets (k's k-idle-lock). logind」
// 「[Fable 5.2] says it over D-Bus alone, so busctl is started for it, once a reading, and waited」
// 「[Fable 5.2] for 2 seconds at most. On k on 2026-12-12 it answered "b false" in 0.17 s, the」
// 「[Fable 5.2] screen unlocked. Linux keeps no seconds since a person's last input: idle is -1,」
// 「[Fable 5.2] not said. 0, or -1 when logind did not say: no busctl, no logind, or no display」
// 「[Fable 5.2] session of this user, as on a machine with no screen.」
int machine_away(long long *idle_seconds, int *locked) {
    *idle_seconds = -1;
    int said[2];
    if (pipe(said) != 0) return -1;
    posix_spawn_file_actions_t to;
    if (posix_spawn_file_actions_init(&to) != 0) {
        close(said[0]);
        close(said[1]);
        return -1;
    }
    posix_spawn_file_actions_adddup2(&to, said[1], 1);
    posix_spawn_file_actions_addopen(&to, 2, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addclose(&to, said[0]);
    posix_spawn_file_actions_addclose(&to, said[1]);
    char *const asked[] = {
        "busctl", "--timeout=2", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
        "org.freedesktop.login1.Session", "LockedHint", NULL,
    };
    pid_t child;
    int started = posix_spawnp(&child, "busctl", &to, NULL, asked, environ);
    posix_spawn_file_actions_destroy(&to);
    close(said[1]);
    if (started != 0) {
        close(said[0]);
        return -1;
    }
    char text[64];
    size_t held = 0;
    for (;;) {
        ssize_t n = read(said[0], text + held, sizeof text - 1 - held);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        held += (size_t) n;
        if (held == sizeof text - 1) break;
    }
    close(said[0]);
    text[held] = 0;
    int status = 0;
    while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
    if (strncmp(text, "b true", 6) == 0) *locked = 1;
    else if (strncmp(text, "b false", 7) == 0) *locked = 0;
    else return -1;
    return 0;
}

// "well, it depends, if there's no network connectivity it would not be usefull"
// 「[Opus 5.5] Whether the machine has a way out: a default route the kernel holds and uses,」
// 「[Opus 5.5] IPv4's (/proc/net/route) or IPv6's (/proc/net/ipv6_route), as `ip route show」
// 「[Opus 5.5] default` would find one. 0, or -1 when the kernel did not say.」
enum { ROUTE_UP = 0x1, ROUTE_REJECT = 0x200 };

int machine_connected(int *connected) {
    int found = 0, read = 0;
    char line[512];
    FILE *f = fopen("/proc/net/route", "r");
    if (f != NULL) {
        read++;
        while (fgets(line, sizeof line, f) != NULL) {
            char iface[64], dest[16], gateway[16];
            unsigned int flags;
            if (sscanf(line, "%63s %15s %15s %x", iface, dest, gateway, &flags) == 4
                && strcmp(dest, "00000000") == 0 && (flags & ROUTE_UP) && !(flags & ROUTE_REJECT))
                found = 1;
        }
        fclose(f);
    }
    f = fopen("/proc/net/ipv6_route", "r");
    if (f != NULL) {
        read++;
        while (fgets(line, sizeof line, f) != NULL) {
            char dest[40], prefix[4];
            unsigned int flags;
            if (sscanf(line, "%39s %3s %*s %*s %*s %*s %*s %*s %x", dest, prefix, &flags) == 3
                && strcmp(dest, "00000000000000000000000000000000") == 0 && strcmp(prefix, "00") == 0
                && (flags & ROUTE_UP) && !(flags & ROUTE_REJECT))
                found = 1;
        }
        fclose(f);
    }
    if (read == 0) return -1;
    *connected = found;
    return 0;
}

// "make Mycelia Battery and Charger aware."
// 「[Opus 5.5] What /sys/class/power_supply says: on the charger while a Mains or USB supply is」
// 「[Opus 5.5] online, or no battery says Discharging; a Battery's capacity, in percent, -1 when」
// 「[Opus 5.5] there is none. A machine that names no supply at all is unread.」
static int supply_line(const char *name, const char *file, char *into, size_t cap) {
    char path[512];
    snprintf(path, sizeof path, "/sys/class/power_supply/%s/%s", name, file);
    FILE *f = fopen(path, "r");
    if (f == NULL) return -1;
    if (fgets(into, (int) cap, f) == NULL) { fclose(f); return -1; }
    fclose(f);
    into[strcspn(into, "\n")] = 0;
    return 0;
}

int machine_power(int *charger, int *battery) {
    DIR *d = opendir("/sys/class/power_supply");
    if (d == NULL) return -1;
    int supplies = 0, mains = 0, online = 0, discharging = 0;
    *battery = -1;
    struct dirent *e;
    char type[64], value[64];
    while ((e = readdir(d)) != NULL) {
        if (e->d_name[0] == '.') continue;
        if (supply_line(e->d_name, "type", type, sizeof type) != 0) continue;
        supplies++;
        if (strcmp(type, "Mains") == 0 || strcmp(type, "USB") == 0) {
            mains++;
            if (supply_line(e->d_name, "online", value, sizeof value) == 0 && strcmp(value, "1") == 0) online = 1;
        } else if (strcmp(type, "Battery") == 0) {
            if (*battery < 0 && supply_line(e->d_name, "capacity", value, sizeof value) == 0) *battery = atoi(value);
            if (supply_line(e->d_name, "status", value, sizeof value) == 0 && strcmp(value, "Discharging") == 0) discharging = 1;
        }
    }
    closedir(d);
    if (supplies == 0) return -1;
    *charger = mains > 0 ? online : !discharging;
    return 0;
}

// "make per-process memory observable on q"
// 「[Opus 5.5] Every process in /proc: VmRSS and VmSwap of its status, the unit of its cgroup」
// 「[Opus 5.5] (the line `0::`, cgroup v2), and its command line, NULs as spaces. A process with」
// 「[Opus 5.5] no VmRSS holds no memory of its own (a kernel thread) and is not said; one that」
// 「[Opus 5.5] went between the listing and its reading is not said. The same struct as」
// 「[Opus 5.5] machine.d's Process.」
// 「[Opus 5.5] Its cpu is the microseconds it and its threads worked since it started, user」
// 「[Opus 5.5] and system (utime and stime of /proc/<pid>/stat), and started is when it」
// 「[Opus 5.5] started, in ticks since boot (starttime): a pid used again starts later.」
// 「[Opus 5.5] NO_PROCESS_CPU where that file did not read.」
struct machine_process {
    long long pid;
    unsigned long long resident;
    unsigned long long swapped;
    char unit[96];
    char name[128];
    unsigned long long cpu;
    unsigned long long started;
};

#define NO_PROCESS_CPU (~0ULL)

// 「[Opus 5.5] The cpu and start of /proc/<pid>/stat. Its second field is the name in」
// 「[Opus 5.5] parentheses, which can hold spaces and parentheses itself, so the fields are」
// 「[Opus 5.5] counted from the last ')': state is the 3rd, utime the 14th, stime the 15th,」
// 「[Opus 5.5] starttime the 22nd.」
static int process_cpu(long long pid, unsigned long long *usec, unsigned long long *started) {
    static char text[4096];
    char path[64];
    snprintf(path, sizeof path, "/proc/%lld/stat", pid);
    if (whole(path, text, sizeof text) < 0) return -1;
    char *at = strrchr(text, ')');
    if (at == NULL) return -1;
    at++;
    unsigned long long field[23] = { 0 };
    for (int i = 3; i <= 22; i++) {
        while (*at == ' ') at++;
        if (i == 3) {
            if (*at == 0) return -1;
            at++;
            continue;
        }
        char *end;
        field[i] = strtoull(at, &end, 10);
        if (end == at) return -1;
        at = end;
    }
    long hz = sysconf(_SC_CLK_TCK);
    if (hz <= 0) return -1;
    *usec = (field[14] + field[15]) * (1000000ULL / (unsigned long long) hz);
    *started = field[22];
    return 0;
}

int machine_processes(struct machine_process *into, int room, int *count) {
    *count = 0;
    DIR *proc = opendir("/proc");
    if (proc == NULL) return NO_MEMORY | NO_SWAP;
    static char text[8192];
    char path[64];
    struct dirent *e;
    while ((e = readdir(proc)) != NULL && *count < room) {
        char *end;
        long long pid = strtoll(e->d_name, &end, 10);
        if (*end != 0 || pid <= 0) continue;
        snprintf(path, sizeof path, "/proc/%lld/status", pid);
        if (whole(path, text, sizeof text) < 0) continue;
        unsigned long long rss_kib, swap_kib = 0;
        if (named(text, "VmRSS:", &rss_kib) != 0) continue;
        named(text, "VmSwap:", &swap_kib);
        struct machine_process *p = &into[*count];
        memset(p, 0, sizeof *p);
        p->pid = pid;
        p->resident = rss_kib * 1024;
        p->swapped = swap_kib * 1024;
        snprintf(path, sizeof path, "/proc/%lld/cgroup", pid);
        if (whole(path, text, sizeof text) >= 0) {
            char *v2 = strstr(text, "0::/");
            if (v2 != NULL) {
                v2 += 4;
                size_t n = strcspn(v2, "\n");
                if (n >= sizeof p->unit) n = sizeof p->unit - 1;
                memcpy(p->unit, v2, n);
            }
        }
        snprintf(path, sizeof path, "/proc/%lld/cmdline", pid);
        long n = -1;
        int fd = open(path, O_RDONLY | O_CLOEXEC);
        if (fd >= 0) {
            n = read(fd, text, sizeof p->name);
            close(fd);
        }
        if (n > 0) {
            if ((size_t) n >= sizeof p->name) n = sizeof p->name - 1;
            for (long i = 0; i < n; i++) p->name[i] = text[i] == 0 ? ' ' : text[i];
            while (n > 0 && p->name[n - 1] == ' ') p->name[--n] = 0;
        }
        if (process_cpu(pid, &p->cpu, &p->started) != 0) p->cpu = NO_PROCESS_CPU;
        (*count)++;
    }
    closedir(proc);
    return 0;
}

// 「[Opus 5.5] The microseconds every process of a unit worked since the unit's cgroup began,」
// 「[Opus 5.5] the ones that ended included: usage_usec of /sys/fs/cgroup/<unit>/cpu.stat,」
// 「[Opus 5.5] which cgroup v2 keeps with or without its cpu controller. On q the agents'」
// 「[Opus 5.5] sessions all run in qntx-herdr-core.service's. 0, or -1 when it did not read.」
int machine_unit_cpu(const char *unit, unsigned long long *usec) {
    char path[160], text[1024];
    if (snprintf(path, sizeof path, "/sys/fs/cgroup/%s/cpu.stat", unit) >= (int) sizeof path) return -1;
    if (whole(path, text, sizeof text) < 0) return -1;
    return named(text, "usage_usec ", usec);
}

// "a simple signal could be that the screen is unlocked"
// 「[Opus 5.5] Whether this user's session is the one seat0 shows: logind keeps the seat's」
// 「[Opus 5.5] active user in /run/systemd/seats/seat0 as ACTIVE_UID, the file libsystemd's」
// 「[Opus 5.5] sd_seat_get_active reads. logind's lock hint is said only over D-Bus, and is」
// 「[Opus 5.5] not read here. 1 shown, 0 not, -1 when logind did not say.」
int machine_unlocked(void) {
    char text[4096];
    if (whole("/run/systemd/seats/seat0", text, sizeof text) < 0) return -1;
    unsigned long long uid;
    if (named(text, "ACTIVE_UID=", &uid) != 0) return 0;
    return uid == (unsigned long long) getuid() ? 1 : 0;
}
