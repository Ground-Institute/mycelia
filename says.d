module says;

// "why should we keep each node up to date about its Mycelia readings all the time? cant it be asked when needed? like for github actions distribution?"
// "nodes ask their own mycelia, and mycelia stops writing its readings and their history to etcd"
//
// 「[Opus 5.6] What the machine says of itself and what it has, said to whoever on this machine calls at」
// 「[Opus 5.6] a door of its own. The door answers that alone, and hears nothing: a caller says nothing, is」
// 「[Opus 5.6] answered and let go, so none of them can hold mycelia's loop. What a person does goes」
// 「[Opus 5.6] through the other door (mycelia.d SOCKET), which only that person's user opens.」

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

// 「[Opus 5.5] What the machine has now, as the socket answers it.」
string readingNow() {
    import machine : machineNow, saidInto;
    import puts : puttingNow, servicesHold, timeStolen;
    import ready : saysOf;
    char[1024] text = void;
    auto has = machineNow();
    auto now = saysOf(has, servicesHold(), puttingNow() ? "mycelia asks what to put, and puts it" : null, timeStolen());
    auto itself = saysOf(has, null, null, timeStolen());
    return readingJson(text[0 .. saidInto(has, text[])], now.says, now.why, itself.says, itself.why);
}

// 「[Opus 5.6] What the door answers: 200 and the reading, or 0 and why there is none.」
string answerNow() {
    auto reading = readingNow();
    return reading.length ? "200\n" ~ reading ~ "\n" : "0\nmycelia has not read the machine yet\n";
}

// 「[Opus 5.6] The door, opened at path for every user who can come there. -1 when it could not be,」
// 「[Opus 5.6] and why.」
int openAt(string path, out string why) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.fcntl : fcntl, F_SETFL, O_NONBLOCK;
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
    // 「[Opus 5.6] A caller that left before it was let in is not waited for: O_NONBLOCK.」
    if (fd < 0 || bind(fd, cast(sockaddr*) &at, cast(uint) sockaddr_un.sizeof) != 0
        || chmod(beside.toStringz, 438) != 0 // 0666
        || listen(fd, 128) != 0 || fcntl(fd, F_SETFL, O_NONBLOCK) != 0
        || rename(beside.toStringz, path.toStringz) != 0) {
        why = strerror(errno).fromStringz.idup;
        if (fd >= 0) close(fd);
        return -1;
    }
    return fd;
}

// 「[Opus 5.6] One caller at the door, answered and let go.」
void answer(int fd) {
    import core.sys.posix.sys.socket : accept;
    import core.sys.posix.unistd : close, write;
    auto c = accept(fd, null, null);
    if (c < 0) return;
    auto said = answerNow();
    write(c, said.ptr, said.length);
    close(c);
}
