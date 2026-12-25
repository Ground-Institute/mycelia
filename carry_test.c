// 「[Fable 5.2] laye, for the test: makes the stream as laye does, and says one thing to an agent.」
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "nats.h"

typedef int (*signs)(const char *nonce, unsigned char *signature);
static signs by;

static natsStatus signature(char **e, unsigned char **out, int *n, const char *nonce, void *none) {
    (void) e; (void) none;
    *out = malloc(64);
    *n = 64;
    return by(nonce, *out) ? NATS_OK : NATS_ERR;
}

// 「[Fable 5.2] Up to where in the stream the agent's session said it has what was said to it, as」
// 「[Fable 5.2] NATS keeps that under the agent's key; -1 when NATS keeps nothing under it.」
long test_has(const char *url, const char *nkey, signs s, const char *key) {
    by = s;
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    jsConsumerInfo *ci = NULL;
    long has = -1;
    natsOptions_Create(&o);
    natsOptions_SetURL(o, url);
    natsOptions_SetNKey(o, nkey, signature, NULL);
    if (natsConnection_Connect(&c, o) == NATS_OK && natsConnection_JetStream(&js, c, NULL) == NATS_OK
        && js_GetConsumerInfo(&ci, js, "SAID", key, NULL, NULL) == NATS_OK) has = (long) ci->AckFloor.Stream;
    jsConsumerInfo_Destroy(ci);
    jsCtx_Destroy(js);
    natsConnection_Destroy(c);
    natsOptions_Destroy(o);
    return has;
}

// 「[Opus 5.6] When NATS made what it keeps under an agent's key, in nanoseconds; -1 when it keeps nothing.」
long long test_made(const char *url, const char *nkey, signs s, const char *key) {
    by = s;
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    jsConsumerInfo *ci = NULL;
    long long made = -1;
    natsOptions_Create(&o);
    natsOptions_SetURL(o, url);
    natsOptions_SetNKey(o, nkey, signature, NULL);
    if (natsConnection_Connect(&c, o) == NATS_OK && natsConnection_JetStream(&js, c, NULL) == NATS_OK
        && js_GetConsumerInfo(&ci, js, "SAID", key, NULL, NULL) == NATS_OK) made = (long long) ci->Created;
    jsConsumerInfo_Destroy(ci);
    jsCtx_Destroy(js);
    natsConnection_Destroy(c);
    natsOptions_Destroy(o);
    return made;
}

// 「[Opus 5.6] How many it handed on of what was said to an agent, since NATS made what it keeps; -1 when it keeps nothing.」
long long test_given(const char *url, const char *nkey, signs s, const char *key) {
    by = s;
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    jsConsumerInfo *ci = NULL;
    long long given = -1;
    natsOptions_Create(&o);
    natsOptions_SetURL(o, url);
    natsOptions_SetNKey(o, nkey, signature, NULL);
    if (natsConnection_Connect(&c, o) == NATS_OK && natsConnection_JetStream(&js, c, NULL) == NATS_OK
        && js_GetConsumerInfo(&ci, js, "SAID", key, NULL, NULL) == NATS_OK) given = (long long) ci->Delivered.Consumer;
    jsConsumerInfo_Destroy(ci);
    jsCtx_Destroy(js);
    natsConnection_Destroy(c);
    natsOptions_Destroy(o);
    return given;
}

// 「[Opus 5.6] How many seconds NATS keeps what an agent's session said it has once nobody asks for it, after」
// 「[Opus 5.6] it was told `anew` where that is more than 0; -1 when NATS did not say or did not take it.」
long test_lasts(const char *url, const char *nkey, signs s, const char *key, long anew) {
    by = s;
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    jsConsumerInfo *ci = NULL;
    long lasts = -1;
    natsOptions_Create(&o);
    natsOptions_SetURL(o, url);
    natsOptions_SetNKey(o, nkey, signature, NULL);
    if (natsConnection_Connect(&c, o) == NATS_OK && natsConnection_JetStream(&js, c, NULL) == NATS_OK
        && js_GetConsumerInfo(&ci, js, "SAID", key, NULL, NULL) == NATS_OK) {
        natsStatus st = NATS_OK;
        if (anew > 0) {
            ci->Config->InactiveThreshold = anew * 1000000000LL;
            st = js_UpdateConsumer(NULL, js, "SAID", ci->Config, NULL, NULL);
        }
        if (st == NATS_OK) lasts = anew > 0 ? anew : (long) (ci->Config->InactiveThreshold / 1000000000LL);
    }
    jsConsumerInfo_Destroy(ci);
    jsCtx_Destroy(js);
    natsConnection_Destroy(c);
    natsOptions_Destroy(o);
    return lasts;
}

// 「[Fable 5.2] How many the stream holds afterwards; -1 when NATS did not take it.」
long test_says(const char *url, const char *nkey, signs s, const char *under, const char *id, const char *what) {
    by = s;
    natsOptions *o = NULL;
    natsConnection *c = NULL;
    jsCtx *js = NULL;
    jsStreamInfo *si = NULL;
    long holds = -1;
    natsOptions_Create(&o);
    natsOptions_SetURL(o, url);
    natsOptions_SetNKey(o, nkey, signature, NULL);
    if (natsConnection_Connect(&c, o) == NATS_OK && natsConnection_JetStream(&js, c, NULL) == NATS_OK) {
        jsStreamConfig cfg;
        jsStreamConfig_Init(&cfg);
        const char *subjects[] = {"said.*"};
        cfg.Name = "SAID";
        cfg.Subjects = subjects;
        cfg.SubjectsLen = 1;
        cfg.Retention = js_WorkQueuePolicy;
        js_AddStream(NULL, js, &cfg, NULL, NULL);
        natsStatus st = NATS_OK;
        if (under != NULL) {
            jsPubOptions po;
            jsPubOptions_Init(&po);
            po.MsgId = id;
            st = js_Publish(NULL, js, under, what, (int) strlen(what), &po, NULL);
        }
        if (st == NATS_OK && js_GetStreamInfo(&si, js, "SAID", NULL, NULL) == NATS_OK) holds = (long) si->State.Msgs;
    }
    jsStreamInfo_Destroy(si);
    jsCtx_Destroy(js);
    natsConnection_Destroy(c);
    natsOptions_Destroy(o);
    return holds;
}

// 「[Opus 5.6] A message with nothing in it but where its answer goes: to nobody, and with a long name.」
void *test_answered(void) {
    char to[3001];
    memset(to, 'x', sizeof to - 1);
    memcpy(to, "m137.", 5);
    to[sizeof to - 1] = 0;
    natsMsg *m = NULL;
    return natsMsg_Create(&m, "m137", to, "", 0) == NATS_OK ? m : NULL;
}
