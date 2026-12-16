// "maybe that should just be the thing that owns this actually,"
// "Net also means throughput"
//
// 「[Fable 5.2] What the Mac's kernel says of the machine, asked of the kernel itself: no」
// 「[Fable 5.2] other program is started. In C, as touch.c is, so every struct the kernel」
// 「[Fable 5.2] fills is the one its own header declares (machine.d holds what is read).」

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>
#include <IOKit/storage/IOBlockStorageDriver.h>
#include <mach/mach.h>
#include <net/if.h>
#include <net/route.h>
#include <netinet/in.h>
#include <stdlib.h>
#include <sys/mount.h>
#include <sys/sysctl.h>
#include <time.h>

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

// 「[Fable 5.2] The bytes every disk read and wrote since boot (IOBlockStorageDriver's Statistics).」
static int disks(unsigned long long *read, unsigned long long *written) {
    io_iterator_t drives;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOBlockStorageDriverClass), &drives) != KERN_SUCCESS)
        return -1;
    int found = 0;
    io_registry_entry_t drive;
    while ((drive = IOIteratorNext(drives)) != 0) {
        CFDictionaryRef stats = IORegistryEntryCreateCFProperty(drive, CFSTR(kIOBlockStorageDriverStatisticsKey), kCFAllocatorDefault, 0);
        if (stats != NULL) {
            long long r = 0, w = 0;
            CFNumberRef n = CFDictionaryGetValue(stats, CFSTR(kIOBlockStorageDriverStatisticsBytesReadKey));
            CFNumberRef m = CFDictionaryGetValue(stats, CFSTR(kIOBlockStorageDriverStatisticsBytesWrittenKey));
            if (n != NULL && m != NULL && CFNumberGetValue(n, kCFNumberSInt64Type, &r) && CFNumberGetValue(m, kCFNumberSInt64Type, &w)) {
                *read += (unsigned long long) r;
                *written += (unsigned long long) w;
                found++;
            }
            CFRelease(stats);
        }
        IOObjectRelease(drive);
    }
    IOObjectRelease(drives);
    return found > 0 ? 0 : -1;
}

// 「[Fable 5.2] The bytes in and out of every interface but the loopback, counted from this」
// 「[Fable 5.2] process's first reading. The kernel gives a process each interface's counters」
// 「[Fable 5.2] in 32 bits, to the kibibyte: on l on 2026-12-03 en0 read 3,092,655,104 here where」
// 「[Fable 5.2] netstat said 88,992,001,904. So each interface is counted by what its counter」
// 「[Fable 5.2] moved since the reading before. One that stands lower than it did either went」
// 「[Fable 5.2] round or is a new interface under an old number: which is not known, so that」
// 「[Fable 5.2] reading says no net, and the counting goes on from where it stands now.」
enum { INTERFACES = 1024 };
static unsigned int was_in[INTERFACES], was_out[INTERFACES];
static unsigned char was_seen[INTERFACES];
static unsigned long long counted_in, counted_out;

static int interfaces(unsigned long long *in, unsigned long long *out) {
    int mib[6] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0 };
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0 || len == 0) return -1;
    // 「[Fable 5.2] An interface may come up between the two asks: room for a few more.」
    len += 16 * sizeof(struct if_msghdr2);
    char *list = malloc(len);
    if (list == NULL) return -1;
    if (sysctl(mib, 6, list, &len, NULL, 0) != 0) { free(list); return -1; }
    int known = 0;
    for (char *at = list; at < list + len;) {
        struct if_msghdr *m = (struct if_msghdr *) at;
        if (m->ifm_msglen == 0) break;
        if (m->ifm_type == RTM_IFINFO2) {
            struct if_msghdr2 *i = (struct if_msghdr2 *) at;
            if (!(i->ifm_flags & IFF_LOOPBACK)) {
                unsigned int now_in = (unsigned int) i->ifm_data.ifi_ibytes, now_out = (unsigned int) i->ifm_data.ifi_obytes;
                if (i->ifm_index >= INTERFACES) known = -1;
                else {
                    unsigned short n = i->ifm_index;
                    if (was_seen[n]) {
                        if (now_in < was_in[n] || now_out < was_out[n]) known = -1;
                        else {
                            counted_in += now_in - was_in[n];
                            counted_out += now_out - was_out[n];
                        }
                    }
                    was_seen[n] = 1;
                    was_in[n] = now_in;
                    was_out[n] = now_out;
                }
            }
        }
        at += m->ifm_msglen;
    }
    free(list);
    *in = counted_in;
    *out = counted_out;
    return known;
}

// 「[Fable 5.2] One reading. What comes back names each part the kernel did not give; that part」
// 「[Fable 5.2] of `into` is then 0 and is not a reading.」
int machine_read(struct machine_read *into) {
    // 「[Fable 5.2] How long work waited is Linux's to say here (machine_linux.c). The Mac's」
    // 「[Fable 5.2] kernel keeps the time a process waited for a core (proc_pid_rusage,」
    // 「[Fable 5.2] ri_runnable_time) for the processes this user may read, 390 of the 600 on l」
    // 「[Fable 5.2] on 2026-12-12, and loses it with each process that ends; for the machine it」
    // 「[Fable 5.2] gives none, so that part is said unread, not made up.」
    // 「[Opus 5.5] What memory the kernel could give without swapping is Linux's MemAvailable;」
    // 「[Opus 5.5] the Mac's kernel says no such number, so that part is said unread, not made up.」
    // 「[Opus 5.5] Steal is a hypervisor's; the Mac's kernel counts none, so it is said unread.」
    int unread = NO_WAITED | NO_AVAILABLE | NO_STEAL;
    *into = (struct machine_read) { 0 };

    double loads[3];
    if (getloadavg(loads, 3) >= 1) into->load = loads[0];
    else unread |= NO_LOAD;

    static mach_port_t host = MACH_PORT_NULL;
    if (host == MACH_PORT_NULL) host = mach_host_self();
    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t) &vm, &count) == KERN_SUCCESS) {
        into->mem_free = (unsigned long long) vm.free_count * vm_kernel_page_size;
        into->swap_outs = vm.swapouts;
    } else unread |= NO_MEMORY;

    int level = 0;
    size_t size = sizeof level;
    if (sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, NULL, 0) == 0) into->mem_pressure = level;
    else unread |= NO_PRESSURE;

    struct xsw_usage swap;
    size = sizeof swap;
    if (sysctlbyname("vm.swapusage", &swap, &size, NULL, 0) == 0) into->swap_used = swap.xsu_used;
    else unread |= NO_SWAP;

    if (disks(&into->disk_read, &into->disk_written) != 0) unread |= NO_DISK_RATE;
    if (interfaces(&into->net_in, &into->net_out) != 0) unread |= NO_NET;

    // "i see, but then we can add busy to it"
    // 「[Opus 5.5] The ticks every core spent working and idle since boot, as the host counts」
    // 「[Opus 5.5] them (HOST_CPU_LOAD_INFO): user, system and nice are working.」
    host_cpu_load_info_data_t cpu;
    count = HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t) &cpu, &count) == KERN_SUCCESS) {
        into->cpu_busy = (unsigned long long) cpu.cpu_ticks[CPU_STATE_USER] + cpu.cpu_ticks[CPU_STATE_SYSTEM] + cpu.cpu_ticks[CPU_STATE_NICE];
        into->cpu_idle = cpu.cpu_ticks[CPU_STATE_IDLE];
    } else unread |= NO_CPU;
    return unread;
}

// 「[Fable 5.2] The bytes free to this user on the volume that holds path. 0, or -1 when the」
// 「[Fable 5.2] kernel did not say.」
int machine_disk_free(const char *path, unsigned long long *free_bytes) {
    struct statfs fs;
    if (statfs(path, &fs) != 0) return -1;
    *free_bytes = (unsigned long long) fs.f_bavail * fs.f_bsize;
    return 0;
}

// 「[Fable 5.2] Seconds on a clock that only goes forward, for what happened between two readings.」
double machine_seconds(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return 0;
    return (double) t.tv_sec + (double) t.tv_nsec / 1e9;
}

// "Why wouldn't we be able to use L ? When I am not using it myself."
// 「[Opus 5.5] Whether the person is at the Mac: the seconds since their last keyboard, mouse」
// 「[Opus 5.5] or trackpad input (IOHIDSystem's HIDIdleTime, in nanoseconds), and whether」
// 「[Opus 5.5] their screen is locked, as the session they are logged in to says it. 0, or -1」
// 「[Opus 5.5] when either was not said.」
int machine_away(long long *idle_seconds, int *locked) {
    int said = 0;
    io_iterator_t found;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"), &found) == KERN_SUCCESS) {
        io_registry_entry_t hid = IOIteratorNext(found);
        if (hid != 0) {
            CFTypeRef idle = IORegistryEntryCreateCFProperty(hid, CFSTR("HIDIdleTime"), kCFAllocatorDefault, 0);
            if (idle != NULL) {
                long long ns = 0;
                if (CFGetTypeID(idle) == CFNumberGetTypeID() && CFNumberGetValue(idle, kCFNumberSInt64Type, &ns)) {
                    *idle_seconds = ns / 1000000000LL;
                    said++;
                }
                CFRelease(idle);
            }
            IOObjectRelease(hid);
        }
        IOObjectRelease(found);
    }
    CFDictionaryRef session = CGSessionCopyCurrentDictionary();
    if (session != NULL) {
        CFBooleanRef held = CFDictionaryGetValue(session, CFSTR("CGSSessionScreenIsLocked"));
        *locked = held != NULL && CFBooleanGetValue(held);
        said++;
        CFRelease(session);
    }
    return said == 2 ? 0 : -1;
}

// "well, it depends, if there's no network connectivity it would not be usefull"
// 「[Opus 5.5] Whether the machine has a way out: a default route the kernel holds and uses,」
// 「[Opus 5.5] IPv4's or IPv6's, as `route -n get default` would find one. 0, or -1 when the」
// 「[Opus 5.5] kernel did not say.」
static int has_default(int family, int *found) {
    int mib[6] = { CTL_NET, PF_ROUTE, 0, family, NET_RT_DUMP, 0 };
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0) return -1;
    if (len == 0) return 0;
    len += 16 * sizeof(struct rt_msghdr);
    char *list = malloc(len);
    if (list == NULL) return -1;
    if (sysctl(mib, 6, list, &len, NULL, 0) != 0) { free(list); return -1; }
    for (char *at = list; at < list + len;) {
        struct rt_msghdr *r = (struct rt_msghdr *) at;
        if (r->rtm_msglen == 0) break;
        if ((r->rtm_flags & RTF_UP) && !(r->rtm_flags & (RTF_REJECT | RTF_BLACKHOLE)) && (r->rtm_addrs & RTA_DST)) {
            struct sockaddr *dst = (struct sockaddr *) (r + 1);
            if (dst->sa_family == AF_INET && ((struct sockaddr_in *) dst)->sin_addr.s_addr == 0) *found = 1;
            if (dst->sa_family == AF_INET6 && IN6_IS_ADDR_UNSPECIFIED(&((struct sockaddr_in6 *) dst)->sin6_addr)) *found = 1;
        }
        at += r->rtm_msglen;
    }
    free(list);
    return 0;
}

int machine_connected(int *connected) {
    int found = 0;
    int v4 = has_default(AF_INET, &found), v6 = has_default(AF_INET6, &found);
    if (v4 != 0 && v6 != 0) return -1;
    *connected = found;
    return 0;
}

// "make Mycelia Battery and Charger aware."
// 「[Opus 5.5] Whether the Mac draws from its charger (IOPSGetProvidingPowerSourceType says AC」
// 「[Opus 5.5] Power), and its internal battery's charge, current over max, in percent; -1 when」
// 「[Opus 5.5] it has none.」
int machine_power(int *charger, int *battery) {
    CFTypeRef info = IOPSCopyPowerSourcesInfo();
    if (info == NULL) return -1;
    CFStringRef from = IOPSGetProvidingPowerSourceType(info);
    if (from == NULL) { CFRelease(info); return -1; }
    *charger = CFStringCompare(from, CFSTR(kIOPMACPowerKey), 0) == kCFCompareEqualTo;
    *battery = -1;
    CFArrayRef list = IOPSCopyPowerSourcesList(info);
    if (list != NULL) {
        for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
            CFDictionaryRef one = IOPSGetPowerSourceDescription(info, CFArrayGetValueAtIndex(list, i));
            if (one == NULL) continue;
            CFStringRef type = CFDictionaryGetValue(one, CFSTR(kIOPSTypeKey));
            if (type == NULL || CFStringCompare(type, CFSTR(kIOPSInternalBatteryType), 0) != kCFCompareEqualTo) continue;
            CFNumberRef now = CFDictionaryGetValue(one, CFSTR(kIOPSCurrentCapacityKey));
            CFNumberRef most = CFDictionaryGetValue(one, CFSTR(kIOPSMaxCapacityKey));
            int n = 0, m = 0;
            if (now != NULL && most != NULL && CFNumberGetValue(now, kCFNumberIntType, &n)
                && CFNumberGetValue(most, kCFNumberIntType, &m) && m > 0)
                *battery = n * 100 / m;
            break;
        }
        CFRelease(list);
    }
    CFRelease(info);
    return 0;
}

// "make per-process memory observable on q"
// 「[Opus 5.5] Every process this user may read (libproc): its resident size, and its path. The」
// 「[Opus 5.5] Mac's kernel gives no swap a process holds and no systemd unit, so swapped is said」
// 「[Opus 5.5] unread and the unit left empty. The same struct as machine.d's Process.」
#include <libproc.h>
#include <mach/mach_time.h>
#include <string.h>
#include <sys/resource.h>

// 「[Opus 5.5] cpu is the microseconds a process worked since it started, user and system」
// 「[Opus 5.5] (ri_user_time and ri_system_time, in the units of mach_absolute_time), and」
// 「[Opus 5.5] started is when it started, in those units: a pid used again starts later.」
struct machine_process {
    long long pid;
    unsigned long long resident;
    unsigned long long swapped;
    char unit[96];
    char name[128];
    unsigned long long cpu;
    unsigned long long started;
};

int machine_processes(struct machine_process *into, int room, int *count) {
    *count = 0;
    static pid_t pids[8192];
    int listed = proc_listallpids(pids, sizeof pids);
    if (listed <= 0) return 2 | 8;
    for (int i = 0; i < listed && *count < room; i++) {
        if (pids[i] <= 0) continue;
        struct rusage_info_v0 ri;
        if (proc_pid_rusage(pids[i], RUSAGE_INFO_V0, (rusage_info_t *) &ri) != 0) continue;
        struct machine_process *p = &into[*count];
        memset(p, 0, sizeof *p);
        p->pid = pids[i];
        p->resident = ri.ri_resident_size;
        static mach_timebase_info_data_t base;
        if (base.denom == 0) mach_timebase_info(&base);
        p->cpu = (ri.ri_user_time + ri.ri_system_time) * base.numer / base.denom / 1000;
        p->started = ri.ri_proc_start_abstime;
        char path[PROC_PIDPATHINFO_MAXSIZE];
        if (proc_pidpath(pids[i], path, sizeof path) > 0) strncpy(p->name, path, sizeof p->name - 1);
        (*count)++;
    }
    return 8;
}

// 「[Opus 5.5] A Mac keeps no cgroup a unit runs in: no unit's cpu is read.」
int machine_unit_cpu(const char *unit, unsigned long long *usec) {
    (void) unit;
    *usec = 0;
    return -1;
}

// "a simple signal could be that the screen is unlocked"
// 「[Opus 5.5] Whether this user's session is on the console with its screen unlocked, as the」
// 「[Opus 5.5] window server says it. On l on 2026-12-07 the key CGSSessionScreenIsLocked was」
// 「[Opus 5.5] there and true while the screen was locked (21:02:39), and absent once it was」
// 「[Opus 5.5] unlocked (21:05:04). 1 unlocked, 0 not, -1 when no session was said.」
#include <CoreGraphics/CoreGraphics.h>
int machine_unlocked(void) {
    CFDictionaryRef session = CGSessionCopyCurrentDictionary();
    if (session == NULL) return -1;
    CFBooleanRef console = CFDictionaryGetValue(session, kCGSessionOnConsoleKey);
    CFBooleanRef locked = CFDictionaryGetValue(session, CFSTR("CGSSessionScreenIsLocked"));
    int unlocked = console != NULL && CFBooleanGetValue(console) && !(locked != NULL && CFBooleanGetValue(locked));
    CFRelease(session);
    return unlocked;
}
