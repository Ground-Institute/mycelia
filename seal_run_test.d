module seal_run_test;

// 「[Opus 5.5] A tree sealed for a machine opens there and nowhere else, and one changed on its」
// 「[Opus 5.5] way does not open.」

import seal;
import std.file : exists, mkdirRecurse, read, rmdirRecurse, tempDir, write;
import std.path : buildPath;
import std.stdio : writeln;

void main() {
    auto dir = buildPath(tempDir(), "mycelia-seal-test");
    if (exists(dir)) rmdirRecurse(dir);
    mkdirRecurse(dir);
    scope (exit) rmdirRecurse(dir);

    Keys a, b;
    assert(machineKeys(a, buildPath(dir, "a.key")) is null);
    assert(machineKeys(b, buildPath(dir, "b.key")) is null);
    // 「[Opus 5.5] A key is made once and read after.」
    Keys again;
    assert(machineKeys(again, buildPath(dir, "a.key")) is null);
    assert(again.public_ == a.public_ && again.secret == a.secret);
    ubyte[PUBLIC] parsed;
    assert(unhex(hexOf(a.public_[]), parsed) && parsed == a.public_);
    assert(!unhex("xyz", parsed));

    foreach (size; [0, 1, CHUNK - 1, CHUNK, CHUNK + 1, 3 * CHUNK + 17]) {
        auto tree = new ubyte[size];
        foreach (i, ref x; tree) x = cast(ubyte)(i * 31 + 7);
        auto plain = buildPath(dir, "tree.tar.gz");
        auto sealed = buildPath(dir, "tree.sealed");
        auto opened = buildPath(dir, "tree.opened");
        write(plain, tree);
        ubyte[PUBLIC][1] forA = [a.public_];
        assert(sealFor(forA[], plain, sealed) is null);
        assert(isSealed(sealed) && !isSealed(plain));

        assert(openWith(a, sealed, opened) is null);
        assert(cast(const(ubyte)[]) read(opened) == tree);

        auto refused = openWith(b, sealed, opened);
        assert(refused !is null && !exists(opened), refused);

        auto bytes = cast(ubyte[]) read(sealed);
        bytes[$ - 1] ^= 1;
        write(sealed, bytes);
        refused = openWith(a, sealed, opened);
        assert(refused !is null && !exists(opened), refused);
    }

    // 「[Opus 5.5] Sealed for two, each opens it.」
    auto plain = buildPath(dir, "two.tar.gz");
    write(plain, "both");
    ubyte[PUBLIC][2] both = [a.public_, b.public_];
    auto sealed = buildPath(dir, "two.sealed");
    assert(sealFor(both[], plain, sealed) is null);
    foreach (k; [a, b]) {
        auto opened = buildPath(dir, "two.opened");
        assert(openWith(k, sealed, opened) is null);
        assert(cast(const(char)[]) read(opened) == "both");
    }
    writeln("seal: a tree sealed for a machine opens there alone, and not when changed");
}
