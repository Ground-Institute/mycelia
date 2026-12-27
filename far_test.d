module far_test;

// 「[Opus 5.6] CTFE tests — failure shows as a compile error.」
// "not just the distance from L, but each relative to each other, bi-directional"

import far;

// 「[Opus 5.6] As tailscaled said it on L, 2026-12-27, with fewer of its fields.」
enum STATUS = `{"Self": {"DNSName": "l.tail.example.org."}, "Peer": {
    "a": {"DNSName": "q.tail.example.org.", "TailscaleIPs": ["100.64.0.6", "fd7a:115c:a1e0::6"], "Online": true},
    "b": {"DNSName": "k.tail.example.org.", "TailscaleIPs": ["100.64.0.2"], "Online": true},
    "c": {"DNSName": "g.tail.example.org.", "TailscaleIPs": ["100.64.0.4"], "Online": false},
    "d": {"DNSName": "", "TailscaleIPs": ["100.64.0.9"], "Online": true}}}`;

struct Said { string self; Other[] others; bool read; }
Said status(string text) { Said s; s.read = othersOf(text, s.self, s.others); return s; }
enum all = status(STATUS);
static assert(all.read && all.self == "l");
static assert(all.others == [Other("g", "100.64.0.4", false), Other("k", "100.64.0.2", true), Other("q", "100.64.0.6", true)]);
static assert(status(`{"Self": {"DNSName": "l.tail.example.org."}, "Peer": null}`).read, "a machine alone");
static assert(!status(`{"Peer": {}}`).read && !status("").read);

enum K = `{"IP":"100.64.0.2","NodeName":"k","Err":"","LatencySeconds":0.007273958,"Endpoint":"192.0.2.2:41641","DERPRegionID":0,"DERPRegionCode":""}`;
enum K_SLOW = `{"Err":"","LatencySeconds":0.067,"Endpoint":"192.0.2.2:41641","DERPRegionCode":""}`;
enum RELAYED = `{"Err":"","LatencySeconds":0.002,"Endpoint":"","DERPRegionID":4,"DERPRegionCode":"fra"}`;
enum REFUSED = `{"Err":"no matching peer"}`;

Other after(string[] answers...) {
    auto o = Other("k", "100.64.0.2", true);
    foreach (a; answers) heard(o, a);
    return o;
}
static assert(rounded(after(K_SLOW, K).ms, 1) == "7.3" && rounded(after(K, K_SLOW).ms, 1) == "7.3", "the fastest counts");
static assert(after(RELAYED).relay == "fra" && rounded(after(RELAYED).ms, 1) == "2.0");
static assert(after(RELAYED, K).relay is null && after(K, RELAYED).relay is null, "a direct way counts over a relay, also where that is faster");
static assert(after(REFUSED).ms < 0 && after(REFUSED).why == "no matching peer" && after("nonsense").why.length > 0);
static assert(after(K, REFUSED).ms > 0 && after(REFUSED, K).why is null, "what was measured stands");

static assert(rounded(0, 1) == "0.0" && rounded(0.05, 2) == "0.05" && rounded(116.96, 1) == "117.0" && rounded(1, 2) == "1.00");

static assert(whose("http://q:2379", all.others) == "q" && whose("nats://100.64.0.2:4222", all.others) == "k");
static assert(whose("http://127.0.0.1:2379", all.others) is null && whose("", all.others) is null, "its own is nobody else's");

enum AT = 1_798_365_600;
Other[] measured() {
    auto o = status(STATUS).others;
    heard(o[1], K);
    heard(o[2], RELAYED);
    return o;
}
static assert(farJson("t", AT, 0.4189, measured(), "q", "k")
    == `{"at":"2026-12-27T10:00:00Z","is":"t","busy":0.42,"etcd":"q","nats":"k","far":{"k":7.3},"relayed":{"q":2.0},"down":["g"]}`);
static assert(farJson("t", AT, -1, [after(REFUSED)], null, null)
    == `{"at":"2026-12-27T10:00:00Z","is":"t","far":{},"not":{"k":"no matching peer"}}`, "what is not known is not said as nothing");
