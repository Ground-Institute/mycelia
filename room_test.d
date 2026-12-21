module room_test;

// 「[Fable 5.2] CTFE tests — failure shows as a compile error.」

// "Mycelia could just say, I am going to deploy this soon, but not now, because of reason xyz"
import room : Held, heldBy, saidBy, saidOf, saysBeside, wordOf;

enum healthy = saidOf(1797600000, 41, false, [Held("devkq", 900, 0), Held("K", 540, 540)]);
static assert(healthy == "at 1797600000\npid 41\nservice devkq 900 0\nservice K 540 540\n");
static assert(saidBy(healthy) == 41);

// 「[Fable 5.2] Every service has answered healthy for as long as its pbt says: there is room.」
static assert(heldBy(healthy, false) is null);

// 「[Fable 5.2] k, 2026-12-18 14:33: K started, and a build beside it is held, with the reason.」
enum starting = saidOf(1797600000, 41, false, [Held("devkq", 900, 0), Held("K", 41, 540)]);
static assert(heldBy(starting, false) == "K has answered healthy for 41 s, and is let be until it has for 540 s");

// 「[Fable 5.2] K's own next tree is not held by K: it is how K gets well.」
static assert(heldBy(starting, false, "K") is null);
static assert(heldBy(starting, false, "devkq") !is null);

// 「[Fable 5.2] A service that does not answer holds as one that only just did.」
enum down = saidOf(1797600000, 41, false, [Held("K", -1, 540)]);
static assert(heldBy(down, false) == "K does not answer healthy, and has to for 540 s");
static assert(heldBy(down, false, "K") is null);

// 「[Fable 5.2] While mycelia asks what to put, a put may be under way: held, whoever it is for.」
enum asking = saidOf(1797600000, 41, true, [Held("K", 600, 540)]);
static assert(heldBy(asking, false) == "mycelia is asking what to put, and puts it");
static assert(heldBy(asking, false, "K") == "mycelia is asking what to put, and puts it");

// 「[Fable 5.2] Both, said together.」
enum both = saidOf(1797600000, 41, true, [Held("K", -1, 540)]);
static assert(heldBy(both, false) == "mycelia is asking what to put, and puts it; K does not answer healthy, and has to for 540 s");

// 「[Fable 5.2] Nothing said, or said by a mycelia that runs no more: held, and it says which.」
static assert(heldBy("", false) == "mycelia has said nothing of this machine's room");
static assert(heldBy(healthy, true) == "the mycelia that last said of this machine's room runs no more");

// 「[Fable 5.2] A machine with no service that says healthy_for has room whenever mycelia is not asking.」
static assert(heldBy(saidOf(1797600000, 41, false, []), false) is null);

// 「[Fable 5.2] A line that is not mycelia's holds nothing and frees nothing.」
static assert(heldBy("at 1\npid 2\nservice K many 540\n", false) == "K does not answer healthy, and has to for 540 s");
static assert(saidBy("nothing") == 0);

// 「[Opus 5.5] The word is beside the room, and nowhere without one; nothing is said while it is not overloaded.」
static assert(saysBeside("/run/mycelia/room") == "/run/mycelia/room.says");
static assert(saysBeside("") is null);
static assert(wordOf(true) == "i am overloaded\n");
static assert(wordOf(false) == "");
