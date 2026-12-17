module camefrom_test;

// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."

import camefrom : cameFromInto, runningHere, runs, sessionOf;
import signed : keptKey, putDID;
import sacred_error : SacredError;
import zbuf : ZBuf;

extern (C) private char* mkdtemp(char*);
extern (C) private int mkdir(const(char)*, ushort);
extern (C) private int chmod(const(char)*, ushort);

unittest {
    import core.stdc.stdio : fopen, fwrite, fclose;
    char[28] home = "/tmp/mycelia-camefromXXXXXX\0";
    assert(mkdtemp(home.ptr) !is null);
    auto root = home[0 .. 27];
    ZBuf at;
    const(char)* under(const(char)[] rest) { at.reset(); at.put(root); at.put(rest); return at.ptr(); }
    void write(const(char)[] rest, const(char)[] text) {
        auto f = fopen(under(rest), "wb");
        assert(f !is null);
        fwrite(text.ptr, 1, text.length, f);
        fclose(f);
        chmod(under(rest), 384);
    }
    foreach (d; ["/.qntx", "/.qntx/sessions", "/.qntx/sessions/aa", "/.qntx/sessions/bb", "/.qntx/sessions/cc", "/.qntx/sessions/dd"])
        mkdir(under(d), 448);
    enum SEED = "0000000000000000000000000000000000000000000000000000000000000000";
    write("/.qntx/sessions/aa/key", SEED ~ "\n");
    write("/.qntx/sessions/aa/name", "Cumulus\n");
    write("/.qntx/sessions/bb/from", "aa\n");
    write("/.qntx/sessions/cc/from", "bb\n");
    write("/.qntx/sessions/cc/key", SEED[0 .. 63] ~ "1\n");

    ZBuf said;
    cameFromInto(said, root, "aa");
    assert(said.len == 0, "a session of its own came from nobody");

    // A fork, and a fork of that one, whose key is gone: Cumulus still is up the line.
    enum CUMULUS = "did:key:z6MkiTBz1ymuepAQ4HEHYSF1H8quG5GLVVQR3djdX3mDooWp=Cumulus ";
    said.reset();
    cameFromInto(said, root, "bb");
    assert(said.slice() == CUMULUS, said.slice());
    said.reset();
    cameFromInto(said, root, "cc");
    assert(said.slice() == CUMULUS, said.slice());

    // The session a DID is, named or not; and none here for another's.
    char[64] found = void;
    assert(found[0 .. sessionOf(root, CUMULUS[0 .. $ - "=Cumulus ".length], found[])] == "aa");
    ZBuf did;
    SacredError why;
    putDID(did, keptKey(under("/.qntx/sessions/cc/key"), why).public_);
    assert(found[0 .. sessionOf(root, did.slice(), found[])] == "cc", "a fork has no name, and is found by its key");
    assert(sessionOf(root, "did:key:z6MkAnothers", found[]) == 0);

    // It runs while Claude Code's file for it names a process that is there.
    import core.sys.posix.unistd : getpid;
    import std.conv : text;
    assert(!runs(root, "cc"), "nothing runs where Claude Code never did");
    mkdir(under("/.claude"), 448);
    mkdir(under("/.claude/sessions"), 448);
    write("/.claude/sessions/1.json", text(`{"pid":`, getpid(), `,"sessionId":"cc"}`));
    write("/.claude/sessions/2.json", `{"pid":2147483646,"sessionId":"bb"}`);
    write("/.claude/sessions/3.json", `{"pid":`);
    assert(runs(root, "cc"));
    assert(!runs(root, "bb"), "its process ended");
    assert(!runs(root, "aa"));
    assert(runningHere(root) == [did.slice().idup], "said by its key");

    // What came round to itself ends.
    write("/.qntx/sessions/aa/from", "cc\n");
    said.reset();
    cameFromInto(said, root, "cc");
    assert(said.slice() == CUMULUS, said.slice());
}
