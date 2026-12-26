module sent_test;

// 「[Opus 5.6] CTFE tests — failure shows as a compile error.」
// "set our own limiter, and see where things would fail first."

import sent;
import went : Line;
import etcd : Stays;

enum DEC = "2026-12", JAN = "2027-01";

// 「[Opus 5.6] The first count: what the card sent since it began, and the image's limit.」
enum first = counted(Kept.init, DEC, 4_000, 100_000);
static assert(sentOf(first) == 4_000 && limitOf(first) == 100_000 && !heldOf(first) && leftOf(first) == 96_000);

// 「[Opus 5.6] Set to what is left, the quota is mycelia's and not taken for the image's.」
Kept put(Kept k, long n) { k.put = n; k.next = n; return k; }
enum set = put(first, 96_000);
static assert(limitOf(counted(set, DEC, 5_000, 96_000)) == 100_000);
static assert(limitOf(counted(() { auto k = first; k.next = 96_000; return k; }(), DEC, 5_000, 96_000)) == 100_000, "ended between");

// 「[Opus 5.6] A reboot: the counter and the quota are the image's again, and what was sent stands.」
enum again = counted(put(counted(set, DEC, 30_000, 96_000), 70_000), DEC, 500, 100_000);
static assert(sentOf(again) == 30_500 && limitOf(again) == 100_000 && leftOf(again) == 69_500);

// 「[Opus 5.6] A month that begins is counted from there, and not from the reboot.」
enum jan = counted(again, JAN, 700, 69_500);
static assert(jan.month == JAN && sentOf(jan) == 0 && sentOf(counted(jan, JAN, 900, 69_500)) == 200);
static assert(sentOf(counted(counted(jan, JAN, 900, 69_500), JAN, 50, 100_000)) == 250, "and a reboot in it is added on");
static assert(sentOf(counted(again, JAN, 60, 100_000)) == 0, "a month that begins while the machine is off");

// 「[Opus 5.6] What etcd says goes before the image, 0 too.」
Kept told(Kept k, long n) { k.said = n; return k; }
static assert(limitOf(told(set, 10_000)) == 10_000 && limitOf(told(set, 0)) == 0 && heldOf(told(set, 0)) && limitOf(told(set, -1)) == 100_000);
static assert(heldOf(told(set, 4_000)) && leftOf(told(set, 3_000)) == 0 && !heldOf(told(set, 4_001)));

static assert(!setAgain(set, 96_000, 0) && !setAgain(set, 96_000, 1_000), "a hundredth off is left");
static assert(setAgain(set, 96_000, 1_001), "more is not");
static assert(setAgain(told(set, 0), 96_000, 0) && !setAgain(told(set, 0), 0, 0), "held");
static assert(setAgain(told(set, 200_000), 1_000, 1_000), "a held one that was given more");

enum NOON = 1_798_286_400L;
static assert(utc(NOON) == "2026-12-26T12:00:00Z" && monthOf(NOON) == DEC && monthOf(NOON + 6 * 24 * 3600) == JAN);
enum last = Said(NOON, DEC, 4_000, 100_000, false, 1);
static assert(sayAgain(Said.init, set, NOON, 0) && !sayAgain(last, set, NOON + 3_599, 1) && sayAgain(last, set, NOON + 3_600, 1), "each hour");
static assert(!sayAgain(last, counted(set, DEC, 4_999, 96_000), NOON, 1) && sayAgain(last, counted(set, DEC, 5_000, 96_000), NOON, 1), "a hundredth");
static assert(sayAgain(last, told(set, 4_000), NOON, 1) && sayAgain(last, told(set, 90_000), NOON, 1), "held, and another limit");
static assert(sayAgain(last, set, NOON, 2) && !sayAgain(last, set, NOON, 0), "a name more, and not one less");

static assert(egressOf(`{"egress": 100000000, "month": "2026-12", "at": "2026-12-26T00:00:00Z"}`) == 100_000_000);
static assert(egressOf(`{"egress": 0}`) == 0 && egressOf(`{"egress": -1}`) == -1 && egressOf(`{"month": "2026-12"}`) == -1);
static assert(egressOf(`{"egress": "much"}`) == -1 && egressOf(`100`) == -1 && egressOf("") == -1);

// 「[Opus 5.6] As nft 1.1.7 said them on T, 2026-12-26.」
enum META = `{"nftables": [{"metainfo": {"version": "1.1.7", "release_name": "Commodore Bullmoose #8", "json_schema_version": 1}}, `;
long[2] says(string answer, string kind) {
    long b, u;
    long[2] none = [-1, -1];
    if (!nftSaid(answer, kind, b, u)) return none;
    long[2] both = [b, u];
    return both;
}
static assert(says(META ~ `{"counter": {"family": "inet", "name": "card", "table": "egress", "handle": 3, "packets": 4, "bytes": 1712}}]}`, "counter") == [1712, 0]);
static assert(says(META ~ `{"quota": {"family": "inet", "name": "spent", "table": "egress", "handle": 2, "bytes": 9000, "used": 4708, "inv": true}}]}`, "quota") == [9000, 4708]);
static assert(says(META[0 .. $ - 2] ~ `]}`, "counter") == [-1, -1] && says("", "quota") == [-1, -1] && says("Error: No such file", "quota") == [-1, -1]);

// 「[Opus 5.6] As teranos/QNTX server/usage_machines.go reads it.」
static assert(sentJson(set, NOON, null) == `{"month":"2026-12","sent":4000,"limit":100000,"held":false,"at":"2026-12-26T12:00:00Z","to":[{"name":"rest","sent":4000}]}`);
static assert(sentJson(set, NOON, [Line("q", 3_000, 1_000)]) == `{"month":"2026-12","sent":4000,"limit":100000,"held":false,"at":"2026-12-26T12:00:00Z","to":[{"name":"q","sent":3000,"said":1000},{"name":"rest","sent":1000}]}`);

Kept through(Kept k) {
    Kept o;
    return keptFrom(keptJson(k), o) ? o : Kept.init;
}
static assert(through(told(again, 7)) == told(again, 7));
static assert(() { Kept o; return !keptFrom(`{"month":"2026-12","before":4`, o); }(), "half a note is none");

static assert(!__traits(compiles, putBody("G", "o")));
static assert(putBody("G", "o", Stays.underLease("7")) == `{"key":"L3NlbnQvRw==","value":"bw==","lease":"7"}`);
