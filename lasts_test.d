module lasts_test;

// 「[Opus 5.5] CTFE tests — failure shows as a compile error.」

import lasts : until, over, unbase64UrlInto;

// 「[Opus 5.5] A door session as laye signs one (mycelia_door.rs send): its claims, and a」
// 「[Opus 5.5] signature that is not read here. Its exp is 2026-11-28T19:07:11Z.」
enum door = "eyJhbGciOiJFZERTQSIsInR5cCI6IkpXVCJ9"
    ~ ".eyJpc3MiOiJodHRwczovL2xheWUuZ3JvdW5kLmluc3RpdHV0ZSIsInN1YiI6ImRpZDprZXk6ejZNayIsImF1ZCI6WyJsYXllLWRvb3IiXSwiZXhwIjoxNzk1ODkyODMxLCJpYXQiOjE3OTUyODgwMzEsImp0aSI6ImoiLCJsYWJlbCI6IlJPT1QiLCJyb3V0ZSI6InIifQ"
    ~ ".c2ln";
static assert(until(door) == 1_795_892_831);

// 「[Opus 5.5] Over once its exp is now or past, as laye has it; until then it is not.」
static assert(over(until(door), 1_795_892_831));
static assert(over(until(door), 1_797_104_390));
static assert(!over(until(door), 1_795_892_830));

// 「[Opus 5.5] What is no JWT says no end, and laye judges it as it did.」
static assert(until("") == -1);
static assert(until("no-dots") == -1);
static assert(until("one.dot") == -1);
static assert(until("a.!!!.c") == -1);
static assert(until("a.e30.c") == -1, "{} names no exp");
static assert(!over(-1, 1_797_104_390));

// 「[Opus 5.5] base64url without padding, '-' and '_' among it.」
char[8] decoded(string s)() {
    char[8] b = '.';
    unbase64UrlInto(s, b[]);
    return b;
}
static assert(decoded!"Pz8-"()[0 .. 3] == "??>");
static assert(decoded!"Pz8_"()[0 .. 3] == "???");
static assert(decoded!"YQ"()[0 .. 1] == "a");
static assert(unbase64UrlInto("YWJj", new char[2]) == size_t.max, "what does not fit is not read");
static assert(unbase64UrlInto("YW=j", new char[8]) == size_t.max, "padding is no base64url");
