// The person's session at the node, kept in the Keychain behind Touch ID.
//
// "kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"
//
// Only a binary signed with the team's profile and its Keychain group sees the
// item (an unsigned one is refused -34018, and finds nothing), and taking the
// session out asks for a touch. What mycelia takes out it holds until it stops.

#include <Security/Security.h>
#include <errno.h>
#include <mach/message.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <sys/un.h>

static CFMutableDictionaryRef item(CFStringRef account) {
    CFMutableDictionaryRef q = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(q, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(q, kSecAttrService, CFSTR("mycelia"));
    CFDictionarySetValue(q, kSecAttrAccount, account);
    CFDictionarySetValue(q, kSecUseDataProtectionKeychain, kCFBooleanTrue);
    return q;
}

static CFMutableDictionaryRef session(void) { return item(CFSTR("session")); }

// "After a reboot, you put your finger on once."
// 「[Opus 5.6] Which start of this Mac the person put a finger on in, kept as the session is: in this」
// 「[Opus 5.6] group alone, so no agent writes it. The OSStatus.」
int touch_keep_finger(const char *boot, int n) {
    CFMutableDictionaryRef gone = item(CFSTR("paired"));
    OSStatus st = SecItemDelete(gone);
    CFRelease(gone);
    if (st != errSecSuccess && st != errSecItemNotFound) return st;
    CFMutableDictionaryRef q = item(CFSTR("paired"));
    CFDictionarySetValue(q, kSecAttrAccessible, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly);
    CFDataRef v = CFDataCreate(NULL, (const UInt8 *) boot, n);
    CFDictionarySetValue(q, kSecValueData, v);
    st = SecItemAdd(q, NULL);
    CFRelease(v);
    CFRelease(q);
    return st;
}

// 「[Opus 5.6] What was kept, into out. The OSStatus; the bytes in *n.」
int touch_take_finger(char *out, int cap, int *n) {
    *n = 0;
    CFMutableDictionaryRef q = item(CFSTR("paired"));
    CFDictionarySetValue(q, kSecReturnData, kCFBooleanTrue);
    CFTypeRef got = NULL;
    OSStatus st = SecItemCopyMatching(q, &got);
    if (st == errSecSuccess) {
        CFIndex len = CFDataGetLength((CFDataRef) got);
        if (len > cap) st = errSecBufferTooSmall;
        else { memcpy(out, CFDataGetBytePtr((CFDataRef) got), len); *n = (int) len; }
        CFRelease(got);
    }
    CFRelease(q);
    return st;
}

// Keeps the session on this device, in place of the one kept before: a new
// passkey at home is a new session. The OSStatus.
//
// "next reboot i expect to have to put my finger again."
// Readable once the Mac is unlocked after it starts, and not before: the
// finger at the login is the touch, once a boot. A touch asked of every
// mycelia that starts was asked again at every install and restart.
int touch_keep(const unsigned char *held, int n) {
    CFMutableDictionaryRef gone = session();
    OSStatus st = SecItemDelete(gone);
    CFRelease(gone);
    if (st != errSecSuccess && st != errSecItemNotFound) return st;

    CFMutableDictionaryRef q = session();
    CFDictionarySetValue(q, kSecAttrAccessible, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly);
    CFDataRef v = CFDataCreate(NULL, held, n);
    CFDictionarySetValue(q, kSecValueData, v);
    st = SecItemAdd(q, NULL);
    CFRelease(v);
    CFRelease(q);
    return st;
}

// Takes the session out into out, asking for a touch with prompt. The
// OSStatus; the bytes taken in *n.
int touch_take(unsigned char *out, int cap, const char *prompt, int *n) {
    *n = 0;
    CFMutableDictionaryRef q = session();
    CFDictionarySetValue(q, kSecReturnData, kCFBooleanTrue);
    CFStringRef p = CFStringCreateWithCString(NULL, prompt, kCFStringEncodingUTF8);
    CFDictionarySetValue(q, kSecUseOperationPrompt, p);
    CFTypeRef got = NULL;
    OSStatus st = SecItemCopyMatching(q, &got);
    if (st == errSecSuccess) {
        CFIndex len = CFDataGetLength((CFDataRef) got);
        if (len > cap) st = errSecBufferTooSmall;
        else { memcpy(out, CFDataGetBytePtr((CFDataRef) got), len); *n = (int) len; }
        CFRelease(got);
    }
    CFRelease(p);
    CFRelease(q);
    return st;
}

// Removes the person's seed kept before presses were made in the session
// (account "person"), which nothing reads since. Only this signed binary
// reaches the item. The OSStatus; errSecItemNotFound is nothing left to remove.
int touch_forget_seed(void) {
    CFMutableDictionaryRef q = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(q, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(q, kSecAttrService, CFSTR("mycelia"));
    CFDictionarySetValue(q, kSecAttrAccount, CFSTR("person"));
    CFDictionarySetValue(q, kSecUseDataProtectionKeychain, kCFBooleanTrue);
    OSStatus st = SecItemDelete(q);
    CFRelease(q);
    return st;
}

// What an OSStatus says, in Apple's words, into out.
void touch_said(int st, char *out, int cap) {
    out[0] = 0;
    CFStringRef m = SecCopyErrorMessageString(st, NULL);
    if (m) { CFStringGetCString(m, out, cap, kCFStringEncodingUTF8); CFRelease(m); }
}

// "Anything else is refused, and doesn't get to ask for your finger."
//
// 「[Opus 5.6] Who is at the other end of a connection to mycelia's socket: macOS names the process that」
// 「[Opus 5.6] opened it by its audit token, which no other process gets, and checks that what runs there」
// 「[Opus 5.6] is Claude Code as Anthropic signed it.」
#define CLAUDE_CODE "anchor apple generic and identifier \"com.anthropic.claude-code\" and certificate leaf[subject.OU] = \"Q6L2SF6YDW\""

static void why_not(char *why, int cap, const char *what, OSStatus st) {
    char words[160] = "";
    CFStringRef s = SecCopyErrorMessageString(st, NULL);
    if (s) {
        CFStringGetCString(s, words, sizeof words, kCFStringEncodingUTF8);
        CFRelease(s);
    }
    snprintf(why, cap, "%s: OSStatus %d %s", what, (int) st, words);
}

// 「[Opus 5.6] Whether the process a token names is Claude Code. 0 with who it is, or why it is not known, in why.」
static int token_is_claude(const audit_token_t *token, char *why, int cap) {
    CFDataRef t = CFDataCreate(NULL, (const UInt8 *) token, sizeof *token);
    const void *k[] = { kSecGuestAttributeAudit }, *v[] = { t };
    CFDictionaryRef who = CFDictionaryCreate(NULL, k, v, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    SecCodeRef code = NULL;
    OSStatus st = SecCodeCopyGuestWithAttributes(NULL, who, kSecCSDefaultFlags, &code);
    CFRelease(who);
    CFRelease(t);
    if (st != errSecSuccess) {
        why_not(why, cap, "what called is not known to macOS", st);
        return 0;
    }
    SecRequirementRef claude = NULL;
    st = SecRequirementCreateWithString(CFSTR(CLAUDE_CODE), kSecCSDefaultFlags, &claude);
    if (st == errSecSuccess) st = SecCodeCheckValidity(code, kSecCSDefaultFlags, claude);
    if (st != errSecSuccess) {
        char path[512] = "";
        CFURLRef at = NULL;
        if (SecCodeCopyPath((SecStaticCodeRef) code, kSecCSDefaultFlags, &at) == errSecSuccess && at) {
            CFURLGetFileSystemRepresentation(at, true, (UInt8 *) path, sizeof path);
            CFRelease(at);
        }
        char what[700];
        snprintf(what, sizeof what, "process %d, %s, is not Claude Code as Anthropic signed it", (int) token->val[5], path);
        why_not(why, cap, what, st);
    }
    if (claude) CFRelease(claude);
    CFRelease(code);
    return st == errSecSuccess;
}

// 「[Opus 5.6] Every session's ag asks every five seconds: a process found to be Claude Code is not looked」
// 「[Opus 5.6] at again. Its token is of that process running that program: another process, or another」
// 「[Opus 5.6] program in this one, has another.」
static audit_token_t known[64];
static int known_next;

static int known_or_claude(const audit_token_t *token, char *why, int cap) {
    for (int i = 0; i < 64; i++)
        if (memcmp(&known[i], token, sizeof *token) == 0) return 1;
    if (!token_is_claude(token, why, cap)) return 0;
    known[known_next] = *token;
    known_next = (known_next + 1) % 64;
    return 1;
}

// 「[Opus 5.6] 1 when Claude Code called, else 0 with who did, or why it is not known, in why.」
int caller_is_claude(int fd, char *why, int cap) {
    if (cap > 0) why[0] = 0;
    audit_token_t token;
    socklen_t len = sizeof token;
    if (getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &len) != 0 || len != sizeof token) {
        snprintf(why, cap, "macOS does not say who called: %s", strerror(errno));
        return 0;
    }
    return known_or_claude(&token, why, cap);
}

// "After a reboot, you put your finger on once."
// 「[Opus 5.6] Which start of this Mac this is: macOS makes a new one each time. How long it is, or 0.」
int this_boot(char *out, int cap) {
    size_t n = cap;
    if (sysctlbyname("kern.bootsessionuuid", out, &n, NULL, 0) != 0) return 0;
    while (n > 0 && out[n - 1] == 0) n--;
    return (int) n;
}
