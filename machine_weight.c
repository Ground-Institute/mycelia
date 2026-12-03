// 「[Fable 5.2] What this process has cost so far, for machine_read_test.d: the processor」
// 「[Fable 5.2] time it used, in microseconds, and the most memory it held, in mebibytes.」

#include <sys/resource.h>

int machine_weight(double *microseconds, double *mebibytes) {
    struct rusage r;
    if (getrusage(RUSAGE_SELF, &r) != 0) return -1;
    *microseconds = r.ru_utime.tv_sec * 1e6 + r.ru_utime.tv_usec + r.ru_stime.tv_sec * 1e6 + r.ru_stime.tv_usec;
#ifdef __APPLE__
    // 「[Fable 5.2] ru_maxrss is bytes on a Mac, and kibibytes elsewhere.」
    *mebibytes = r.ru_maxrss / 1048576.0;
#else
    *mebibytes = r.ru_maxrss / 1024.0;
#endif
    return 0;
}
