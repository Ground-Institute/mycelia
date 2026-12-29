// The Keychain and the door, on a machine that has neither (touch.c and
// door.m are the Mac's).
//
// mycelia on such a machine asks the node and keeps what it learns for the
// sessions there, as on the Mac. It holds no person's session, so a press made
// on it is answered with why, and the press is the Mac's to make.

#include <string.h>

// Apple's errSecUnimplemented, which is what this is: no Keychain here.
#define NO_KEYCHAIN (-4)

int touch_ask(const char *reason, char *why, int cap);

int touch_keep(const unsigned char *held, int n) {
    (void) held;
    (void) n;
    return NO_KEYCHAIN;
}

int touch_take(unsigned char *out, int cap, const char *prompt, int *n) {
    (void) out;
    (void) cap;
    (void) prompt;
    *n = 0;
    return NO_KEYCHAIN;
}

int touch_keep_finger(const char *boot, int n) {
    (void) boot;
    (void) n;
    return NO_KEYCHAIN;
}

int touch_take_finger(char *out, int cap, int *n) {
    (void) out;
    (void) cap;
    *n = 0;
    return NO_KEYCHAIN;
}

int this_boot(char *out, int cap) {
    (void) out;
    (void) cap;
    return 0;
}

// 「[Opus 5.6] Nobody is let in here: there is no Touch ID to put a finger on.」
int caller_is_claude(int fd, char *why, int cap) {
    (void) fd;
    return touch_ask("", why, cap) == 0;
}

// There was never a seed kept here: nothing to remove, said as nothing found.
int touch_forget_seed(void) {
    return -25300;
}

void touch_said(int st, char *out, int cap) {
    const char *said = st == NO_KEYCHAIN
        ? "this machine keeps no Keychain, so mycelia here holds no person's session: presses are made on the Mac, in Mycelia.app"
        : "";
    out[0] = 0;
    if (cap <= 0) return;
    strncpy(out, said, (size_t) cap - 1);
    out[cap - 1] = 0;
}

// No browser comes back to a door here.
int door_url(char *out, int cap, double seconds) {
    (void) seconds;
    if (cap > 0) out[0] = 0;
    return 0;
}

// No Touch ID here: ag is paired with a finger on a Mac, and nowhere else.
int touch_ask(const char *reason, char *why, int cap) {
    (void) reason;
    const char said[] = "this machine has no Touch ID to pair ag with";
    int n = 0;
    while (said[n] != 0 && n + 1 < cap) { why[n] = said[n]; n++; }
    if (cap > 0) why[n] = 0;
    return -1;
}
