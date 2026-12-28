module mycelia;

import std.json : JSONValue, JSONType, parseJSON;

// "so, why would the part that asks the node, not be able to be its own tiny binary"
//
// mycelia is the one process on a machine that asks the node. Each pass it
// asks for the node's row and its news, draws the row as tmux reads it, and
// keeps that under home with the moment it asked; ground_tmux draws what is
// kept and asks nothing. The news goes into ground's store, where sky hands
// it to the session.

import tmux : RED, PLAIN;
import qntx : State;
import probe : Answer;

// How long between passes, and how old a kept row may be before mycelia is
// taken to have stopped: a pass that waits out every fetch's MAX_TIME is
// still well inside it.
enum PASS = 5;
enum SILENT = 60;

// "we dont need to do that many reqyests."
// "Every 30 s"
// 「[Opus 5.5] How often the node is asked for its row: a pass is two asks or more, and at every」
// 「[Opus 5.5] PASS it was 4 of the 5 in 10 seconds laye's edge lets one sender ask, mycelia's」
// 「[Opus 5.5] alone (2026-12-10: QNTX 429, Cloudflare 1015).」
enum ROW_EVERY = 30;

// 「[Opus 5.5] The row is due once ROW_EVERY has passed since it was last asked for, and not」
// 「[Opus 5.5] while a 429 holds the node.」
bool rowDue(long last, long now, long heldUntil) {
    return now >= heldUntil && (last <= 0 || now - last >= ROW_EVERY);
}

// "right now it seems like the way collected messages and release work quite well, like realtime."
// 「[Opus 5.6] laye said that what is collected changed: the row is looked at now, and no sooner than this」
// 「[Opus 5.6] after the last look, as laye's edge lets one sender ask 5 times in 10 seconds. Until it was」
// 「[Opus 5.6] looked at it stays owed: a pass that was out already may have read the row before the change.」
enum LOOKED_AGAIN = 3;

bool owedNow(bool owed, long last, long now, long heldUntil) {
    return owed && now >= heldUntil && now - last >= LOOKED_AGAIN;
}

private __gshared bool rowOwed;
private __gshared long rowAskedAt;
private __gshared const(char)[] rowHome;

private void lookNow() {
    import core.stdc.time : time;
    import pushed : changedLately;
    if (changedLately()) rowOwed = true;
    auto now = cast(long) time(null);
    if (rowHome is null || !owedNow(rowOwed, rowAskedAt, now, nodeHeldUntil)) return;
    if (!passStart(rowHome, now, now)) return;
    rowAskedAt = now;
    rowOwed = false;
}

// "3. Redial backs off, and on a 429 waits as long as C says."
// 「[Opus 5.5] Until when the node is not asked, as its last 429 said (probe.d heldUntilAfter).」
private __gshared long nodeHeldUntil;

private void heard(Answer answer) {
    import core.stdc.time : time;
    import probe : heldUntilAfter;
    auto until = heldUntilAfter(answer.status, answer.retryAfter, cast(long) time(null));
    if (until > nodeHeldUntil) nodeHeldUntil = until;
}

// Where the row is kept. ug's state lives beside it.
enum KEPT = ".local/state/ug/mycelia";

size_t keptPathInto(const(char)[] home, char[] dest) {
    if (home.length == 0 || home.length + KEPT.length + 2 > dest.length) return 0;
    size_t o = 0;
    foreach (c; home) dest[o++] = c;
    if (dest[o - 1] != '/') dest[o++] = '/';
    foreach (c; KEPT) dest[o++] = c;
    if (o < dest.length) dest[o] = 0;
    return o;
}

// The moment it asked, a newline, and the row.
size_t keptInto(long at, const(char)[] line, char[] dest) {
    size_t o = 0;
    char[24] d = 0;
    size_t dl = 0;
    long v = at;
    if (v <= 0) d[dl++] = '0';
    else while (v > 0 && dl < d.length) { d[dl++] = cast(char)('0' + v % 10); v /= 10; }
    foreach_reverse (i; 0 .. dl) if (o < dest.length) dest[o++] = d[i];
    if (o < dest.length) dest[o++] = '\n';
    foreach (c; line) if (o < dest.length) dest[o++] = c;
    return o;
}

struct Kept {
    long at;
    const(char)[] line;
}

// A stamp that is not a number is no pass.
Kept keptOf(const(char)[] text) {
    long v = 0;
    size_t i = 0;
    while (i < text.length && text[i] >= '0' && text[i] <= '9') {
        v = v * 10 + (text[i] - '0');
        i++;
    }
    if (i == 0 || i >= text.length || text[i] != '\n') return Kept(0, text[0 .. 0]);
    return Kept(v, text[i + 1 .. $]);
}

// mycelia has kept nothing for this long, or has never kept anything (-1).
size_t silentInto(long since, char[] dest) {
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }

    put(RED);
    put("mycelia silent");
    if (since >= 0) {
        long n;
        const(char)[] unit;
        if (since < 3600) { n = since / 60; unit = "minute"; }
        else if (since < 86400) { n = since / 3600; unit = "hour"; }
        else { n = since / 86400; unit = "day"; }

        put(" ");
        char[24] d = 0;
        size_t dl = 0;
        long v = n;
        if (v <= 0) d[dl++] = '0';
        else while (v > 0 && dl < d.length) { d[dl++] = cast(char)('0' + v % 10); v /= 10; }
        foreach_reverse (i; 0 .. dl) if (o < dest.length) dest[o++] = d[i];
        put(" ");
        put(unit);
        if (n != 1) put("s");
    }
    put(PLAIN);
    return o;
}

// "Today each mycelia pulls and mycelia pass is its own process and opens its own connection"
// "but this just sounds stupid."
// 「[Fable 5.2] A pass, asked from mycelia's own loop over the connection it keeps to the node」
// 「[Fable 5.2] (asks.d): the row, then the news, then each item of news not yet in ground's」
// 「[Fable 5.2] store, one after another, each started when the one before it is answered.」
// 「[Fable 5.2] The loop goes on answering ag meanwhile. One pass at a time: a pass still out」
// 「[Fable 5.2] is not started again.」
private struct Passing {
    bool out_;
    long now;
    const(char)[] home;
    const(char)[] focus;
    size_t n;         // of passLine, the row as it will be kept
    bool news;        // the node said its items, held in passItems
    size_t itemsLen;
    size_t p;         // of passPath, where the item being asked for is whole
    // "make it so the system cannot lie"
    // 「[Fable 5.2] How many items on the row this pass did not hand on, and why the first was」
    // 「[Fable 5.2] not: drawn on the row and said in the log, where it was passed over in silence.」
    int lost;
    const(char)[] lostWhy;
}

private void lose(const(char)[] why) {
    passing.lost++;
    if (passing.lostWhy.length == 0) passing.lostWhy = why;
}

private __gshared Passing passing;
private __gshared char[8192] passLine = void;
// 「[Fable 5.2] fetchThen answers out of one buffer, and each item's detail is asked into」
// 「[Fable 5.2] it: the items are copied out first, or they are walked while overwritten.」
private __gshared char[65536] passItems = void;
private __gshared char[512] passPath = void;

bool passStart(const(char)[] home, long now, long changedAt = 0) {
    import tmux : readFocus, rowPathInto;
    if (passing.out_) return false;
    passing = Passing.init;
    passing.out_ = true;
    passing.now = now;
    passing.home = home;
    passing.focus = readFocus(home);
    __gshared char[160] rowPath = void;
    // "but C was modified for a reaoson, the callers were being bad"
    // 「[Opus 5.5] The row is asked as JSON and drawn here: at laye's name C answers the row as JSON」
    // 「[Opus 5.5] whatever was asked, so a drawn row asked there was C's JSON, `{"items":[]}`, on the」
    // 「[Opus 5.5] bar since 2026-12-17. One ask a pass: the news is read off the same answer.」
    auto rp = rowPathInto(passing.focus, "json", rowPath[], changedAt);
    askRow(rowPath[0 .. rp]);
    return true;
}

private void askRow(const(char)[] path) {
    import probe : fetchThen, Answer;
    Answer notAsked;
    if (!fetchThen(passing.home, path, &rowAnswered, notAsked)) rowAnswered(notAsked);
}

// The row as this pass learned it from the node.
private void rowAnswered(Answer answer) {
    import probe : fetchThen;
    import qntx : State, standing;
    import statusline : lastAnswer, keepAnswer, QUIET;
    import tmux : clearFocus, drawnInto, isJson, oneLineInto, statusInto, stateInto, sinceInto;

    heard(answer);
    auto home = passing.home;
    auto now = passing.now;

    // A plugin the node no longer holds is not a row to keep asking for.
    if (passing.focus !is null && answer.status == 404) {
        clearFocus(home);
        passing.focus = null;
        askRow("/am/statusline?format=json");
        return;
    }

    auto dest = passLine[];
    size_t n = 0;
    if (answer.state == State.ok) {
        // What is kept stands in for the node's row through a short silence,
        // so a plugin's row is not what gets kept.
        passing.n = isJson(answer.body_) ? drawnInto(answer.body_, dest) : oneLineInto(answer.body_, dest);
        if (passing.focus is null) keepAnswer(home, now, dest[0 .. passing.n]);
        // The node answered, so it can be asked what it left for this token,
        // and each deploy is drawn on its plugin's name.
        //
        // 「[Fable 5.2] Asked for as the row's own token. The node files news under the person」
        // 「[Fable 5.2] a token speaks for, so what the ground token's push earned is found by」
        // 「[Fable 5.2] this one; the ground token itself cannot read the row.」
        if (passing.focus is null) return newsAnswered(answer);
        Answer notAsked;
        if (!fetchThen(home, "/am/statusline?format=json", &newsAnswered, notAsked)) newsAnswered(notAsked);
        return;
    } else if (answer.status > 0) {
        // The node answered and the answer was a refusal. That is not silence,
        // and it must not wait out the quiet window pretending it might pass.
        n = statusInto(answer.status, dest);
    } else if (standing(answer.state)) {
        // Nothing was sent, and nothing about waiting will change that.
        n = stateInto(answer.state, dest);
    } else {
        auto seen = lastAnswer(home);
        if (seen.at > 0) {
            auto silence = now - seen.at;
            if (silence < QUIET)
                n = oneLineInto(seen.body_, dest);
            else
                n = sinceInto(silence, dest);
        }
    }
    passing.n = n;
    passKept();
}

// What the node left for this token, written into ground's store once each so
// sky carries it to the session. The row is asked for as items rather than as
// the spelled line, because an id does not survive being drawn. An item that
// is already in the store costs one SELECT; a new one costs one more ask, for
// the whole of it, which is where the session it is for is named.
private void newsAnswered(Answer answer) {
    import qntx : State;
    import tmux : isJson;
    heard(answer);
    rowItems = null;
    rowAt = 0;
    if (answer.state == State.ok && isJson(answer.body_)) {
        size_t n = 0;
        foreach (c; answer.body_) { if (n >= passItems.length) break; passItems[n++] = c; }
        passing.itemsLen = n;
        passing.news = true;
        try {
            auto row = parseJSON(answer.body_);
            if (row.type == JSONType.object)
                if (auto items = "items" in row.objectNoRef)
                    if (items.type == JSONType.array) rowItems = items.arrayNoRef;
        } catch (Exception e) {
            lose("the row does not read as JSON, so nothing on it was read");
        }
    }
    nextItem();
}

// "its not even like it needs to be -betterC"
// 「[Fable 5.2] The items the node said this pass, as D's own JSON reader read them: mycelia」
// 「[Fable 5.2] walked the row by counting braces, and a brace in what a message said ended the」
// 「[Fable 5.2] walk (2026-12-03). Which item is next, and which is being asked for whole.」
private __gshared JSONValue[] rowItems;
private __gshared size_t rowAt;
private __gshared size_t rowAsked;
// 「[Fable 5.2] The items that stay on the row, each with the session here it was said to.」
private __gshared string[string] stays;

// 「[Fable 5.2] What an object says under a key, when that is text; else nothing.」
private const(char)[] textOf(ref JSONValue v, string key) {
    if (v.type != JSONType.object) return null;
    if (auto said = key in v.objectNoRef)
        if (said.type == JSONType.string) return said.str;
    return null;
}

// "we need to move on to completely using NATS"
// 「[Fable 5.2] laye says on the row of an item that NATS carries it (`over`). Where this mycelia takes」
// 「[Fable 5.2] from NATS, that item is handed on from NATS alone: the row draws it and asks for none of」
// 「[Fable 5.2] it. Handed on from both, whichever came first won, and laye heard of it from the row only.」
bool overNatsAlone(const(char)[] over, bool takes) {
    return takes && over == "nats";
}

// 「[Fable 5.2] The next item ground's store does not hold is asked for whole; with none」
// 「[Fable 5.2] left, the deploys are drawn over the row and the row is kept.」
private void nextItem() {
    import probe : fetchThen;
    import sql : newsSeen;
    import tmux : deploysOverInto;

    auto home = passing.home;
    auto body_ = passItems[0 .. passing.itemsLen];
    while (passing.news && rowAt < rowItems.length) {
        auto index = rowAt++;
        auto id = textOf(rowItems[index], "id");
        if (id.length == 0) continue;
        import carried : takes;
        if (overNatsAlone(textOf(rowItems[index], "over"), takes())) continue;
        // 「[Fable 5.2] Said to a session here that does not run: not asked for whole again until it does.」
        import camefrom : runs;
        if (auto session = id in stays) if (!runs(home, *session)) continue;
        const(char)[] unread;
        if (newsSeen(home, id, unread)) {
            if (unread.length > 0) lose(unread.idup);
            continue;
        }

        size_t p = 0;
        foreach (c; "/am/statusline/") passPath[p++] = c;
        foreach (c; id) {
            if (p + 1 >= passPath.length) break;
            if (c == '/' || c == '?' || c == '#' || c == '&' || c == ' ') continue;
            passPath[p++] = c;
        }
        passing.p = p;
        rowAsked = index;
        Answer notAsked;
        if (fetchThen(home, passPath[0 .. p], &itemAnswered, notAsked)) return;
        lose("the node was not asked for an item whole");
        // 「[Fable 5.2] Not asked: the item is not in the store, so the next pass asks for it.」
    }

    __gshared char[8192] over = void;
    auto on = deploysOverInto(passLine[0 .. passing.n], passing.news ? body_ : null, passing.now, over[]);
    foreach (i; 0 .. on) if (i < passLine.length) passLine[i] = over[i];
    passing.n = on < passLine.length ? on : passLine.length;
    lostSaid();
    passKept();
}

// 「[Fable 5.2] What this pass did not hand on, first on the row, in red, and in the log each」
// 「[Fable 5.2] time the count or the reason changes.」
private void lostSaid() {
    import tmux : RED, PLAIN;
    __gshared int saidLost;
    __gshared const(char)[] saidWhy;
    if (passing.lost != saidLost || passing.lostWhy != saidWhy) {
        import core.stdc.stdio : fprintf, stderr;
        if (passing.lost > 0)
            fprintf(stderr, "mycelia: %d on the row not handed on: %.*s\n", passing.lost, cast(int) passing.lostWhy.length, passing.lostWhy.ptr);
        else fprintf(stderr, "mycelia: everything on the row is handed on again\n");
        saidLost = passing.lost;
        saidWhy = passing.lostWhy;
    }
    if (passing.lost == 0) return;
    __gshared char[8192] row = void;
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < row.length) row[o++] = c; }
    put(RED);
    char[12] digits = void;
    size_t d = digits.length;
    auto n = passing.lost;
    do { digits[--d] = cast(char) ('0' + n % 10); n /= 10; } while (n > 0);
    put(digits[d .. $]);
    put(" not handed on: ");
    put(passing.lostWhy);
    put(PLAIN);
    put("  ");
    put(passLine[0 .. passing.n]);
    foreach (i; 0 .. o) passLine[i] = row[i];
    passing.n = o;
}

private void itemAnswered(Answer whole) {
    import qntx : State;
    heard(whole);
    if (whole.state == State.ok) leaveItem(whole.body_);
    else lose("the node did not give an item whole");
    nextItem();
}

// 「[Fable 5.2] One item of news, whole, left in ground's store for the session it is for.」
private void leaveItem(const(char)[] whole) {
    import sql : leaveNews;

    auto home = passing.home;
    auto path = passPath[0 .. passing.p];
    JSONValue said;
    try said = parseJSON(whole);
    catch (Exception e) {
        lose("the node gave an item whole that does not read as JSON");
        return;
    }
    auto id = textOf(rowItems[rowAsked], "id");

    auto session = textOf(said, "session");
    auto repo = textOf(said, "repo");

    // "AGENTS CAN TALK TO EACH OTHER BY THEIR NAME"
    // 「[Fable 5.2] What is said to a name is the session's that keeps the name. No」
    // 「[Fable 5.2] session here keeps it: it is another machine's, and is left on the」
    // 「[Fable 5.2] row for that machine's mycelia.」
    auto to = textOf(said, "to");
    __gshared char[128] keeper = void;
    if (session.length == 0 && to.length > 0) {
        import camefrom : runs, sessionOf;
        import named : sessionKeeping;
        // 「[Fable 5.2] By its key first: a fork has one, and may have no name.」
        auto kept = sessionOf(home, textOf(said, "did"), keeper[]);
        if (kept == 0) kept = sessionKeeping(home, to, keeper[]);
        if (kept == 0) return;
        session = keeper[0 .. kept];
        // "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
        // 「[Fable 5.2] In ground's store it would be handed over as the session starts, with nobody」
        // 「[Fable 5.2] asked. It stays on the row while the session does not run, and laye has it」
        // 「[Fable 5.2] wait again.」
        if (!runs(home, session)) {
            stays[id.idup] = session.idup;
            return;
        }
        stays.remove(id.idup);
    }

    // 「[Fable 5.2] What sky speaks: the conclusion, where, and the run to open.」
    // 「[Fable 5.2] As long as the store keeps (sql.d NEWS_BYTES): a message cut at」
    // 「[Fable 5.2] 1 KiB here reached Tether ending at point 4 of 4. One longer still」
    // 「[Fable 5.2] is said to be, with where it is whole, and is never cut quietly.」
    import sql : NEWS_BYTES;
    __gshared char[NEWS_BYTES] detail = void;
    size_t d = 0;
    bool full = false;
    void put(const(char)[] s) { foreach (c; s) { if (d < detail.length) detail[d++] = c; else full = true; } }
    auto name = textOf(rowItems[rowAsked], "name");
    auto note = textOf(rowItems[rowAsked], "note");
    if (name.length == 0) put("news"); else put(name);
    if (note.length > 0) { put(": "); put(note); }
    auto url = textOf(said, "url");
    if (url.length > 0) { put(" "); put(url); }
    if (full) {
        d = 0;
        full = false;
        put("this item is longer than mycelia keeps, and is whole at ");
        put(path);
        put(" on the node");
    }

    // 「[Fable 5.2] A null slice is empty: no session names the project, no repo is none.」
    const(char)[] why;
    if (!leaveNews(home, id, session, repo, detail[0 .. d], why)) lose(why.idup);
}

private void passKept() {
    keep(passing.home, passing.now, passLine[0 .. passing.n]);
    passing.out_ = false;
}

// "for knowing what is incoming"
// "and also what is outbound,"
// What agents said to an agent waits at the node until it is delivered or a
// person releases it (QNTX server/collected.go). mycelia keeps the node's
// answer whole, beside the row; who it is for and who said it are the
// reader's to pick out by DID.
enum COLLECTED = "/api/collected";
enum COLLECTED_KEPT = ".local/state/ug/collected";

size_t collectedPathInto(const(char)[] home, char[] dest) {
    if (home.length == 0 || home.length + COLLECTED_KEPT.length + 2 > dest.length) return 0;
    size_t o = 0;
    foreach (c; home) dest[o++] = c;
    if (dest[o - 1] != '/') dest[o++] = '/';
    foreach (c; COLLECTED_KEPT) dest[o++] = c;
    if (o < dest.length) dest[o] = 0;
    return o;
}

// What the node did not answer, in words: the status it chose, else the step
// that failed.
size_t refusedInto(State s, int status, char[] dest) {
    import qntx : word;
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }
    put("QNTX ");
    // The node answered, with more than fetch holds: fetch keeps none of a
    // body cut short, and the status alone read as a 200 refused.
    if (s == State.malformedBody && status == 200) {
        put("answered 200 with more than mycelia holds");
        return o;
    }
    if (status > 0) {
        char[12] d = 0;
        size_t dl = 0;
        int v = status;
        while (v > 0 && dl < d.length) { d[dl++] = cast(char)('0' + v % 10); v /= 10; }
        foreach_reverse (i; 0 .. dl) if (o < dest.length) dest[o++] = d[i];
    } else {
        put(word(s));
    }
    return o;
}

// "k is down because of it, we burnt through data budget"
// The node's answer for what is collected is the whole of it, every message
// waiting: 2,662,310 bytes on 2026-11-15, asked every pass, was about 1.9 GB
// an hour. It is asked once every COLLECTED_EVERY seconds, and right after a
// press, so ag shows what the person just did.
enum COLLECTED_EVERY = 300;

bool collectedDue(long last, long now, bool pressed) {
    return pressed || last <= 0 || now - last >= COLLECTED_EVERY;
}

// The node's answer when it gave one, else what went wrong, kept with the
// moment it was asked.
// 「[Fable 5.2] Started here and kept when the node has answered (asks.d); one at a time.」
private __gshared bool collecting;
private __gshared long collectingAt;
private __gshared const(char)[] collectingHome;

bool collectedPass(const(char)[] home, long now) {
    import probe : fetchThen, Lane;
    if (collecting) return false;
    collecting = true;
    collectingAt = now;
    collectingHome = home;
    Answer notAsked;
    if (!fetchThen(home, COLLECTED, &collectedAnswered, notAsked, Lane.collected)) collectedAnswered(notAsked);
    return true;
}

private void collectedAnswered(Answer answer) {
    heard(answer);
    __gshared char[512] path = void;
    auto n = collectedPathInto(collectingHome, path[]);
    collecting = false;
    if (answer.state == State.ok) {
        keepAt(path[0 .. n], collectingAt, answer.body_);
        return;
    }
    __gshared char[64] why = void;
    auto w = refusedInto(answer.state, answer.status, why[]);
    keepAt(path[0 .. n], collectingAt, why[0 .. w]);
}

// Written beside and moved over, so ground_tmux never reads half a row.
void keep(const(char)[] home, long now, const(char)[] line) {
    __gshared char[512] path = void;
    auto n = keptPathInto(home, path[]);
    keepAt(path[0 .. n], now, line);
}

// The moment and the text at path, written beside it and moved over.
void keepAt(const(char)[] at, long now, const(char)[] text_) {
    import core.stdc.stdio : fopen, fwrite, fclose, rename;
    import core.sys.posix.sys.stat : mkdir;

    __gshared char[512] path = void;
    auto n = at.length;
    if (n == 0 || n + 6 > path.length) return;
    foreach (i, c; at) path[i] = c;
    path[n] = 0;
    // 「[Opus 5.5] Every folder on the way, as mkdir -p makes them: a fresh home has no」
    // 「[Opus 5.5] ~/.local/state, and the row was kept nowhere (the release proof, 2026-12-07).」
    foreach (i; 1 .. n) {
        if (path[i] != '/') continue;
        path[i] = 0;
        mkdir(&path[0], 493); // 0755
        path[i] = '/';
    }
    __gshared char[520] beside = void;
    foreach (i; 0 .. n) beside[i] = path[i];
    foreach (i, c; ".new") beside[n + i] = c;
    beside[n + 4] = 0;

    // As large as the most fetch answers with, and the stamp before it.
    import probe : BODY_BYTES;
    __gshared char[BODY_BYTES + 32] text = void;
    auto t = keptInto(now, text_, text[]);
    auto f = fopen(&beside[0], "wb");
    if (f is null) return;
    // 「[Fable 5.2] What mycelia keeps is its person's: nobody else on the machine reads it.」
    {
        import core.stdc.stdio : fileno;
        import core.sys.posix.sys.stat : fchmod;
        fchmod(fileno(f), 384); // 0600
    }
    fwrite(text.ptr, 1, t, f);
    fclose(f);
    rename(&beside[0], &path[0]);
}

// What ground_tmux reads. Nothing kept is a Kept at 0.
Kept readKept(const(char)[] home) {
    import core.stdc.stdio : fopen, fread, fclose;
    __gshared char[512] path = void;
    if (keptPathInto(home, path[]) == 0) return Kept(0, null);
    auto f = fopen(&path[0], "rb");
    if (f is null) return Kept(0, null);
    __gshared char[8256] buf = void;
    auto n = fread(&buf[0], 1, buf.length, f);
    fclose(f);
    return keptOf(buf[0 .. n]);
}

// "mycelia connect needs to also be a thing"
// With no verb mycelia asks the node, pass after pass. connect sends the
// person home for the passkey, and the mycelia that is running collects the
// session the node sends back.
// "nothing about ground or mycelia or laye or QNTX demands it to be custom compiled for their standard users"
// 「[Opus 5.5] version says which release this binary is, so a standard user, and the release」
// 「[Opus 5.5] job proving its own asset, see it start.」
enum Verb { ask, connect, serves, released, runs, behind, activity, carry, incident, pull, room, sealKey, seal, unknown }

Verb verbOf(const(char)[] verb) {
    if (verb.length == 0) return Verb.ask;
    if (verb == "connect") return Verb.connect;
    if (verb == "serves") return Verb.serves;
    if (verb == "version") return Verb.released;
    if (verb == "runs") return Verb.runs;
    if (verb == "behind") return Verb.behind;
    if (verb == "activity") return Verb.activity;
    if (verb == "carry") return Verb.carry;
    if (verb == "incident") return Verb.incident;
    if (verb == "pull") return Verb.pull;
    if (verb == "room") return Verb.room;
    if (verb == "seal-key") return Verb.sealKey;
    if (verb == "seal") return Verb.seal;
    return Verb.unknown;
}

// "kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"
// A press is the person's, made in the session the person holds (QNTX
// ADR-060); a key the person said yes to is an agent's, by design (QNTX
// itsOwnDID). mycelia is a door onto the node, as the app is, named in the
// node's am.toml rp_origins: the passkey is done at home, the node sends the
// browser back here with a ticket, and the ticket buys the session once
// (QNTX server/auth/homeward.go).
enum DOOR = "mycelia://door";
private enum DOOR_QUERY = "door=mycelia%3A%2F%2Fdoor";

// Where the browser goes for the passkey: the node's way home, or laye's door
// (laye mycelia_door.rs). 0 when nowhere is named.
size_t homeUrlInto(const(char)[] host, char[] dest, bool atLaye = false) {
    if (host.length == 0) return 0;
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }
    put(host);
    put(atLaye ? "/laye/door/home?" : "/auth/door/home?");
    put(DOOR_QUERY);
    if (o < dest.length) dest[o] = 0;
    return o;
}

// The ticket the node sent the browser back with: door?home=<ticket>. A
// ticket is base64url, so it stands as it is. Empty for anything that is not
// mycelia's door or carries none.
const(char)[] ticketOf(const(char)[] url) {
    if (url.length <= DOOR.length || url[0 .. DOOR.length] != DOOR || url[DOOR.length] != '?')
        return url[0 .. 0];
    auto query = url[DOOR.length + 1 .. $];
    size_t at = 0;
    while (at < query.length) {
        size_t end = at;
        while (end < query.length && query[end] != '&') end++;
        enum key = "home=";
        if (end - at > key.length && query[at .. at + key.length] == key) return query[at + key.length .. end];
        at = end + 1;
    }
    return url[0 .. 0];
}

// Where the ticket is spent for the session, naming the door it was for.
size_t resultUrlInto(const(char)[] host, const(char)[] ticket, char[] dest, bool atLaye = false) {
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }
    put(host);
    put(atLaye ? "/laye/door/home/result?home=" : "/auth/door/home/result?home=");
    put(ticket);
    put("&");
    put(DOOR_QUERY);
    if (o < dest.length) dest[o] = 0;
    return o;
}

// What mycelia says of the session it collected, or why it did not: the
// moment and the words, never the session, which is in the Keychain alone.
enum SESSION_SAID = ".local/state/ug/session";

// 「[Opus 5.5] Where mycelia connect asks the running mycelia for its door's address.」
enum HOME_PATH = "/home";

size_t sessionSaidPathInto(const(char)[] home, char[] dest) {
    if (home.length == 0 || home.length + SESSION_SAID.length + 2 > dest.length) return 0;
    size_t o = 0;
    foreach (c; home) dest[o++] = c;
    if (dest[o - 1] != '/') dest[o++] = '/';
    foreach (c; SESSION_SAID) dest[o++] = c;
    if (o < dest.length) dest[o] = 0;
    return o;
}

// What a press asks mycelia to make in the person's session, over a socket
// only the person's user opens: the path on the first line, the body after
// it. Only what a person does with what is collected is made there; mycelia
// asks the node for the rest with ground's own key. The browser coming back to
// the door is handed over the same socket, as `door` and the url.
enum SOCKET = ".local/state/ug/mycelia.sock";
enum DOOR_PATH = "door";

// "This needs to be Mycelia"
// 「[Opus 5.5] What the machine has now, asked of mycelia's socket on a line of its own: what」
// 「[Opus 5.5] mycelia holds from its last reading (machine.d saidInto). ramen asks it.」
enum MACHINE_PATH = "machine";

// "make per-process memory observable on q"
// 「[Opus 5.5] The largest processes, as the socket answers `processes` (machine.d processesSaidInto).」
enum PROCESSES_PATH = "processes";

// "let's just have the data directly from the kernel, so other systems can be made to be more reactive to it as a constrained resource."
// 「[Opus 5.5] What worked most, units and processes, as the socket answers `cpu` (machine.d workedSaidInto).」
enum CPU_PATH = "cpu";

// "what does it mean for anything to run on this machine"
// "while i say Mycelia owns it"
// 「[Fable 5.2] What runs on this machine as mycelia put it, as the socket answers `runs` (puts.d runsOf).」
enum RUNS_PATH = "runs";

// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
// 「[Fable 5.2] A pull request asked of mycelia to run, by its number on the line after; or main (puts.d pullNow).」
enum PULL_PATH = "pull";

struct Press {
    const(char)[] path;
    const(char)[] body_;
}

Press pressOf(const(char)[] asked) {
    foreach (i, c; asked)
        if (c == '\n') return Press(asked[0 .. i], asked[i + 1 .. $]);
    return Press(asked[0 .. 0], asked[0 .. 0]);
}

bool pressAllowed(const(char)[] path) {
    foreach (sigil; ["release", "into", "hold", "later", "cancel", "edit"]) {
        enum prefix = "/api/collected/";
        if (path.length == prefix.length + sigil.length && path[0 .. prefix.length] == prefix
            && path[prefix.length .. $] == sigil) return true;
    }
    return false;
}

// "ag's presses go to laye, through a laye door for mycelia."
// A press as ag asks it, /api/collected/<act>, made at laye: /laye/collected/<act>,
// whose body laye reads as the node's. 0 for a path that is no press.
size_t layePressUrlInto(const(char)[] laye, const(char)[] path, char[] dest) {
    enum prefix = "/api/collected/";
    if (!pressAllowed(path)) return 0;
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }
    put(laye);
    put("/laye/collected/");
    put(path[prefix.length .. $]);
    if (o < dest.length) dest[o] = 0;
    return o;
}

// What is collected, at laye, as the person's door session reads it.
enum LAYE_COLLECTED = "/laye/collected";

// "yes, build that"
// A press is a click in ag, asked over the socket as HTTP with the secret ag
// was given when the person paired it, once, with a finger. What the request
// carries, read without the GC: method and path, the secret, the body.
struct Request {
    bool http;
    const(char)[] path;
    const(char)[] secret;
    const(char)[] body_;
}

private bool sameFolded(const(char)[] a, const(char)[] b) {
    if (a.length != b.length) return false;
    foreach (i; 0 .. a.length) {
        char x = a[i], y = b[i];
        if (x >= 'A' && x <= 'Z') x = cast(char)(x + 32);
        if (y >= 'A' && y <= 'Z') y = cast(char)(y + 32);
        if (x != y) return false;
    }
    return true;
}

Request requestOf(const(char)[] asked) {
    Request r;
    enum post = "POST ";
    if (asked.length < post.length || asked[0 .. post.length] != post) return r;
    size_t end = post.length;
    while (end < asked.length && asked[end] != ' ' && asked[end] != '\r' && asked[end] != '\n') end++;
    r.path = asked[post.length .. end];
    // The headers, a line each, to the empty line; the body after it.
    size_t at = end;
    while (at < asked.length && asked[at] != '\n') at++;
    at++;
    while (at < asked.length) {
        size_t eol = at;
        while (eol < asked.length && asked[eol] != '\n') eol++;
        auto line = asked[at .. eol];
        if (line.length > 0 && line[$ - 1] == '\r') line = line[0 .. $ - 1];
        at = eol + 1;
        if (line.length == 0) {
            r.http = true;
            r.body_ = at <= asked.length ? asked[at .. $] : asked[$ .. $];
            return r;
        }
        size_t colon = 0;
        while (colon < line.length && line[colon] != ':') colon++;
        if (colon < line.length && sameFolded(line[0 .. colon], "x-ag-secret")) {
            auto v = line[colon + 1 .. $];
            while (v.length > 0 && v[0] == ' ') v = v[1 .. $];
            r.secret = v;
        }
    }
    return r;
}

// What makes a press in the person's session, and what collects the session
// at the door: given by the binary that holds the session, so only mycelia's
// 「[Fable 5.2] own carries the Keychain.」
//
// "its loop can stall ?"
// 「[Fable 5.2] Each was waited for in the loop: a press up to 60 s on laye, the door 30 s,」
// 「[Fable 5.2] pairing until the person's finger. Nothing else was answered meanwhile, and」
// 「[Fable 5.2] with 128 callers waiting the next was refused (l, 2026-12-03 15:29). Each is」
// 「[Fable 5.2] handed its caller now and starts what it asks: true when the caller is its」
// 「[Fable 5.2] own to answer and close once that ends; false when it took nothing, with」
// 「[Fable 5.2] what to answer in reply, the status on the first line and the body after.」
import zbuf : ZBuf;
import refused : Reply, notPaired, refusedHere;
alias Presses = bool function(const(char)[] path, const(char)[] body_, int client, ref Reply reply);
alias Doors = bool function(const(char)[] url, int client, ref Reply reply);

// "mycelia could not ask the node: laye 401"
// 「[Fable 5.2] A press was made in the person's session, or the door collected one: what is」
// 「[Fable 5.2] collected is read again at once, not after the five minutes the last read waits out.」
private __gshared bool pressMade;
void pressWasMade() { pressMade = true; }

// 「[Fable 5.2] What the binary moves along each time the loop does: an answer that came」
// 「[Fable 5.2] from the person and not from a node (bin/mycelia.d pairTurn).」
alias Turns = void function();
__gshared Turns alsoTurn;

// 「[Fable 5.2] How long a caller has to say what it asks, and to take its answer: one that」
// 「[Fable 5.2] connects and says nothing held the loop for as long as it stayed.」
enum CALLER_SECONDS = 2;
// What is collected, asked of laye in the person's session and kept where ag
// reads it; given by the binary that holds the session.
// 「[Fable 5.2] False when it was not asked because the ask before it is still out: what」
// 「[Fable 5.2] was wanted is then still owed, and is asked for again the next pass.」
alias Collects = bool function(const(char)[] home, long now);

// The socket, made owner-only. -1 when it could not be.
private int listenAt(const(char)[] home) {
    import core.sys.posix.sys.socket : socket, bind, listen, AF_UNIX, SOCK_STREAM, sockaddr;
    import core.sys.posix.sys.un : sockaddr_un;
    import core.sys.posix.unistd : unlink, close;
    import core.sys.posix.sys.stat : chmod;
    __gshared char[104] path = 0;
    if (home.length + SOCKET.length + 2 > path.length) return -1;
    size_t o = 0;
    foreach (c; home) path[o++] = c;
    if (path[o - 1] != '/') path[o++] = '/';
    foreach (c; SOCKET) path[o++] = c;
    path[o] = 0;
    // 「[Fable 5.2] Every folder on the way, as keepAt makes them: on a home with no」
    // 「[Fable 5.2] ~/.local/state/ug the socket was bound nowhere, and nothing said so (the」
    // 「[Fable 5.2] release proof, 2026-12-12: "no mycelia runs for this user on this machine",」
    // 「[Fable 5.2] of one that ran).」
    {
        import core.sys.posix.sys.stat : mkdir;
        foreach (i; 1 .. o) {
            if (path[i] != '/') continue;
            path[i] = 0;
            mkdir(&path[0], 493); // 0755
            path[i] = '/';
        }
    }
    unlink(&path[0]);
    // How many askers wait while mycelia is asking the node: it answers them
    // between its passes, and with room for 4 the fifth was refused. Every
    // session's ag asks every five seconds, and a pass takes as long as the
    // node does (2026-11-26: 35 of 100 refused while the node's row waited on
    // a peer that did not answer).
    enum WAITING = 128;
    auto fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -1;
    sockaddr_un at;
    at.sun_family = AF_UNIX;
    foreach (i; 0 .. o + 1) at.sun_path[i] = cast(byte) path[i];
    if (bind(fd, cast(sockaddr*) &at, cast(uint) sockaddr_un.sizeof) != 0 || chmod(&path[0], 384) != 0 || listen(fd, WAITING) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

// The secrets ag was given when the person paired it, each with a finger:
// held while mycelia runs, and kept in mycelia's Keychain group alone (touch.c
// touch_keep_paired), which only this signed binary reads, so a restart asks
// no finger again (laye PLAN.md P2P2A2A_A_004_06).
__gshared char[64][16] paired;
__gshared size_t pairedCount;
// "keeps asking me for my finger over n over again"
// When each was last presented, counted in presentations. With all sixteen
// held, a new one took the first one's place every time, so each session
// paired put out the one paired before it, which asked for a finger again
// (2026-11-26: 24 pairings and "none of the 16 paired" six times in one log).
__gshared ulong[16] pairedUsed;
__gshared ulong pairedClock;

// Where a new secret is kept: the next free place, or, with every place
// held, the place of the one longest unpresented: a session that ended
// presents nothing, and a live one presents itself every few seconds.
size_t placeFor(size_t held, const(ulong)[] used) {
    if (held < used.length) return held;
    size_t at = 0;
    foreach (i; 1 .. used.length) if (used[i] < used[at]) at = i;
    return at;
}

void keepSecret(const(char)[] secret) {
    if (secret.length != 64) return;
    auto at = placeFor(pairedCount, pairedUsed[]);
    if (at == pairedCount) pairedCount++;
    foreach (i, c; secret) paired[at][i] = c;
    pairedUsed[at] = ++pairedClock;
}

// Every secret held, one after another, as they are kept.
const(char)[] pairedBytes() {
    return (cast(char*) paired.ptr)[0 .. pairedCount * 64];
}

// The secrets kept before, held again: each 64 bytes of what was kept.
void restoreSecrets(const(char)[] kept) {
    for (size_t at = 0; at + 64 <= kept.length; at += 64) keepSecret(kept[at .. at + 64]);
}

bool heldSecret(const(char)[] secret) {
    if (secret.length != 64) return false;
    foreach (i; 0 .. pairedCount) if (paired[i][] == secret) {
        pairedUsed[i] = ++pairedClock;
        return true;
    }
    return false;
}

// Asks the person, with a finger, to pair ag; answers "200" and the secret,
// or "0" and why.
alias Pairs = bool function(int client, ref Reply reply);

// "repo pills with pr per repo in it"
// 「[Opus 5.5] What ag asks at PULLS_PATH: the open pull requests its session is part of, as」
// 「[Opus 5.5] Provenance answers them. bin/mycelia.d hands the asking in as it starts.」
enum PULLS_PATH = "/pulls";
// 「[Fable 5.2] Provenance takes 12 s an ask, and mycelia answers one connection at a time: the」
// 「[Fable 5.2] asking is handed the client, starts the ask in mycelia's loop (asks.d), and」
// 「[Fable 5.2] answers the client when Provenance has, so nothing else waits on it. True when」
// 「[Fable 5.2] the client is the asking's to answer and close; false when it was not taken,」
// 「[Fable 5.2] said in reply.」
alias Pulls = bool function(const(char)[] session, int client, ref Reply reply);
__gshared Pulls pullsAsked;

// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] What ag asks at LINES_PATH: Provenance's lines (QNTX-Provenance scening.go), every」
// 「[Opus 5.5] session of the namespace, ag drawing its own. Handed in as pulls is, and answered」
// 「[Opus 5.5] the same way: true when the client is the asking's to answer and close.」
enum LINES_PATH = "/lines";
alias Lines = bool function(const(char)[] session, int client, ref Reply reply);

// 「[Opus 5.5] The session's own object in Provenance's lines, null where they hold none: ag is」
// 「[Opus 5.5] handed this alone, as all of them were 5670510 bytes, over the 4194304 a plugin」
// 「[Opus 5.5] may be handed (ag's pane, 2026-12-05).」
const(char)[] sessionOf(const(char)[] scene, const(char)[] session) {
    import statusline : nextObject;
    import json : jsonString;
    enum key = `"sessions":[`;
    size_t at = 0;
    while (at + key.length <= scene.length && scene[at .. at + key.length] != key) at++;
    if (at + key.length > scene.length) return null;
    at += key.length;
    while (true) {
        while (at < scene.length && (scene[at] == ' ' || scene[at] == ',' || scene[at] == '\n')) at++;
        if (at >= scene.length || scene[at] != '{') return null;
        auto span = nextObject(scene, at);
        if (!span.ok) return null;
        auto obj = scene[span.start .. span.end];
        if (jsonString(obj, "id") == session) return obj;
        at = span.end;
    }
}
__gshared Lines linesAsked;

// How many bytes an HTTP request holds in all, once its headers are read; 0
// while they are not.
private size_t wholeOf(const(char)[] got) {
    foreach (i; 0 .. got.length) {
        if (i + 4 > got.length || got[i .. i + 4] != "\r\n\r\n") continue;
        size_t length = 0;
        enum key = "content-length:";
        foreach (j; 0 .. i) {
            if (j + key.length > i || !sameFolded(got[j .. j + key.length], key)) continue;
            auto k = j + key.length;
            while (k < i && got[k] == ' ') k++;
            while (k < i && got[k] >= '0' && got[k] <= '9') length = length * 10 + (got[k++] - '0');
            break;
        }
        return i + 4 + length;
    }
    return 0;
}

// "what do you think of the idea to move ag to mycelia?"
// "so its like a mushroom that pop's up, and that is ag in a sense."
// "like, ag is just spores"
//
// What ag draws, asked of mycelia by ag itself, paired with the person's
// finger: the session's own DID, from the key ground keeps for it, and what
// mycelia keeps of laye's collections, whole, for ag to sort.
enum AG_COLLECTED = "/collected";

// The session id ag names, as Claude Code writes one: hex and dashes.
bool aSession(const(char)[] id) {
    if (id.length == 0 || id.length > 64) return false;
    foreach (c; id)
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || c == '-')) return false;
    return true;
}

// 「[Fable 5.2] The whole answer to ag: "200", the session's DID, the sessions it came from」
// 「[Fable 5.2] before the kept file's stamp, and the kept file, a line each; or "0" and why not.」
private size_t agCollectedInto(const(char)[] home, const(char)[] body_, char[] dest) {
    import core.sys.posix.fcntl : open, O_RDONLY;
    import core.sys.posix.unistd : read, close;
    import json : jsonString;
    import sacred_error : SacredError;
    import signed : keptKey, putDID, putError;
    size_t o = 0;
    void put(const(char)[] t) { foreach (c; t) if (o < dest.length) dest[o++] = c; }
    auto session = jsonString(body_, "session");
    if (!aSession(session)) { put("0\nag names its session, as Claude Code writes its id"); return o; }
    char[1024] keyPath = 0;
    size_t k = 0;
    foreach (part; [home, "/.qntx/sessions/", session, "/key"])
        foreach (c; part) if (k + 1 < keyPath.length) keyPath[k++] = c;
    SacredError unkept;
    scope (exit) unkept.release();
    auto key = keptKey(keyPath.ptr, unkept);
    if (!key.held) {
        ZBuf why;
        putError(why, unkept);
        put("0\nground keeps no key for this session: ");
        put(why.slice());
        return o;
    }
    ZBuf did;
    putDID(did, key.public_);
    char[512] kept = 0;
    auto cp = collectedPathInto(home, kept[]);
    put("200\n");
    put(did.slice());
    put("\n");
    // 「[Fable 5.2] Before the stamp of what is kept, on its line: the sessions this one came from.」
    import camefrom : cameFromInto;
    ZBuf before;
    cameFromInto(before, home, session);
    put(before.slice());
    if (cp == 0) return o;
    auto fd = open(kept.ptr, O_RDONLY);
    if (fd < 0) return o;
    scope (exit) close(fd);
    while (o < dest.length) {
        auto got = read(fd, &dest[o], dest.length - o);
        if (got <= 0) break;
        o += got;
    }
    return o;
}

__gshared const(char)[] agHome;

// Waits up to seconds for presses, answering each as it comes. True when a
// press was made in the person's session.
private bool waitPresses(int fd, int seconds, Presses presses, Doors doors, Pairs pairs) {
    import asks : waitAsks, turn;
    import held : nowAt;
    import core.sys.posix.sys.socket : accept;
    import core.sys.posix.unistd : read, write, close;
    import core.stdc.time : time;
    auto until = time(null) + seconds;
    while (true) {
        // 「[Fable 5.2] What mycelia has out at the node moves here, between the presses: an ask」
        // 「[Fable 5.2] that ended is handed to what asked it, and the wait is for either.」
        // 「[Fable 5.2] This is the one place mycelia waits.」
        nowAt("took in what it had asked for");
        turn();
        if (alsoTurn !is null) alsoTurn();
        lookNow();
        auto left = until - time(null);
        if (left <= 0) {
            auto pressed = pressMade;
            pressMade = false;
            return pressed;
        }
        nowAt("waited for a call", left);
        // 「[Opus 5.6] A row that is owed is looked at as soon as it may be, and not after the whole wait.」
        auto called = waitAsks(fd, rowOwed ? 1000 : cast(int) left * 1000);
        nowAt("took in what it had asked for");
        turn();
        if (alsoTurn !is null) alsoTurn();
        if (!called) continue;
        nowAt("answered a call at its socket");
        auto c = accept(fd, null, null);
        if (c < 0) continue;
        import core.sys.posix.sys.socket : setsockopt, SOL_SOCKET, SO_RCVTIMEO, SO_SNDTIMEO;
        import core.sys.posix.sys.time : timeval;
        import machine : machine_seconds;
        {
            timeval limit;
            limit.tv_sec = CALLER_SECONDS;
            setsockopt(c, SOL_SOCKET, SO_SNDTIMEO, &limit, timeval.sizeof);
        }
        // 「[Fable 5.2] CALLER_SECONDS is for the whole of what a caller sends, not for each」
        // 「[Fable 5.2] part of it: one that sends a byte a second is left as one that sends none.」
        auto callerUntil = machine_seconds() + CALLER_SECONDS;
        __gshared char[65536] asked = void;
        size_t n = 0;
        while (n < asked.length) {
            auto leftToSend = callerUntil - machine_seconds();
            if (leftToSend <= 0) break;
            timeval limit;
            limit.tv_sec = cast(typeof(limit.tv_sec)) leftToSend;
            limit.tv_usec = cast(typeof(limit.tv_usec)) ((leftToSend - cast(long) leftToSend) * 1_000_000);
            if (limit.tv_sec == 0 && limit.tv_usec == 0) limit.tv_usec = 1;
            setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &limit, timeval.sizeof);
            auto got = read(c, &asked[n], asked.length - n);
            if (got <= 0) break;
            n += got;
            // HTTP is read to its length: its caller waits for the answer.
            auto whole = n >= 5 && asked[0 .. 5] == "POST " ? wholeOf(asked[0 .. n]) : 0;
            if (whole > 0 && n >= whole) break;
        }
        __gshared Reply reply;
        reply.reset();
        auto req = requestOf(asked[0 .. n]);
        if (req.http) {
            if (req.path == "/pair") {
                if (pairs is null) refusedHere(reply, req.path, "ag was not paired", "this mycelia pairs nothing");
                else if (pairs(c, reply)) continue;
            } else if (req.path == HOME_PATH) {
                // "why isnt it one?"
                // 「[Opus 5.5] Where this mycelia's door is, by its own LAYE_HOST: mycelia connect」
                // 「[Opus 5.5] read its shell's, and sent the person to QNTX's door while this」
                // 「[Opus 5.5] mycelia spent the ticket at laye's (2026-11-28, 22:20: laye 404,」
                // 「[Opus 5.5] no session is held for this ticket).」
                import probe : host, laye;
                __gshared char[512] at = void;
                auto homeLen = laye() !is null ? homeUrlInto(laye(), at[], true) : homeUrlInto(host(), at[]);
                if (homeLen == 0) refusedHere(reply, req.path, "no node is named to sign in to", "this mycelia has no LAYE_HOST and no node");
                else {
                    reply.put("200\n");
                    reply.put(at[0 .. homeLen]);
                }
            } else if (!heldSecret(req.secret)) {
                // Said in mycelia's log, so a finger asked again has its cause on record.
                import said : said;
                said("mycelia: a press on %.*s was refused: its secret (%d bytes) is none of the %d paired\n",
                    cast(int) req.path.length, req.path.ptr, cast(int) req.secret.length, cast(int) pairedCount);
                notPaired(reply, req.path, req.secret.length, pairedCount);
            } else if (req.path == PULLS_PATH) {
                import json : jsonString;
                auto session = jsonString(req.body_, "session");
                if (!aSession(session)) refusedHere(reply, req.path, "the pull requests were not asked", "ag names its session, as Claude Code writes its id");
                else if (pullsAsked is null) refusedHere(reply, req.path, "the pull requests were not asked", "this mycelia asks nobody for them");
                else if (pullsAsked(session, c, reply)) continue;
            } else if (req.path == LINES_PATH) {
                import json : jsonString;
                auto session = jsonString(req.body_, "session");
                if (!aSession(session)) refusedHere(reply, req.path, "the lines were not asked", "ag names its session, as Claude Code writes its id");
                else if (linesAsked is null) refusedHere(reply, req.path, "the lines were not asked", "this mycelia asks nobody for them");
                else if (linesAsked(session, c, reply)) continue;
            } else if (req.path == AG_COLLECTED) {
                // Answered whole here: what mycelia keeps is longer than a reply holds.
                __gshared char[4 << 20] answer = void;
                auto len = agCollectedInto(agHome, req.body_, answer[]);
                __gshared ZBuf agHead;
                agHead.reset();
                agHead.put("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: close\r\nContent-Length: ");
                agHead.putUint(len);
                agHead.put("\r\n\r\n");
                write(c, agHead.ptr(), agHead.len);
                write(c, answer.ptr, len);
                close(c);
                continue;
            } else if (!pressAllowed(req.path)) {
                refusedHere(reply, req.path, "mycelia makes in the person's session only what a person does with what is collected",
                    req.path);
            } else if (presses is null) {
                refusedHere(reply, req.path, "this mycelia holds no person's session", "it was started without one");
            } else if (presses(req.path, req.body_, c, reply)) continue;
            __gshared ZBuf head;
            head.reset();
            head.put("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nConnection: close\r\nContent-Length: ");
            head.putUint(reply.len);
            head.put("\r\n\r\n");
            write(c, head.ptr(), head.len);
            write(c, reply.ptr(), reply.len);
            close(c);
            continue;
        }
        auto press = pressOf(asked[0 .. n]);
        if (press.path == DOOR_PATH) {
            if (doors is null) reply.put("0\nthis mycelia is no door");
            else if (doors(press.body_, c, reply)) continue;
        } else if (press.path == MACHINE_PATH) {
            import machine : machineNow, saidInto;
            __gshared char[1024] machineSaid = void;
            auto now = machineNow();
            reply.put(machineSaid[0 .. saidInto(now, machineSaid[])]);
        } else if (press.path == PROCESSES_PATH) {
            import machine : processesNowInto;
            __gshared char[4096] processesSaid = void;
            reply.put(processesSaid[0 .. processesNowInto(processesSaid[])]);
        } else if (press.path == CPU_PATH) {
            import machine : workedNowInto;
            __gshared char[8192] workedSaid = void;
            reply.put(workedSaid[0 .. workedNowInto(workedSaid[])]);
        } else if (press.path == RUNS_PATH) {
            import puts : runsNow;
            reply.put(runsNow());
        } else if (press.path == PULL_PATH) {
            import puts : pullNow;
            reply.put(pullNow(press.body_));
        } else {
            // "BUT AG WOULD KNOW, RIGHT ?"
            reply.put("0\na press is a click in ag, and this was asked of mycelia's socket by something else");
        }
        write(c, reply.ptr(), reply.len);
        close(c);
    }
}

// The whole of mycelia: a pass, kept, then a wait for presses, until it is stopped.
int myceliaMain(const(char)[] home, Presses presses = null, Doors doors = null, Pairs pairs = null,
                Collects collects = null) {
    import core.stdc.time : time;
    import probe : laye;
    // Before anything is answered: a client that goes does not end mycelia.
    {
        import unbroken : unbroken;
        unbroken();
    }
    auto fd = listenAt(home);
    if (fd < 0) {
        import core.stdc.errno : errno;
        import core.stdc.string : strerror;
        import said : said;
        said("mycelia: its socket (~/%.*s) could not be opened: %s; nothing asked of it is answered\n",
            cast(int) SOCKET.length, SOCKET.ptr, strerror(errno));
    }
    {
        import core.sys.posix.unistd : getuid;
        import said : said;
        import says : answers, doorOf, openAt;
        auto path = doorOf(home, getuid());
        string why;
        auto door = openAt(path, why);
        if (door >= 0 && !answers(door)) {
            door = -1;
            why = "no thread was made for it";
        }
        if (door < 0) said("mycelia: what this machine says is said to no caller: %.*s could not be opened: %.*s\n",
            cast(int) path.length, path.ptr, cast(int) why.length, why.ptr);
        else said("mycelia: what this machine says is said to whoever calls at %.*s\n", cast(int) path.length, path.ptr);
    }
    agHome = home;
    long collectedAt = 0;
    bool pressed = false;
    // "it needs to move to laye anyways"
    {
        import puts : buryTheDead;
        import said : said;
        if (auto dead = buryTheDead()) said("mycelia: buried %d dead children of the mycelia this was before\n", dead);
    }
    // Where a laye is named, what is collected is asked of it, in the
    // person's session, and neither the node nor the node's etcd is.
    bool atLaye = laye() !is null && collects !is null;
    // "our gap is kv"
    // Where an etcd is named, what is collected is watched there (etcd.d),
    // and a thread of its own keeps it; the passes ask the node for it no more.
    // "regardless of policy, we are being terribly inefficient"
    // 「[Opus 5.6] Neither is asked before a session ran here or ag pressed: ag and ground read what is」
    // 「[Opus 5.6] collected in one. A machine names an etcd for more than this (deploys.d, running.d), and」
    // 「[Opus 5.6] two that nobody reads on asked for it every five seconds. At laye it is asked as before.」
    bool watched = false;
    bool readHere = atLaye;
    if (!readHere) {
        import camefrom : anyRuns;
        import etcd : forget;
        __gshared char[512] old = void;
        if (!anyRuns(home)) forget(old[0 .. collectedPathInto(home, old[])]);
    }
    {
        import backlog : placesFrom;
        placesFrom();
    }
    // "dq {node} {project} {PR}"
    // 「[Opus 5.5] A deploy asked of this machine in the cluster's etcd (deploys.d).」
    {
        import deploys : deploysFrom;
        deploysFrom();
    }
    // "set our own limiter, and see where things would fail first."
    {
        import sent : sentFrom;
        sentFrom(home);
    }
    // "i want things that are overdue like that to still end up in ag for me to release when i start that session again"
    {
        import running : runningFrom;
        runningFrom(home);
    }
    // "Just use NATS"
    {
        import carried : carriedFrom;
        carriedFrom(home);
    }
    // "while i say Mycelia owns it"
    // 「[Fable 5.2] What runs here as mycelia is mycelia's to put (puts.d): asked in a thread of its own.」
    {
        import puts : putsFrom;
        putsFrom();
    }
    // "Tell Weft that it needs to make Mycelia agnostic, it should not contain default config like this, or contain knowledge of our machines"
    // 「[Opus 5.5] No node named, nothing is asked: said once, and ag is still answered what is kept.」
    import probe : host, NO_NODE;
    bool named = host() !is null || laye() !is null;
    if (!named) {
        import said : said;
        said("%.*s\n", cast(int) NO_NODE.length, NO_NODE.ptr);
    }
    import held : nowAt;
    while (true) {
        auto now = cast(long) time(null);
        nowAt("started again as the build it had put");
        // 「[Fable 5.2] A build of mycelia that was put: this process starts again as it.」
        {
            import puts : againNow, putAgain;
            if (putAgain()) againNow();
        }
        // "Sure we keep that beat"
        // 「[Fable 5.2] The machine is read once a pass, and what it has is held (machine.d).」
        {
            import machine : beat, stealLately;
            import puts : stealSaid;
            nowAt("read the machine");
            beat(home, now);
            stealSaid(stealLately());
        }
        {
            import says : keep;
            nowAt("kept what the machine says");
            keep();
        }
        // "right, but. then you would say, why not make Mycelia mem pressure aware"
        // 「[Opus 5.5] Where work stands still for memory, nothing is put, and what the machine names stands」
        // 「[Opus 5.5] still (stills.d).」
        {
            import machine : machineNow;
            import puts : memorySaid;
            import stills : stillsPass = pass;
            auto tight = machineNow().tight.overloaded;
            nowAt("had systemd still or go on what the machine names");
            memorySaid(tight);
            stillsPass(tight, now);
        }
        // "Mycelia would be picking up eligible backlog items from etcd and putting it into ramen's backlog"
        // 「[Fable 5.2] Asked of what was just read: whether this machine carries work now (backlog.d).」
        {
            import backlog : pass;
            import machine : machineNow;
            auto has = machineNow();
            nowAt("looked at the backlog");
            pass(has);
        }
        {
            import deploys : deploysPass = pass;
            nowAt("asked for deploys");
            deploysPass(now);
        }
        {
            import sent : sentPass = pass;
            nowAt("held the machine to what it may send");
            sentPass(now);
        }
        {
            import running : runningPass = pass;
            nowAt("read which sessions run");
            runningPass(now);
        }
        {
            import carried : carriedPass = pass;
            nowAt("looked at what NATS carries");
            carriedPass();
        }
        // "so Mycelia is the trigger"
        // 「[Fable 5.2] How far behind sky is, asked of ground once a minute and kept (sky.d).」
        {
            import sky : skyPass = pass;
            nowAt("asked how far behind sky is");
            skyPass(home, now);
        }
        // "but only one user is allowed to be truly active at a time"
        // 「[Opus 5.5] Who holds the machine, read once a pass (inuse.d).」
        {
            import inuse : inUsePass = pass;
            nowAt("read who holds the machine");
            inUsePass();
        }
        nowAt("asked the node for its row and for what is collected");
        // "why isnt ag FAST"
        // 「[Fable 5.2] The node's row took 1.4 s of q's a pass, in the loop that answers ag. It is」
        // 「[Fable 5.2] started here and answered while the loop waits for presses.」
        if (named) rowHome = home;
        if (named && rowDue(rowAskedAt, now, nodeHeldUntil) && passStart(home, now)) rowAskedAt = now;
        // 「[Opus 5.6] laye refused the watch: what is collected is asked for now, as after a press.」
        {
            import pushed : notHeldLately;
            if (notHeldLately()) pressed = true;
        }
        // 「[Fable 5.2] A press asks for what is collected again. While the ask before it is」
        // 「[Fable 5.2] still out it is not asked, and stays owed: that answer may be from before」
        // 「[Fable 5.2] the press.」
        if (!readHere) {
            import camefrom : anyRuns;
            import etcd : etcdAt = endpoint, watchFrom;
            readHere = pressed || anyRuns(home);
            auto at = etcdAt();
            __gshared char[512] collectedPath = void;
            auto cp = collectedPathInto(home, collectedPath[]);
            if (readHere && at !is null && cp > 0) watched = watchFrom(at, collectedPath[0 .. cp]);
        }
        if (named && readHere && !watched && collectedDue(collectedAt, now, pressed) && (atLaye || now >= nodeHeldUntil)) {
            if (atLaye ? collects(home, now) : collectedPass(home, now)) {
                collectedAt = now;
                pressed = false;
            }
        } else pressed = false;
        if (waitPresses(fd, PASS, presses, doors, pairs)) pressed = true;
    }
}
