// 「[Fable 5.2] The machine, on one whose kernel mycelia does not read yet (machine_mac.c is the」
// 「[Fable 5.2] Mac's). Nothing is read here, and every part is said to be unread: none of it」
// 「[Fable 5.2] is a reading of zero.」

#include <time.h>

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
};

// 「[Fable 5.2] Every bit machine.d names: load, memory, pressure, swap, disk rate, net.」
int machine_read(struct machine_read *into) {
    *into = (struct machine_read) { 0 };
    return 1 | 2 | 4 | 8 | 16 | 32;
}

int machine_disk_free(const char *path, unsigned long long *free_bytes) {
    (void) path;
    *free_bytes = 0;
    return -1;
}

double machine_seconds(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return 0;
    return (double) t.tv_sec + (double) t.tv_nsec / 1e9;
}
