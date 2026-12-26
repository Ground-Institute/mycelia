module carried;

// "Just use NATS"
// "yes, i want to reach any agent from anywhere"
//
// 「[Fable 5.2] What a person releases stands on NATS under the key of the agent it is for (laye」
// 「[Fable 5.2] carried.rs). Here it is taken for each session that runs on this machine, put in」
// 「[Fable 5.2] ground's store, where ground hands it to the session, and confirmed only then. It goes」
// 「[Fable 5.2] by key and never by name: from 2026-12-08 to 2026-12-17 what was released to a name」
// 「[Fable 5.2] nobody here held was left without a word.」

import homes : Home;
import said : said;

extern (C) nothrow @nogc {
    private alias Signs = int function(const(char)* nonce, ubyte* signature);
    private int carry_from(const(char)* at, const(char)* as, Signs by);
    private int carry_wants(const(char)* keys, int* unpulled);
    private int carry_landed(const(char)* keys);
    private int carry_heard(char* out_, size_t size);
    private void* carry_next(const(char)** says, int* length);
    private void carry_done(void* message, int landed, const(char)* what, char* why, size_t size);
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
    string id, did, detail, until, why;
}

// "is the issue we were using NATS as a database in a sense?"
// 「[Opus 5.6] What laye is answered: which message, and whether it stands where its session reads it. laye」
// 「[Opus 5.6] takes nothing else for a receipt (laye-front, handed.rs).」
// 「[Opus 5.6] `by` is this machine's own key: two that answer for one session's key are told apart by it.」
string answerOf(string id, string why, string by) {
    import std.json : JSONValue;
    JSONValue v = ["id": JSONValue(id), "landed": JSONValue(why.length == 0)];
    if (why.length) v["why"] = why;
    if (by.length) v["by"] = by;
    return v.toString();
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
    import sql : NEWS_ID_BYTES;
    if (t.id.length > NEWS_ID_BYTES) { t.why = "its id is longer than ground's store is given"; return t; }
    // "make it so the system cannot lie"
    // 「[Opus 5.6] A time that is there and is none is not taken for one that says none.」
    if (auto one = "until" in v.objectNoRef) {
        t.until = text("until");
        if (!aTime(t.until)) { t.why = "its time on the row does not read: " ~ (t.until.length ? t.until : one.toString()); return t; }
    }
    // 「[Opus 5.6] laye says both of each message (laye-said, collected.rs, detail). Without them its session」
    // 「[Opus 5.6] would be shown that there is news, and not which, and laye would have its receipt.」
    foreach (key; ["name", "note"]) {
        auto one = key in v.objectNoRef;
        if (one is null || one.type != JSONType.string) {
            t.why = "what it says does not read: its " ~ key ~ " is " ~ (one is null ? "not there" : one.toString());
            return t;
        }
    }
    auto name = text("name"), note = text("note");
    if (name.length == 0 && note.length == 0) { t.why = "what it says is empty"; return t; }
    t.detail = (name.length ? name : "news") ~ (note.length ? ": " ~ note : "");
    return t;
}

// 「[Opus 5.6] How long a time is as laye writes one: 2026-12-25T11:22:25Z.」
enum STAMP = 20;

bool aTime(string at) {
    import std.datetime.systime : SysTime;
    if (at.length != STAMP || at[$ - 1] != 'Z') return false;
    try SysTime.fromISOExtString(at);
    catch (Exception e) return false;
    return true;
}

// 「[Opus 5.6] Whether `until` is past. One that says none is not. The second it ends in is past: laye has it」
// 「[Opus 5.6] wait for its person again from that second (laye-said, collected.rs, waits_again).」
bool over(string until) {
    import std.datetime.systime : Clock;
    import std.datetime.timezone : UTC;
    if (until.length != STAMP) return false;
    return Clock.currTime(UTC()).toISOExtString()[0 .. 19] >= until[0 .. 19];
}

private enum NOT_HERE = "the session it is for does not run here any more";
private string pastOf(ref const Told t) { return "its time on the row was over at " ~ t.until; }

// "so it should use NATS"
// 「[Opus 5.6] The same, in whichever home of these holds its session (homes.d). Where one of them did not read,」
// 「[Opus 5.6] that is said beside it: the session can be there.」
bool landed(const Home[] homes, ref const Told t, out string why) {
    import homes : asIn;
    string unread;
    bool nowhere, past;
    foreach (h; homes) {
        bool there;
        string not;
        auto shut = asIn(h, { there = landed(h.at, t, not); });
        if (there) { why = null; return true; }
        if (shut.length == 0 && not == NOT_HERE) nowhere = true;
        else if (shut.length == 0 && not == pastOf(t)) past = true;
        else if (unread.length == 0) unread = shut.length ? shut : homes.length > 1 ? h.at ~ ": " ~ not : not;
    }
    why = past ? pastOf(t) : !nowhere ? unread : unread.length ? NOT_HERE ~ ", as far as was read: " ~ unread : NOT_HERE;
    return false;
}

// 「[Fable 5.2] Puts what one message says where its session reads it. True when it is there, or was.」
bool landed(const(char)[] home, ref const Told t, out string why) {
    import camefrom : runs, sessionOf;
    import sql : leaveNews, newsSeen, NEWS_BYTES;
    char[128] buf = void;
    string unfound, unknown;
    auto session = buf[0 .. sessionOf(home, t.did, buf[], unfound)];
    // 「[Opus 5.6] What landed is said to have, also once its session ended: a laye that restarted before etcd」
    // 「[Opus 5.6] had the answer asks again, and its person is not asked about what was read.」
    const(char)[] unread;
    if (newsSeen(home, t.id, unread)) {
        if (unread.length) { why = unread.idup; return false; }
        return true;
    }
    // 「[Opus 5.6] Its time on the row is over: laye has it wait for its person again, who can let it go under」
    // 「[Opus 5.6] another id. What was asked of a machine that slept comes to it once it is awake.」
    if (over(t.until)) { why = pastOf(t); return false; }
    // "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
    // 「[Fable 5.2] One that ended as it came is not handed it at its next start, with nobody asked.」
    // 「[Opus 5.6] What could not be read is not that it does not run.」
    if (session.length == 0 || !runs(home, session, unknown)) {
        auto unsure = session.length == 0 ? unfound : unknown;
        why = unsure.length ? "whether the session it is for runs here is not known: " ~ unsure : NOT_HERE;
        return false;
    }
    auto detail = t.detail.length <= NEWS_BYTES ? t.detail
        : "this message is longer than mycelia keeps, and is whole at /am/statusline/" ~ t.id;
    const(char)[] untaken;
    if (!leaveNews(home, t.id, session, null, detail, untaken)) { why = untaken.idup; return false; }
    said("mycelia: %.*s is with %.*s\n", cast(int) t.id.length, t.id.ptr, cast(int) session.length, session.ptr);
    return true;
}

private __gshared {
    import dq.sign : Key;
    Key key_;
    string home_, asked_, saidWhy_, by_, saidUnread_, endedUnread_, endedAsked_, saidAt_;
    bool endedKnown_;
    // 「[Opus 5.6] What was heard from NATS beside what is asked of it: the same over and over is said once.」
    bool[string] heard_;
    // 「[Opus 5.6] Why each message that did not land did not, as it was said: laye asks for it every five seconds.」
    string[string] saidNot_;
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
    {
        import signed : putDID;
        import zbuf : ZBuf;
        ZBuf did;
        putDID(did, key_.public_);
        by_ = did.slice().idup;
    }
    answersForEnded();
    going_ = carry_from(at.toStringz, nkeyOf(key_.public_).toStringz, &signed) != 0;
    if (going_) said("mycelia: what is released to a session here is taken from NATS at %.*s\n", cast(int) at.length, at.ptr);
    else said("mycelia: what is released is not taken from NATS: no thread was made for it\n");
}

// "make it so the system cannot lie"
// 「[Opus 5.6] The mycelia before this one can have put down what laye has no answer of yet, for a session that」
// 「[Opus 5.6] ended since. Ground's store says for whom. Until that is read it is asked again, at each pass.」
private void answersForEnded() {
    import homes : endedHere, holding, served;
    import std.string : toStringz;
    if (endedKnown_) return;
    string now, unkept;
    auto ended = endedHere(holding(served(home_)), now, unkept);
    endedKnown_ = now.length == 0;
    if (endedKnown_) now = unkept;
    // 「[Opus 5.6] A home that does not read hides no session of another.」
    auto wanted = wantedOf(ended);
    if (wanted != endedAsked_) {
        endedAsked_ = wanted;
        auto over = carry_landed(wanted.toStringz);
        if (over) said("mycelia: %d sessions more were sent something in the last day than mycelia listens for\n", over);
    }
    if (now == endedUnread_) return;
    endedUnread_ = now;
    if (now.length) said("mycelia: not every session that ended is answered for: %.*s\n", cast(int) now.length, now.ptr);
    else said("mycelia: the sessions that ended are answered for\n");
}

// 「[Fable 5.2] Whether this mycelia takes what is released from NATS: MYCELIA_NATS names one.」
bool takes() {
    return going_;
}

// 「[Opus 5.6] What an agent's own program is given of a message (hands.d).」
string lineOf(ref const Told t) {
    import std.json : JSONValue;
    JSONValue v = ["id": t.id, "detail": t.detail];
    if (t.until.length) v["until"] = t.until;
    return v.toString();
}

// 「[Opus 5.6] Says to laye what became of a message: an empty why is that it is with its agent.」
private void answers(void* message, string id, string did, string why) {
    import core.stdc.string : strlen;
    import std.string : toStringz;
    if (why.length == 0) saidNot_.remove(id);
    else if (id.length == 0 || saidNot_.get(id, null) != why) {
        said("mycelia: %.*s for %.*s is not handed on: %.*s\n", cast(int) id.length, id.ptr,
            cast(int) did.length, did.ptr, cast(int) why.length, why.ptr);
        // 「[Opus 5.6] What laye asks for no more is never seen to land: past this many each is said once more.」
        if (saidNot_.length >= 1024) saidNot_.clear();
        saidNot_[id] = why;
    }
    char[2048] buf = void;
    carry_done(message, why.length == 0, answerOf(id, why, by_).toStringz, buf.ptr, buf.length);
    auto untold = buf[0 .. strlen(buf.ptr)];
    if (untold.length) said("mycelia: NATS was not told what became of %.*s: %.*s\n", cast(int) id.length, id.ptr,
        cast(int) untold.length, untold.ptr);
}

// 「[Fable 5.2] Once a pass: who runs here, and what came for them.」
void pass() {
    import hands : agents, programOf, step, take;
    import homes : holding, runHere, served;
    import std.string : toStringz;
    if (!going_) return;
    answersForEnded();
    string unread;
    auto homes = holding(served(home_));
    string[] dids = runHere(homes, unread);
    foreach (one; agents()) dids ~= one.did;
    auto wanted = wantedOf(dids);
    if (unread != saidUnread_) {
        saidUnread_ = unread;
        if (unread.length) said("mycelia: not every session that runs here is known: %.*s\n", cast(int) unread.length, unread.ptr);
        else said("mycelia: every session that runs here is known again\n");
    }
    if (wanted != asked_) {
        int unpulled;
        auto over = carry_wants(wanted.toStringz, &unpulled);
        if (over) said("mycelia: %d sessions more run here than mycelia listens for: laye is told that nobody does\n", over);
        if (unpulled) said("mycelia: %d sessions here are answered for when laye asks, and not asked for on the stream\n", unpulled);
        asked_ = wanted;
    }
    import core.stdc.string : strlen;
    char[2048] buf = void;
    const(char)* says;
    int length;
    while (auto message = carry_next(&says, &length)) {
        auto t = toldOf(says[0 .. length]);
        if (t.why.length == 0)
            if (auto program = programOf(t.did)) {
                take(program, t.id, t.did, lineOf(t), message);
                continue;
            }
        string why = t.why;
        bool there = why.length == 0 && landed(homes, t, why);
        // 「[Opus 5.6] An empty reason is what laye takes for a receipt (answerOf).」
        if (!there && why.length == 0) why = "it did not land, and nothing said why";
        answers(message, t.id, t.did, why);
    }
    foreach (one; step()) {
        if (one.why.length == 0) said("mycelia: %.*s is with %.*s\n", cast(int) one.id.length, one.id.ptr, cast(int) one.did.length, one.did.ptr);
        foreach (ask; one.asks) answers(ask, one.id, one.did, one.why);
    }
    // 「[Opus 5.6] Which server it is on, said once it is and at each change: the line at the start says only」
    // 「[Opus 5.6] where it will be looked for.」
    carry_at(buf.ptr, buf.length);
    if (buf[0 .. strlen(buf.ptr)] != saidAt_) {
        saidAt_ = buf[0 .. strlen(buf.ptr)].idup;
        said("mycelia: NATS is reached at %.*s\n", cast(int) saidAt_.length, saidAt_.ptr);
    }
    while (carry_heard(buf.ptr, buf.length)) {
        auto heard = buf[0 .. strlen(buf.ptr)];
        if (heard in heard_) continue;
        if (heard_.length >= 1024) heard_.clear();
        heard_[heard.idup] = true;
        said("mycelia: %.*s\n", cast(int) heard.length, heard.ptr);
    }
    carry_why(buf.ptr, buf.length);
    auto now = buf[0 .. strlen(buf.ptr)];
    if (now != saidWhy_) {
        saidWhy_ = now.idup;
        if (now.length) said("mycelia: %.*s\n", cast(int) now.length, now.ptr);
        else said("mycelia: what is released is taken from NATS again\n");
    }
}
