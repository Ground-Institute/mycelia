module says;

// "why should we keep each node up to date about its Mycelia readings all the time? cant it be asked when needed? like for github actions distribution?"
// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
//
// 「[Opus 5.6] What the machine says of itself and what it has, said to whoever on this machine calls at」
// 「[Opus 5.6] a door of its own. The door answers that alone, and hears nothing: a caller says nothing, is」
// 「[Opus 5.6] answered and let go. What a person does goes through the other door (mycelia.d SOCKET),」
// 「[Opus 5.6] which only that person's user opens.」
//
// "its loop can stall ?"
// 「[Opus 5.6] It did: a node on k waited ten seconds for what its machine says (2026-12-26 02:32:39). So the」
// 「[Opus 5.6] loop keeps what is said after each reading, and a thread at the door hands it out. That thread」
// 「[Opus 5.6] reads no disk, waits for no lock, and is none the collector stops.」

// 「[Opus 5.6] Where the door is: of a mycelia that is the system's own, in the system's run folder,」
// 「[Opus 5.6] where only root makes a file and every user of the machine comes; of a person's, in that」
// 「[Opus 5.6] person's home. T's mycelia is root's and its node is not, and root's home opens to none.」
enum OF_SYSTEM = "/run/mycelia/says.sock";
enum OF_HOME = ".local/state/ug/says.sock";

string doorOf(const(char)[] home, uint user) {
    if (user == 0) return OF_SYSTEM;
    return (home ~ (home.length && home[$ - 1] == '/' ? "" : "/") ~ OF_HOME).idup;
}

// 「[Opus 5.5] What the machine says of itself (ready.d), then the reading, from what the socket」
// 「[Opus 5.5] answers `machine`: each name and its number. Null before the first reading.」
//
// "so QNTX is given 5m at least to do things before it get's killed again."
// 「[Opus 5.6] While a service is let be, or mycelia asks what to put, its machine takes no work from」
// 「[Opus 5.6] elsewhere. `itself` is what the machine says apart from that, where it is not the same,」
// 「[Opus 5.6] and a node goes by it for its own work: on q on 2026-12-24 a node that was let be did」
// 「[Opus 5.6] none for six minutes after each start, and received no mail.」
string readingJson(const(char)[] answer, const(char)[] says = null, const(char)[] why = null,
                   const(char)[] itself = null, const(char)[] itselfWhy = null) {
    import deploys : quoted;
    enum OK = "200\n";
    if (answer.length <= OK.length || answer[0 .. OK.length] != OK) return null;
    string o;
    if (says.length) o = `{"says":` ~ quoted(says) ~ (why.length ? `,"why":` ~ quoted(why) : "");
    if (says.length && itself.length && itself != says)
        o ~= `,"itself":` ~ quoted(itself) ~ (itselfWhy.length ? `,"itself_why":` ~ quoted(itselfWhy) : "");
    size_t from = OK.length;
    foreach (i; OK.length .. answer.length) {
        if (answer[i] != '\n') continue;
        auto line = answer[from .. i];
        from = i + 1;
        foreach (gap, c; line) {
            if (c != ' ') continue;
            o ~= (o.length ? `,"` : `{"`) ~ line[0 .. gap] ~ `":` ~ line[gap + 1 .. $];
            break;
        }
    }
    return o.length ? o ~ "}" : null;
}

// 「[Opus 5.6] How old a reading may be, in seconds, before the door says that instead of it: a node」
// 「[Opus 5.6] would go by a machine as it was.」
enum OLD = 30.0;

// 「[Opus 5.6] How long the first callers of a mycelia that just started wait for its first reading, in」
// 「[Opus 5.6] seconds: less than a node waits for its answer.」
private enum FIRST = 5.0;

private enum UNREAD = "0\nmycelia has not read the machine yet\n";
private enum TOO_LONG = "0\nwhat the machine says is longer than mycelia keeps for a caller\n";

// 「[Opus 5.6] What the door answers, as the loop kept it: while mycelia puts nothing, and while it does,」
// 「[Opus 5.6] which begins and ends between two readings.」
private struct Kept {
    char[4096][2] text;
    size_t[2] length;
    double at;
}
// 「[Opus 5.6] The nth kept is in kept_[n % 2], and keptLast is the last n that is whole. The loop writes」
// 「[Opus 5.6] over the one before the last, so what is being handed out changes only once keptLast did,」
// 「[Opus 5.6] and then it is taken again.」
private __gshared Kept[2] kept_;
private shared uint keptLast;

// 「[Opus 5.6] The loop keeps what the machine says, right after it read it. Nobody else does.」
void keep() {
    import core.atomic : atomicFence, atomicLoad, atomicStore;
    import held : awake;
    import machine : machineNow, saidInto;
    import puts : servicesHold, timeStolen;
    import ready : saysOf;
    auto at = awake();
    char[1024] text = void;
    auto has = machineNow();
    auto numbers = text[0 .. saidInto(has, text[])];
    auto services = servicesHold(), stolen = timeStolen();
    auto itself = saysOf(has, null, null, stolen);
    auto n = atomicLoad(keptLast) + 1;
    auto kept = &kept_[n % 2];
    atomicFence();
    foreach (i, putting; [null, "mycelia asks what to put, and puts it"]) {
        auto now = saysOf(has, services, putting, stolen);
        auto reading = readingJson(numbers, now.says, now.why, itself.says, itself.why);
        string whole = reading.length ? "200\n" ~ reading ~ "\n" : UNREAD;
        if (whole.length > kept.text[i].length) whole = TOO_LONG;
        kept.text[i][0 .. whole.length] = whole[];
        kept.length[i] = whole.length;
    }
    kept.at = at;
    atomicStore(keptLast, n);
}

// 「[Opus 5.6] What the door answers: 200 and the reading, or 0 and why there is none. Gives how much of」
// 「[Opus 5.6] dest it took.」
size_t answerInto(char[] dest, double now, bool putting) nothrow @nogc {
    import core.atomic : atomicFence, atomicLoad;
    import core.stdc.stdio : snprintf;
    import held : stepNow;
    size_t put(const(char)[] whole) nothrow @nogc {
        auto n = whole.length < dest.length ? whole.length : dest.length;
        dest[0 .. n] = whole[0 .. n];
        return n;
    }
    size_t wrote(int said) nothrow @nogc {
        return said < 0 ? 0 : said < dest.length ? said : dest.length - 1;
    }
    while (true) {
        auto n = atomicLoad(keptLast);
        if (n == 0) return wrote(snprintf(dest.ptr, dest.length,
            "0\nmycelia has not read the machine yet: its loop is held while it %s\n", stepNow()));
        auto kept = &kept_[n % 2];
        auto at = kept.at;
        auto length = kept.length[putting];
        auto took = length <= kept.text[putting].length ? put(kept.text[putting][0 .. length]) : 0;
        atomicFence();
        if (atomicLoad(keptLast) != n) continue;
        if (now - at <= OLD) return took;
        return wrote(snprintf(dest.ptr, dest.length,
            "0\nmycelia has not read the machine for %.0f s: its loop is held while it %s\n", now - at, stepNow()));
    }
}

// 「[Opus 5.6] The door, opened at path for every user who can come there. -1 when it could not be,」
// 「[Opus 5.6] and why.」
int openAt(string path, out string why) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.sys.socket : AF_UNIX, bind, listen, sockaddr, socket, SOCK_STREAM;
    import core.sys.posix.sys.stat : chmod;
    import core.sys.posix.sys.un : sockaddr_un;
    import core.stdc.stdio : rename;
    import core.sys.posix.unistd : close, unlink;
    import std.file : exists, mkdirRecurse;
    import std.path : dirName;
    import std.string : fromStringz, toStringz;
    sockaddr_un at;
    // 「[Opus 5.6] Opened beside the door before it and moved onto it, so a caller finds one or the other:」
    // 「[Opus 5.6] where it finds none, it takes the machine for one that has no mycelia.」
    auto beside = path ~ ".next";
    if (beside.length + 1 > at.sun_path.length) {
        why = path ~ " is longer than a socket's place may be";
        return -1;
    }
    try {
        auto folder = path.dirName;
        if (!folder.exists) {
            mkdirRecurse(folder);
            chmod(folder.toStringz, 493); // 0755
        }
    } catch (Exception e) {
        why = e.msg;
        return -1;
    }
    unlink(beside.toStringz);
    auto fd = socket(AF_UNIX, SOCK_STREAM, 0);
    at.sun_family = AF_UNIX;
    foreach (i, c; beside) at.sun_path[i] = c;
    if (fd < 0 || bind(fd, cast(sockaddr*) &at, cast(uint) sockaddr_un.sizeof) != 0
        || chmod(beside.toStringz, 438) != 0 // 0666
        || listen(fd, 128) != 0 || rename(beside.toStringz, path.toStringz) != 0) {
        why = strerror(errno).fromStringz.idup;
        if (fd >= 0) close(fd);
        return -1;
    }
    return fd;
}

// 「[Opus 5.6] Callers at the door are answered from here on, each let go before the next. False, and the」
// 「[Opus 5.6] door is closed, where no thread was made for it: a caller is refused, and waits for nobody.」
bool answers(int fd) {
    import core.sys.posix.pthread : pthread_create, pthread_t;
    import core.sys.posix.unistd : close;
    pthread_t t;
    if (pthread_create(&t, null, &doorMain, cast(void*) cast(size_t) fd) == 0) return true;
    close(fd);
    return false;
}

private extern (C) void* doorMain(void* at) {
    import core.atomic : atomicLoad;
    import core.stdc.errno : ECONNABORTED, EINTR, errno;
    import core.stdc.string : strerror;
    import core.sys.posix.poll : poll;
    import core.sys.posix.sys.socket : accept;
    import core.sys.posix.unistd : close, sleep, write;
    import held : awake;
    import puts : puttingNow;
    import said : said;
    auto fd = cast(int) cast(size_t) at;
    auto from = awake();
    while (atomicLoad(keptLast) == 0 && awake() - from < FIRST) poll(null, 0, 10);
    int refused;
    while (true) {
        auto c = accept(fd, null, null);
        if (c < 0) {
            auto why = errno;
            if (why == EINTR || why == ECONNABORTED) continue;
            if (why != refused)
                said("mycelia: no caller was let in to hear what this machine says: %s; it is tried each second\n", strerror(why));
            refused = why;
            sleep(1);
            continue;
        }
        refused = 0;
        char[4096] whole = void;
        auto n = answerInto(whole[], awake(), puttingNow());
        write(c, whole.ptr, n);
        close(c);
    }
}
