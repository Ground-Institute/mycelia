module mycelia_test;

// CTFE tests — failure shows as a compile error.

// "so, why would the part that asks the node, not be able to be its own tiny binary"
// mycelia asks the node and keeps the row it learned; ground_tmux draws what
// is kept and asks nothing.
import mycelia : keptPathInto, keptOf, keptInto, silentInto, SILENT, overNatsAlone;
import tmux : RED, PLAIN;

// Where the row is kept, under home.
char[128] keptPath(const(char)[] home)() {
    char[128] buf = '.';
    keptPathInto(home, buf[]);
    return buf;
}

enum kept = "/h/.local/state/ug/mycelia";
static assert(keptPathInto("/h", new char[128]) == kept.length);
static assert(keptPath!"/h"()[0 .. kept.length] == kept);
static assert(keptPath!"/h/"()[0 .. kept.length] == kept, "a home ending in / is the same home");
static assert(keptPathInto("", new char[128]) == 0, "no home is nowhere to keep it");

// What is kept: when mycelia last asked, and the row it drew from the answer.
static assert(keptInto(1000, "#[fg=colour34]QNTX#[default]", new char[64]) == "1000\n#[fg=colour34]QNTX#[default]".length);
static assert(keptOf("1000\n#[fg=colour34]QNTX#[default]").at == 1000);
static assert(keptOf("1000\n#[fg=colour34]QNTX#[default]").line == "#[fg=colour34]QNTX#[default]");
static assert(keptOf("1000\n").line == "", "a pass that drew nothing kept an empty row");
static assert(keptOf("").at == 0, "nothing kept is no pass");
static assert(keptOf("x\nrow").at == 0, "a stamp that is not a number is no pass");

// A row kept longer ago than mycelia's passes go is a mycelia that stopped
// asking. That is said, and the row it last kept is not drawn as if current.
char[96] silent(long since)() {
    char[96] buf = '.';
    silentInto(since, buf[]);
    return buf;
}

static assert(SILENT > 0);
enum sixMinutes = RED ~ "mycelia silent 6 minutes" ~ PLAIN;
static assert(silent!(6 * 60)()[0 .. sixMinutes.length] == sixMinutes);
enum oneHour = RED ~ "mycelia silent 1 hour" ~ PLAIN;
static assert(silent!(3600)()[0 .. oneHour.length] == oneHour);
enum never = RED ~ "mycelia silent" ~ PLAIN;
static assert(silentInto(-1, new char[96]) == never.length, "never kept anything");
static assert(silent!(-1)()[0 .. never.length] == never);

// "for knowing what is incoming"
// "and also what is outbound,"
// What is collected for each agent (QNTX server/collected.go), kept as the
// node answered it, beside the row.
import mycelia : collectedPathInto, COLLECTED, refusedInto;
import qntx : State;

static assert(COLLECTED == "/api/collected");

char[128] collectedPath(const(char)[] home)() {
    char[128] buf = '.';
    collectedPathInto(home, buf[]);
    return buf;
}

enum collected = "/h/.local/state/ug/collected";
static assert(collectedPathInto("/h", new char[128]) == collected.length);
static assert(collectedPath!"/h"()[0 .. collected.length] == collected);
static assert(collectedPathInto("", new char[128]) == 0);

// What the node did not answer is kept in its place, in words: the reader
// says it, and never draws an old answer as the current one.
char[64] refused(State s, int status)() {
    char[64] buf = '.';
    refusedInto(s, status, buf[]);
    return buf;
}

enum badGateway = "QNTX 502";
static assert(refusedInto(State.serverError, 502, new char[64]) == badGateway.length);
static assert(refused!(State.serverError, 502)()[0 .. badGateway.length] == badGateway);
enum timedOut = "QNTX timeout";
static assert(refused!(State.timeout, 0)()[0 .. timedOut.length] == timedOut);
enum noKey = "QNTX key";
static assert(refused!(State.noKey, 0)()[0 .. noKey.length] == noKey);
// The node answered 200 with more than mycelia holds: not a 200 to draw as a
// refusal, and not the node failing. Said as what it is.
enum tooLarge = "QNTX answered 200 with more than mycelia holds";
static assert(refusedInto(State.malformedBody, 200, new char[64]) == tooLarge.length);
static assert(refused!(State.malformedBody, 200)()[0 .. tooLarge.length] == tooLarge);

// "mycelia connect needs to also be a thing"
// The key mycelia asks with is the one a person says yes to at the node, so
// mycelia is what connects it. With no verb it asks, pass after pass.
import mycelia : verbOf, Verb;

static assert(verbOf(null) == Verb.ask);
static assert(verbOf("behind") == Verb.behind);
static assert(verbOf("activity") == Verb.activity);
static assert(verbOf("connect") == Verb.connect);
static assert(verbOf("serves") == Verb.serves);
static assert(verbOf("runs") == Verb.runs);
static assert(verbOf("pull") == Verb.pull);
static assert(verbOf("room") == Verb.room);
static assert(verbOf("conect") == Verb.unknown, "a verb mycelia does not know is said, not run as the loop");

// "kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"
// A press is the person's, made in the session the person holds (QNTX
// ADR-060). mycelia is a door onto the node, as the app is: the passkey is
// done at home, the node sends the browser back to mycelia://door with a
// ticket, and mycelia collects the session with it.
import mycelia : DOOR, homeUrlInto, ticketOf, resultUrlInto, sessionSaidPathInto;

static assert(DOOR == "mycelia://door");

char[256] homeUrl(const(char)[] host)() {
    char[256] buf = '.';
    homeUrlInto(host, buf[]);
    return buf;
}

enum home = "https://api.q.sbvh.nl/auth/door/home?door=mycelia%3A%2F%2Fdoor";
static assert(homeUrlInto("https://api.q.sbvh.nl", new char[256]) == home.length);
static assert(homeUrl!"https://api.q.sbvh.nl"()[0 .. home.length] == home);
static assert(homeUrlInto("", new char[256]) == 0, "no node is nowhere to go home to");

// The node sends the browser back as door?home=<ticket>; a ticket is
// base64url, so it is taken as it stands.
static assert(ticketOf("mycelia://door?home=AbC-_9") == "AbC-_9");
static assert(ticketOf("mycelia://door?home=AbC-_9&other=x") == "AbC-_9");
static assert(ticketOf("mycelia://door?x=1&home=AbC") == "AbC");
static assert(ticketOf("mycelia://door").length == 0, "no ticket is nothing to collect");
static assert(ticketOf("qntx://door?home=AbC").length == 0, "another door's ticket is not mycelia's");

char[256] resultUrl(const(char)[] host, const(char)[] ticket)() {
    char[256] buf = '.';
    resultUrlInto(host, ticket, buf[]);
    return buf;
}

enum result = "https://api.q.sbvh.nl/auth/door/home/result?home=AbC-_9&door=mycelia%3A%2F%2Fdoor";
static assert(resultUrlInto("https://api.q.sbvh.nl", "AbC-_9", new char[256]) == result.length);
static assert(resultUrl!("https://api.q.sbvh.nl", "AbC-_9")()[0 .. result.length] == result);

// What mycelia says of the session it collected, or why it did not: written
// down beside the row, never the session itself, for mycelia connect to say.
char[128] sessionSaidPath(const(char)[] home)() {
    char[128] buf = '.';
    sessionSaidPathInto(home, buf[]);
    return buf;
}

enum said = "/h/.local/state/ug/session";
static assert(sessionSaidPathInto("/h", new char[128]) == said.length);
static assert(sessionSaidPath!"/h"()[0 .. said.length] == said);
static assert(sessionSaidPathInto("", new char[128]) == 0);

// What a press asks mycelia to make in the person's session: a path and a
// body, on two lines and the rest. Only what a person does with what is
// collected is made there; anything else asked of the socket is refused.
import mycelia : pressOf, pressAllowed, SOCKET;

static assert(SOCKET == ".local/state/ug/mycelia.sock");
static assert(pressOf("/api/collected/cancel\n{\"to\":\"a\",\"id\":\"b\"}").path == "/api/collected/cancel");
static assert(pressOf("/api/collected/cancel\n{\"to\":\"a\",\"id\":\"b\"}").body_ == "{\"to\":\"a\",\"id\":\"b\"}");
static assert(pressOf("/api/collected/release\n{\"says\":\"one\\ntwo\"}").body_ == "{\"says\":\"one\\ntwo\"}");
static assert(pressOf("no line").path.length == 0, "a request with no line is no press");

static assert(pressAllowed("/api/collected/release"));
static assert(pressAllowed("/api/collected/into"));
static assert(pressAllowed("/api/collected/hold"));
static assert(pressAllowed("/api/collected/later"));
static assert(pressAllowed("/api/collected/cancel"));
static assert(pressAllowed("/api/collected/edit"));
static assert(!pressAllowed("/api/collected"), "listing is mycelia's own, signed by ground's key");
static assert(!pressAllowed("/auth/admit"), "the person's session admits nobody through the socket");
static assert(!pressAllowed("/auth/tokens"), "the person's session mints nothing through the socket");
static assert(!pressAllowed("/api/collected/release/../../auth/admit"));
static assert(!pressAllowed("/api/collected/releasex"));

// "yes, build that"
// A press is a click in ag: ag asks mycelia over its socket as HTTP, carrying
// the secret it was given when the person paired it with a finger. Anything
// else that writes to the socket is no click.
import mycelia : requestOf, Request;

enum PRESS = "POST /api/collected/cancel HTTP/1.1\r\nHost: mycelia\r\nX-Ag-Secret: s3cr3t\r\nContent-Length: 19\r\n\r\n{\"to\":\"a\",\"id\":\"b\"}";
static assert(requestOf(PRESS).http);
static assert(requestOf(PRESS).path == "/api/collected/cancel");
static assert(requestOf(PRESS).secret == "s3cr3t");
static assert(requestOf(PRESS).body_ == "{\"to\":\"a\",\"id\":\"b\"}");
static assert(requestOf("POST /pair HTTP/1.1\r\nHost: mycelia\r\n\r\n").path == "/pair");
static assert(requestOf("POST /pair HTTP/1.1\r\nHost: mycelia\r\n\r\n").secret.length == 0, "pairing carries no secret");
static assert(!requestOf("/api/collected/cancel\n{}").http, "the old way of asking is no click");
static assert(requestOf("POST /x HTTP/1.1\r\nx-ag-secret: lower\r\n\r\n").secret == "lower", "a header's name is any case");

// "keeps asking me for my finger over n over again"
// A new pairing takes the next free place; with every place held, the place
// of the one longest unpresented, and never the first one's every time.
import mycelia : placeFor;
static assert(placeFor(0, [0UL, 0, 0]) == 0);
static assert(placeFor(2, [1UL, 2, 0]) == 2, "a free place is taken first");
static assert(placeFor(3, [5UL, 2, 9]) == 1, "then the one longest unpresented");
static assert(placeFor(3, [5UL, 7, 6]) == 0);
static assert(placeFor(3, [10UL, 7, 6]) == 2, "the first one's place is no more taken than another's");

// "k is down because of it, we burnt through data budget"
// The node's answer for what is collected was 2,662,310 bytes, asked every
// five-second pass: about 1.9 GB an hour. It is asked once COLLECTED_EVERY,
// and once right after a press, so ag shows what the person just did.
import mycelia : collectedDue, COLLECTED_EVERY;
static assert(collectedDue(0, 1000, false), "never asked is due");
static assert(!collectedDue(1000, 1000 + COLLECTED_EVERY - 1, false), "asked within the interval is not");
static assert(collectedDue(1000, 1000 + COLLECTED_EVERY, false));
static assert(collectedDue(1000, 1001, true), "a press makes it due");
static assert(COLLECTED_EVERY >= 300);

// "ag's presses go to laye, through a laye door for mycelia."
// At laye the way home is laye's door, and a press as ag asks it is made at
// /laye/collected/<act>, which reads the node's body.
import mycelia : layePressUrlInto;

char[256] layeHomeUrl(const(char)[] host)() {
    char[256] buf = '.';
    homeUrlInto(host, buf[], true);
    return buf;
}

enum layeHome = "https://l.sbvh.nl/laye/door/home?door=mycelia%3A%2F%2Fdoor";
static assert(layeHomeUrl!"https://l.sbvh.nl"()[0 .. layeHome.length] == layeHome);

char[256] layeResultUrl(const(char)[] host, const(char)[] ticket)() {
    char[256] buf = '.';
    resultUrlInto(host, ticket, buf[], true);
    return buf;
}

enum layeResult = "https://l.sbvh.nl/laye/door/home/result?home=AbC-_9&door=mycelia%3A%2F%2Fdoor";
static assert(layeResultUrl!("https://l.sbvh.nl", "AbC-_9")()[0 .. layeResult.length] == layeResult);

char[256] layePress(const(char)[] laye, const(char)[] path)() {
    char[256] buf = '.';
    layePressUrlInto(laye, path, buf[]);
    return buf;
}

enum layeRelease = "https://l.sbvh.nl/laye/collected/release";
static assert(layePress!("https://l.sbvh.nl", "/api/collected/release")()[0 .. layeRelease.length] == layeRelease);
static assert(layePressUrlInto("https://l.sbvh.nl", "/api/collected", new char[256]) == 0,
    "listing is no press");
static assert(layePressUrlInto("https://l.sbvh.nl", "/auth/admit", new char[256]) == 0,
    "only what a person does with what is collected is made at laye");

// "like, ag is just spores"
// ag names its session as Claude Code writes its id, and nothing else reaches a key.
import mycelia : aSession;
static assert(aSession("ca78ba0e-1232-4704-b194-8497a934f9d3"));
static assert(!aSession(""));
static assert(!aSession("../../.ssh/id_ed25519"));
static assert(!aSession("CA78BA0E"));

// "it needs to show the provenance lines of said session."
// 「[Opus 5.5] Provenance's lines hold every session, 5670510 bytes, over the 4194304 a plugin」
// 「[Opus 5.5] may be handed (seen in ag's pane, 2026-12-05): ag is handed its own session's alone.」
import mycelia : sessionOf;
enum SCENE = `{"scene":{"sessions":[{"id":"a1","turns":[{"symbol":"S","said":"{ and }"}]},` ~
    `{"id":"sid","from":-1,"turns":[{"at_ms":1,"symbol":"-"},{"at_ms":2,"symbol":"g"}]}],"threads":[]},"page":"<html>"}`;
static assert(sessionOf(SCENE, "sid") == `{"id":"sid","from":-1,"turns":[{"at_ms":1,"symbol":"-"},{"at_ms":2,"symbol":"g"}]}`);
static assert(sessionOf(SCENE, "a1") == `{"id":"a1","turns":[{"symbol":"S","said":"{ and }"}]}`, "a brace in what was said is text");
static assert(sessionOf(SCENE, "none") is null, "a session the lines do not hold is none");
static assert(sessionOf(`{"page":"x"}`, "sid") is null, "a scene with no sessions holds none");

// "we dont need to do that many reqyests."
// "Every 30 s"
// 「[Opus 5.5] The row is asked for once ROW_EVERY, and not while a 429 holds the node.」
import mycelia : rowDue, ROW_EVERY;
static assert(rowDue(0, 1000, 0), "never asked is due");
static assert(!rowDue(1000, 1000 + ROW_EVERY - 1, 0), "asked within ROW_EVERY is not");
static assert(rowDue(1000, 1000 + ROW_EVERY, 0));
static assert(!rowDue(1000, 1000 + ROW_EVERY, 1000 + ROW_EVERY + 1), "held by a 429, it waits");
static assert(rowDue(1000, 1000 + ROW_EVERY + 1, 1000 + ROW_EVERY + 1), "and is asked once the hold is over");
static assert(ROW_EVERY == 30);

// "right now it seems like the way collected messages and release work quite well, like realtime."
// 「[Opus 5.6] What laye said changed is looked at now, not at the next look, and not more often than laye's edge lets.」
import mycelia : owedNow, LOOKED_AGAIN;
static assert(owedNow(true, 1000, 1000 + LOOKED_AGAIN, 0) && LOOKED_AGAIN < ROW_EVERY);
static assert(!owedNow(true, 1000, 1000 + LOOKED_AGAIN - 1, 0), "looked at just now, it stays owed");
static assert(!owedNow(false, 0, 5000, 0), "nothing changed, and it is looked at");
static assert(!owedNow(true, 1000, 2000, 2001), "a 429 holds what is owed too");

// "we need to move on to completely using NATS"
static assert(overNatsAlone("nats", true), "what NATS carries is handed on from NATS alone");
static assert(!overNatsAlone("nats", false), "a mycelia that takes nothing from NATS hands it on from the row");
static assert(!overNatsAlone("", true), "what the node itself put on the row is not NATS's to carry");
