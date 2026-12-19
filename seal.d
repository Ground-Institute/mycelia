module seal;

// "Mycelia will own it by itself without needing anything else except for etcd"
// 「[Opus 5.5] A private project's tree is handed to nobody who does not say who they are, and」
// 「[Opus 5.5] mycelia says nothing. So such a tree is sealed for the machines that serve it: each」
// 「[Opus 5.5] machine's mycelia holds a key of its own, and a tree sealed for its public half is」
// 「[Opus 5.5] opened by that machine alone. What is sealed may stand anywhere anyone can read.」
// 「[Opus 5.5] A sealed tree is MAGIC; n, one byte, and n sealed keys of 80 bytes, the tree's key」
// 「[Opus 5.5] for each machine; the stream's header, 24 bytes; then its chunks, each its length」
// 「[Opus 5.5] in 4 bytes big-endian and the chunk sealed, the last one tagged final.」

extern (C) @nogc nothrow {
    int sodium_init();
    int crypto_box_keypair(ubyte* pk, ubyte* sk);
    int crypto_box_seal(ubyte* c, const(ubyte)* m, ulong mlen, const(ubyte)* pk);
    int crypto_box_seal_open(ubyte* m, const(ubyte)* c, ulong clen, const(ubyte)* pk, const(ubyte)* sk);
    void crypto_secretstream_xchacha20poly1305_keygen(ubyte* k);
    int crypto_secretstream_xchacha20poly1305_init_push(void* state, ubyte* header, const(ubyte)* k);
    int crypto_secretstream_xchacha20poly1305_push(void* state, ubyte* c, ulong* clen, const(ubyte)* m, ulong mlen,
                                                   const(ubyte)* ad, ulong adlen, ubyte tag);
    int crypto_secretstream_xchacha20poly1305_init_pull(void* state, const(ubyte)* header, const(ubyte)* k);
    int crypto_secretstream_xchacha20poly1305_pull(void* state, ubyte* m, ulong* mlen, ubyte* tag, const(ubyte)* c,
                                                   ulong clen, const(ubyte)* ad, ulong adlen);
    void sodium_memzero(void* p, size_t n);
}

enum MAGIC = "mycelia sealed 1\n";
enum PUBLIC = 32;
enum SECRET = 32;
enum KEY = 32;
enum SEALED_KEY = KEY + 48;
enum HEADER = 24;
enum ABYTES = 17;
enum TAG_FINAL = 3;
enum CHUNK = 1 << 16;
// 「[Opus 5.5] libsodium's stream state is 52 bytes; it is kept in more, aligned.」
private enum STATE = 64;

struct Keys {
    ubyte[PUBLIC] public_;
    ubyte[SECRET] secret;
}

// 「[Opus 5.5] Where this machine's key is kept: MYCELIA_SEAL_KEY, else beside what mycelia keeps」
// 「[Opus 5.5] of itself in the user's state.」
string keyPath() {
    import std.path : buildPath;
    import std.process : environment;
    auto named = environment.get("MYCELIA_SEAL_KEY", "");
    if (named.length) return named;
    auto state = environment.get("XDG_STATE_HOME", "");
    if (state.length == 0) state = buildPath(environment.get("HOME", "/"), ".local", "state");
    return buildPath(state, "mycelia", "seal.key");
}

string hexOf(const(ubyte)[] b) {
    enum DIGITS = "0123456789abcdef";
    auto s = new char[b.length * 2];
    foreach (i, x; b) {
        s[2 * i] = DIGITS[x >> 4];
        s[2 * i + 1] = DIGITS[x & 15];
    }
    return cast(string) s;
}

// 「[Opus 5.5] A public key as hex says it; false where it is not 64 hex digits.」
bool unhex(const(char)[] s, ref ubyte[PUBLIC] into) {
    int digit(char c) {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    }
    if (s.length != 2 * PUBLIC) return false;
    foreach (i; 0 .. PUBLIC) {
        auto hi = digit(s[2 * i]), lo = digit(s[2 * i + 1]);
        if (hi < 0 || lo < 0) return false;
        into[i] = cast(ubyte)(hi << 4 | lo);
    }
    return true;
}

// 「[Opus 5.5] This machine's key: read where it is kept, or made there once, open to the user」
// 「[Opus 5.5] alone. Null, or why it could not be had.」
string machineKeys(ref Keys keys, string at = null) {
    import core.sys.posix.sys.stat : chmod;
    import std.file : exists, mkdirRecurse, read, rename, write;
    import std.path : dirName;
    import std.string : toStringz;
    if (sodium_init() < 0) return "libsodium did not start";
    auto path = at.length ? at : keyPath();
    try {
        if (exists(path)) {
            auto b = cast(const(ubyte)[]) read(path);
            if (b.length != SECRET + PUBLIC) return path ~ " is not a key mycelia made";
            keys.secret[] = b[0 .. SECRET];
            keys.public_[] = b[SECRET .. $];
            return null;
        }
        mkdirRecurse(dirName(path));
        if (crypto_box_keypair(keys.public_.ptr, keys.secret.ptr) != 0) return "libsodium made no key";
        auto beside = path ~ ".new";
        ubyte[SECRET + PUBLIC] both;
        both[0 .. SECRET] = keys.secret[];
        both[SECRET .. $] = keys.public_[];
        write(beside, both[]);
        sodium_memzero(both.ptr, both.length);
        chmod(beside.toStringz, 0x180); // 0600
        rename(beside, path);
        return null;
    } catch (Exception e) {
        return e.msg;
    }
}

// 「[Opus 5.5] Whether the file at path is a sealed tree.」
bool isSealed(string path) {
    import std.stdio : File;
    try {
        auto f = File(path, "rb");
        char[MAGIC.length] head;
        auto got = f.rawRead(head[]);
        return got.length == MAGIC.length && got == MAGIC;
    } catch (Exception) {
        return false;
    }
}

// 「[Opus 5.5] The file at from, sealed for each public key into to. Null, or why not.」
string sealFor(const(ubyte[PUBLIC])[] machines, string from, string to) {
    import std.stdio : File;
    if (sodium_init() < 0) return "libsodium did not start";
    if (machines.length == 0 || machines.length > 255) return "a tree is sealed for 1 to 255 machines";
    ubyte[KEY] key;
    scope (exit) sodium_memzero(key.ptr, key.length);
    crypto_secretstream_xchacha20poly1305_keygen(key.ptr);
    try {
        auto input = File(from, "rb");
        auto output = File(to, "wb");
        output.rawWrite(MAGIC);
        output.rawWrite([cast(ubyte) machines.length]);
        foreach (m; machines) {
            ubyte[SEALED_KEY] sealed;
            if (crypto_box_seal(sealed.ptr, key.ptr, KEY, m.ptr) != 0) return "libsodium did not seal the key";
            output.rawWrite(sealed[]);
        }
        align(16) ubyte[STATE] state;
        ubyte[HEADER] header;
        crypto_secretstream_xchacha20poly1305_init_push(state.ptr, header.ptr, key.ptr);
        output.rawWrite(header[]);
        auto plain = new ubyte[CHUNK];
        auto sealed = new ubyte[CHUNK + ABYTES];
        auto size = input.size;
        ulong done = 0;
        do {
            auto got = input.rawRead(plain);
            done += got.length;
            ubyte tag = done >= size ? TAG_FINAL : 0;
            ulong clen;
            crypto_secretstream_xchacha20poly1305_push(state.ptr, sealed.ptr, &clen, got.ptr, got.length, null, 0, tag);
            ubyte[4] n = [cast(ubyte)(clen >> 24), cast(ubyte)(clen >> 16), cast(ubyte)(clen >> 8), cast(ubyte) clen];
            output.rawWrite(n[]);
            output.rawWrite(sealed[0 .. cast(size_t) clen]);
        } while (done < size);
        return null;
    } catch (Exception e) {
        return e.msg;
    }
}

// 「[Opus 5.5] The sealed tree at from, opened with this machine's keys into to. Null, or why」
// 「[Opus 5.5] not: one not sealed for this machine, or changed on its way, is not opened.」
string openWith(const ref Keys keys, string from, string to) {
    import std.file : exists, remove;
    import std.stdio : File;
    if (sodium_init() < 0) return "libsodium did not start";
    ubyte[KEY] key;
    scope (exit) sodium_memzero(key.ptr, key.length);
    string fail(string why) {
        try {
            if (exists(to)) remove(to);
        } catch (Exception) {
        }
        return why;
    }
    try {
        auto input = File(from, "rb");
        char[MAGIC.length] magic;
        if (input.rawRead(magic[]).length != MAGIC.length || magic != MAGIC) return fail("it is not a sealed tree");
        ubyte[1] count;
        if (input.rawRead(count[]).length != 1 || count[0] == 0) return fail("it is sealed for no machine");
        bool opened;
        foreach (i; 0 .. count[0]) {
            ubyte[SEALED_KEY] sealed;
            if (input.rawRead(sealed[]).length != SEALED_KEY) return fail("it ends among the sealed keys");
            if (!opened && crypto_box_seal_open(key.ptr, sealed.ptr, SEALED_KEY, keys.public_.ptr, keys.secret.ptr) == 0)
                opened = true;
        }
        if (!opened) return fail("it is not sealed for this machine (" ~ hexOf(keys.public_[]) ~ ")");
        ubyte[HEADER] header;
        if (input.rawRead(header[]).length != HEADER) return fail("it ends before its stream");
        align(16) ubyte[STATE] state;
        if (crypto_secretstream_xchacha20poly1305_init_pull(state.ptr, header.ptr, key.ptr) != 0)
            return fail("its stream's header is not one libsodium reads");
        auto output = File(to, "wb");
        auto sealed = new ubyte[CHUNK + ABYTES];
        auto plain = new ubyte[CHUNK];
        import tree : Pieces;
        Pieces pieces;
        while (true) {
            ubyte[4] n;
            auto got = input.rawRead(n[]);
            if (got.length != 4) return fail("it ends before its last chunk");
            size_t clen = cast(size_t) n[0] << 24 | cast(size_t) n[1] << 16 | cast(size_t) n[2] << 8 | n[3];
            if (clen < ABYTES || clen > sealed.length) return fail("a chunk says a length no chunk has");
            if (input.rawRead(sealed[0 .. clen]).length != clen) return fail("a chunk is cut short");
            ulong mlen;
            ubyte tag;
            if (crypto_secretstream_xchacha20poly1305_pull(state.ptr, plain.ptr, &mlen, &tag, sealed.ptr, clen, null, 0) != 0)
                return fail("a chunk was changed on its way");
            output.rawWrite(plain[0 .. cast(size_t) mlen]);
            pieces.wrote(output, cast(size_t) mlen);
            if (tag == TAG_FINAL) break;
        }
        ubyte[1] more;
        if (input.rawRead(more[]).length != 0) return fail("something follows its last chunk");
        return null;
    } catch (Exception e) {
        return fail(e.msg);
    }
}
