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

#define STREAM "SAID"
#define MOST_AGENTS 64
#define MOST_WAITING 256
#define KEY_BYTES 64
#define SECOND 1000000000LL
// 「[Opus 5.6] How long one ask lasts, in milliseconds; a test's is shorter (Makefile, carry_short.o).」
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
static char url[256], nkey[KEY_BYTES], why[1280];
static char wanted[MOST_AGENTS][KEY_BYTES];
static int wants;
static natsMsg *waiting[MOST_WAITING];
static int waits;
static signs sign_;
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

// "regardless of policy, we are being terribly inefficient"
// 「[Opus 5.6] What NATS knows of an agent may have been made by a mycelia that asked for another time, older」
// 「[Opus 5.6] or newer. nats.c refuses to ask for it then (js.c, _checkConfig), and nothing would come to that」
// 「[Opus 5.6] agent. It is given this one's time where it is: NATS keeps what the agent has (nats-server 2.14.6,」
// 「[Opus 5.6] consumer.go, updateConfig). The whole of `as` is sent: what is left out NATS sets back.」
// 「[Opus 5.6] False when its time is not what differs; and when NATS did not say or did not take it, which」
// 「[Opus 5.6] `reason` then says after what it said already.」
static bool given_time(jsCtx *js, Agent *a, const jsConsumerConfig *as, char *reason, size_t size) {
    jsConsumerInfo *is = NULL;
    jsErrCode code = 0;
    const char *what = "; what NATS knows of it was not read: ";
    natsStatus s = js_GetConsumerInfo(&is, js, STREAM, a->key, NULL, &code);
    if (s == NATS_OK) {
        bool differs = is->Config != NULL && is->Config->InactiveThreshold != as->InactiveThreshold;
        jsConsumerInfo_Destroy(is);
        if (!differs) return false;
        jsConsumerConfig c = *as;
        c.Durable = a->key;
        what = "; it was not given this mycelia's time: ";
        s = js_UpdateConsumer(NULL, js, STREAM, &c, NULL, &code);
        if (s == NATS_OK) return true;
    }
    size_t n = strlen(reason);
    n += (size_t) snprintf(reason + n, size - n, "%s", what);
    if (n < size) refused(reason + n, size - n, s, code);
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
    so.Stream = STREAM;
    so.ManualAck = true;
    so.Config.AckPolicy = js_AckExplicit;
    so.Config.AckWait = 30 * SECOND;
    so.Config.FilterSubject = under;
    // 「[Fable 5.2] What NATS knows of an agent that ran nowhere for a week is let go; what is said to it is not.」
    so.Config.InactiveThreshold = 7 * 24 * 3600 * SECOND;
    natsStatus s = js_PullSubscribeAsync(&a->sub, js, under, a->key, came, NULL, &o, &so, &code);
    if (s == NATS_OK) return;
    char reason[1024];
    refused(reason, sizeof reason, s, code);
    // 「[Opus 5.6] Refused by nats.c itself, and not by NATS: what is there differs from what is asked for.」
    if (s == NATS_ERR && code == 0 && given_time(js, a, &so.Config, reason, sizeof reason)) {
        s = js_PullSubscribeAsync(&a->sub, js, under, a->key, came, NULL, &o, &so, &code);
        if (s == NATS_OK) return;
        refused(reason, sizeof reason, s, code);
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
        if (c == NULL && (c = link_()) == NULL) { sleep(4); continue; }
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
void carry_done(void *m, int landed) {
    if (landed) natsMsg_Ack(m, NULL);
    else natsMsg_NakWithDelay(m, 10000, NULL);
    natsMsg_Destroy(m);
}

// 「[Fable 5.2] Why nothing can come now; empty when it can.」
void carry_why(char *out, size_t size) {
    pthread_mutex_lock(&held);
    snprintf(out, size, "%s", why);
    pthread_mutex_unlock(&held);
}
