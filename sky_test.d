module sky_test;

// 「[Fable 5.2] CTFE tests: a failure shows as a compile error.」

import sky;

// "Thats like, 40 minutes of knowing its bad"
static assert(minutesOf(`{"days":0,"files":0,"bytes":0,"oldest":0,"minutes":85,"rows":774,"since":1797941336}`) == 85);
static assert(minutesOf(`{"days":0,"files":1,"bytes":3065,"oldest":1797946470,"minutes":0,"rows":2,"since":1797946470}`) == 0);
// 「[Fable 5.2] A ground from before it said minutes, and one that said something else, name none.」
static assert(minutesOf(`{"days":3,"files":2,"bytes":74,"oldest":1796428800}`) == -1);
static assert(minutesOf("ground built-main-12\n") == -1);
static assert(rowsOf(`{"days":0,"files":0,"bytes":0,"oldest":0,"minutes":85,"rows":774,"since":1797941336}`) == 774);
static assert(rowsOf(`{"days":3,"files":2,"bytes":74,"oldest":1796428800}`) == -1);
static assert(minutesOf(`{"minutes":"85"}`) == -1);
static assert(minutesOf("") == -1);

// "where N is more than 40"
static assert(saysOf(0) is null);
static assert(saysOf(40) is null);
static assert(saysOf(41) == "Sky down for 41 minutes");
static assert(saysOf(85) == "Sky down for 85 minutes");
static assert(saysOf(-1) is null);

static assert(commandOf("", "/home/p") == ["/home/p/.local/bin/ground", "behind"]);
static assert(commandOf("", "/home/p/") == ["/home/p/.local/bin/ground", "behind"]);
static assert(commandOf("/var/lib/ground/current/bin/ground", "/home/p") == ["/var/lib/ground/current/bin/ground", "behind"]);

static assert(unsaidOf(["/g", "behind"], 1, "ground behind: the store would not open\n")
    == "/g behind did not say how far behind sky is: it exited 1: ground behind: the store would not open");
static assert(unsaidOf(["/g", "behind"], 0, `{"days":3}` ~ "\n")
    == `/g behind did not say how far behind sky is: it named no minutes: {"days":3}`);

static assert(keptPathOf("/home/p") == "/home/p/.local/state/ug/behind");

static assert(due(0, 100));
static assert(!due(100, 159));
static assert(due(100, 160));

// 「[Fable 5.2] What `mycelia behind` answers from what is kept: ground's answer while it is fresh.」
static assert(wordOf(1000, `{"days":0,"minutes":85}`, 1100).says == `{"days":0,"minutes":85}`);
static assert(wordOf(1000, `{"days":0,"minutes":85}`, 1100).status == 0);
static assert(wordOf(0, "", 1100).status == 1);
// "and the first ask is "T Sky down, start RCA ritual?""
static assert(questionOf("T") == "T Sky down, start RCA ritual?");
static assert(questionOf("") == "Sky down, start RCA ritual?");
// 「[Fable 5.2] A ground from before it said minutes still says its days, and ag draws those.」
static assert(wordOf(1000, `{"days":3,"files":2,"bytes":74,"oldest":1796428800}`, 1100).status == 0);
// 「[Fable 5.2] What was kept in ground's answer's place is said as it is, and is no answer.」
static assert(wordOf(1000, "/g behind did not say how far behind sky is: it exited 1: no", 1100).status == 1);
static assert(wordOf(1000, "/g behind did not say how far behind sky is: it exited 1: no", 1100).says
    == "/g behind did not say how far behind sky is: it exited 1: no");
static assert(wordOf(0, "", 1100).says == "mycelia keeps nothing of how far behind sky is");
static assert(wordOf(1000, `{"days":0,"minutes":85}`, 1000 + 181).status == 1);
static assert(wordOf(1000, `{"days":0,"minutes":85}`, 1000 + 181).says
    == "what mycelia keeps of how far behind sky is, is 181 seconds old: no mycelia asks ground here");
