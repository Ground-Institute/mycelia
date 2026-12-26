module activity;
// "when we lose T ritual observability."
// "for long enough, and we know nothing is getting sent to K"
// "a live activity starts"
// "and the first ask is "T Sky down, start RCA ritual?""
// "like, maybe Mycelia owns the Starting and Stopping of it"
//
// 「[Fable 5.2] mycelia asks the person on the phone, as the machine: each call is one of」
// 「[Fable 5.2] remote-notification-service's contract (teranos/ios-common proto/rns/v1/rns.proto), said as」
// 「[Fable 5.2] Connect's JSON and signed by the key mycelia asks its node with (signed.d). The service is」
// 「[Fable 5.2] the one MYCELIA_RNS names and the phone the one MYCELIA_PHONE names; the activity is named」
// 「[Fable 5.2] as the machine is, MYCELIA_NODE. `mycelia activity ask` is run by the mycelia in the loop」
// 「[Fable 5.2] (sky.d) and never waited for: what it comes to is kept (asked.d).」

import asked;
import core.time : Duration, msecs, seconds;
import std.json : JSONValue, parseJSON;

// "no, the caller cant go longer than 25 min"
enum LASTS = 25 * 60;

// 「[Fable 5.2] How long the service is given to answer one call: a feed is held until it is displayed.」
enum ANSWERS_WITHIN = 25;

enum SERVICE = "/rns.v1.ActivityService/";
enum CATALOG = "https://github.com/teranos/elements/blob/main/catalog/v1/catalog.json";

// 「[Fable 5.2] Where the service is, the phone it reaches, and the machine's name for its activity.」
struct To {
    string service;
    string phone;
    string name;
}

struct Pace {
    // "you need to give it at least 6 seconds, before you decide to start the 1st feed"
    Duration firstFeedAfter = 6.seconds;
    // 「[Fable 5.2] How often the answer is read: each read is one call.」
    Duration readsEvery = 2.seconds;
    // "feed after approval is allowed to happen immediately after. and continues with 6s cadence"
    Duration feedsEvery = 6.seconds;
    long lasts = LASTS;
}

// 「[Fable 5.2] The island's A2UI surface, as teranos/ios-common's activity writes it (activity/source/activity.d」
// 「[Fable 5.2] surface): the island draws the Pill's title and the lead Approval's says.」
JSONValue surfaceOf(string name, string text, long due, bool asking = false) {
    JSONValue approval = parseJSON(`{"id":"waits","component":"Approval","checks":[],"value":{"@path":"/stands"},"says":"","options":[]}`);
    approval["title"] = text.length ? text : name;
    if (asking) {
        approval["says"] = name ~ " asks";
        approval["options"].array ~= parseJSON(`{"label":"yes","means":"yes","steps":[{"says":"Approved","settles":"stands"}]}`);
        approval["options"].array ~= parseJSON(`{"label":"no","means":"no","steps":[{"says":"Denied","settles":"stands"}]}`);
    }
    approval["action"] = parseJSON(`{"event":{"name":"decided","context":{"stands":{"@path":"/stands"}}}}`);
    approval["action"]["event"]["context"]["waits"] = "activity/" ~ name;
    if (asking) approval["action"]["event"]["context"]["proposal"] = text;

    JSONValue create = parseJSON(`{"components":[{"id":"root","component":"Pill","child":"waits","title":{"@path":"/title"}}]}`);
    create["surfaceId"] = "activity/" ~ name;
    create["catalogId"] = CATALOG;
    create["components"].array ~= approval;
    JSONValue data = ["title": text.length ? text : name];
    create["dataModel"] = data;
    JSONValue metadata = ["due": due];
    create["metadata"] = metadata;
    JSONValue message = ["version": "1.0"];
    message["createSurface"] = create;
    return message;
}

// 「[Fable 5.2] A moment as the contract's Timestamp is written in JSON.」
string stampOf(long unix) {
    import std.datetime.systime : SysTime;
    import std.datetime.timezone : UTC;
    return SysTime.fromUnixTime(unix, UTC()).toISOExtString();
}

JSONValue startOf(To to, string word, string body_, long now, long lasts) {
    JSONValue j = ["activity": to.name, "phone": to.phone, "word": word, "title": to.name, "body": body_];
    j["a2ui"] = [surfaceOf(to.name, "", now + lasts)];
    // "When the time expires, it's gone"
    j["ends"] = stampOf(now + lasts);
    return j;
}

JSONValue feedOf(To to, string text, long due) {
    JSONValue j = ["activity": to.name, "name": text];
    j["a2ui"] = [surfaceOf(to.name, text, due)];
    return j;
}

JSONValue askOf(To to, string question, string of, long due) {
    JSONValue j = ["activity": to.name, "proposal": question, "of": of];
    j["a2ui"] = [surfaceOf(to.name, question, due, true)];
    return j;
}

JSONValue endOf(To to, string start, string unanswered, long now) {
    JSONValue j = ["activity": to.name, "start": start, "unanswered": unanswered];
    j["a2ui"] = [surfaceOf(to.name, "", now)];
    return j;
}

// 「[Fable 5.2] As whom mycelia asks: the did:key of the key it holds, for the one who lists the service's callers.」
private string asWhom() {
    import sacred_error : SacredError;
    import signed : keptKey, keyFile;
    static import dq.sign;
    SacredError why;
    scope (exit) why.release();
    auto key = keptKey(keyFile(), why);
    if (!key.held) return "mycelia holds no key to ask as";
    char[64] buf = void;
    return "mycelia asked as " ~ dq.sign.didOf(buf, key.public_()).idup;
}

// 「[Fable 5.2] One call of the contract. Null where the service did what was asked, with its answer in」
// 「[Fable 5.2] said; else what it refused or why it was not reached, whole.」
string call(To to, string rpc, JSONValue asks, out JSONValue said) {
    import http : httpPostInto, ToNode;
    import std.conv : to_ = to;
    import std.json : JSONException;
    auto dest = new char[256 * 1024];
    auto body_ = asks.toString;
    auto r = httpPostInto(to.service ~ SERVICE ~ rpc, body_, ToNode(), dest, ANSWERS_WITHIN, "application/json");
    if (r.code != 0)
        return rpc ~ ": the service at " ~ to.service ~ " was not reached: " ~ r.why().idup;
    if (r.overran)
        return rpc ~ ": " ~ r.why().idup;
    auto answered = dest[0 .. r.len].idup;
    if (r.status != 200)
        return rpc ~ ": the service answered " ~ r.status.to_!string ~ ": " ~ answered
            ~ (r.why().length ? "; " ~ r.why().idup : "") ~ "; " ~ asWhom();
    try
        said = parseJSON(answered.length ? answered : "{}");
    catch (JSONException e)
        return rpc ~ ": the service answered 200 with what is no JSON: " ~ e.msg ~ ": " ~ answered;
    return null;
}

private void say(string line) {
    import said : said;
    import std.stdio : stderr;
    // 「[Fable 5.2] The moment as said writes it, and the line whole after it: said cuts a line at 2048.」
    said("mycelia: ");
    stderr.writeln(line);
    stderr.flush();
}

// 「[Fable 5.2] What was refused is kept in the answer's place and said, and nothing after it is asked.」
private int refused(const(char)[] home, long now, Asked a, string why) {
    a.refused = why;
    if (auto unkept = keep(home, now, a)) say(unkept);
    say(why);
    return 1;
}

private string strOf(JSONValue j, string key) {
    import std.json : JSONType;
    if (j.type != JSONType.object) return null;
    auto v = key in j;
    return v !is null && v.type == JSONType.string ? v.str : null;
}

// 「[Opus 5.6] The moment a Timestamp of the contract names, as unix seconds; 0 where it names none.」
long unixOf(string stamp) {
    import std.datetime.systime : SysTime;
    if (stamp.length == 0) return 0;
    try
        return SysTime.fromISOExtString(stamp).toUnixTime();
    catch (Exception)
        return 0;
}

// "it's just feed and ask."
// 「[Opus 5.6] What the work says of itself now: a line to feed, and the question it waits on an answer to, by the」
// 「[Opus 5.6] name the work gave it. Each is empty where there is none.」
struct Says {
    string line;
    string of;
    string question;
}

// 「[Opus 5.6] The first line is what is fed, the second is `<name> <question>`.」
Says saysIn(string printed) {
    import std.string : indexOf, splitLines, strip;
    auto lines = printed.splitLines;
    Says s;
    if (lines.length) s.line = lines[0].strip;
    if (lines.length < 2) return s;
    auto second = lines[1].strip;
    const at = second.indexOf(' ');
    if (at > 0) {
        s.of = second[0 .. at];
        s.question = second[at + 1 .. $].strip;
    }
    return s;
}

// 「[Opus 5.6] works is run with the moment of the press, and says how the work goes; or with that, a question's name」
// 「[Opus 5.6] and what it came to, which it hands to the work. Nothing where it did not run, and why says the last.」
private Says worked(const(string)[] works, long since, const(string)[] handed, out string why) {
    import std.conv : to_ = to;
    import std.process : Config, execute;
    try {
        auto r = execute(works ~ since.to_!string ~ handed, null, Config.stderrPassThrough, 4096);
        if (r.status == 0) return saysIn(r.output);
        why = works[0] ~ " exited " ~ r.status.to_!string ~ (handed.length
            ? " and " ~ handed[1] ~ " did not reach the one who asked" : " and did not say how the work goes");
    } catch (Exception e)
        why = works[0] ~ " did not run: " ~ e.msg;
    return Says.init;
}

// 「[Opus 5.6] What was pressed on question, on the activity a yes left standing: yes, no, or `! ` and why there is」
// 「[Opus 5.6] none. closes is when the service ends the activity, which an answer puts off.」
private string askedOn(To to, const(string)[] works, long since, string question, string of, ref long closes, Pace pace) {
    import core.stdc.time : time;
    import core.thread : Thread;
    import core.time : MonoTime;
    import std.json : JSONType;
    JSONValue said;
    if (auto no = call(to, "Ask", askOf(to, question, of, closes), said)) return "! " ~ no;
    auto told = MonoTime.currTime;
    while (time(null) < closes) {
        if (auto no = call(to, "Answer", JSONValue(["activity": to.name]), said)) return "! " ~ no;
        if (strOf(said, "proposal") == question && said.type == JSONType.object)
            if (auto answer = "answer" in said) {
                auto option = strOf(*answer, "option");
                if (option.length) {
                    if (const later = unixOf(strOf(*answer, "closes"))) closes = later;
                    return option;
                }
            }
        // 「[Opus 5.6] The work goes on hearing that it is carried while its question waits.」
        if (MonoTime.currTime - told >= pace.feedsEvery) {
            string why;
            worked(works, since, null, why);
            told = MonoTime.currTime;
        }
        Thread.sleep(pace.readsEvery);
    }
    return "! " ~ question ~ " was not answered: nothing was pressed while the activity stood, until " ~ stampOf(closes);
}

// "Mycelia would be able to say multiple things about this, including that the ritual is approved"
// "it would be way more interesting if it kept streaming for like 5 minutes, so you actually see what happened."
// "it's just feed and ask."
// 「[Opus 5.6] After a yes, until the service ends the activity: that it is approved, and then each line the」
// 「[Opus 5.6] work says that is not the one fed before it, and each question it asks. The press is kept by then,」
// 「[Opus 5.6] so what is not fed is said and changes nothing of it.」
private void feedsOf(To to, const(string)[] works, long pressed, long closes, Pace pace) {
    import core.stdc.time : time;
    import core.thread : Thread;
    JSONValue said;
    // 「[Opus 5.6] over is the question that was last seen to its end, and sinceAsked whether a line was fed after it.」
    string fed, unsaid, over, came;
    bool sinceAsked;
    bool feeds(string line) {
        if (auto no = call(to, "Feed", feedOf(to, line, closes), said)) {
            say(line ~ " was not fed: " ~ no);
            return false;
        }
        sinceAsked = true;
        return true;
    }
    auto now = Says("Approved");
    while (true) {
        if (now.line.length && now.line != fed) {
            if (!feeds(now.line)) return;
            fed = now.line;
        }
        if (now.question.length && now.of != over) {
            // "same rule for approval, but for an approval a feed needs to have been displayed first."
            auto of = fed;
            if (!sinceAsked) {
                of = "You said " ~ came;
                if (!feeds(of)) return;
            }
            say("asked on the phone: " ~ now.question);
            const got = askedOn(to, works, pressed, now.question, of, closes, pace);
            say(now.question ~ " " ~ got);
            over = now.of;
            if (got[0] != '!') {
                came = got;
                sinceAsked = false;
            }
            string unhanded;
            worked(works, pressed, [now.of, got], unhanded);
            if (unhanded.length) say(unhanded);
        } else
            Thread.sleep(pace.feedsEvery);
        if (time(null) >= closes) return;
        string why;
        now = worked(works, pressed, null, why);
        if (why.length && why != unsaid) say(why);
        unsaid = why;
    }
}

// 「[Fable 5.2] Asks the person question on the phone, of what is fed first, and reads the answer until it」
// 「[Fable 5.2] holds a press or the activity's time is up. 0 where a press was kept. Asked while the same」
// 「[Fable 5.2] question still waits, as a mycelia started again asks, it starts nothing and reads on.」
int ask(To to, const(char)[] home, string word, string feed, string question, long now, Pace pace = Pace.init, const(string)[] works = null) {
    import core.stdc.time : time;
    import core.thread : Thread;
    import std.json : JSONType;

    string why;
    auto a = kept(home, why);
    if (why.length) say(why);
    JSONValue said;
    if (!(asking(a, now) && a.proposal == question)) {
        a = Asked(null, feed, question, now + pace.lasts);
        if (auto no = call(to, "Start", startOf(to, word, feed, now, pace.lasts), said)) return refused(home, now, a, no);
        a.start = strOf(said, "start");
        if (a.start.length == 0) return refused(home, now, a, "Start: the service named no start: " ~ said.toString);
        if (auto unkept = keep(home, now, a)) say(unkept);
        Thread.sleep(pace.firstFeedAfter);
        if (auto no = call(to, "Feed", feedOf(to, feed, a.ends), said)) return refused(home, now, a, no);
        // "same rule for approval, but for an approval a feed needs to have been displayed first."
        if (auto no = call(to, "Ask", askOf(to, question, feed, a.ends), said)) return refused(home, now, a, no);
    }
    // "Answer says what was pressed. The caller asks; the service never calls back." (rns.proto)
    const began = time(null);
    while (true) {
        if (auto no = call(to, "Answer", JSONValue(["activity": to.name]), said)) return refused(home, now, a, no);
        if (strOf(said, "start") != a.start)
            return refused(home, now, a, question ~ " was not answered: " ~ a.start ~ " is over, and "
                ~ strOf(said, "start") ~ " was started since");
        if (strOf(said, "proposal") == question && said.type == JSONType.object) {
            if (auto answer = "answer" in said) {
                auto option = strOf(*answer, "option");
                if (option.length) {
                    // 「[Fable 5.2] Another mycelia reading the same answer kept it first: it is kept once.」
                    auto before = kept(home, why);
                    if (before.start == a.start && before.answer.length) return 0;
                    a.answer = option;
                    if (auto unkept = keep(home, now, a)) {
                        say(unkept);
                        return 1;
                    }
                    if (option == "yes" && works.length)
                        feedsOf(to, works, time(null), unixOf(strOf(*answer, "closes")), pace);
                    return 0;
                }
            }
        }
        if (now + (time(null) - began) >= a.ends)
            return refused(home, now, a, question ~ " was not answered: nothing was pressed in the activity's time, which ended at " ~ stampOf(a.ends));
        Thread.sleep(pace.readsEvery);
    }
}

// 「[Fable 5.2] Ends what waits for a press, while it still waits. Nothing waiting, nothing is ended.」
int end(To to, const(char)[] home, long now) {
    string why;
    auto a = kept(home, why);
    if (why.length) say(why);
    if (!asking(a, now)) return 0;
    JSONValue said;
    if (auto no = call(to, "End", endOf(to, a.start, a.proposal, now), said)) return refused(home, now, a, no);
    a.refused = a.proposal ~ " was ended unanswered";
    if (auto unkept = keep(home, now, a)) say(unkept);
    return 0;
}

// 「[Fable 5.2] `mycelia activity ask <word> <what it displays> <yes or no question>` and `mycelia activity end`.」
int activityMain(string[] args, const(char)[] home) {
    import core.stdc.time : time;
    import std.algorithm.searching : endsWith, startsWith;
    import std.process : environment;
    import std.stdio : stderr;

    enum usage = "mycelia activity ask <word> <what it displays> <yes or no question> | mycelia activity end";
    To to;
    try {
        to = To(environment.get("MYCELIA_RNS", ""), environment.get("MYCELIA_PHONE", ""), environment.get("MYCELIA_NODE", ""));
    } catch (Exception e) {
        stderr.writeln("mycelia activity: the environment was not read: ", e.msg);
        return 1;
    }
    while (to.service.endsWith("/")) to.service = to.service[0 .. $ - 1];
    string unnamed = to.service.length == 0 ? "MYCELIA_RNS names no service" : to.phone.length == 0 ? "MYCELIA_PHONE names no phone"
        : to.name.length == 0 ? "MYCELIA_NODE names no machine to name the activity as" : null;
    if (unnamed.length) {
        stderr.writeln("mycelia activity: nothing was asked: ", unnamed);
        return 1;
    }
    // 「[Fable 5.2] What is signed and what is fed never cross the wire in the clear, as activity holds it.」
    if (!to.service.startsWith("https://")) {
        stderr.writeln("mycelia activity: nothing was asked: MYCELIA_RNS is ", to.service, ", and mycelia speaks to the service over https alone");
        return 1;
    }
    const now = cast(long) time(null);
    // 「[Opus 5.6] What MYCELIA_SKY_WORKS names says how the work a yes started goes; naming none, nothing is fed after a yes.」
    if (args.length == 4 && args[0] == "ask") {
        import std.array : split;
        return ask(to, home, args[1], args[2], args[3], now, Pace.init, environment.get("MYCELIA_SKY_WORKS", "").split);
    }
    if (args.length == 1 && args[0] == "end") return end(to, home, now);
    stderr.writeln(usage);
    return 2;
}
