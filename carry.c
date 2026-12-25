// "Just use NATS"
//
// 「[Fable 5.2] mycelia's link to this machine's NATS, by NATS's own C client. A thread of its own keeps」
// 「[Fable 5.2] it: it asks for what is said to each agent that runs here, and puts what comes in a list.」
// 「[Fable 5.2] mycelia's loop takes from the list (carried.d), and only what it has put where the agent」
// 「[Fable 5.2] reads it is confirmed. Nothing of D runs on this thread but the signature.」
//
// "is the issue we were using NATS as a database in a sense?"
// 「[Opus 5.6] It comes two ways, and which of them a laye uses is that laye's: put on the stream, from which」
// 「[Opus 5.6] it is pulled and confirmed; or asked under `handed.<key>`, where it is answered whether it landed」
// 「[Opus 5.6] (laye-front, handed.rs) and nothing of it stays in NATS.」

#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "nats.h"
// 「[Opus 5.6] For the words JetStream takes as an answer to a message (jsAckAck, jsAckNak).」
#include "js.h"

#define STREAM "SAID"
// 「[Opus 5.6] Not under `said.`, where the stream itself answers what is asked.」
#define HANDED "handed."
// 「[Opus 5.6] For so many the stream is asked: each is something NATS keeps, and beats for. A test's are fewer」
// 「[Opus 5.6] (Makefile, carry_watched.o).」
#ifndef MOST_AGENTS
#define MOST_AGENTS 64
#endif
// 「[Opus 5.6] For so many mycelia listens: those that run, and those that ended in the last day. Listening is」
// 「[Opus 5.6] nothing that NATS keeps.」
#ifndef MOST_HEARD
#define MOST_HEARD 256
#endif
#define MOST_WAITING 256
#define KEY_BYTES 64
#define SECOND 1000000000LL
// 「[Opus 5.6] How long one ask lasts, in milliseconds; a test's is shorter (Makefile, carry_watched.o).」
#ifndef ASK_LASTS
#define ASK_LASTS 300000
#endif

// 「[Opus 5.6] How long, in seconds, a session that ended is still answered for: what landed stays asked for」
// 「[Opus 5.6] until its day on the row is over, by a laye that restarted before etcd had the answer.」
#ifndef ENDED_HEARD
#define ENDED_HEARD 86400
#endif

typedef int (*signs)(const char *nonce, unsigned char *signature);

typedef struct {
    char key[KEY_BYTES];
    natsSubscription *sub;
    // 「[Opus 5.6] What is asked under its key. It stands while the session runs, also as `sub` ends, and」
    // 「[Opus 5.6] ENDED_HEARD after it.」
    natsSubscription *asks;
    // 「[Opus 5.6] When it was first seen not to run; 0 while it does.」
    time_t since;
    bool ended;
    bool wanted;
    // 「[Opus 5.6] The stream is asked for it.」
    bool pulled;
    // 「[Opus 5.6] NATS said that it does not let mycelia hear what is asked under its key. NATS says so beside」
    // 「[Opus 5.6] the asking, and nats.c takes it for heard all the same (conn.c, _processPermissionViolation).」
    bool barred;
    // 「[Opus 5.6] Seconds until it is tried again, and how many it has been heard since without a word against」
    // 「[Opus 5.6] it. `doubted` until those are enough.」
    int rests, sure;
    bool doubted;
    // 「[Fable 5.2] How many seconds it has been asked for without a word against it.」
    int well;
} Agent;

static pthread_mutex_t held = PTHREAD_MUTEX_INITIALIZER;
static char url[1024], nkey[KEY_BYTES], why[1280];
// "it should be able to have like multiple ones right?"
// "what's the use otherwise ?"
// 「[Opus 5.6] The servers named, in the order given, with a comma between them. They are of one cluster: what is」
// 「[Opus 5.6] said to an agent stands behind each of them. `at` is the one mycelia is on.」
#define MOST_SERVERS 8
static char at[256];
// 「[Opus 5.6] That NATS closed the link, and with which words: it stays beside `why` until the next link has」
// 「[Opus 5.6] stood for CALM seconds, so that a link that is closed over and over is one thing said, once.」
static char closed_[640];
#define CALM 10
// 「[Opus 5.6] What happened once, which `why` does not hold: that is how it stands, and is gone when it stands」
// 「[Opus 5.6] well. mycelia's loop takes these and says them (carry_heard).」
#define MOST_EVENTS 16
static char events[MOST_EVENTS][640];
static int happened, unsaid;
static char barred_[512];
#define BARRED_RESTS 10
static char wanted[MOST_HEARD][KEY_BYTES];
static int wants;
// 「[Opus 5.6] Those something was put down for before this mycelia began, until the worker has them.」
static char putFor[MOST_HEARD][KEY_BYTES];
static int lands;
static natsMsg *waiting[MOST_WAITING];
static int waits;
static signs sign_;
// 「[Opus 5.6] The one link to NATS, once there is one; what is confirmed is confirmed over it. Its lock is its own:」
// 「[Opus 5.6] whoever holds it may wait for NATS, and `held`, which NATS's own threads take, never waits for that.」
static pthread_mutex_t linked = PTHREAD_MUTEX_INITIALIZER;
static natsConnection *link_;
// 「[Fable 5.2] The worker's alone, but for `ended`, which NATS's threads set under the lock.」
static Agent agents[MOST_HEARD];

static void say(const char *what, const char *of, const char *said) {
    pthread_mutex_lock(&held);
    snprintf(why, sizeof why, "%s%s%s%s%s", what, of[0] ? " " : "", of, said[0] ? ": " : "", said);
    pthread_mutex_unlock(&held);
}

static void once(const char *what, const char *of, const char *said) {
    pthread_mutex_lock(&held);
    if (happened < MOST_EVENTS)
        snprintf(events[happened++], sizeof events[0], "%s%s%s%s%s", what, of[0] ? " " : "", of, said[0] ? ": " : "", said);
    else unsaid++;
    pthread_mutex_unlock(&held);
}

// 「[Opus 5.6] What NATS or its client says beside what was asked. Without this nats.c writes it to stderr by」
// 「[Opus 5.6] itself, and nothing here knows of it.」
static void spoke(natsConnection *c, natsSubscription *s, natsStatus st, void *none) {
    (void) c; (void) s; (void) none;
    const char *words = nats_GetLastError(NULL);
    if (words == NULL || !words[0]) words = natsStatus_GetText(st);
    once("NATS says", "", words);
    if (st != NATS_NOT_PERMITTED) return;
    pthread_mutex_lock(&held);
    for (int i = 0; i < MOST_HEARD; i++) {
        char under[KEY_BYTES + sizeof HANDED + 2];
        snprintf(under, sizeof under, "\"" HANDED "%s\"", agents[i].key);
        if (!agents[i].key[0] || strstr(words, under) == NULL) continue;
        agents[i].barred = true;
        snprintf(barred_, sizeof barred_, "%s", words);
    }
    pthread_mutex_unlock(&held);
}

static natsStatus signature(char **error, unsigned char **out, int *length, const char *nonce, void *none) {
    (void) none;
    unsigned char *s = malloc(64);
    if (s == NULL) return NATS_NO_MEMORY;
    if (!sign_(nonce, s)) {
        free(s);
        *error = strdup("this machine's key did not sign");
        return NATS_ERR;
    }
    *out = s;
    *length = 64;
    return NATS_OK;
}

static bool handed(natsMsg *m) {
    return strncmp(natsMsg_GetSubject(m), HANDED, sizeof HANDED - 1) == 0;
}

static void answers(natsConnection *c, natsMsg *m, const char *what) {
    const char *to = natsMsg_GetReply(m);
    natsStatus s = to == NULL ? NATS_ILLEGAL_STATE : natsConnection_PublishString(c, to, what);
    // 「[Opus 5.6] laye heard nothing, says so, and asks again.」
    if (to == NULL) once("what was asked says nowhere to answer", natsMsg_GetSubject(m), what);
    else if (s != NATS_OK) once("laye was not told", what, natsStatus_GetText(s));
}

static void came(natsConnection *c, natsSubscription *s, natsMsg *m, void *none) {
    (void) s; (void) none;
    pthread_mutex_lock(&held);
    bool room = waits < MOST_WAITING;
    if (room) waiting[waits++] = m;
    pthread_mutex_unlock(&held);
    if (room) return;
    // 「[Fable 5.2] Not confirmed: NATS hands it again.」
    if (handed(m)) answers(c, m, "{\"landed\":false,\"why\":\"mycelia holds as many messages as it has room for\"}");
    natsMsg_Destroy(m);
}

static void ended(natsConnection *c, natsSubscription *s, natsStatus st, void *agent) {
    (void) c; (void) s;
    Agent *a = agent;
    // 「[Fable 5.2] It ends by itself after a while, and is asked for again. Any other end is said.」
    if (st != NATS_OK && st != NATS_TIMEOUT) say("what is said to an agent here stopped coming", a->key, natsStatus_GetText(st));
    pthread_mutex_lock(&held);
    a->ended = true;
    pthread_mutex_unlock(&held);
}

// 「[Fable 5.2] With what NATS itself said: on 2026-12-18 at 03:37 this read "Error" and no more.」
static void refused(char *reason, size_t size, natsStatus s, jsErrCode code) {
    const char *last = nats_GetLastError(NULL);
    snprintf(reason, size, "%s, JetStream's %d%s%s", natsStatus_GetText(s), (int) code,
             last != NULL && last[0] ? ": " : "", last != NULL ? last : "");
}

// "we need to move on to completely using NATS"
// 「[Fable 5.2] What an agent's session said it has is kept by NATS under the agent's key, and laye」
// 「[Fable 5.2] reads there that a message was received. Unsubscribe deletes that from NATS (nats.c」
// 「[Fable 5.2] js.c, sub.c: the library made it, so an explicit unsubscribe takes it away), and」
// 「[Fable 5.2] Destroy alone does not. Until 2026-12-18 one this mycelia made was deleted when its」
// 「[Fable 5.2] ask ended other than by its time, and when its session ended: at 08:56 one said it」
// 「[Fable 5.2] had 1, and at 09:01 it was made anew and said 0.」
static void drop(Agent *a, bool gone) {
    natsSubscription *s = a->sub;
    if (s != NULL) natsSubscription_Destroy(s);
    if (gone) {
        natsSubscription_Destroy(a->asks);
        a->asks = NULL;
    }
    pthread_mutex_lock(&held);
    a->sub = NULL;
    a->ended = false;
    a->well = 0;
    if (gone) { a->key[0] = 0; a->since = 0; a->barred = a->doubted = a->pulled = false; a->rests = a->sure = 0; }
    pthread_mutex_unlock(&held);
}

// "we need to move on to completely using NATS"
// "regardless of policy, we are being terribly inefficient"
// 「[Opus 5.6] mycelia makes what NATS keeps of an agent, and nats.c only asks for it. What nats.c made for an」
// 「[Opus 5.6] ask it deletes as that ask ends (dispatch.c, natsSubscription_Unsubscribe; sub.c), before `drop`」
// 「[Opus 5.6] is reached: on 2026-12-24 that was every five minutes, for six sessions, and what a session said」
// 「[Opus 5.6] it has went with it.」
// 「[Opus 5.6] One that is there and differs, made by an older mycelia or a newer, is given this one's where it」
// 「[Opus 5.6] is: NATS keeps what the agent has (nats-server 2.14.6, consumer.go, updateConfig). The whole of」
// 「[Opus 5.6] `as` is sent: what is left out NATS sets back.」
static natsStatus made(jsCtx *js, Agent *a, const jsConsumerConfig *as, jsErrCode *code) {
    jsConsumerConfig c = *as;
    c.Durable = a->key;
    return js_AddConsumer(NULL, js, STREAM, &c, NULL, code);
}

// 「[Opus 5.6] Whether what is asked under its key is heard. One that NATS barred is tried again after a while,」
// 「[Opus 5.6] and stays said to be barred until it was heard for five seconds without a word against it.」
static bool listens(natsConnection *c, Agent *a) {
    pthread_mutex_lock(&held);
    bool barred = a->barred;
    a->barred = false;
    pthread_mutex_unlock(&held);
    if (barred) {
        natsSubscription_Destroy(a->asks);
        a->asks = NULL;
        a->rests = BARRED_RESTS;
        a->doubted = true;
    }
    if (a->asks == NULL && a->rests > 0) a->rests--;
    else if (a->asks == NULL) {
        char under[KEY_BYTES + sizeof HANDED];
        snprintf(under, sizeof under, HANDED "%s", a->key);
        natsStatus s = natsConnection_Subscribe(&a->asks, c, under, came, NULL);
        if (s != NATS_OK) {
            a->asks = NULL;
            say("what is asked of an agent here is not heard", a->key, natsStatus_GetText(s));
            return false;
        }
        a->sure = 0;
    } else if (a->doubted && ++a->sure >= 5) a->doubted = false;
    if (!a->doubted) return true;
    char words[sizeof barred_];
    pthread_mutex_lock(&held);
    memcpy(words, barred_, sizeof words);
    pthread_mutex_unlock(&held);
    say("what is asked of an agent here is not heard", a->key, words);
    return false;
}

// 「[Opus 5.6] NATS_OK also where there is no stream yet, which is nothing against it.」
static natsStatus take(jsCtx *js, Agent *a) {
    char under[KEY_BYTES + 8];
    snprintf(under, sizeof under, "said.%s", a->key);
    jsOptions o;
    jsSubOptions so;
    jsErrCode code = 0;
    jsOptions_Init(&o);
    jsSubOptions_Init(&so);
    o.PullSubscribeAsync.CompleteHandler = ended;
    o.PullSubscribeAsync.CompleteHandlerClosure = a;
    // 「[Fable 5.2] NATS says every five seconds that it is there: a machine that slept asks anew.」
    // 「[Fable 5.2] It takes that only of a request that ends (400, 2026-12-18).」
    o.PullSubscribeAsync.Heartbeat = 5000;
    o.PullSubscribeAsync.Timeout = ASK_LASTS;
    o.PullSubscribeAsync.FetchSize = 16;
    // 「[Opus 5.6] Both named, it is asked for and never made by nats.c (js.c, consBound).」
    so.Stream = STREAM;
    so.Consumer = a->key;
    so.ManualAck = true;
    so.Config.AckPolicy = js_AckExplicit;
    so.Config.AckWait = 30 * SECOND;
    so.Config.FilterSubject = under;
    // "regardless of policy, we are being terribly inefficient"
    // 「[Opus 5.6] What NATS keeps of an agent nobody asks for is let go after a day; what is said to it is not.」
    // 「[Opus 5.6] While it is kept, three machines beat for it every second. laye reads in it that a message was」
    // 「[Opus 5.6] received for as long as the message stands, 24 hours from its release (laye-said, collected.rs,」
    // 「[Opus 5.6] ON_THE_ROW). NATS counts from the last ask, or from the last it handed on where that is later」
    // 「[Opus 5.6] (nats-server 2.14.6, consumer.go), and nothing is handed on before its release: so it outlasts」
    // 「[Opus 5.6] the last question. With less than a day, a laye that was down can find nothing, and say of what」
    // 「[Opus 5.6] was received that it was not.」
    so.Config.InactiveThreshold = 24 * 3600 * SECOND;
    natsStatus s = js_PullSubscribeAsync(&a->sub, js, under, NULL, came, NULL, &o, &so, &code);
    if (s == NATS_OK) return s;
    char reason[1024];
    refused(reason, sizeof reason, s, code);
    // 「[Opus 5.6] NATS has none, or nats.c itself refused, and not NATS: what is there differs from `so.Config`.」
    if (code == JSConsumerNotFoundErr || (s == NATS_ERR && code == 0)) {
        s = made(js, a, &so.Config, &code);
        if (s != NATS_OK) {
            size_t n = strlen(reason);
            n += (size_t) snprintf(reason + n, sizeof reason - n, "; it was not made: ");
            if (n < sizeof reason) refused(reason + n, sizeof reason - n, s, code);
        } else {
            s = js_PullSubscribeAsync(&a->sub, js, under, NULL, came, NULL, &o, &so, &code);
            if (s == NATS_OK) return s;
            refused(reason, sizeof reason, s, code);
        }
    }
    a->sub = NULL;
    // 「[Fable 5.2] Nothing was ever said to an agent: laye makes the stream at the first release.」
    if (code == JSStreamNotFoundErr) return NATS_OK;
    say("what is said to agents here is not asked for", a->key, reason);
    return s;
}

// 「[Opus 5.6] The first is dialed first, and one that is away or refuses this key is passed (conn.c, _connect).」
// 「[Opus 5.6] When the one it is on goes, nats.c takes the next, and stays there when the first is back」
// 「[Opus 5.6] (srvpool.c, natsSrvPool_GetNextServer). What the servers say of each other is not dialed: each」
// 「[Opus 5.6] listens on its own machine alone, and would be looked for on this one.」
static natsStatus servers(natsOptions *o) {
    static char named[sizeof url];
    const char *each[MOST_SERVERS];
    int n = 0;
    char *rest = NULL;
    snprintf(named, sizeof named, "%s", url);
    for (char *one = strtok_r(named, ", ", &rest); one != NULL; one = strtok_r(NULL, ", ", &rest)) {
        if (n == MOST_SERVERS) return NATS_INVALID_ARG;
        each[n++] = one;
    }
    natsStatus s = natsOptions_SetServers(o, each, n);
    if (s == NATS_OK) s = natsOptions_SetNoRandomize(o, true);
    if (s == NATS_OK) s = natsOptions_SetIgnoreDiscoveredServers(o, true);
    return s;
}

static void on(natsConnection *c) {
    char now[sizeof at];
    if (natsConnection_GetConnectedUrl(c, now, sizeof now) != NATS_OK || now[0] == 0) return;
    pthread_mutex_lock(&held);
    snprintf(at, sizeof at, "%s", now);
    pthread_mutex_unlock(&held);
}

static natsConnection *dialed(void) {
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    natsStatus s = natsOptions_Create(&o);
    if (s == NATS_OK) s = servers(o);
    if (s == NATS_OK) s = natsOptions_SetName(o, "mycelia");
    if (s == NATS_OK) s = natsOptions_SetNKey(o, nkey, signature, NULL);
    if (s == NATS_OK) s = natsOptions_SetMaxReconnect(o, -1);
    if (s == NATS_OK) s = natsOptions_SetTimeout(o, 2000);
    if (s == NATS_OK) s = natsOptions_SetErrorHandler(o, spoke, NULL);
    // 「[Opus 5.6] nats.c sets no end to a write, and holds the link's lock while it writes: its own pings, which」
    // 「[Opus 5.6] would find that NATS takes nothing, wait for that lock too (conn.c, _processPingTimer). After」
    // 「[Opus 5.6] this long it shuts the link and dials again (comsock.c, natsSock_WriteFully).」
    if (s == NATS_OK) s = natsOptions_SetWriteDeadline(o, 2000);
    if (s == NATS_OK) s = natsConnection_Connect(&c, o);
    natsOptions_Destroy(o);
    if (s != NATS_OK) {
        const char *said = nats_GetLastError(NULL);
        say("NATS is not reached at", url, said != NULL && said[0] ? said : natsStatus_GetText(s));
        return NULL;
    }
    pthread_mutex_lock(&linked);
    link_ = c;
    pthread_mutex_unlock(&linked);
    on(c);
    say("", "", "");
    return c;
}

static void *works(void *none) {
    (void) none;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    int calm = 0, from = 0;
    static char now[MOST_HEARD][KEY_BYTES], before[MOST_HEARD][KEY_BYTES];
    for (;; sleep(1)) {
        if (c == NULL && (c = dialed()) == NULL) { sleep(4); continue; }
        // 「[Opus 5.6] nats.c dials again by itself, but not after an error it does not know, nor after a sign-in」
        // 「[Opus 5.6] refused twice (conn.c, natsConn_processErr): it closes the link for good. Asked for first:」
        // 「[Opus 5.6] of a link it closed it still says that it is reconnecting (conn.c, natsConn_isReconnecting).」
        if (natsConnection_IsClosed(c)) {
            const char *last = NULL;
            natsConnection_GetLastError(c, &last);
            pthread_mutex_lock(&held);
            snprintf(closed_, sizeof closed_, "NATS closed the link at %s: %s", at,
                     last != NULL && last[0] ? last : natsStatus_GetText(NATS_CONNECTION_CLOSED));
            pthread_mutex_unlock(&held);
            pthread_mutex_lock(&linked);
            link_ = NULL;
            pthread_mutex_unlock(&linked);
            for (int i = 0; i < MOST_HEARD; i++) {
                natsSubscription_Destroy(agents[i].asks);
                agents[i].asks = NULL;
                agents[i].rests = 0;
                drop(&agents[i], false);
            }
            jsCtx_Destroy(js);
            js = NULL;
            natsConnection_Destroy(c);
            c = NULL;
            calm = 0;
            sleep(4);
            continue;
        }
        if (js == NULL) {
            jsOptions o;
            jsOptions_Init(&o);
            o.Wait = 3000;
            natsStatus made_ = natsConnection_JetStream(&js, c, &o);
            if (made_ != NATS_OK) { js = NULL; say("NATS's streams are not asked at", url, natsStatus_GetText(made_)); continue; }
        }
        if (natsConnection_IsReconnecting(c)) { calm = 0; say("NATS is not reached at", url, "it is dialed again"); continue; }
        on(c);
        if (calm < CALM && ++calm == CALM) {
            pthread_mutex_lock(&held);
            closed_[0] = 0;
            pthread_mutex_unlock(&held);
        }
        pthread_mutex_lock(&held);
        int n = wants;
        memcpy(now, wanted, sizeof now);
        int ended_ = lands;
        memcpy(before, putFor, sizeof before);
        lands = 0;
        pthread_mutex_unlock(&held);
        for (int i = 0; i < MOST_HEARD; i++) agents[i].wanted = false;
        for (int w = 0; w < n; w++) {
            Agent *a = NULL, *free_ = NULL, *oldest = NULL;
            for (int i = 0; i < MOST_HEARD && a == NULL; i++) {
                Agent *one = &agents[i];
                if (one->key[0] && strcmp(one->key, now[w]) == 0) a = one;
                else if (!one->key[0]) { if (free_ == NULL) free_ = one; }
                else if (one->since && (oldest == NULL || one->since < oldest->since)) oldest = one;
            }
            // 「[Opus 5.6] One that runs goes before the one that ended longest ago.」
            if (a == NULL && free_ == NULL && oldest != NULL) {
                once("a session that ended is not answered for any more, before its day is over: others run in its place", oldest->key, "");
                drop(oldest, true);
                free_ = oldest;
            }
            if (a == NULL && free_ != NULL) {
                a = free_;
                pthread_mutex_lock(&held);
                snprintf(a->key, sizeof a->key, "%s", now[w]);
                pthread_mutex_unlock(&held);
            }
            if (a != NULL) { a->wanted = true; a->since = 0; }
        }
        // 「[Opus 5.6] As one that ended just now. One that runs has its place already, and goes before.」
        for (int e = 0; e < ended_; e++) {
            Agent *a = NULL, *free_ = NULL;
            for (int i = 0; i < MOST_HEARD && a == NULL; i++) {
                if (agents[i].key[0] && strcmp(agents[i].key, before[e]) == 0) a = &agents[i];
                else if (!agents[i].key[0] && free_ == NULL) free_ = &agents[i];
            }
            if (a != NULL) continue;
            if (free_ == NULL) { once("a session that ended is not answered for: others run in its place", before[e], ""); continue; }
            pthread_mutex_lock(&held);
            snprintf(free_->key, sizeof free_->key, "%s", before[e]);
            pthread_mutex_unlock(&held);
            free_->since = time(NULL);
        }
        bool all = true;
        int pulls = 0;
        for (int i = 0; i < MOST_HEARD; i++) {
            Agent *a = &agents[i];
            if (!a->key[0]) continue;
            if (!a->wanted) {
                a->pulled = false;
                if (a->since == 0) { drop(a, false); a->since = time(NULL); }
                else if (time(NULL) - a->since >= ENDED_HEARD) { drop(a, true); continue; }
            }
            if (a->pulled) pulls++;
            if (!listens(c, a)) all = false;
        }
        // 「[Opus 5.6] After all are listened for: the stream can keep each of these waiting for seconds. One that」
        // 「[Opus 5.6] it did not answer ends the round, and the next begins after it, with who runs by then.」
        for (int k = 0, start = from; k < MOST_HEARD; k++) {
            int i = (start + k) % MOST_HEARD;
            Agent *a = &agents[i];
            if (!a->key[0] || !a->wanted) continue;
            if (!a->pulled && pulls < MOST_AGENTS) { a->pulled = true; pulls++; }
            if (!a->pulled) continue;
            pthread_mutex_lock(&held);
            bool over = a->ended;
            pthread_mutex_unlock(&held);
            if (over) drop(a, false);
            if (a->sub == NULL) {
                natsStatus s = take(js, a);
                if (s != NATS_OK) all = false;
                if (s == NATS_TIMEOUT) { from = (i + 1) % MOST_HEARD; break; }
            } else if (a->well < 5) a->well++;
            if (a->sub != NULL && a->well < 5) all = false;
        }
        if (all) say("", "", "");
    }
    return NULL;
}

// 「[Fable 5.2] Begins, once. 0 when no thread of its own was made.」
int carry_from(const char *at, const char *as, signs by) {
    pthread_t t;
    snprintf(url, sizeof url, "%s", at);
    snprintf(nkey, sizeof nkey, "%s", as);
    sign_ = by;
    if (pthread_create(&t, NULL, works, NULL) != 0) return 0;
    pthread_detach(t);
    return 1;
}

// 「[Opus 5.6] Each key of `keys` into `list`, and how many it has no room for.」
static int listed(const char *keys, char list[MOST_HEARD][KEY_BYTES], int *many) {
    int over = 0;
    *many = 0;
    while (*keys) {
        size_t n = strcspn(keys, "\n");
        if (n > 0 && n < KEY_BYTES) {
            if (*many < MOST_HEARD) {
                memcpy(list[*many], keys, n);
                list[(*many)++][n] = 0;
            } else over++;
        }
        keys += n + (keys[n] != 0);
    }
    return over;
}

// 「[Opus 5.6] The agents something was put down for in the last day, whether they run or not. Those that do」
// 「[Opus 5.6] not are answered for as one that ends now. How many it has no room for.」
int carry_landed(const char *keys) {
    pthread_mutex_lock(&held);
    int over = listed(keys, putFor, &lands);
    pthread_mutex_unlock(&held);
    return over;
}

// 「[Fable 5.2] The agents that run here, each by its key: `z6Mk…\n` for each. How many it has no room for.」
// 「[Opus 5.6] In `unpulled`, how many of the others the stream is not asked for.」
int carry_wants(const char *keys, int *unpulled) {
    pthread_mutex_lock(&held);
    int over = listed(keys, wanted, &wants);
    *unpulled = wants > MOST_AGENTS ? wants - MOST_AGENTS : 0;
    pthread_mutex_unlock(&held);
    return over;
}

// 「[Fable 5.2] The next that came, or NULL: what it says, and how long that is.」
void *carry_next(const char **says, int *length) {
    pthread_mutex_lock(&held);
    natsMsg *m = NULL;
    if (waits > 0) {
        m = waiting[0];
        memmove(waiting, waiting + 1, (size_t) --waits * sizeof waiting[0]);
    }
    pthread_mutex_unlock(&held);
    if (m != NULL) {
        *says = natsMsg_GetData(m);
        *length = natsMsg_GetDataLength(m);
    }
    return m;
}

// 「[Fable 5.2] It is where its agent reads it: NATS keeps it no more. Else NATS hands it again, in ten seconds.」
// 「[Opus 5.6] Said to the address the message itself has for it, and not through nats.c's natsMsg_Ack: that」
// 「[Opus 5.6] reads the ask the message came with (js.c, _ackMsg), which `drop` let go once it ended. What NATS」
// 「[Opus 5.6] was not told is in `reason`, which is empty when it was: it hands such a message again, and laye,」
// 「[Opus 5.6] which is told `what`, asks again.」
void carry_done(void *m, int landed, const char *what, char *reason, size_t size) {
    const char *to = natsMsg_GetReply(m);
    if (!handed(m)) what = landed ? jsAckAck : jsAckNak " {\"delay\":10000000000}";
    // 「[Opus 5.6] Under the lock: the worker takes a link that was closed away under it, and lets go of it after.」
    pthread_mutex_lock(&linked);
    natsStatus s = to == NULL ? NATS_ILLEGAL_STATE : link_ == NULL ? NATS_CONNECTION_CLOSED
        : natsConnection_PublishString(link_, to, what);
    pthread_mutex_unlock(&linked);
    snprintf(reason, size, "%s", s == NATS_OK ? "" : natsStatus_GetText(s));
    natsMsg_Destroy(m);
}

// 「[Fable 5.2] Why nothing can come now; empty when it can.」
void carry_why(char *out, size_t size) {
    pthread_mutex_lock(&held);
    snprintf(out, size, "%s%s%s", closed_, closed_[0] && why[0] ? "; " : "", why);
    pthread_mutex_unlock(&held);
}

// 「[Opus 5.6] The server it is on, or was on last; empty until it was on one.」
void carry_at(char *out, size_t size) {
    pthread_mutex_lock(&held);
    snprintf(out, size, "%s", at);
    pthread_mutex_unlock(&held);
}

// 「[Opus 5.6] The next thing that happened once and is not said yet. 0 when there is none.」
int carry_heard(char *out, size_t size) {
    pthread_mutex_lock(&held);
    int one = happened > 0;
    if (one) {
        snprintf(out, size, "%s", events[0]);
        memmove(events, events + 1, (size_t) --happened * sizeof events[0]);
    } else if (unsaid > 0) {
        snprintf(out, size, "%d things more happened than mycelia has room to say", unsaid);
        unsaid = 0;
        one = 1;
    }
    pthread_mutex_unlock(&held);
    return one;
}
