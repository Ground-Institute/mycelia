module went_test;

// 「[Opus 5.6] CTFE tests — failure shows as a compile error.」
// "so we kind of have an idea where 100mb are going for example."

import went;

enum DEC = "2026-12", JAN = "2027-01";

// 「[Opus 5.6] As tailscaled 1.104.7 said its peers on T, 2026-12-26, with documentation's addresses.」
enum PEERS = `{"Version": "1.104.7", "Self": {"HostName": "t"}, "Peer": {
    "nodekey:1": {"HostName": "K's own name", "DNSName": "k.tail.abcd.nl.", "TailscaleIPs": ["100.64.0.2", "fd7a:115c:a1e0::2"], "CurAddr": "[2001:db8::40]:41641", "Addrs": null, "Relay": "ams"},
    "nodekey:2": {"HostName": "q", "DNSName": "q.tail.abcd.nl.", "TailscaleIPs": ["100.64.0.6"], "CurAddr": "192.0.2.6:41641", "Addrs": null, "Relay": "fra"},
    "nodekey:3": {"HostName": "g", "DNSName": "g.tail.abcd.nl.", "TailscaleIPs": ["100.64.0.4"], "CurAddr": "", "Addrs": null, "Relay": "nyc"}}}`;

string[string] outside() { string[string] o, i; assert(peersOf(PEERS, o, i)); return alsoAlone(o); }
string[string] inside() { string[string] o, i; assert(peersOf(PEERS, o, i)); return i; }
static assert(outside() == ["[2001:db8::40]:41641": "k", "2001:db8::40": "k", "192.0.2.6:41641": "q", "192.0.2.6": "q"], "a peer that is not reached directly has no address there");
static assert(addressOf("192.0.2.6:443") == "192.0.2.6" && addressOf("[2001:db8::1]:443") == "2001:db8::1");

// 「[Opus 5.6] Two machines behind one router: told apart by the port, and another port there is neither's.」
string[string] home() {
    string[string] o, i;
    assert(peersOf(`{"Peer": {"1": {"DNSName": "l.tail.example.org.", "CurAddr": "192.0.2.3:50941"}, "2": {"DNSName": "t.tail.example.org.", "CurAddr": "192.0.2.3:41641"}}}`, o, i));
    return alsoAlone(o);
}
static assert(whoAt(home(), "192.0.2.3:50941") == "l" && whoAt(home(), "192.0.2.3:41641") == "t" && whoAt(home(), "192.0.2.3:443") is null);
// 「[Opus 5.6] Where q was is remembered while it is said to be nowhere, and as what it is now where another has it.」
string[string] after(string says) { string[string] o = ["192.0.2.6:41641": "q"], i; assert(peersOf(says, o, i)); return o; }
static assert(after(`{"Peer": {"1": {"DNSName": "q.tail.example.org.", "CurAddr": ""}}}`) == ["192.0.2.6:41641": "q"]);
static assert(after(`{"Peer": {"1": {"DNSName": "k.tail.example.org.", "CurAddr": "192.0.2.6:41641"}}}`) == ["192.0.2.6:41641": "k"]);
static assert(whoAt(outside(), "192.0.2.6:443") == "q" && whoAt(outside(), "203.0.113.9:443") is null);
static assert(inside() == ["100.64.0.2": "k", "fd7a:115c:a1e0::2": "k", "100.64.0.6": "q", "100.64.0.4": "g"]);
static assert(() { string[string] o, i; return !peersOf("404 page not found", o, i) && !peersOf(`[]`, o, i); }());
static assert(() { string[string] o, i; return peersOf(`{"Peer": null}`, o, i) && o.length == 0; }(), "a tailnet of one");

// 「[Opus 5.6] As it said its relays there.」
string[string] relays(string said) { string[string] o; return relaysOf(said, o) ? o : ["none": "read"]; }
static assert(relays(`{"Regions": {"1": {"RegionID": 1, "Nodes": [{"Name": "1i", "HostName": "derp1i.example.com", "IPv4": "198.51.100.103", "IPv6": "2001:db8:f::e19", "CanPort80": true}]},
    "4": {"RegionID": 4, "Nodes": [{"Name": "4c", "IPv4": "198.51.100.4"}]}}}`)
    == ["198.51.100.103": "relay", "2001:db8:f::e19": "relay", "198.51.100.4": "relay"]);
static assert(relays("no") == ["none": "read"]);

static assert(isGithub("https://api.github.com/repos") && isGithub("https://github.com") && isGithub("https://release-assets.githubusercontent.com/x"));
static assert(!isGithub("https://github.com.example.org/") && !isGithub("https://notgithub.com/") && !isGithub("http://q:2379/v3") && !isGithub(""));

// 「[Opus 5.6] As nft 1.1.7 said such a table on T, 2026-12-26.」
string elem(string address, string proto, string port, string bytes) {
    return `{"elem": {"val": {"concat": ["` ~ address ~ `", "` ~ proto ~ `", ` ~ port ~ `]}, "counter": {"packets": 1, "bytes": ` ~ bytes ~ `}}}`;
}
string setOf(string name, string elems) {
    return `{"set": {"family": "inet", "name": "` ~ name ~ `", "table": "egress", "handle": 4, "size": 65535, "count": 3, "flags": ["dynamic"], `
        ~ (elems.length ? `"elem": [` ~ elems ~ `], ` : "") ~ `"stmt": [{"counter": null}]}}`;
}
string table(string sent, string sent6, string tailnet) {
    return `{"nftables": [{"metainfo": {"version": "1.1.7"}}, {"table": {"family": "inet", "name": "egress", "handle": 1}}, `
        ~ `{"counter": {"family": "inet", "name": "card", "table": "egress", "handle": 3, "packets": 6, "bytes": 348}}, `
        ~ setOf("sent", sent) ~ `, ` ~ setOf("sent6", sent6) ~ `, ` ~ setOf("tailnet", tailnet) ~ `, ` ~ setOf("refused6", elem("192.0.2.6", "udp", "9", "5000")) ~ `]}`;
}
enum NOW = table(elem("192.0.2.6", "udp", "41641", "900") ~ `, ` ~ elem("192.0.2.6", "tcp", "443", "100") ~ `, ` ~ elem("203.0.113.9", "tcp", "443", "50"),
    elem("2001:db8::40", "udp", "41641", "70"), elem("100.64.0.6", "tcp", "2379", "300"));

Table read(string said) { Table t; return tableOf(said, t) ? t : Table.init; }
static assert(read(NOW).sent == ["192.0.2.6:41641": 900L, "192.0.2.6:443": 100L, "203.0.113.9:443": 50L, "[2001:db8::40]:41641": 70L], "what was refused is not sent");
static assert(read(NOW).tailnet == ["100.64.0.6": 300L]);
static assert(!tableSaid("Error: No such file or directory") && !tableSaid(`{"nftables": [{"metainfo": {"version": "1.1.7"}}]}`), "no table is not a table that sent nothing");
bool tableSaid(string said) { Table t; return tableOf(said, t); }

// 「[Opus 5.6] By name, and what has none is not named.」
enum first = counted(Went.init, DEC, read(NOW), outside(), inside());
static assert(linesOf(first) == [Line("q", 1_000, 300), Line("k", 70, 0)]);

// 「[Opus 5.6] A reboot: the table begins at nothing, and what went stands.」
enum again = counted(first, DEC, read(table(elem("192.0.2.6", "udp", "41641", "10"), "", elem("100.64.0.6", "tcp", "2379", "5"))), outside(), inside());
static assert(linesOf(again) == [Line("q", 1_010, 305), Line("k", 70, 0)]);

// 「[Opus 5.6] A month that begins counts from there: also for an address that is given its name later in it.」
enum jan = counted(first, JAN, read(NOW), outside(), inside());
static assert(linesOf(jan) == []);
enum later = table(elem("192.0.2.6", "udp", "41641", "900") ~ `, ` ~ elem("192.0.2.6", "tcp", "443", "100") ~ `, ` ~ elem("203.0.113.9", "tcp", "443", "80"), elem("2001:db8::40", "udp", "41641", "70"), "");
static assert(linesOf(counted(jan, JAN, read(later), outside(), inside())) == []);
static assert(linesOf(counted(jan, JAN, read(later), ["203.0.113.9": "github"], inside())) == [Line("github", 30, 0)]);

// 「[Opus 5.6] A peer that is now at another address keeps what went to it at the one before.」
enum moved = table(elem("192.0.2.6", "udp", "41641", "900") ~ `, ` ~ elem("192.0.2.7", "udp", "41641", "40"), "", "");
static assert(linesOf(counted(first, DEC, read(moved), ["192.0.2.7:41641": "q"], inside())) == [Line("q", 1_040, 300), Line("k", 70, 0)]);

// 「[Opus 5.6] At most six lines, the last the rest, and together what was sent.」
static assert(toJson([Line("q", 186_556, 77_027), Line("github", 9_000, 0)], 226_556)
    == `[{"name":"q","sent":186556,"said":77027},{"name":"github","sent":9000},{"name":"rest","sent":31000}]`);
static assert(toJson([], 4_000) == `[{"name":"rest","sent":4000}]`);
static assert(toJson([Line("a", 7, 0), Line("b", 6, 0), Line("c", 5, 0), Line("d", 4, 0), Line("e", 3, 0), Line("f", 2, 0)], 30)
    == `[{"name":"a","sent":7},{"name":"b","sent":6},{"name":"c","sent":5},{"name":"d","sent":4},{"name":"e","sent":3},{"name":"rest","sent":5}]`);
static assert(toJson([Line("q", 5_000, 0)], 4_000) == `[{"name":"rest","sent":4000}]`, "names that add up to more than was sent are not known");

Went through(Went w) {
    Went o;
    return wentFrom(wentJson(w), o) ? o : Went.init;
}
static assert(linesOf(through(again)) == linesOf(again) && through(again).month == DEC);
static assert(linesOf(counted(through(jan), JAN, read(later), ["203.0.113.9": "github"], inside())) == [Line("github", 30, 0)], "where the month began is kept too");
static assert(() { Went o; return !wentFrom(`{"month":"2026-12"`, o); }());
