module homes;

// "so it should use NATS"
//
// 「[Opus 5.6] Whose sessions this mycelia serves. Its own home's, always; and those of each home MYCELIA_HOMES」
// 「[Opus 5.6] names, for a mycelia that is the machine's and not a person's (T's runs as root, with a home that」
// 「[Opus 5.6] holds no session). A home nobody named is not looked into.」
//
// 「[Opus 5.6] MYCELIA_HOMES=/home/person:/home/another」
//
// 「[Opus 5.6] The agents a node starts hold no key (teranos/QNTX server/agent_door.go): the node delivers to them,」
// 「[Opus 5.6] and mycelia does not look for them.」
//
// 「[Opus 5.6] Read of a named home, and no more than of its own: Claude Code's sessions/*.json (which session,」
// 「[Opus 5.6] which pid), and .qntx/sessions/<session>/key. That file is the session's secret; only the DID made」
// 「[Opus 5.6] of it is kept. Written: one row in ground's store there, which that session's own ground hands it.」

import said : said;

struct Home {
    string at;
    bool own;
}

// 「[Opus 5.6] A home that did not read is told apart from a session that runs nowhere.」
enum Found { runs, nowhere, unread }

Home[] homesOf(string own, string named, out string[] refused) {
    import std.algorithm : canFind, splitter;
    auto all = [Home(own, true)];
    foreach (at; named.splitter(':')) {
        if (at.length == 0) continue;
        if (at.length < 2 || at[0] != '/') { refused ~= at; continue; }
        if (!all.canFind!(h => h.at == at)) all ~= Home(at, false);
    }
    return all;
}

private __gshared {
    Home[] served_;
    string[string] saidOf_;
}

// 「[Opus 5.6] The homes this mycelia serves, read from its environment once.」
Home[] served(string own) {
    import std.process : environment;
    if (served_.length) return served_;
    string[] refused;
    served_ = homesOf(own, environment.get("MYCELIA_HOMES", ""), refused);
    foreach (r; refused) tell(r, "MYCELIA_HOMES names each home by its whole path");
    foreach (h; served_[1 .. $]) said("mycelia: the sessions of %.*s are served here too\n", cast(int) h.at.length, h.at.ptr);
    return served_;
}

version (linux) private extern (C) nothrow @nogc {
    int setfsuid(uint);
    int setfsgid(uint);
}

// 「[Opus 5.6] Does what is asked in a home as whoever that home is of: root opens there what its owner can, and」
// 「[Opus 5.6] what it makes is its owner's, whose own ground writes in the same store after. It is this thread's」
// 「[Opus 5.6] alone (setfsuid(2)); the rest of mycelia stays who it is. Why it was not done, else null.」
string asIn(const Home h, scope void delegate() does) {
    version (linux) {
        import core.stdc.errno : errno;
        import core.stdc.string : strerror;
        import core.sys.posix.sys.stat : stat, stat_t;
        import core.sys.posix.unistd : getegid, geteuid;
        import std.string : fromStringz, toStringz;
        if (!h.own && geteuid() == 0) {
            stat_t of;
            if (stat(h.at.toStringz, &of) != 0) return h.at ~ ": " ~ strerror(errno).fromStringz.idup;
            setfsgid(of.st_gid);
            setfsuid(of.st_uid);
            scope (exit) {
                setfsuid(geteuid());
                setfsgid(getegid());
            }
            // 「[Opus 5.6] It never says it failed: asked for nobody, it answers who is now.」
            if (setfsuid(uint.max) != of.st_uid || setfsgid(uint.max) != of.st_gid)
                return h.at ~ ": mycelia could not act there as its owner";
            does();
            return null;
        }
    }
    does();
    return null;
}

private string shut(string at) {
    import core.stdc.errno : errno;
    import core.stdc.string : strerror;
    import core.sys.posix.dirent : closedir, opendir;
    import std.string : fromStringz, toStringz;
    if (auto open = opendir(at.toStringz)) { closedir(open); return null; }
    return at ~ ": " ~ strerror(errno).fromStringz.idup;
}

// 「[Opus 5.6] Why the sessions of a home do not read, else null. Mycelia's own may hold none.」
string unreadOf(const Home h) {
    if (h.own) return null;
    string why;
    auto not = asIn(h, {
        why = shut(h.at ~ "/.qntx/sessions");
        if (why.length == 0) why = shut(h.at ~ "/.claude/sessions");
    });
    return not.length ? not : why;
}

// 「[Opus 5.6] The sessions that run in any of these homes, by the key each has.」
string[] runHere(const Home[] homes) {
    import camefrom : runningHere;
    string[] dids;
    foreach (h; homes) {
        auto why = unreadOf(h);
        tell(h.at, why);
        if (why.length) continue;
        asIn(h, { dids ~= runningHere(h.at); });
    }
    return dids;
}

// 「[Opus 5.6] The home the session with this key runs in.」
Found homeOf(const Home[] homes, string did, out Home at, out string why) {
    import camefrom : runs, sessionOf;
    foreach (h; homes) {
        auto unread = unreadOf(h);
        if (unread.length) { if (why.length == 0) why = unread; continue; }
        bool here;
        asIn(h, {
            char[128] buf = void;
            auto session = buf[0 .. sessionOf(h.at, did, buf[])];
            here = session.length > 0 && runs(h.at, session);
        });
        if (here) { at = h; why = null; return Found.runs; }
    }
    return why.length ? Found.unread : Found.nowhere;
}

// 「[Opus 5.6] Said as it turns: once that a home does not read, and once that it does again.」
private void tell(string home, string why) {
    import sacred_error : SacredError, Severity, What;
    import signed : here, putError;
    import zbuf : ZBuf;
    if (saidOf_.get(home, null) == why) return;
    saidOf_[home] = why;
    if (why.length == 0) {
        said("mycelia: the sessions of %.*s are read again\n", cast(int) home.length, home.ptr);
        return;
    }
    What what;
    what.severity = Severity.error;
    what.context.surface = "mycelia";
    what.title = "the sessions of " ~ home ~ " are not served";
    what.why = why;
    auto error = here.make(what);
    scope (exit) error.release();
    ZBuf line;
    putError(line, error);
    said("%.*s\n", cast(int) line.slice().length, line.slice().ptr);
}
