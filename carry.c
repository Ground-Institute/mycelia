// "Just use NATS"
//
// 「[Fable 5.2] mycelia's link to this machine's NATS, by NATS's own C client. A thread of its own keeps」
// 「[Fable 5.2] it: it asks for what is said to each agent that runs here, and puts what comes in a list.」
// 「[Fable 5.2] mycelia's loop takes from the list (carried.d), and only what it has put where the agent」
// 「[Fable 5.2] reads it is confirmed. Nothing of D runs on this thread but the signature.」

#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "nats.h"
// 「[Opus 5.6] For the words JetStream takes as an answer to a message (jsAckAck, jsAckNak).」
#include "js.h"

#define STREAM "SAID"
#define MOST_AGENTS 64
#define MOST_WAITING 256
#define KEY_BYTES 64
#define SECOND 1000000000LL
// 「[Opus 5.6] How long one ask lasts, in milliseconds; a test's is shorter (Makefile, carry_watched.o).」
#ifndef ASK_LASTS
#define ASK_LASTS 300000
#endif

typedef int (*signs)(const char *nonce, unsigned char *signature);

typedef struct {
    char key[KEY_BYTES];
    natsSubscription *sub;
    bool ended;
    bool wanted;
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
static char wanted[MOST_AGENTS][KEY_BYTES];
static int wants;
static natsMsg *waiting[MOST_WAITING];
static int waits;
static signs sign_;
// 「[Opus 5.6] The one link to NATS, once there is one; what is confirmed is confirmed over it. Its lock is its own:」
// 「[Opus 5.6] whoever holds it may wait for NATS, and `held`, which NATS's own threads take, never waits for that.」
static pthread_mutex_t linked = PTHREAD_MUTEX_INITIALIZER;
static natsConnection *link_;
// 「[Fable 5.2] The worker's alone, but for `ended`, which NATS's threads set under the lock.」
static Agent agents[MOST_AGENTS];

static void say(const char *what, const char *of, const char *said) {
    pthread_mutex_lock(&held);
    snprintf(why, sizeof why, "%s%s%s%s%s", what, of[0] ? " " : "", of, said[0] ? ": " : "", said);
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

static void came(natsConnection *c, natsSubscription *s, natsMsg *m, void *none) {
    (void) c; (void) s; (void) none;
    pthread_mutex_lock(&held);
    bool room = waits < MOST_WAITING;
    if (room) waiting[waits++] = m;
    pthread_mutex_unlock(&held);
    // 「[Fable 5.2] Not confirmed: NATS hands it again.」
    if (!room) natsMsg_Destroy(m);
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
    pthread_mutex_lock(&held);
    a->sub = NULL;
    a->ended = false;
    a->well = 0;
    if (gone) a->key[0] = 0;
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

static void take(jsCtx *js, Agent *a) {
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
    if (s == NATS_OK) return;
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
            if (s == NATS_OK) return;
            refused(reason, sizeof reason, s, code);
        }
    }
    a->sub = NULL;
    // 「[Fable 5.2] Nothing was ever said to an agent: laye makes the stream at the first release.」
    if (code == JSStreamNotFoundErr) say("", "", "");
    else say("what is said to agents here is not asked for", a->key, reason);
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
    int calm = 0;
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
            for (int i = 0; i < MOST_AGENTS; i++) drop(&agents[i], false);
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
        char now[MOST_AGENTS][KEY_BYTES];
        pthread_mutex_lock(&held);
        int n = wants;
        memcpy(now, wanted, sizeof now);
        pthread_mutex_unlock(&held);
        for (int i = 0; i < MOST_AGENTS; i++) agents[i].wanted = false;
        for (int w = 0; w < n; w++) {
            Agent *a = NULL, *free_ = NULL;
            for (int i = 0; i < MOST_AGENTS && a == NULL; i++) {
                if (agents[i].key[0] && strcmp(agents[i].key, now[w]) == 0) a = &agents[i];
                else if (!agents[i].key[0] && free_ == NULL) free_ = &agents[i];
            }
            if (a == NULL && free_ != NULL) { a = free_; snprintf(a->key, sizeof a->key, "%s", now[w]); }
            if (a != NULL) a->wanted = true;
        }
        bool all = true;
        for (int i = 0; i < MOST_AGENTS; i++) {
            Agent *a = &agents[i];
            if (!a->key[0]) continue;
            pthread_mutex_lock(&held);
            bool over = a->ended;
            pthread_mutex_unlock(&held);
            if (!a->wanted) { drop(a, true); continue; }
            if (over) drop(a, false);
            if (a->sub == NULL) take(js, a);
            else if (a->well < 5) a->well++;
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

// 「[Fable 5.2] The agents that run here, each by its key: `z6Mk…\n` for each. How many it has no room for.」
int carry_wants(const char *keys) {
    int over = 0;
    pthread_mutex_lock(&held);
    wants = 0;
    while (*keys) {
        size_t n = strcspn(keys, "\n");
        if (n > 0 && n < KEY_BYTES) {
            if (wants < MOST_AGENTS) {
                memcpy(wanted[wants], keys, n);
                wanted[wants++][n] = 0;
            } else over++;
        }
        keys += n + (keys[n] != 0);
    }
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
// 「[Opus 5.6] was not told is in `reason`, which is empty when it was: it hands such a message again.」
void carry_done(void *m, int landed, char *reason, size_t size) {
    const char *to = natsMsg_GetReply(m);
    // 「[Opus 5.6] Under the lock: the worker takes a link that was closed away under it, and lets go of it after.」
    pthread_mutex_lock(&linked);
    natsStatus s = to == NULL ? NATS_ILLEGAL_STATE : link_ == NULL ? NATS_CONNECTION_CLOSED
        : natsConnection_PublishString(link_, to, landed ? jsAckAck : jsAckNak " {\"delay\":10000000000}");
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
