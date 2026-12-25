module carried;

// "Just use NATS"
// "yes, i want to reach any agent from anywhere"
//
// 「[Fable 5.2] What a person releases stands on NATS under the key of the agent it is for (laye」
// 「[Fable 5.2] carried.rs). Here it is taken for each session that runs on this machine, put in」
// 「[Fable 5.2] ground's store, where ground hands it to the session, and confirmed only then. It goes」
// 「[Fable 5.2] by key and never by name: from 2026-12-08 to 2026-12-17 what was released to a name」
// 「[Fable 5.2] nobody here held was left without a word.」

import said : said;

extern (C) nothrow @nogc {
    private alias Signs = int function(const(char)* nonce, ubyte* signature);
    private int carry_from(const(char)* at, const(char)* as, Signs by);
    private int carry_wants(const(char)* keys);
    private void* carry_next(const(char)** says, int* length);
    private void carry_done(void* message, int landed, char* why, size_t size);
    private void carry_why(char* out_, size_t size);
    private void carry_at(char* out_, size_t size);
}

enum KEY = "did:key:";

// 「[Fable 5.2] An ed25519 key as NATS writes one of a user: base32 of its kind, the key and its crc16.」
string nkeyOf(ref const ubyte[32] public_) {
    ubyte[35] raw;
    raw[0] = 20 << 3;
    raw[1 .. 33] = public_[];
    ushort crc = 0;
    foreach (b; raw[0 .. 33]) {
        crc ^= cast(ushort)(b << 8);
        foreach (_; 0 .. 8) crc = cast(ushort)((crc & 0x8000) ? (crc << 1) ^ 0x1021 : crc << 1);
    }
    raw[33] = crc & 0xff;
    raw[34] = crc >> 8;
    enum LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    string text;
    uint held, bits;
    foreach (b; raw) {
        held = (held << 8) | b;
        bits += 8;
        while (bits >= 5) { bits -= 5; text ~= LETTERS[(held >> bits) & 31]; }
    }
    if (bits) text ~= LETTERS[(held << (5 - bits)) & 31];
    return text;
}

// 「[Fable 5.2] The agents asked for, each by its key alone, as laye says what is said to it under.」
string wantedOf(const string[] dids) {
    string all;
    foreach (did; dids) if (did.length > KEY.length && did[0 .. KEY.length] == KEY) all ~= did[KEY.length .. $] ~ "\n";
    return all;
}

// 「[Fable 5.2] What one message is, read: none is left out, and why it cannot be put anywhere.」
struct Told {
    string id, did, detail, why;
}

Told toldOf(const(char)[] whole) {
    import std.json : JSONType, JSONValue, parseJSON;
    Told t;
    JSONValue v;
    try v = parseJSON(whole);
    catch (Exception e) { t.why = "it does not read as JSON: " ~ e.msg; return t; }
    string text(string key) {
        if (v.type != JSONType.object) return null;
        auto one = key in v.objectNoRef;
        return one !is null && one.type == JSONType.string ? one.str : null;
    }
    t.id = text("id");
    t.did = text("did");
    if (t.id.length == 0 || t.did.length == 0) { t.why = "it names no id and no agent"; return t; }
    auto name = text("name"), note = text("note");
    t.detail = (name.length ? name : "news") ~ (note.length ? ": " ~ note : "");
    return t;
}

// 「[Fable 5.2] Puts what one message says where its session reads it. True when it is there, or was.」
bool landed(const(char)[] home, ref const Told t, out string why) {
    import camefrom : runs, sessionOf;
    import sql : leaveNews, newsSeen, NEWS_BYTES;
    char[128] buf = void;
    auto session = buf[0 .. sessionOf(home, t.did, buf[])];
    // "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
    // 「[Fable 5.2] One that ended as it came is not handed it at its next start, with nobody asked.」
    if (session.length == 0 || !runs(home, session)) { why = "the session it is for does not run here any more"; return false; }
    const(char)[] unread;
    if (newsSeen(home, t.id, unread)) {
        if (unread.length) { why = unread.idup; return false; }
        return true;
    }
    auto detail = t.detail.length <= NEWS_BYTES ? t.detail
        : "this message is longer than mycelia keeps, and is whole at /am/statusline/" ~ t.id;
    if (!leaveNews(home, t.id, session, null, detail)) { why = "ground's store did not take it"; return false; }
    said("mycelia: %.*s is with %.*s\n", cast(int) t.id.length, t.id.ptr, cast(int) session.length, session.ptr);
    return true;
}

private __gshared {
    import dq.sign : Key;
    Key key_;
    string home_, asked_, saidWhy_, saidAt_;
    bool going_;
}

private extern (C) int signed(const(char)* nonce, ubyte* signature) nothrow @nogc {
    import core.stdc.string : strlen;
    import dq.sign : crypto_sign_detached;
    return crypto_sign_detached(signature, null, cast(const(ubyte)*) nonce, strlen(nonce), key_.secret.ptr) == 0;
}

// "Tell Weft that it needs to make Mycelia agnostic, it should not contain default config like this, or contain knowledge of our machines"
// 「[Fable 5.2] Begins once, with this machine's own key, where MYCELIA_NATS says NATS is; unset, nothing is dialed.」
void carriedFrom(const(char)[] home) {
    import sacred_error : SacredError;
    import signed : keyFile;
    import dq.sign : readKey;
    import std.process : environment;
    import std.string : toStringz;
    auto at = environment.get("MYCELIA_NATS", "");
    if (at.length == 0) return;
    SacredError why;
    scope (exit) why.release();
    if (!readKey(keyFile(), key_, why)) {
        said("mycelia: what is released is not taken from NATS: this machine's key was not read\n");
        return;
    }
    home_ = home.idup;
    going_ = carry_from(at.toStringz, nkeyOf(key_.public_).toStringz, &signed) != 0;
    if (going_) said("mycelia: what is released to a session here is taken from NATS at %.*s\n", cast(int) at.length, at.ptr);
    else said("mycelia: what is released is not taken from NATS: no thread was made for it\n");
}

// 「[Fable 5.2] Whether this mycelia takes what is released from NATS: MYCELIA_NATS names one.」
bool takes() {
    return going_;
}

// 「[Fable 5.2] Once a pass: who runs here, and what came for them.」
void pass() {
    import homes : asIn, Found, Home, homeOf, runHere, served;
    import std.string : toStringz;
    if (!going_) return;
    auto homes = served(home_);
    auto wanted = wantedOf(runHere(homes));
    if (wanted != asked_) {
        auto over = carry_wants(wanted.toStringz);
        if (over) said("mycelia: %d sessions more run here than NATS is asked for\n", over);
        asked_ = wanted;
    }
    import core.stdc.string : strlen;
    char[2048] buf = void;
    const(char)* says;
    int length;
    while (auto message = carry_next(&says, &length)) {
        auto t = toldOf(says[0 .. length]);
        string why = t.why;
        bool there;
        Home at;
        string unread;
        if (why.length == 0) final switch (homeOf(homes, t.did, at, unread)) {
            case Found.runs: unread = asIn(at, { there = landed(at.at, t, why); }); break;
            case Found.nowhere: there = landed(home_, t, why); break;
            case Found.unread: break;
        }
        if (!there && why.length == 0) why = unread;
        if (!there) said("mycelia: %.*s for %.*s is not handed on: %.*s\n", cast(int) t.id.length, t.id.ptr,
            cast(int) t.did.length, t.did.ptr, cast(int) why.length, why.ptr);
        carry_done(message, there, buf.ptr, buf.length);
        auto untold = buf[0 .. strlen(buf.ptr)];
        if (untold.length) said("mycelia: NATS was not told what became of %.*s: %.*s\n", cast(int) t.id.length, t.id.ptr,
            cast(int) untold.length, untold.ptr);
    }
    // 「[Opus 5.6] Which server it is on, said once it is and at each change: the line at the start says only」
    // 「[Opus 5.6] where it will be looked for.」
    carry_at(buf.ptr, buf.length);
    if (buf[0 .. strlen(buf.ptr)] != saidAt_) {
        saidAt_ = buf[0 .. strlen(buf.ptr)].idup;
        said("mycelia: NATS is reached at %.*s\n", cast(int) saidAt_.length, saidAt_.ptr);
    }
    carry_why(buf.ptr, buf.length);
    auto now = buf[0 .. strlen(buf.ptr)];
    if (now != saidWhy_) {
        saidWhy_ = now.idup;
        if (now.length) said("mycelia: %.*s\n", cast(int) now.length, now.ptr);
        else said("mycelia: what is released is taken from NATS again\n");
    }
}
