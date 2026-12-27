module far_run_test;

// "i say we can put this kind of reading in, as long as we do it sanely, I can't imagine it needing a lot or needing to be updated more often than once an hour"
// 「[Opus 5.6] How far the others are, run: as T, against the etcd the test starts (deploys_run_test.sh), with a stand-in」
// 「[Opus 5.6] for tailscaled that counts what it is asked. The first member of etcd it names answers nobody.」

import far : asking, farFrom, pass;
import core.stdc.stdio : printf;
import std.conv : to;
import std.json : JSONValue, parseJSON;
import std.process : environment, execute, thisProcessID;
import std.string : strip;

__gshared int failed;

void check(bool ok, const(char)[] what) {
    printf("%s %.*s\n", ok ? "ok  ".ptr : "FAIL".ptr, cast(int) what.length, what.ptr);
    if (!ok) failed++;
}

JSONValue said() {
    import std.array : split;
    import std.file : readText;
    auto word = readText(environment["BACKLOG_TEST_ROOT_PASSWORD_FILE"]).strip;
    auto all = environment["QNTX_ETCD_ENDPOINT"].split(",");
    auto r = execute(["etcdctl", "--endpoints", all[$ - 1], "--user", "root", "--password", word, "get", "/machine/far/T", "--print-value-only"]);
    try return parseJSON(r.output.strip);
    catch (Exception) return JSONValue(["none": r.output]);
}

__gshared int statuses, pings;
__gshared bool gone;

// 「[Opus 5.6] k is direct and slower at first, q comes through a relay, r says nothing, and g is not there.」
void tailscaledAt(string path) {
    import core.thread : Thread;
    import core.time : seconds;
    import std.algorithm : canFind, startsWith;
    import std.socket : AddressFamily, Socket, SocketType, UnixAddress;
    auto listens = new Socket(AddressFamily.UNIX, SocketType.STREAM);
    listens.bind(new UnixAddress(path));
    listens.listen(8);
    auto t = new Thread({
        int[string] times;
        while (true) {
            auto one = listens.accept();
            char[4096] buf;
            auto n = one.receive(buf[]);
            auto asked = n > 0 ? buf[0 .. n].idup : "";
            string says, status = "200 OK";
            if (gone) { status = "503 Service Unavailable"; says = "starting"; }
            else if (asked.startsWith("GET /localapi/v0/status ")) {
                statuses++;
                says = `{"Self": {"DNSName": "t.tail.example.org."}, "Peer": {"1": {"DNSName": "k.tail.example.org.", "TailscaleIPs": ["100.64.0.2"], "Online": true},
                    "2": {"DNSName": "q.tail.example.org.", "TailscaleIPs": ["100.64.0.6"], "Online": true}, "3": {"DNSName": "g.tail.example.org.", "TailscaleIPs": ["100.64.0.4"], "Online": false},
                    "4": {"DNSName": "r.tail.example.org.", "TailscaleIPs": ["100.64.0.7"], "Online": true}}}`;
            } else if (asked.startsWith("POST /localapi/v0/ping?ip=")) {
                pings++;
                if (asked.canFind("100.64.0.2&type=disco ")) {
                    auto nth = times.get("k", 0);
                    times["k"] = nth + 1;
                    says = `{"Err":"","LatencySeconds":` ~ (nth % 3 == 0 ? "0.067" : "0.0009") ~ `,"DERPRegionCode":""}`;
                } else if (asked.canFind("100.64.0.6&type=disco ")) says = `{"Err":"","LatencySeconds":0.036,"DERPRegionCode":"fra"}`;
                else if (asked.canFind("100.64.0.7&type=disco ")) {
                    // 「[Opus 5.6] Held open without a word, as tailscaled does for one that does not answer.」
                    new Thread({ Thread.sleep(8.seconds); one.close(); }).start();
                    continue;
                } else { status = "400 Bad Request"; says = "asked for one that is not there"; }
            } else { status = "404 Not Found"; says = "asked something else"; }
            one.send("HTTP/1.1 " ~ status ~ "\r\nContent-Length: " ~ says.length.to!string ~ "\r\n\r\n" ~ says);
            one.close();
        }
    });
    t.isDaemon = true;
    t.start();
}

void passAt(long now, double busy) {
    import asks : turn, waitAsks;
    import core.time : MonoTime, seconds;
    pass(now, busy);
    auto until = MonoTime.currTime + 20.seconds;
    while (MonoTime.currTime < until) {
        turn();
        if (!asking()) return;
        waitAsks(-1, 100);
    }
    check(false, "the round was through within twenty seconds");
}

int main() {
    import std.file : exists, remove, tempDir;
    import std.string : toStringz;
    import went : tailscaled;
    auto path = tempDir ~ "/mycelia-far-" ~ thisProcessID.to!string ~ ".sock";
    if (path.length > 100) path = "/tmp/mycelia-far-" ~ thisProcessID.to!string ~ ".sock";
    scope (exit) if (path.exists) remove(path);
    tailscaledAt(path);
    tailscaled = path.toStringz;
    farFrom();

    enum HOUR = 1_798_365_600; // 2026-12-27T10:00:00Z
    passAt(HOUR + 100, 0.2);
    check(statuses == 0, "one that just started measures nothing yet");
    passAt(HOUR + 160, 0.6);
    auto first = said();
    check("far" in first && first["far"].object.length == 1 && first["far"]["k"].floating == 0.9, "k is as far as its fastest answer: " ~ first.toString);
    check("relayed" in first && first["relayed"]["q"].floating == 36.0, "q is said apart: it came through a relay");
    check("not" in first && first["not"]["r"].str.length > 0, "r did not answer, and why is said");
    check("down" in first && first["down"].array.length == 1 && first["down"][0].str == "g", "g is down, and was not asked");
    check(first["busy"].floating == 0.4 && first["is"].str == "t", "how busy it was is the mean since it began");
    check(pings == 3 + 3 + 1, "k and q were asked three times, and r once: " ~ pings.to!string);

    foreach (i; 0 .. 5) passAt(HOUR + 400 + 600 * i, 0.9);
    check(statuses == 1 && pings == 7, "nothing more is asked within the hour");

    passAt(HOUR + 3600, 0.9);
    auto second = said();
    check(statuses == 2 && second["at"].str == "2026-12-27T11:00:00Z" && second["busy"].floating == 0.9, "the next hour is said over it: " ~ second.toString);

    gone = true;
    passAt(HOUR + 7200, 0.1);
    check(said()["at"].str == "2026-12-27T11:00:00Z", "without tailscaled what was said stands, with its time");
    gone = false;
    passAt(HOUR + 7210, 0.1);
    check(said()["at"].str == "2026-12-27T11:00:00Z", "it is not asked again at once");
    passAt(HOUR + 7260, 0.1);
    check(said()["at"].str == "2026-12-27T12:01:00Z", "but a minute later, once");
    return failed;
}
