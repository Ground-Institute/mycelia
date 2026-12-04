module said;

// "its loop can stall ?"
//
// 「[Fable 5.2] What the running mycelia says in its log is said with the moment it was said,」
// 「[Fable 5.2] UTC to the second, as an Error says its own (refused.d clock). On l, 2026-12-03」
// 「[Fable 5.2] 15:29, ag was refused at mycelia's socket, and nothing in the log said what」
// 「[Fable 5.2] mycelia was doing then: its lines carried no time.」

// 「[Fable 5.2] A line of the log: the moment, then what printf would have written. One」
// 「[Fable 5.2] write, so a line said from another thread is not cut into this one.」
extern (C) void said(const(char)* format, ...) {
    import core.stdc.stdarg : va_list, va_start, va_end;
    import core.stdc.stdio : vsnprintf, fwrite, stderr;
    import core.stdc.time : time, strftime, time_t, tm;
    import core.sys.posix.time : gmtime_r;

    char[2048] line = 0;
    size_t n = 0;
    time_t now = time(null);
    tm t;
    if (gmtime_r(&now, &t) !is null) n = strftime(line.ptr, line.length, "%Y-%m-%dT%H:%M:%SZ ", &t);

    va_list given;
    va_start(given, format);
    auto wrote = vsnprintf(line.ptr + n, line.length - n, format, given);
    va_end(given);
    if (wrote > 0) n += wrote;
    // 「[Fable 5.2] A line longer than this holds is cut, and ends as a line all the same.」
    if (n >= line.length) {
        n = line.length;
        line[n - 1] = '\n';
    }
    fwrite(line.ptr, 1, n, stderr);
}
