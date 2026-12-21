module room;

// "Part of why Mycelia exists is to make sure we dont need to think about resource util of K"
// "Mycelia could just say, I am going to deploy this soon, but not now, because of reason xyz"
// "why cant we have a release valve like mechanism ?"
// "and they just wait paitiently"
//
// 「[Fable 5.2] mycelia says whether its machine has room for heavy work, a build above all, in」
// 「[Fable 5.2] the file MYCELIA_ROOM names, and `mycelia room` waits there until it has. Where」
// 「[Fable 5.2] the machine names no such file mycelia says nothing, and nothing is waited for.」
// 「[Fable 5.2] There is room when every service whose pbt says healthy_for has answered healthy」
// 「[Fable 5.2] for that long, and mycelia is not asking what to put. No other number is in it.」
// 「[Fable 5.2] k, 2026-12-18: k's runner built QNTX beside k's node at every start the node」
// 「[Fable 5.2] failed, and nothing held a build back (k.sbvh.nl k-down-h006).」

// 「[Fable 5.2] A service whose pbt says healthy_for: for how many seconds what stands of it has」
// 「[Fable 5.2] answered healthy, -1 where it does not, and how long its pbt says.」
struct Held {
    string name;
    long healthy;
    int healthyFor;
}

// 「[Fable 5.2] What mycelia writes: when, as which process, whether it is asking what to put,」
// 「[Fable 5.2] and a line for each such service.」
string saidOf(long at, long pid, bool asking, const(Held)[] held) {
    import std.conv : to;
    auto s = "at " ~ at.to!string ~ "\npid " ~ pid.to!string ~ "\n";
    if (asking) s ~= "asking\n";
    foreach (h; held)
        s ~= "service " ~ h.name ~ " " ~ h.healthy.to!string ~ " " ~ h.healthyFor.to!string ~ "\n";
    return s;
}

// 「[Fable 5.2] The process that wrote `said`; 0 where it names none.」
long saidBy(const(char)[] said) {
    foreach (line; linesOf(said)) {
        auto w = wordsOf(line);
        if (w.length == 2 && w[0] == "pid") return numberOf(w[1], 0);
    }
    return 0;
}

// 「[Fable 5.2] What holds work back, in mycelia's words; null where there is room. Work that is」
// 「[Fable 5.2] for a service is not held by that service: its next tree is how it gets well.」
// 「[Fable 5.2] `gone` is whether the process that wrote it runs no more.」
string heldBy(const(char)[] said, bool gone, const(char)[] forService = null) {
    import std.conv : to;
    bool any;
    string why;
    void add(string w) { why = why.length ? why ~ "; " ~ w : w; }
    foreach (line; linesOf(said)) {
        auto w = wordsOf(line);
        if (w.length == 0) continue;
        any = true;
        if (w.length == 1 && w[0] == "asking") add("mycelia is asking what to put, and puts it");
        if (w.length == 4 && w[0] == "service") {
            if (forService.length && w[1] == forService) continue;
            auto healthy = numberOf(w[2], -1);
            auto healthyFor = numberOf(w[3], 0);
            if (healthy < 0)
                add((w[1] ~ " does not answer healthy, and has to for " ~ healthyFor.to!string ~ " s").idup);
            else if (healthy < healthyFor)
                add((w[1] ~ " has answered healthy for " ~ healthy.to!string ~ " s, and is let be until it has for "
                    ~ healthyFor.to!string ~ " s").idup);
        }
    }
    if (!any) return "mycelia has said nothing of this machine's room";
    if (gone) return "the mycelia that last said of this machine's room runs no more";
    return why;
}

private const(char)[][] linesOf(const(char)[] s) {
    const(char)[][] lines;
    size_t from = 0;
    foreach (i, c; s)
        if (c == '\n') {
            lines ~= s[from .. i];
            from = i + 1;
        }
    if (from < s.length) lines ~= s[from .. $];
    return lines;
}

private const(char)[][] wordsOf(const(char)[] line) {
    const(char)[][] words;
    size_t from = 0;
    foreach (i, c; line)
        if (c == ' ') {
            if (i > from) words ~= line[from .. i];
            from = i + 1;
        }
    if (from < line.length) words ~= line[from .. $];
    return words;
}

private long numberOf(const(char)[] s, long otherwise) {
    if (s.length == 0) return otherwise;
    bool minus = s[0] == '-';
    auto digits = minus ? s[1 .. $] : s;
    if (digits.length == 0 || digits.length > 18) return otherwise;
    long n;
    foreach (c; digits) {
        if (c < '0' || c > '9') return otherwise;
        n = n * 10 + (c - '0');
    }
    return minus ? -n : n;
}

// 「[Fable 5.2] Written whole or not at all: beside the file, then moved onto it. Any user of the」
// 「[Fable 5.2] machine reads it: a runner is not mycelia's user.」
void write(string path, const(char)[] said) {
    import core.sys.posix.sys.stat : chmod;
    import std.file : rename, fwrite = write;
    import std.string : toStringz;
    if (path.length == 0) return;
    try {
        auto beside = path ~ ".next";
        fwrite(beside, said);
        chmod(beside.toStringz, octal!644);
        rename(beside, path);
    } catch (Exception) {
    }
}

private template octal(int n) {
    enum octal = (n / 100) * 64 + ((n / 10) % 10) * 8 + (n % 10);
}

// 「[Fable 5.2] `mycelia room [service]`: waits until mycelia says the machine has room, saying」
// 「[Fable 5.2] what holds it whenever that changes. `every` seconds between two readings.」
int roomMain(const(char)[] forService, int every = 5) {
    import core.stdc.errno : errno, ESRCH;
    import core.stdc.stdio : fflush, printf, stdout;
    import core.sys.posix.signal : kill;
    import core.thread : Thread;
    import core.time : seconds;
    import std.file : exists, readText;
    import std.process : environment;
    auto path = environment.get("MYCELIA_ROOM", "");
    if (path.length == 0) {
        printf("mycelia: MYCELIA_ROOM names no file on this machine: mycelia says nothing of its room, and nothing is waited for\n");
        return 0;
    }
    string last;
    for (;;) {
        string said;
        try {
            if (exists(path)) said = readText(path);
        } catch (Exception) {
        }
        auto pid = saidBy(said);
        auto gone = pid > 0 && kill(cast(int) pid, 0) != 0 && errno == ESRCH;
        auto why = heldBy(said, gone, forService);
        if (why is null) {
            printf("mycelia: there is room on this machine\n");
            fflush(stdout);
            return 0;
        }
        if (why != last) {
            printf("mycelia: not now: %.*s\n", cast(int) why.length, why.ptr);
            fflush(stdout);
            last = why;
        }
        Thread.sleep(every.seconds);
    }
}

// "it would be nice if it would just tell me, literally, over tts"
// "I am overloaded"
// "a thump could work as well"
// 「[Opus 5.5] Beside the room, what the machine says of being overloaded, for what makes the sound」
// 「[Opus 5.5] on it (ramen): its word while it is, and nothing while it is not. No room, no file.」
string saysBeside(const(char)[] room) {
    return room.length ? (room ~ ".says").idup : null;
}

string wordOf(bool overloaded) {
    return overloaded ? "i am overloaded\n" : "";
}
