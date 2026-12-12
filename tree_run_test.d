module tree_run_test;

// 「[Fable 5.2] tree.d against trees the machine's own tar wrote: what stands after is what was」
// 「[Fable 5.2] packed, and a tree that names or links outside itself is refused whole.」

import tree;

static assert(inside("qntx"));
static assert(inside("plugins/a/b"));
static assert(!inside(""));
static assert(!inside("/etc/passwd"));
static assert(!inside("../x"));
static assert(!inside("a/../../x"));
static assert(inside("a/..b/c"));
static assert(linkInside("bin/qntx", "../lib/libduckdb.so"));
static assert(linkInside("current", "a/b"));
static assert(!linkInside("current", "../x"));
static assert(!linkInside("bin/qntx", "../../x"));
static assert(!linkInside("bin/qntx", "/bin/sh"));
static assert(!linkInside("bin/qntx", ""));
static assert(octalOf(cast(const(ubyte)[]) "0000644\0") == 420);
static assert(octalOf(cast(const(ubyte)[]) "     17 ") == 15);
static assert(paxPath("19 path=a/long/one\n") == "a/long/one");
static assert(paxPath("11 mtime=1\n19 path=a/long/one\n") == "a/long/one");
static assert(paxPath("11 mtime=1\n") is null);
static assert(paxPath("nonsense") is null);

int failed;

void check(bool held, string what) {
    import std.stdio : writeln;
    writeln(held ? "ok   " : "FAIL ", what);
    if (!held) failed++;
}

int main() {
    import std.conv : octal;
    import std.file : exists, getAttributes, isSymlink, mkdirRecurse, readLink, readText, rmdirRecurse, setAttributes,
        symlink, tempDir, write;
    import std.path : buildPath;
    import std.process : execute, thisProcessID;
    import std.conv : to;
    import std.stdio : writeln;

    auto at = buildPath(tempDir(), "mycelia-tree-test-" ~ thisProcessID.to!string);
    if (exists(at)) rmdirRecurse(at);
    scope (exit) if (exists(at)) rmdirRecurse(at);
    auto from = buildPath(at, "from");
    mkdirRecurse(buildPath(from, "plugins", "deep"));
    mkdirRecurse(buildPath(from, "lib"));
    write(buildPath(from, "program"), "#!/bin/sh\necho program\n");
    setAttributes(buildPath(from, "program"), octal!755);
    write(buildPath(from, "commit"), "0123456789abcdef0123456789abcdef01234567\n");
    write(buildPath(from, "lib", "one.so"), "one");
    symlink("../lib/one.so", buildPath(from, "plugins", "one.so"));
    // 「[Fable 5.2] A name longer than a tar header's hundred, so the long form is read.」
    string longName = "plugins/deep/";
    foreach (i; 0 .. 12) longName ~= "a-long-part-";
    longName ~= "end";
    write(buildPath(from, longName), "long");
    auto big = new ubyte[200_000];
    foreach (i, ref b; big) b = cast(ubyte)(i * 31);
    write(buildPath(from, "lib", "big"), big);

    auto good = buildPath(at, "good.tar.gz");
    auto packed = execute(["tar", "-czf", good, "-C", from, "."]);
    check(packed.status == 0, "the machine's tar packed a tree: " ~ packed.output);

    auto into = buildPath(at, "into");
    auto why = unpack(good, into);
    check(why is null, "a tree is opened: " ~ (why is null ? "whole" : why));
    check(exists(buildPath(into, "program")) && (getAttributes(buildPath(into, "program")) & octal!777) == octal!755,
        "a program in it can be started as it was packed");
    check(readText(buildPath(into, "commit")) == "0123456789abcdef0123456789abcdef01234567\n", "a file says what it said");
    check(isSymlink(buildPath(into, "plugins", "one.so")) && readLink(buildPath(into, "plugins", "one.so")) == "../lib/one.so"
        && readText(buildPath(into, "plugins", "one.so")) == "one", "a link inside it leads where it led");
    check(exists(buildPath(into, longName)) && readText(buildPath(into, longName)) == "long", "a name longer than a header holds is whole");
    import std.file : read;
    check(cast(ubyte[]) read(buildPath(into, "lib", "big")) == big, "a file larger than one read is whole");
    check(unpack(good, into) !is null, "a folder already there is not opened into");

    // 「[Fable 5.2] A link that leaves the tree.」
    auto out_ = buildPath(at, "out");
    mkdirRecurse(out_);
    write(buildPath(out_, "file"), "x");
    symlink("../../outside", buildPath(out_, "leaves"));
    auto bad = buildPath(at, "bad.tar.gz");
    execute(["tar", "-czf", bad, "-C", out_, "."]);
    why = unpack(bad, buildPath(at, "bad"));
    check(why !is null, "a tree whose link leaves it is refused: " ~ (why is null ? "opened" : why));

    // 「[Fable 5.2] A name that leaves the tree, as tar writes it when told to keep it.」
    auto up = buildPath(at, "up", "inner");
    mkdirRecurse(up);
    write(buildPath(at, "up", "escaped"), "x");
    auto worse = buildPath(at, "worse.tar.gz");
    auto w = execute(["tar", "-czPf", worse, "-C", up, "../escaped"]);
    if (w.status == 0) {
        why = unpack(worse, buildPath(at, "worse"));
        check(why !is null && !exists(buildPath(at, "escaped")), "a tree that names a file outside itself is refused: "
            ~ (why is null ? "opened" : why));
    } else writeln("     (this machine's tar writes no name that leaves a tree: ", w.output, ")");

    // 「[Fable 5.2] What is no tree, and a tree cut off.」
    write(buildPath(at, "none.tar.gz"), "not a tree at all");
    why = unpack(buildPath(at, "none.tar.gz"), buildPath(at, "none"));
    check(why !is null, "what is no tree is refused: " ~ (why is null ? "opened" : why));
    auto whole = cast(ubyte[]) read(good);
    write(buildPath(at, "cut.tar.gz"), whole[0 .. $ / 2]);
    why = unpack(buildPath(at, "cut.tar.gz"), buildPath(at, "cut"));
    check(why !is null, "a tree cut off is refused: " ~ (why is null ? "opened" : why));

    writeln("tree: ", failed, " failed");
    return failed ? 1 : 0;
}
