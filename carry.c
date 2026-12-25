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

#define STREAM "SAID"
// 「[Opus 5.6] Not under `said.`, where the stream itself answers what is asked.」
#define HANDED "handed."
#define MOST_AGENTS 64
// 「[Opus 5.6] Those that run, and those that ended in the last day.」
#define MOST_HEARD 256
#define MOST_WAITING 256
#define KEY_BYTES 64
#define SECOND 1000000000LL
// 「[Opus 5.6] How long one ask lasts, in milliseconds; a test's is shorter (Makefile, carry_short.o).」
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
    // 「[Fable 5.2] How many seconds it has been asked for without a word against it.」
    int well;
} Agent;

static pthread_mutex_t held = PTHREAD_MUTEX_INITIALIZER;
static char url[256], nkey[KEY_BYTES], why[1280];
static char wanted[MOST_AGENTS][KEY_BYTES];
static int wants;
static natsMsg *waiting[MOST_WAITING];
static int waits;
// 「[Opus 5.6] What the answers go over: the one link, once it was made.」
static natsConnection *answered_over;
static signs sign_;
// 「[Fable 5.2] The worker's alone, but for `ended`, which NATS's threads set under the lock.」
static Agent agents[MOST_HEARD];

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

static bool handed(natsMsg *m) {
    return strncmp(natsMsg_GetSubject(m), HANDED, sizeof HANDED - 1) == 0;
}

static void answers(natsConnection *c, natsMsg *m, const char *what) {
    const char *to = natsMsg_GetReply(m);
    if (c == NULL || to == NULL) return;
    natsStatus s = natsConnection_PublishString(c, to, what);
    // 「[Opus 5.6] laye heard nothing, says so, and asks again.」
    if (s != NATS_OK) say("laye was not answered on", to, natsStatus_GetText(s));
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
    if (gone) { a->key[0] = 0; a->since = 0; }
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

static bool listens(natsConnection *c, Agent *a) {
    if (a->asks != NULL) return true;
    char under[KEY_BYTES + sizeof HANDED];
    snprintf(under, sizeof under, HANDED "%s", a->key);
    natsStatus s = natsConnection_Subscribe(&a->asks, c, under, came, NULL);
    if (s == NATS_OK) return true;
    a->asks = NULL;
    say("what is asked of an agent here is not heard", a->key, natsStatus_GetText(s));
    return false;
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
    // 「[Fable 5.2] What NATS knows of an agent that ran nowhere for a week is let go; what is said to it is not.」
    so.Config.InactiveThreshold = 7 * 24 * 3600 * SECOND;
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

static natsConnection *link_(void) {
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    natsStatus s = natsOptions_Create(&o);
    if (s == NATS_OK) s = natsOptions_SetURL(o, url);
    if (s == NATS_OK) s = natsOptions_SetName(o, "mycelia");
    if (s == NATS_OK) s = natsOptions_SetNKey(o, nkey, signature, NULL);
    if (s == NATS_OK) s = natsOptions_SetMaxReconnect(o, -1);
    if (s == NATS_OK) s = natsOptions_SetTimeout(o, 2000);
    if (s == NATS_OK) s = natsConnection_Connect(&c, o);
    natsOptions_Destroy(o);
    if (s != NATS_OK) {
        const char *said = nats_GetLastError(NULL);
        say("NATS is not reached at", url, said != NULL && said[0] ? said : natsStatus_GetText(s));
        return NULL;
    }
    say("", "", "");
    return c;
}

static void *works(void *none) {
    (void) none;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    for (;; sleep(1)) {
        if (c == NULL) {
            if ((c = link_()) == NULL) { sleep(4); continue; }
            pthread_mutex_lock(&held);
            answered_over = c;
            pthread_mutex_unlock(&held);
        }
        if (js == NULL) {
            jsOptions o;
            jsOptions_Init(&o);
            o.Wait = 3000;
            if (natsConnection_JetStream(&js, c, &o) != NATS_OK) { js = NULL; continue; }
        }
        if (natsConnection_IsReconnecting(c)) { say("NATS is not reached at", url, "it is dialed again"); continue; }
        char now[MOST_AGENTS][KEY_BYTES];
        pthread_mutex_lock(&held);
        int n = wants;
        memcpy(now, wanted, sizeof now);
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
            if (a == NULL && free_ == NULL && oldest != NULL) { drop(oldest, true); free_ = oldest; }
            if (a == NULL && free_ != NULL) { a = free_; snprintf(a->key, sizeof a->key, "%s", now[w]); }
            if (a != NULL) { a->wanted = true; a->since = 0; }
        }
        bool all = true;
        for (int i = 0; i < MOST_HEARD; i++) {
            Agent *a = &agents[i];
            if (!a->key[0]) continue;
            pthread_mutex_lock(&held);
            bool over = a->ended;
            pthread_mutex_unlock(&held);
            if (!a->wanted) {
                if (a->since == 0) { drop(a, false); a->since = time(NULL); }
                else if (time(NULL) - a->since >= ENDED_HEARD) drop(a, true);
                continue;
            }
            if (!listens(c, a)) all = false;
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
// 「[Opus 5.6] Asked for, laye is told `what`, which is JSON.」
void carry_done(void *m, int landed, const char *what) {
    if (handed(m)) {
        pthread_mutex_lock(&held);
        natsConnection *c = answered_over;
        pthread_mutex_unlock(&held);
        answers(c, m, what);
    } else if (landed) natsMsg_Ack(m, NULL);
    else natsMsg_NakWithDelay(m, 10000, NULL);
    natsMsg_Destroy(m);
}

// 「[Fable 5.2] Why nothing can come now; empty when it can.」
void carry_why(char *out, size_t size) {
    pthread_mutex_lock(&held);
    snprintf(out, size, "%s", why);
    pthread_mutex_unlock(&held);
}
