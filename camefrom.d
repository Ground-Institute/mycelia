module camefrom;

// "so, if i pdk fork Cumulus, the new session would be eligible to receive Cumulus's messages, even though it's name may not be Cumulus."
//
// 「[Fable 5.2] The sessions a session came from, the nearest first, each as ground kept it under」
// 「[Fable 5.2] ~/.qntx/sessions: `from` names the one before, `key` is who it is, `name` what it」
// 「[Fable 5.2] holds. ground keeps `from` at a session's first start (Ground-Code lineage.d).」

import zbuf : ZBuf;

// 「[Fable 5.2] How far up is gone: a `from` that came round to itself ends here.」
enum FAR = 16;

private const(char)[] lineOf(const(char)[] home, const(char)[] session, const(char)[] file, char[] buf) {
    import core.stdc.stdio : fopen, fread, fclose;
    ZBuf at;
    pathInto(at, home, session, file);
    auto f = fopen(at.ptr(), "rb");
    if (f is null) return null;
    scope (exit) fclose(f);
    auto got = fread(buf.ptr, 1, buf.length, f);
    size_t n = 0;
    while (n < got && buf[n] != '\n') n++;
    return buf[0 .. n];
}

private void pathInto(ref ZBuf at, const(char)[] home, const(char)[] session, const(char)[] file) {
    at.reset();
    at.put(home);
    at.put("/.qntx/sessions/");
    at.put(session);
    at.put("/");
    at.put(file);
}

private bool anId(const(char)[] id) {
    if (id.length == 0 || id.length > 64) return false;
    foreach (c; id)
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || c == '-')) return false;
    return true;
}

// 「[Fable 5.2] `did=name ` for each, on one line: a name holds no space, and one without says none.」
void cameFromInto(ref ZBuf out_, const(char)[] home, const(char)[] session) {
    import sacred_error : SacredError;
    import signed : keptKey, putDID;
    char[64][FAR + 1] seen = void;
    size_t[FAR + 1] lens;
    if (!anId(session)) return;
    seen[0][0 .. session.length] = session[];
    lens[0] = session.length;
    foreach (n; 1 .. FAR + 1) {
        char[65] buf = void;
        auto from = lineOf(home, seen[n - 1][0 .. lens[n - 1]], "from", buf[]);
        if (!anId(from)) return;
        foreach (i; 0 .. n) if (seen[i][0 .. lens[i]] == from) return;
        seen[n][0 .. from.length] = from[];
        lens[n] = from.length;
        ZBuf at;
        pathInto(at, home, from, "key");
        SacredError why;
        scope (exit) why.release();
        // 「[Fable 5.2] One whose key is gone is nobody a message waits for; what it came from may be.」
        auto key = keptKey(at.ptr(), why);
        if (!key.held) continue;
        ZBuf did;
        putDID(did, key.public_);
        out_.put(did.slice());
        out_.put("=");
        char[256] nameBuf = void;
        foreach (c; lineOf(home, from, "name", nameBuf[])) if (c > ' ') { char[1] one = [c]; out_.put(one[]); }
        out_.put(" ");
    }
}
