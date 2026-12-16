module lasts;

// "how do we make it a lot more like red screaming obvious, and giving us the user the command as well?"
// "just to have this be more easier to follow, not require an agentic session, and for it to be obvious"
//
// 「[Opus 5.5] Until when the person's session lasts is written in it: laye's door session」
// 「[Opus 5.5] is a JWT, and its exp is when laye stops taking it (laye mycelia_door.rs LIFE,」
// 「[Opus 5.5] seven days). mycelia holds it, so mycelia knows it is over before laye says」
// 「[Opus 5.5] so: laye's own refusal was a 401 whose words ag never drew (2026-12-12).」

import json : jsonNumber;

// 「[Opus 5.5] The most of a payload read: a door session is about 500 bytes whole.」
enum PAYLOAD_BYTES = 1024;

// 「[Opus 5.5] base64url as the bytes it stands for, unpadded as a JWT writes it. size_t.max」
// 「[Opus 5.5] when it is not base64url or does not fit.」
size_t unbase64UrlInto(const(char)[] src, char[] dest) {
    size_t o = 0;
    uint bits = 0;
    int held = 0;
    foreach (c; src) {
        int v;
        if (c >= 'A' && c <= 'Z') v = c - 'A';
        else if (c >= 'a' && c <= 'z') v = c - 'a' + 26;
        else if (c >= '0' && c <= '9') v = c - '0' + 52;
        else if (c == '-') v = 62;
        else if (c == '_') v = 63;
        else return size_t.max;
        bits = (bits << 6) | v;
        held += 6;
        if (held >= 8) {
            held -= 8;
            if (o >= dest.length) return size_t.max;
            dest[o++] = cast(char) ((bits >> held) & 0xFF);
        }
    }
    return o;
}

// 「[Opus 5.5] The exp of a JWT, in seconds since 1970: -1 when it is no JWT or says none.」
long until(const(char)[] jwt) {
    size_t first = 0;
    while (first < jwt.length && jwt[first] != '.') first++;
    if (first >= jwt.length) return -1;
    size_t second = first + 1;
    while (second < jwt.length && jwt[second] != '.') second++;
    if (second >= jwt.length) return -1;
    char[PAYLOAD_BYTES] payload = 0;
    auto n = unbase64UrlInto(jwt[first + 1 .. second], payload[]);
    if (n == size_t.max) return -1;
    return jsonNumber(payload[0 .. n], "exp");
}

// 「[Opus 5.5] Whether a session that lasts until `ends` is over at `now`, as laye has it:」
// 「[Opus 5.5] over once exp <= now (laye-said sessions.rs door_person_of). One that says no」
// 「[Opus 5.5] end is laye's to judge.」
bool over(long ends, long now) {
    return ends >= 0 && ends <= now;
}
