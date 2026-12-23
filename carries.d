module carries;

// "can you at least make sure we have K side obs into T rituals ?"
// "my original ask is still a real ask"
// "and Agents cannot go around Mycelia's production workload, unless they do it via it."
//
// 「[Fable 5.2] A ground that reaches no node keeps its rows: on t, 2026-12-23, the one in the ritual box」
// 「[Fable 5.2] held 774 and the one of t's own user 529. mycelia has a key the node lets in, so it asks」
// 「[Fable 5.2] such a ground for a list of what waits (`ground handed`), posts that list as ground wrote」
// 「[Fable 5.2] it, signed by its own key, and gives the node's answer back to that ground whole. The」
// 「[Fable 5.2] ground marks its rows by that answer; one that is answered nothing keeps them.」

// 「[Fable 5.2] How long the node is given to answer one list.」
enum ANSWERS_WITHIN = 60;
// 「[Fable 5.2] The most lists of one carry: what is left waits for the next.」
enum PASSES_MOST = 64;

struct Carried {
    long passes;
    long rows;
    long stored;
    // "If K refuses one, tell me the literal answer."
    string[] refused;
    string why;
}

// 「[Fable 5.2] What the node answered for each row of list: how many it stored, and each it refused, as it said it.」
private void read(const(char)[] list, const(char)[] answer, ref Carried c) {
    import std.conv : to;
    import std.json : JSONException, JSONType, parseJSON;
    try {
        auto sent = parseJSON(list);
        auto said = parseJSON(answer);
        if (said.type != JSONType.object || "results" !in said) return;
        foreach (i, r; said["results"].array) {
            const status = r["status"].integer;
            if (status >= 200 && status < 300) {
                c.stored++;
                continue;
            }
            string id = i < sent.array.length && "id" in sent.array[i] ? sent.array[i]["id"].str : i.to!string;
            c.refused ~= id ~ ": " ~ status.to!string ~ " " ~ ("answer" in r ? r["answer"].toString : "");
        }
    } catch (JSONException) {
    } catch (Exception) {
    }
}

private long rowsOf(const(char)[] list) {
    import std.json : JSONType, parseJSON;
    try {
        auto j = parseJSON(list);
        return j.type == JSONType.array ? cast(long) j.array.length : -1;
    } catch (Exception) {
        return -1;
    }
}

// "If K refuses one, tell me the literal answer."
// 「[Fable 5.2] On t, 2026-12-23, the first lists went to k through q, and k answered 401: "the signature was not」
// 「[Fable 5.2] admitted: the signature is for [did:key:z6Mkh24w5VtGRLhZ3HWCKMyDQuY4VtvmmxWp8HC2toKgNLed], and this」
// 「[Fable 5.2] node is did:key:z6MkqdYXAX6w86NfwcfShUJEweGBSGMHP3YJXXRbpSYhTTXX". laye stands before q and puts」
// 「[Fable 5.2] its own signature, for q alone, in place of a key's (laye-front `carried`); q held no grant for」
// 「[Fable 5.2] mycelia's key and passed that on as it came (QNTX server/auth/peers.go). So a list goes to the」
// 「[Fable 5.2] node itself, and a node admits a key's own signature only for the origin it holds itself at」
// 「[Fable 5.2] (QNTX server/auth/signed.go), which is not always where it is reached: the node is asked.」
enum SAYS_WHAT_IT_IS = "/.well-known/oauth-authorization-server";

// 「[Fable 5.2] The origin node holds itself at, as it says it; null with why, in the node's words, where it says none.」
private string heldAt(string node, ref string why) {
    import http : httpGet;
    import std.conv : to;
    import std.json : JSONType, parseJSON;
    auto dest = new char[64 * 1024];
    auto r = httpGet(node ~ SAYS_WHAT_IT_IS, "", dest, ANSWERS_WITHIN);
    if (r.code != 0 || r.overran || r.status != 200) {
        why = node ~ SAYS_WHAT_IT_IS ~ " did not say the origin the node holds itself at: "
            ~ (r.code != 0 ? "curl " ~ r.code.to!string ~ ": " ~ r.why().idup
                : r.overran ? "its answer was larger than mycelia reads"
                : r.status.to!string ~ ": " ~ dest[0 .. r.len].idup);
        return null;
    }
    try {
        auto said = parseJSON(dest[0 .. r.len]);
        if (said.type == JSONType.object && "issuer" in said && said["issuer"].type == JSONType.string
            && said["issuer"].str.length)
            return said["issuer"].str;
    } catch (Exception) {
    }
    why = node ~ SAYS_WHAT_IT_IS ~ " names no issuer: " ~ dest[0 .. r.len].idup;
    return null;
}

// 「[Fable 5.2] Lists are carried until the ground hands out an empty one. It stops at the first the」
// 「[Fable 5.2] node did not serve, with why whole: that ground was answered nothing and keeps its rows.」
Carried carry(const(string)[] ground, string node, int most, int passesMost = PASSES_MOST) {
    import http : httpPostInto, ToNode;
    import std.array : join;
    import std.conv : to;
    import std.process : pipeProcess, Redirect, wait;
    import std.string : strip;

    Carried c;
    auto dest = new char[4 * 1024 * 1024];
    string signedFor;
    foreach (pass; 0 .. passesMost) {
        auto command = ground ~ ["handed", most.to!string];
        char[] list;
        try {
            auto p = pipeProcess(command, Redirect.stdin | Redirect.stdout);
            // 「[Fable 5.2] One line: through ssh the far ground's output is not seen to end while it reads.」
            list = p.stdout.readln().dup;
            while (list.length && (list[$ - 1] == '\n' || list[$ - 1] == '\r')) list = list[0 .. $ - 1];
            const rows = rowsOf(list);
            if (rows <= 0) {
                p.stdin.close();
                const status = wait(p.pid);
                if (rows < 0 || status != 0)
                    c.why = command.join(" ") ~ " handed out no list: it exited " ~ status.to!string ~ ": " ~ list.strip.idup;
                return c;
            }
            if (signedFor is null && (signedFor = heldAt(node, c.why)) is null) {
                p.stdin.close();
                wait(p.pid);
                return c;
            }
            c.passes++;
            c.rows += rows;
            auto r = httpPostInto(node ~ "/api/attestations", list, ToNode(null, signedFor), dest, ANSWERS_WITHIN);
            if (r.code != 0 || r.overran || r.status != 200) {
                p.stdin.close();
                wait(p.pid);
                c.why = node ~ " did not take the list of " ~ rows.to!string ~ " rows: "
                    ~ (r.code != 0 ? "curl " ~ r.code.to!string ~ ": " ~ r.why().idup
                        : r.overran ? "its answer was larger than mycelia reads"
                        : r.status.to!string ~ ": " ~ dest[0 .. r.len].idup);
                return c;
            }
            read(list, dest[0 .. r.len], c);
            p.stdin.rawWrite(dest[0 .. r.len]);
            p.stdin.close();
            const status = wait(p.pid);
            // 「[Fable 5.2] ground exits 1 where a row is asked again; a row the node refused is not asked again.」
            if (status != 0) {
                c.why = command.join(" ") ~ " exited " ~ status.to!string ~ " on the node's answer: " ~ dest[0 .. r.len].idup;
                return c;
            }
        } catch (Exception e) {
            c.why = command.join(" ") ~ " did not run: " ~ e.msg;
            return c;
        }
    }
    return c;
}

// 「[Fable 5.2] mycelia carry <node> <ground and its words>: what was carried is said, and each refusal whole.」
int carryMain(string[] args) {
    import said : said;
    import std.array : join;
    if (args.length < 2) {
        said("mycelia carry <node> <ground command>: the node the rows go to, and the ground that holds them\n");
        return 2;
    }
    auto c = carry(args[1 .. $], args[0], 64);
    auto of = args[1 .. $].join(" ");
    foreach (r; c.refused)
        said("mycelia: %.*s refused a row of %.*s: %.*s\n", cast(int) args[0].length, args[0].ptr,
            cast(int) of.length, of.ptr, cast(int) r.length, r.ptr);
    if (c.rows > 0 || c.why.length)
        said("mycelia: carried %lld of %lld rows of %.*s to %.*s\n", c.stored, c.rows,
            cast(int) of.length, of.ptr, cast(int) args[0].length, args[0].ptr);
    if (c.why.length) {
        said("mycelia: %.*s\n", cast(int) c.why.length, c.why.ptr);
        return 1;
    }
    return 0;
}
