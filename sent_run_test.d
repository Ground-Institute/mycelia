module sent_run_test;

// "set our own limiter, and see where things would fail first."
// "because i could control the limit"
// 「[Opus 5.6] What a machine sends, run: as T, against the etcd the test starts (deploys_run_test.sh), with a」
// 「[Opus 5.6] stand-in for nft that keeps the counter and the quota in files, as the kernel did on T: the」
// 「[Opus 5.6] quota says no more than its limit as used, and a new limit keeps what was used.」

import sent : asking, pass, sentFrom;
import core.stdc.stdio : printf;
import std.conv : to;
import std.file : exists, mkdirRecurse, readText, remove, setAttributes, tempDir, write;
import std.json : JSONValue, parseJSON;
import std.process : environment, execute, thisProcessID;
import std.string : strip;

__gshared int failed;
__gshared string home, nft;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

enum NFT = `#!/bin/sh
d=$(dirname "$0")
echo "$*" >> "$d/asked"
[ -e "$d/gone" ] && { echo "Error: No such file or directory"; exit 1; }
case "$*" in
"-j list counter inet egress card")
    echo "{\"nftables\": [{\"metainfo\": {\"version\": \"1.1.7\"}}, {\"counter\": {\"name\": \"card\", \"packets\": 1, \"bytes\": $(cat "$d/card")}}]}" ;;
"-j list quota inet egress spent")
    q=$(cat "$d/quota"); u=$(cat "$d/used"); [ "$u" -gt "$q" ] && u=$q
    echo "{\"nftables\": [{\"metainfo\": {\"version\": \"1.1.7\"}}, {\"quota\": {\"name\": \"spent\", \"bytes\": $q, \"used\": $u, \"inv\": true}}]}" ;;
"-j list table inet egress")
    echo "{\"nftables\": [{\"metainfo\": {\"version\": \"1.1.7\"}}, {\"table\": {\"name\": \"egress\"}}$(cat "$d/sets" 2>/dev/null)]}" ;;
"add quota inet egress spent { over "*" bytes }") echo "$8" > "$d/quota" ;;
"reset quota inet egress spent") echo 0 > "$d/used" ;;
*) echo "nft was asked something else: $*"; exit 1 ;;
esac
`;

long at(string name) { return readText(home ~ "/" ~ name).strip.to!long; }
void set(string name, long n) { write(home ~ "/" ~ name, n.to!string ~ "\n"); }

// 「[Opus 5.6] Bytes leave: over the quota they are dropped and counted by it alone.」
void sends(long n) {
    immutable through = at("used") <= at("quota");
    set("used", at("used") + n);
    if (through) set("card", at("card") + n);
}

string ctl(string[] asked) {
    import std.array : split;
    auto word = readText(environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"]).strip;
    auto all = environment["QNTX_ETCD_ENDPOINT"].split(",");
    auto r = execute(["etcdctl", "--endpoints", all[$ - 1], "--user", "root", "--password", word] ~ asked);
    return r.status == 0 ? r.output.strip : "etcdctl: " ~ r.output;
}

JSONValue said() {
    auto text = ctl(["get", "/sent/T", "--print-value-only"]);
    try return parseJSON(text);
    catch (Exception) return JSONValue(["sent": -1]);
}

// "so we kind of have an idea where 100mb are going for example."
// 「[Opus 5.6] What the kernel's sets say left, by address and port, and inside the tunnel to q.」
void went(long toQ, long toRelay, long toNobody, long inside) {
    static string elem(string address, int port, long n) {
        return `{"elem": {"val": {"concat": ["` ~ address ~ `", "udp", ` ~ port.to!string ~ `]}, "counter": {"packets": 1, "bytes": ` ~ n.to!string ~ `}}}`;
    }
    write(home ~ "/sets", `, {"set": {"name": "sent", "elem": [` ~ elem("192.0.2.6", 41_641, toQ) ~ `, ` ~ elem("198.51.100.4", 3478, toRelay) ~ `, `
        ~ elem("203.0.113.9", 443, toNobody) ~ `]}}, {"set": {"name": "tailnet", "elem": [` ~ elem("100.64.0.6", 2379, inside) ~ `]}}`);
}

// 「[Opus 5.6] tailscaled, as it answered on T, on a socket of this test's. It ends with the test. It says where q」
// 「[Opus 5.6] is once something went there, and not before: on T, 2026-12-26, z was at no address, had one for a」
// 「[Opus 5.6] minute after a connection, and then none again. So Z named github and l, and not q.」
__gshared ulong openedBefore;
void tailscaledAt(string path) {
    import core.thread : Thread;
    import asks : opened;
    import std.socket : AddressFamily, Socket, SocketType, UnixAddress;
    auto listens = new Socket(AddressFamily.UNIX, SocketType.STREAM);
    listens.bind(new UnixAddress(path));
    listens.listen(4);
    auto t = new Thread({
        while (true) {
            auto one = listens.accept();
            char[4096] asked;
            auto n = one.receive(asked[]);
            enum RELAYS = "GET /localapi/v0/derpmap HTTP/1.1\r\nHost: local-tailscaled.sock\r\n";
            auto relays = n > RELAYS.length && asked[0 .. RELAYS.length] == RELAYS;
            auto says = relays ? `{"Regions": {"4": {"Nodes": [{"Name": "4c", "IPv4": "198.51.100.4"}]}}}`
                : `{"Peer": {"1": {"DNSName": "q.tail.example.org.", "TailscaleIPs": ["100.64.0.6"], "CurAddr": "` ~ (opened() > openedBefore ? "192.0.2.6:41641" : "") ~ `"}}}`;
            one.send("HTTP/1.1 200 OK\r\nContent-Length: " ~ says.length.to!string ~ "\r\n\r\n" ~ says);
            one.close();
        }
    });
    t.isDaemon = true;
    t.start();
}

void passAt(long now) {
    import asks : opened;
    import went : askingNames = asking;
    openedBefore = opened();
    import asks : turn, waitAsks;
    import core.time : MonoTime, seconds;
    pass(now);
    auto until = MonoTime.currTime + 10.seconds;
    while (MonoTime.currTime < until) {
        turn();
        if (!asking() && !askingNames()) return;
        waitAsks(-1, 100);
    }
    check(false, "the round was through within ten seconds");
}

int main() {
    home = tempDir ~ "/mycelia-sent-" ~ thisProcessID.to!string;
    mkdirRecurse(home);
    scope (exit) execute(["rm", "-r", home]);
    nft = home ~ "/nft";
    write(nft, NFT);
    setAttributes(nft, 7 * 64 + 5 * 8 + 5);
    set("card", 0);
    set("quota", 100_000);
    set("used", 0);
    enum NOON = 1_798_286_400L;

    sentFrom(home);
    passAt(NOON);
    check(!exists(home ~ "/asked"), "where no nft is named, nothing is asked of any");

    environment["MYCELIA_NFT"] = nft;
    sentFrom(home);
    sends(4_000);
    // 「[Opus 5.6] The first member answers nobody.」
    passAt(NOON);
    passAt(NOON + 60);
    auto s = said();
    check(s["sent"].integer == 4_000 && s["limit"].integer == 100_000 && !s["held"].boolean && s["month"].str == "2026-12",
        "what it sent is said, with its image's limit: " ~ s.toString);
    check(ctl(["get", "/sent/T", "-w", "json"]).length > 0 && parseJSON(ctl(["get", "/sent/T", "-w", "json"]))["kvs"][0]["lease"].integer != 0,
        "and it does not stay for ever");

    sends(10);
    passAt(NOON + 120);
    check(said()["sent"].integer == 4_000, "less than a hundredth more is not said");
    sends(2_000);
    passAt(NOON + 180);
    check(said()["sent"].integer == 6_010, "a hundredth more is");

    ctl(["put", "/limit/T", `{"egress": 7000, "month": "2026-12", "at": "2026-12-26T12:00:00Z"}`]);
    passAt(NOON + 240);
    s = said();
    check(s["limit"].integer == 7_000 && !s["held"].boolean && at("quota") == 990 && at("used") == 0,
        "the limit etcd says is held to: 990 are left, and the quota is " ~ at("quota").to!string);

    sends(1_200);
    sends(50_000);
    passAt(NOON + 300);
    s = said();
    check(s["held"].boolean && s["sent"].integer == 7_210, "past it the machine is held, and what was dropped is not said as sent: " ~ s.toString);

    ctl(["put", "/limit/T", `{"egress": 20000, "month": "2026-12", "at": "2026-12-26T12:05:00Z"}`]);
    passAt(NOON + 360);
    s = said();
    check(!s["held"].boolean && at("quota") == 12_790 && at("used") == 0, "given more, it sends on, and has all of it: " ~ at("quota").to!string);
    sends(100);
    check(at("card") == 7_310, "and its bytes leave again");

    // 「[Opus 5.6] A reboot: the table is the image's, and mycelia starts again.」
    passAt(NOON + 420);
    set("card", 0);
    set("quota", 100_000);
    set("used", 0);
    sentFrom(home);
    sends(500);
    passAt(NOON + 480);
    passAt(NOON + 540);
    s = said();
    check(s["sent"].integer == 7_810 && s["limit"].integer == 20_000 && at("quota") == 12_190,
        "after a reboot what was sent and the limit stand: " ~ s.toString ~ ", quota " ~ at("quota").to!string);

    ctl(["put", "/limit/T", "much"]);
    passAt(NOON + 600);
    check(said()["limit"].integer == 100_000, "a limit that names no bytes leaves the image's");
    ctl(["put", "/limit/T", `{"egress": 0, "month": "2026-12", "at": "2026-12-26T12:10:00Z"}`]);
    passAt(NOON + 660);
    check(said()["held"].boolean && at("quota") == 0, "0 lets nothing through");
    ctl(["del", "/limit/T"]);
    passAt(NOON + 720);
    check(!said()["held"].boolean && said()["limit"].integer == 100_000, "no limit leaves the image's");

    enum NEW_YEAR = 1_798_761_600L;
    passAt(NEW_YEAR + 5);
    s = said();
    check(s["month"].str == "2027-01" && s["sent"].integer == 0, "a new month begins at nothing: " ~ s.toString);
    sends(300);
    passAt(NEW_YEAR + 65);
    passAt(NEW_YEAR + 3_605);
    check(said()["sent"].integer == 300, "and is said each hour");

    // 「[Opus 5.6] What etcd let mycelia in with ends after a second here: a pause does not wait a round for it.」
    {
        import core.sys.posix.unistd : sleep;
        ctl(["put", "/limit/T", `{"egress": 0, "month": "2027-01", "at": "2027-01-01T01:00:00Z"}`]);
        sleep(3);
        passAt(NEW_YEAR + 3_665);
        check(at("quota") == 0 && said()["held"].boolean, "let in anew, it is held in the same round");
        ctl(["del", "/limit/T"]);
        passAt(NEW_YEAR + 3_725);
    }

    // 「[Opus 5.6] Rounds far apart: counted each minute, and nothing asked of etcd between two.」
    {
        import asks : allAsked = asked;
        environment["MYCELIA_ETCD_EVERY"] = "300";
        sentFrom(home);
        // 「[Opus 5.6] Each begins at the member that answers nobody, and goes again a minute later.」
        passAt(NEW_YEAR + 6_300);
        passAt(NEW_YEAR + 6_360);
        auto before = allAsked();
        sends(40_000);
        foreach (i; 2 .. 5) passAt(NEW_YEAR + 6_300 + i * 60);
        check(allAsked() == before && readText(home ~ "/.local/state/ug/sent").length > 0 && said()["sent"].integer == 300,
            "between two rounds etcd is asked nothing");
        passAt(NEW_YEAR + 6_600);
        passAt(NEW_YEAR + 6_660);
        check(said()["sent"].integer == 40_300, "and the next round says it");
    }

    // 「[Opus 5.6] Where it went, by name.」
    {
        import std.string : toStringz;
        import went : tailscaled;
        check(said()["to"].array.length == 1, "with no tailscaled to name them, all of it is the rest: " ~ said()["to"].toString);
        tailscaledAt(home ~ "/tailscaled");
        tailscaled = (home ~ "/tailscaled").toStringz;
        went(30_000, 2_000, 500, 9_000);
        passAt(NEW_YEAR + 6_720);
        passAt(NEW_YEAR + 6_780);
        passAt(NEW_YEAR + 6_900);
        passAt(NEW_YEAR + 6_960);
        // 「[Opus 5.6] The round that reached q is the one that learns where it is.」
        passAt(NEW_YEAR + 7_200);
        passAt(NEW_YEAR + 7_260);
        auto to = said()["to"].toString;
        check(to == `[{"name":"q","said":9000,"sent":30000},{"name":"relay","sent":2000},{"name":"rest","sent":8300}]`, "named, it is said in the next round: " ~ to);
        // 「[Opus 5.6] A reboot, and a mycelia that starts again: what went stands, by name too.」
        set("card", 0);
        went(100, 0, 0, 50);
        sentFrom(home);
        sends(100);
        passAt(NEW_YEAR + 10_800);
        passAt(NEW_YEAR + 10_860);
        passAt(NEW_YEAR + 14_400);
        passAt(NEW_YEAR + 14_460);
        s = said();
        check(s["sent"].integer == 40_400 && s["to"][0]["sent"].integer == 30_100 && s["to"][0]["said"].integer == 9_050 && s["to"][1]["sent"].integer == 2_000,
            "after a reboot what went to each stands: " ~ s.toString);
    }

    // 「[Opus 5.6] A download says the address it was made at.」
    {
        import http : httpGetToFile, reached;
        import std.array : split;
        import std.string : toStringz;
        __gshared string where, by;
        auto before = reached;
        reached = (const(char)[] url, const(char)[] address) { by = url.idup; where = address.idup; };
        auto url = environment["QNTX_ETCD_ENDPOINT"].split(",")[$ - 1] ~ "/version";
        auto r = httpGetToFile(url, null, (home ~ "/version").toStringz, 5);
        reached = before;
        check(r.status == 200 && by == url && (where == "127.0.0.1" || where == "::1"), "a download says its address: " ~ where);
    }

    // 「[Opus 5.6] A machine that lost its table, or never had one, says no number it does not have.」
    {
        auto stood = said().toString;
        write(home ~ "/gone", "");
        passAt(NEW_YEAR + 14_700);
        check(said().toString == stood, "where nft says nothing, nothing is said in etcd");
    }

    printf("sent: %d failed\n", failed);
    return failed == 0 ? 0 : 1;
}
